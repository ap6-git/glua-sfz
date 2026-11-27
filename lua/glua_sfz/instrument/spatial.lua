local meta = SFZ.Instrument
local internal = SFZ._InstrumentInternal
local dbToGain = internal.dbToGain
local copyTable = internal.copyTable
local getCurveValue = internal.getCurveValue
local regionNumber = internal.regionNumber

function meta:IsValid()
    return self.Loaded == true
end

function meta:SetVolume(volume)
    self.Volume = math.Clamp(tonumber(volume) or 15, 0, 15)
    return self
end

function meta:SetMasterGainDB(decibels)
    self.MasterGainDB = math.Clamp(tonumber(decibels) or 0, -60, 36)
    return self
end

function meta:SetPolyphony(polyphony)
    self.Polyphony = math.max(1, math.floor(tonumber(polyphony) or 96))
    if self.SampleChannelLimitIsAutomatic then
        self.SampleChannelLimitPerSample = self.Polyphony
    else
        self.SampleChannelLimitPerSample = math.min(self.SampleChannelLimitPerSample, self.Polyphony)
    end
    return self
end

function meta:SetPosition(position)
    self.Position = position
    return self
end

function meta:GetPosition()
    local position = self.Position
    if isfunction(position) then
        local ok, result = pcall(position, self)
        if ok then position = result else position = nil end
    elseif isentity(position) then
        position = IsValid(position) and position:GetPos() or nil
    end

    return isvector(position) and position or nil
end

-- The performer gets a centered mix; everyone else hears the instrument in the world.
function meta:_IsLocalPerformer()
    local entity = self.NetworkEntity
    local player = LocalPlayer()
    local network = SFZ.Network

    return IsValid(entity)
        and IsValid(player)
        and network
        and network.IsPerformer
        and network.IsPerformer(entity, player) == true
end

-- Stereo samples use manual distance gain and pan rather than BASS 3D positioning.
function meta:_GetSpatialMix(position)
    if not isvector(position) then return 1, 0 end

    local listener = LocalPlayer()
    if not IsValid(listener) then return 1, 0 end

    local listenerPosition = listener:EyePos()
    local offset = position - listenerPosition
    local distance = offset:Length()
    local minDistance = self.SpatialMinDistance
    local maxDistance = math.max(minDistance + 1, self.SpatialMaxDistance)

    local normalizedDistance = math.Clamp((distance - minDistance) / (maxDistance - minDistance), 0, 1)
    local distanceGain = (1 - normalizedDistance) ^ self.SpatialRolloff

    local pan = 0
    if distance > 0.001 then
        local direction = offset / distance
        local listenerRight = listener:EyeAngles():Right()
        pan = math.Clamp(direction:Dot(listenerRight) * self.SpatialPanStrength, -1, 1)
    end

    -- Keep distance attenuation, but center the seated performer's mix.
    if self:_IsLocalPerformer() then
        pan = 0
    end

    return distanceGain, pan
end

function meta:_GetControllerValue(controller)
    return math.Clamp(tonumber(self.Controllers[controller]) or 0, 0, 127)
end

function meta:_GetCurveValue(curveIndex, value)
    return getCurveValue(self.Data.curves, curveIndex, value)
end

function meta:_RegionPassesControllers(region)
    for _, range in ipairs(region._controllerRanges or {}) do
        local value = self:_GetControllerValue(range.controller)
        if value < range.low or value > range.high then
            return false
        end
    end

    return true
end

function meta:_RegionPassesNote(region, note, velocity, channel, randomValue)
    local key = regionNumber(region, "key", nil)
    local lowKey = regionNumber(region, "lokey", key or 0)
    local highKey = regionNumber(region, "hikey", key or 127)

    if lowKey ~= -1 and highKey ~= -1 and (note < lowKey or note > highKey) then
        return false
    end

    local lowVelocity = regionNumber(region, "lovel", 1)
    local highVelocity = regionNumber(region, "hivel", 127)
    if velocity < lowVelocity or velocity > highVelocity then
        return false
    end

    local lowChannel = regionNumber(region, "lochan", 1)
    local highChannel = regionNumber(region, "hichan", 16)
    local sfzChannel = (tonumber(channel) or 0) + 1
    if sfzChannel < lowChannel or sfzChannel > highChannel then
        return false
    end

    if not self:_RegionPassesControllers(region) then
        return false
    end

    local lowRandom = regionNumber(region, "lorand", 0)
    local highRandom = regionNumber(region, "hirand", 1)
    if randomValue < lowRandom or randomValue >= highRandom then
        return false
    end

    return true
end

function meta:_GetVoiceVolume(region, velocity)
    local decibels = regionNumber(region, "volume", 0) + regionNumber(region, "group_volume", 0)
    local velocityTrack = regionNumber(region, "amp_veltrack", regionNumber(self.Data.global, "amp_veltrack", 100))

    local velocityTrackCC = regionNumber(region, "amp_veltrack_oncc99", 0)
    local velocityTrackCurve = regionNumber(region, "amp_veltrack_curvecc99", 0)
    if velocityTrackCC ~= 0 then
        velocityTrack = velocityTrack + velocityTrackCC * self:_GetCurveValue(velocityTrackCurve, self:_GetControllerValue(99))
    end

    velocity = math.Clamp(velocity, 1, 127)
    if velocityTrack ~= 0 then
        decibels = decibels + (40 * math.log10(velocity / 127)) * (velocityTrack / 100)
    end

    local amplitude = 1
    for _, mod in ipairs(region._volumeMods or {}) do
        decibels = decibels + mod.amount * self:_GetCurveValue(mod.curve, self:_GetControllerValue(mod.controller))
    end

    for _, mod in ipairs(region._amplitudeMods or {}) do
        local normalized = self:_GetCurveValue(mod.curve, self:_GetControllerValue(mod.controller))
        amplitude = amplitude * math.Clamp(mod.amount / 100 * normalized, 0, 2)
    end

    return dbToGain(decibels) * amplitude * self.Volume * dbToGain(self.MasterGainDB)
