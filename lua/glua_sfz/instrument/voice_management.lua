local meta = SFZ.Instrument
local internal = SFZ._InstrumentInternal
local dbToGain = internal.dbToGain
local copyTable = internal.copyTable
local getCurveValue = internal.getCurveValue
local regionNumber = internal.regionNumber

function meta:_RemoveVoice(voice, stopChannel)
    if voice.removed then return end
    voice.removed = true

    self:_RemoveWaitingSampleVoice(voice)
    self:_ReturnSampleChannel(voice)

    self.Voices[voice.id] = nil
    if voice.noteRecord then
        voice.noteRecord.voices[voice.id] = nil
    end
end

function meta:_BeginVoiceRelease(voice, duration)
    if not voice or voice.removed or voice.releaseStarted then return end

    if not voice.channel then
        -- There is no channel to fade, so discard the voice rather than starting it late.
        if voice.awaitingSampleChannel then
            self:_RemoveVoice(voice, false)
            return
        end

        voice.pendingRelease = true
        voice.pendingReleaseDuration = duration or self:_GetReleaseTime(voice.region)
        return
    end

    local now = CurTime()
    local envelope = 1
    if voice.startedAt and voice.attackTime and voice.attackTime > 0 then
        envelope = math.Clamp((now - voice.startedAt) / voice.attackTime, 0, 1)
    end

    voice.releaseStarted = now
    voice.releaseDuration = math.max(0.005, duration or self:_GetReleaseTime(voice.region))
    -- Start the release from the current level to avoid a jump at key-off.
    voice.releaseStartGain = envelope * self.ReleaseGain

    -- Apply the first release step now; short notes may end before the next Think.
    if IsValid(voice.channel) then
        local spatialGain = self:_GetSpatialMix(self:GetPosition() or voice.initialPosition)
        local noteVolume = self:_GetVoiceVolume(voice.region, voice.velocity) * envelope * self.ReleaseGain
        local volume = math.Clamp(math.max(noteVolume, self:_GetReleaseMinimumVolume(voice.region, voice.velocity)) * spatialGain, 0, 20)
        pcall(voice.channel.SetVolume, voice.channel, volume)
        voice.lastAppliedVolume = volume
    end
end

function meta:_EnforceNotePolyphony(note, channelNumber, velocity, maximum, groupID)
    maximum = tonumber(maximum)
    if not maximum or maximum < 1 then return end

    -- note_selfmask lets a new note replace older notes at the same or lower velocity.
    -- Treat all regions triggered by one NoteOn as a single note when stealing voices.
    local batches = {}
    local batchSet = {}
    for _, voice in pairs(self.Voices) do
        if not voice.oneShot and not voice.releaseStarted and not voice.pendingRelease
            and voice.note == note and voice.midiChannel == channelNumber
            and (tonumber(voice.groupID) or 0) == (tonumber(groupID) or 0)
            and velocity >= (tonumber(voice.velocity) or 0) then
            local batch = voice.triggerBatch or voice
            if not batchSet[batch] then
                batchSet[batch] = true
                batches[#batches + 1] = {
                    key = batch,
                    createdAt = voice.createdAt
                }
            end
        end
    end

    table.sort(batches, function(a, b) return a.createdAt < b.createdAt end)
    while #batches >= maximum do
        local oldestBatch = batches[1].key
        local remove = {}
        for _, voice in pairs(self.Voices) do
            if not voice.oneShot and not voice.releaseStarted and not voice.pendingRelease
                and voice.note == note and voice.midiChannel == channelNumber
                and (tonumber(voice.groupID) or 0) == (tonumber(groupID) or 0)
                and (voice.triggerBatch or voice) == oldestBatch
                and velocity >= (tonumber(voice.velocity) or 0) then
                remove[#remove + 1] = voice
            end
        end

        for _, voice in ipairs(remove) do
            self:_BeginVoiceRelease(voice, self.NoteRetriggerFade)
        end
        table.remove(batches, 1)
    end
end

function meta:_StopOldestVoice()
    local oldestReleasing
    local oldestHeld

    for _, voice in pairs(self.Voices) do
        if not voice.removed then
            local releasing = voice.releaseStarted ~= nil or voice.pendingRelease == true
            if releasing then
                if not oldestReleasing or voice.createdAt < oldestReleasing.createdAt then
                    oldestReleasing = voice
                end
            elseif not oldestHeld or voice.createdAt < oldestHeld.createdAt then
                oldestHeld = voice
            end
        end
    end

    -- Drop a release tail before stealing a note that is still held.
    local victim = oldestReleasing or oldestHeld
    if victim then self:_RemoveVoice(victim, true) end
end

function meta:_EnforceRegionPolyphony(region, triggerBatch)
    local groupID = tonumber(region.group) or 0
    local maximum = tonumber(region.polyphony)
    if not maximum then return end

    -- Count the trigger once so later sample layers don't evict earlier ones.
    if triggerBatch then
        triggerBatch.polyphonyGroups = triggerBatch.polyphonyGroups or {}
        if triggerBatch.polyphonyGroups[groupID] then return end
        triggerBatch.polyphonyGroups[groupID] = true
    end

    maximum = math.floor(maximum)
    if maximum < 1 then maximum = 1 end

    local batches = {}
    local batchSet = {}
    for _, voice in pairs(self.Voices) do
        if not voice.releaseStarted and not voice.pendingRelease
            and (tonumber(voice.groupID) or 0) == groupID then
            local batch = voice.triggerBatch or voice
            if not batchSet[batch] then
                batchSet[batch] = true
                batches[#batches + 1] = {
                    key = batch,
                    createdAt = voice.createdAt
                }
            end
        end
    end

    table.sort(batches, function(a, b) return a.createdAt < b.createdAt end)
    while #batches >= maximum do
        local oldestBatch = batches[1].key
        local remove = {}
        for _, voice in pairs(self.Voices) do
            if not voice.releaseStarted and not voice.pendingRelease
                and (tonumber(voice.groupID) or 0) == groupID
                and (voice.triggerBatch or voice) == oldestBatch then
                remove[#remove + 1] = voice
            end
        end

        local fade = math.max(0.005, regionNumber(region, "off_time", 0.02))
        for _, voice in ipairs(remove) do
            self:_BeginVoiceRelease(voice, fade)
        end
        table.remove(batches, 1)
    end
end

function meta:_ApplyOffBy(region)
    local offBy = tonumber(region.off_by)
    if not offBy then return end

    local fade = math.max(0.005, regionNumber(region, "off_time", 0.02))
    for _, voice in pairs(self.Voices) do
        if voice.groupID == offBy then
            self:_BeginVoiceRelease(voice, fade)
        end
    end
end

