local meta = SFZ.Instrument
local internal = SFZ._InstrumentInternal
local dbToGain = internal.dbToGain
local copyTable = internal.copyTable
local getCurveValue = internal.getCurveValue
local regionNumber = internal.regionNumber

function meta:_GetSamplePool(samplePath)
    local pool = self.SamplePools[samplePath]

    if not pool then
        pool = {key = samplePath, samplePath = samplePath, slots = {}, waiting = {}, loading = 0}
        self.SamplePools[samplePath] = pool
    end

    return pool
end

function meta:_RemoveWaitingSampleVoice(voice)
    local pool = voice.samplePool
    if not pool or not voice.awaitingSampleChannel then return end

    for index = #pool.waiting, 1, -1 do
        if pool.waiting[index] == voice then
            table.remove(pool.waiting, index)
            break
        end
    end

    voice.awaitingSampleChannel = nil
end

function meta:_TakeWaitingSampleVoice(pool)
    while #pool.waiting > 0 do
        local voice = table.remove(pool.waiting, 1)
        voice.awaitingSampleChannel = nil

        if not voice.removed and self.Voices[voice.id] == voice then
            return voice
        end
    end

    return nil
end

function meta:_DestroySampleSlot(pool, slot)
    if not slot then return end

    if slot.cached then
        self.CachedSampleChannelCount = math.max(0, self.CachedSampleChannelCount - 1)
        slot.cached = false
    end

    local channel = slot.channel
    slot.channel = nil
    slot.busy = false

    if IsValid(channel) then
        pcall(channel.Stop, channel)
    end

    for index = #pool.slots, 1, -1 do
        if pool.slots[index] == slot then
            table.remove(pool.slots, index)
            break
        end
    end
end

function meta:_CacheSampleSlot(slot)
    if not slot or slot.busy or slot.cached then return end

    local pool = slot.pool
    if not self.Loaded or not IsValid(slot.channel) or self.SampleChannelCacheLimit <= 0 then
        self:_DestroySampleSlot(pool, slot)
        return
    end

    slot.cached = true
    slot.lastUsedAt = SysTime()
    self.CachedSampleChannelCount = self.CachedSampleChannelCount + 1
    self:_TrimSampleChannelCache()
end

function meta:_TrimSampleChannelCache()
    while self.CachedSampleChannelCount > self.SampleChannelCacheLimit do
        local oldestPool
        local oldestSlot
        local oldestTime = math.huge

        for _, pool in pairs(self.SamplePools) do
            for _, slot in ipairs(pool.slots) do
                if slot.cached and (slot.lastUsedAt or 0) < oldestTime then
                    oldestTime = slot.lastUsedAt or 0
                    oldestPool = pool
                    oldestSlot = slot
                end
            end
        end

        if not oldestSlot then break end
        self:_DestroySampleSlot(oldestPool, oldestSlot)
    end
end

function meta:_FindIdleSampleSlot(pool)
    for index = #pool.slots, 1, -1 do
        local slot = pool.slots[index]
        if not slot.busy then
            if not IsValid(slot.channel) then
                self:_DestroySampleSlot(pool, slot)
            else
                if slot.cached then
                    slot.cached = false
                    self.CachedSampleChannelCount = math.max(0, self.CachedSampleChannelCount - 1)
                end
                return slot
            end
        end
    end

    return nil
end