end

function meta:_GetVoicePan(region)
    -- Ignore region pan for the performer as well.
    if self:_IsLocalPerformer() then return 0 end

    local pan = regionNumber(region, "pan", 0) / 100
    local amount = region._panModAmount or 0
    if amount ~= 0 then
        pan = pan + self:_GetCurveValue(region._panModCurve or 1, self:_GetControllerValue(10)) * (amount / 100)
    end

    return math.Clamp(pan, -1, 1)
end

function meta:_GetPitchRate(region, note, channel)
    local center = regionNumber(region, "pitch_keycenter", regionNumber(region, "key", 60))
    local keyTrack = regionNumber(region, "pitch_keytrack", 100) / 100
    local semitones = ((note - center) * keyTrack)
    semitones = semitones + (regionNumber(region, "tune", 0) / 100)
    semitones = semitones + regionNumber(region, "transpose", 0)
    semitones = semitones + (self.PitchBends[channel or 0] or 0)

    return 2 ^ (semitones / 12)
end

function meta:_GetReleaseMinimumVolume(region, velocity)
    if self.ReleaseGain <= 0 or self.ReleaseMinimumGain <= 0 then return 0 end

    -- Keep a quiet release floor, capped at the note's own volume.
    local noteVolume = self:_GetVoiceVolume(region, velocity)
    local referenceVolume = math.Clamp(self:_GetVoiceVolume(region, 127), 0, 1)
    return math.min(noteVolume, referenceVolume * self.ReleaseMinimumGain)
end

function meta:_GetReleaseTime(region)
    local release = math.max(0, regionNumber(region, "ampeg_release", regionNumber(self.Data.global, "ampeg_release", 0.03)))

    local releaseCC = regionNumber(region, "ampeg_release_oncc72", 0)
    if releaseCC ~= 0 then
        release = release + releaseCC * self:_GetCurveValue(regionNumber(region, "ampeg_release_curvecc72", 0), self:_GetControllerValue(72))
    end

    -- Approximate half-pedal release; sound.PlayFile channels cannot apply a true envelope.
    local pedalAmount = regionNumber(region, "ampeg_releasecc64", 0)
    if pedalAmount ~= 0 then
        local pedalCurve = regionNumber(region, "ampeg_release_curvecc64", 0)
        local pedalValue = self:_GetCurveValue(pedalCurve, self:_GetControllerValue(64))
        release = release * (1 + math.Clamp(pedalAmount / 100 * pedalValue, 0, 2))
    end

    -- The Salamander bank uses long high-note releases, so clamp rather than shorten them aggressively.
    return math.Clamp(release, 0.005, self.MaxReleaseTime or 8.0)
end

function meta:_GetSustainThreshold()
    return math.Clamp(self.SustainThreshold or 64, 1, 127)
end

function meta:_IsSustainDown()
    return self:_GetControllerValue(64) >= self:_GetSustainThreshold()
end

function meta:_PlayPedalNoise(kind)
    if not self.PedalNoiseEnabled or self.PedalNoiseVolume <= 0 then return end

    local pedalSamples = kind == "down"
        and {"sound/soundfonts/moonlight/48khz24bit/pedalD1.mp3", "sound/soundfonts/moonlight/48khz24bit/pedalD2.mp3"}
        or {"sound/soundfonts/moonlight/48khz24bit/pedalU1.mp3", "sound/soundfonts/moonlight/48khz24bit/pedalU2.mp3"}
    local path = pedalSamples[math.random(1, #pedalSamples)]
    local spatialGain, spatialPan = self:_GetSpatialMix(self:GetPosition())

    for index = #self.PedalChannels, 1, -1 do
        local entry = self.PedalChannels[index]
        if not IsValid(entry.channel) then table.remove(self.PedalChannels, index) end
    end

    while #self.PedalChannels >= self.PedalChannelLimit do
        local oldest = table.remove(self.PedalChannels, 1)
        if IsValid(oldest.channel) then pcall(oldest.channel.Stop, oldest.channel) end
    end

    pcall(sound.PlayFile, path, "noplay noblock", function(channel)
        if not self.Loaded or not IsValid(channel) then return end
        -- Normalize instrument volume so pedal noise stays within the 0-1 range.
        local instrumentGain = math.Clamp((self.Volume or 15) / 15, 0, 1)
        local volume = math.Clamp(self.PedalNoiseVolume * spatialGain * instrumentGain, 0, 1)
        pcall(function()
            channel:SetVolume(volume)
            if channel.SetPan then channel:SetPan(spatialPan) end
            channel:Play()
        end)
        self.PedalChannels[#self.PedalChannels + 1] = {channel = channel, startedAt = CurTime()}
    end)
end

function meta:_FlushSustainedNotes()
    local sustained = self.SustainedNotes
    self.SustainedNotes = {}
    for _, record in ipairs(sustained) do
        self:_ReleaseNoteRecord(record, true)
    end
end

