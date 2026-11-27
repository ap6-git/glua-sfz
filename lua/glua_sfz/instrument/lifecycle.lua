local meta = SFZ.Instrument
local internal = SFZ._InstrumentInternal
local dbToGain = internal.dbToGain
local copyTable = internal.copyTable
local getCurveValue = internal.getCurveValue
local regionNumber = internal.regionNumber

function meta:_Think()
    if not self.Loaded then return end

    local now = CurTime()
    local position = self.Position and self:GetPosition() or nil
    local remove = {}
    local timeCheckInterval = self.VoiceTimeCheckInterval or 0.05
    local spatialGain, spatialPan = self:_GetSpatialMix(position)

    for id, voice in pairs(self.Voices) do
        local channel = voice.channel
        if voice.removed then
            remove[#remove + 1] = voice
        elseif channel then
            if not IsValid(channel) then
                remove[#remove + 1] = voice
            else
                local envelope = 1

                if voice.startedAt and voice.attackTime and voice.attackTime > 0 then
                    envelope = math.Clamp((now - voice.startedAt) / voice.attackTime, 0, 1)
                end

                if voice.releaseStarted then
                    local fraction = math.Clamp((now - voice.releaseStarted) / voice.releaseDuration, 0, 1)
                    envelope = voice.releaseStartGain * math.pow(1 - fraction, self.ReleaseCurve or 0.75)
                    if fraction >= 1 then
                        self:_RemoveVoice(voice, true)
                        remove[#remove + 1] = voice
                    end
                end

                if not voice.removed and now >= (voice.nextTimeCheck or 0) then
                    voice.nextTimeCheck = now + timeCheckInterval
                    if voice.endSeconds then
                        local okTime, playedTime = pcall(channel.GetTime, channel)
                        if okTime and playedTime >= voice.endSeconds then
                            self:_RemoveVoice(voice, true)
                            remove[#remove + 1] = voice
                        end
                    end
                end

                if not voice.removed then
                    local noteVolume = self:_GetVoiceVolume(voice.region, voice.velocity) * envelope
                    if voice.releaseStarted then
                        noteVolume = math.max(noteVolume, self:_GetReleaseMinimumVolume(voice.region, voice.velocity))
                    end
                    local volume = math.Clamp(noteVolume * spatialGain, 0, 20)
                    if not voice.lastAppliedVolume or math.abs(volume - voice.lastAppliedVolume) > 0.00001 then
                        channel:SetVolume(volume)
                        voice.lastAppliedVolume = volume
                    end

                    local playbackRate = self:_GetPitchRate(voice.region, voice.note, voice.midiChannel)
                    if not voice.lastPlaybackRate or math.abs(playbackRate - voice.lastPlaybackRate) > 0.0001 then
                        channel:SetPlaybackRate(playbackRate)
                        voice.lastPlaybackRate = playbackRate
                    end

                    local pan = math.Clamp(self:_GetVoicePan(voice.region) + spatialPan, -1, 1)
                    if channel.SetPan and (not voice.lastPan or math.abs(pan - voice.lastPan) > 0.001) then
                        channel:SetPan(pan)
                        voice.lastPan = pan
                    end
                end
            end
        end
    end

    for _, voice in ipairs(remove) do
        self:_RemoveVoice(voice, false)
    end
end

function meta:StopAll()
    self._suppressSampleDispatch = true

    for _, voice in pairs(self.Voices) do
        self:_RemoveVoice(voice, true)
    end

    self.Voices = {}
    self.ActiveNotes = {}
    self.SustainedNotes = {}
    self._legatoCount = 0

    for _, entry in ipairs(self.PedalChannels) do
        if IsValid(entry.channel) then pcall(entry.channel.Stop, entry.channel) end
    end
    self.PedalChannels = {}

    for _, pool in pairs(self.SamplePools) do
        pool.waiting = {}
    end

    self._suppressSampleDispatch = false
    return true
end

function meta:Unload()
    if not self.Loaded then return end
    if self.UnbindEntity then self:UnbindEntity() end
    if SFZ.MIDI and SFZ.MIDI.Detach then SFZ.MIDI.Detach(self) end
    self:StopAll()
    self.Loaded = false
    self:_DestroySampleChannels()
    SFZ._Instruments[self] = nil
end

hook.Add("Think", "glua_sfz.InstrumentThink", function()
    for instrument in pairs(SFZ._Instruments) do
        instrument:_Think()
    end
end)

hook.Add("ShutDown", "glua_sfz.Cleanup", function()
    for instrument in pairs(SFZ._Instruments) do
        instrument:Unload()
    end
end)