function meta:_StartVoiceOnSampleChannel(voice, slot)
    if not self.Loaded or voice.removed or self.Voices[voice.id] ~= voice then
        self:_CacheSampleSlot(slot)
        return
    end

    local audioChannel = slot.channel
    if not IsValid(audioChannel) then
        local pool = slot.pool
        self:_DestroySampleSlot(pool, slot)
        self:_RemoveVoice(voice, false)
        if not self._suppressSampleDispatch then self:_DispatchSamplePool(pool) end
        return
    end

    slot.busy = true
    voice.channelSlot = slot
    voice.channel = audioChannel

    local started, startError = pcall(function()
        local offset = math.max(0, regionNumber(voice.region, "offset", 0))
        if offset > 0 then
            audioChannel:SetTime(offset / self.SourceSampleRate)
        else
            audioChannel:SetTime(0)
        end

        voice.endSeconds = tonumber(voice.region["end"])
        if voice.endSeconds then
            voice.endSeconds = voice.endSeconds / self.SourceSampleRate
        else
            local lengthOK, length = pcall(audioChannel.GetLength, audioChannel)
            if lengthOK and tonumber(length) and length > 0 then
                voice.endSeconds = length
            end
        end

        voice.attackTime = math.max(0, regionNumber(voice.region, "ampeg_attack", regionNumber(self.Data.global, "ampeg_attack", 0)))
        if voice.attackTime < 0.002 then voice.attackTime = 0 end

        local playbackRate = self:_GetPitchRate(voice.region, voice.note, voice.midiChannel)
        audioChannel:SetPlaybackRate(playbackRate)
        voice.lastPlaybackRate = playbackRate

        local pan = self:_GetVoicePan(voice.region)
        local position = self:GetPosition() or voice.initialPosition
        local spatialGain, spatialPan = self:_GetSpatialMix(position)
        pan = math.Clamp(pan + spatialPan, -1, 1)
        if audioChannel.SetPan then audioChannel:SetPan(pan) end
        voice.lastPan = pan

        local initialEnvelope = voice.attackTime > 0 and 0 or 1
        local initialVolume = math.Clamp(self:_GetVoiceVolume(voice.region, voice.velocity) * initialEnvelope * spatialGain, 0, 1)
        audioChannel:SetVolume(initialVolume)
        voice.lastAppliedVolume = initialVolume

        audioChannel:Play()
        voice.startedAt = CurTime()

        if voice.pendingRelease then
            self:_BeginVoiceRelease(voice, voice.pendingReleaseDuration)
            voice.pendingRelease = nil
        end
    end)

    if not started then
        voice.channel = nil
        voice.channelSlot = nil
        self:_RemoveVoice(voice, false)
        self:_DestroySampleSlot(slot.pool, slot)
        MsgC(Color(230, 100, 100), "[glua-sfz] ", color_white, "Could not start sample ", voice.samplePath,
            " (", tostring(startError), ").\n")
    end
end

function meta:_DispatchSamplePool(pool)
    while #pool.waiting > 0 do
        local slot = self:_FindIdleSampleSlot(pool)
        if not slot then break end

        local voice = self:_TakeWaitingSampleVoice(pool)
        if not voice then
            self:_CacheSampleSlot(slot)
            break
        end

        self:_StartVoiceOnSampleChannel(voice, slot)
    end

    if #pool.waiting > 0
        and (#pool.slots + pool.loading) < self.SampleChannelLimitPerSample then
        self:_CreateSampleChannel(pool)
    end
end

function meta:_CreateSampleChannel(pool)
    pool.loading = pool.loading + 1

    -- Keep the sample in stereo; _Think applies distance and pan for each listener.
    local flags = "noplay noblock"
    local started, startError = pcall(sound.PlayFile, pool.samplePath, flags, function(audioChannel, errorCode, errorName)
        pool.loading = math.max(0, pool.loading - 1)

        if not self.Loaded then
            if IsValid(audioChannel) then audioChannel:Stop() end
            return
        end

        if not IsValid(audioChannel) then
            local failedVoice = self:_TakeWaitingSampleVoice(pool)
            if failedVoice then
                MsgC(Color(230, 100, 100), "[glua-sfz] ", color_white, "Could not load sample ", pool.samplePath,
                    " (", tostring(errorCode), ": ", tostring(errorName), ").\n")
                self:_RemoveVoice(failedVoice, false)
            end
            self:_DispatchSamplePool(pool)
            return
        end

        local slot = {
            channel = audioChannel,
            pool = pool,
            busy = false,
            cached = false
        }
        pool.slots[#pool.slots + 1] = slot

        self:_DispatchSamplePool(pool)
        if not slot.busy and not slot.cached then
            self:_CacheSampleSlot(slot)
        end
    end)

    if not started then
        pool.loading = math.max(0, pool.loading - 1)
        local failedVoice = self:_TakeWaitingSampleVoice(pool)
        if failedVoice then
            MsgC(Color(230, 100, 100), "[glua-sfz] ", color_white, "Could not load sample ", pool.samplePath,
                " (", tostring(startError), ").\n")
            self:_RemoveVoice(failedVoice, false)
        end
        self:_DispatchSamplePool(pool)
    end
end

function meta:_StealSamplePoolVoice(pool)
    local victim
    for _, candidate in pairs(self.Voices) do
        if candidate.samplePool == pool and candidate.channelSlot and not candidate.removed then
            local releasing = candidate.releaseStarted ~= nil or candidate.pendingRelease == true
            local victimReleasing = victim and (victim.releaseStarted ~= nil or victim.pendingRelease == true)
            if not victim or (releasing and not victimReleasing)
                or (releasing == victimReleasing and candidate.createdAt < victim.createdAt) then
                victim = candidate
            end
        end
    end

    if not victim then return nil end

    local slot = victim.channelSlot
    -- Hold off dispatching queued voices until the stolen slot is ready for reuse.
    self._suppressSampleDispatch = true
    self:_RemoveVoice(victim, true)
    self._suppressSampleDispatch = false


    if slot and not slot.busy and IsValid(slot.channel) then
        return slot
    end

    return self:_FindIdleSampleSlot(pool)
end


function meta:_RequestSampleChannel(voice)
    local position = self:GetPosition()
    local pool = self:_GetSamplePool(voice.samplePath)
    voice.samplePool = pool
    voice.initialPosition = position

    local slot = self:_FindIdleSampleSlot(pool)
    if slot then
        self:_StartVoiceOnSampleChannel(voice, slot)
        return
    end

    -- At the limit, reuse the oldest voice. Release tails are stolen before held notes.
    if (#pool.slots + pool.loading) >= self.SampleChannelLimitPerSample then
        local stolenSlot = self:_StealSamplePoolVoice(pool)
        if stolenSlot then
            self:_StartVoiceOnSampleChannel(voice, stolenSlot)
        else
            self:_RemoveVoice(voice, false)
        end
        return
    end

    pool.waiting[#pool.waiting + 1] = voice
    voice.awaitingSampleChannel = true
    self:_DispatchSamplePool(pool)
end

function meta:_ReturnSampleChannel(voice)
    local slot = voice.channelSlot
    voice.channelSlot = nil
    voice.channel = nil
    if not slot then return end

    local pool = slot.pool
    local channel = slot.channel
    if not IsValid(channel) then
        self:_DestroySampleSlot(pool, slot)
        if not self._suppressSampleDispatch then self:_DispatchSamplePool(pool) end
        return
    end

    local reset = pcall(function()
        channel:Pause()
        channel:SetVolume(0)
        channel:SetPlaybackRate(1)
        if channel.SetPan then channel:SetPan(0) end
        channel:SetTime(0)
    end)

    if not reset then
        self:_DestroySampleSlot(pool, slot)
        if not self._suppressSampleDispatch then self:_DispatchSamplePool(pool) end
        return
    end

    slot.busy = false
    if not self._suppressSampleDispatch then
        self:_DispatchSamplePool(pool)
    end

    if not slot.busy and not slot.cached then
        self:_CacheSampleSlot(slot)
    end
end

function meta:_DestroySampleChannels()
    for _, pool in pairs(self.SamplePools) do
        for index = #pool.slots, 1, -1 do
            self:_DestroySampleSlot(pool, pool.slots[index])
        end
        pool.waiting = {}
    end

    self.SamplePools = {}
    self.CachedSampleChannelCount = 0
end

