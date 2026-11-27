local meta = SFZ.Instrument
local internal = SFZ._InstrumentInternal
local dbToGain = internal.dbToGain
local copyTable = internal.copyTable
local getCurveValue = internal.getCurveValue
local regionNumber = internal.regionNumber

function meta:_PlayRegion(region, note, velocity, channelNumber, noteRecord, oneShot, triggerBatch)
    if not self.Loaded then return nil end

    self:_ApplyOffBy(region)
    self:_EnforceRegionPolyphony(region, triggerBatch)

    while table.Count(self.Voices) >= self.Polyphony do
        self:_StopOldestVoice()
    end

    self._nextVoiceID = self._nextVoiceID + 1
    local voice = {
        id = self._nextVoiceID,
        region = region,
        note = note,
        velocity = velocity,
        midiChannel = channelNumber or 0,
        noteRecord = noteRecord,
        groupID = tonumber(region.group) or 0,
        triggerBatch = triggerBatch,
        createdAt = CurTime(),
        oneShot = oneShot == true,
        baseVolume = 0,
        lastEnvelope = 1,
        samplePath = region._samplePath,
        removed = false
    }

    self.Voices[voice.id] = voice
    if noteRecord then noteRecord.voices[voice.id] = voice end

    self:_RequestSampleChannel(voice)
    return voice
end

function meta:_TriggerNoteRegions(note, velocity, channelNumber, trigger, noteRecord, isLegato)
    local randomValue = math.Rand(0, 1)
    local triggerBatch = {}
    local matched = 0

    for _, region in ipairs(self.Data.regions) do
        local regionTrigger = string.lower(tostring(region.trigger or "attack"))
        local controllerTriggered = region._controllerTriggered == true
        local shouldPlay = regionTrigger == trigger and not controllerTriggered

        if trigger == "attack" and not controllerTriggered then
            if regionTrigger == "first" and not isLegato then
                shouldPlay = true
            elseif regionTrigger == "legato" and isLegato then
                shouldPlay = true
            end
        end

        if shouldPlay and self:_RegionPassesNote(region, note, velocity, channelNumber, randomValue) then
            self:_PlayRegion(region, note, velocity, channelNumber, noteRecord, trigger ~= "attack", triggerBatch)
            matched = matched + 1
        end
    end

    return matched
end

function meta:_TriggerControllerRegions(controller, oldValue, newValue)
    local randomValue = math.Rand(0, 1)
    local triggerBatch = {}

    for _, region in ipairs(self.Data.regions) do
        local low = region["on_locc" .. controller]
        local high = region["on_hicc" .. controller]

        if low ~= nil or high ~= nil then
            low = tonumber(low) or 0
            high = tonumber(high) or 127
            local wasInside = oldValue >= low and oldValue <= high
            local isInside = newValue >= low and newValue <= high

            if isInside and not wasInside and self:_RegionPassesNote(region, 60, 127, 0, randomValue) then
                self:_PlayRegion(region, 60, 127, 0, nil, true, triggerBatch)
            end
        end
    end
end

function meta:NoteOn(note, velocity, channelNumber)
    if not self.Loaded then return false end

    note = math.Clamp(math.floor(tonumber(note) or -1), 0, 127)
    velocity = math.Clamp(math.floor(tonumber(velocity) or 0), 0, 127)
    channelNumber = math.Clamp(math.floor(tonumber(channelNumber) or 0), 0, 15)

    if velocity <= 0 then
        return self:NoteOff(note, 0, channelNumber)
    end

    local key = tostring(channelNumber) .. ":" .. tostring(note)
    local stack = self.ActiveNotes[key] or {}
    self.ActiveNotes[key] = stack

    local record = {
        key = key,
        note = note,
        velocity = velocity,
        channel = channelNumber,
        createdAt = CurTime(),
        voices = {},
        keyReleased = false
    }

    stack[#stack + 1] = record
    local isLegato = self._legatoCount > 0
    self._legatoCount = self._legatoCount + 1

    local polyphonyGroups = {}
    local randomValue = math.Rand(0, 1)
    for _, region in ipairs(self.Data.regions) do
        local regionTrigger = string.lower(tostring(region.trigger or "attack"))
        local eligibleTrigger = regionTrigger == "attack"
            or (regionTrigger == "first" and not isLegato)
            or (regionTrigger == "legato" and isLegato)
        local controllerTriggered = region._controllerTriggered == true

        if eligibleTrigger and not controllerTriggered
            and self:_RegionPassesNote(region, note, velocity, channelNumber, randomValue) then
            local maximum = tonumber(region.note_polyphony) or tonumber(self.Data.global.note_polyphony)
            local groupID = tonumber(region.group) or 0
            if maximum and maximum > 0 then
                polyphonyGroups[groupID] = math.max(polyphonyGroups[groupID] or 0, maximum)
            end
        end
    end

    for groupID, maximum in pairs(polyphonyGroups) do
        self:_EnforceNotePolyphony(note, channelNumber, velocity, maximum, groupID)
    end

    self:_TriggerNoteRegions(note, velocity, channelNumber, "attack", record, isLegato)
    return true
end

function meta:_ReleaseNoteRecord(record, playRelease)
    if not record or record.finished then return end
    record.finished = true

    -- Copy the list first; _BeginVoiceRelease can remove entries from record.voices.
    local voices = {}
    for _, voice in pairs(record.voices) do voices[#voices + 1] = voice end
    for _, voice in ipairs(voices) do
        if not voice.oneShot then
            self:_BeginVoiceRelease(voice, self:_GetReleaseTime(voice.region))
        end
    end

    if playRelease then
        self:_TriggerNoteRegions(record.note, record.velocity, record.channel, "release", record)
    end

    record.voices = {}
    self._legatoCount = math.max(0, self._legatoCount - 1)
end

function meta:NoteOff(note, velocity, channelNumber)
    if not self.Loaded then return false end

    note = math.Clamp(math.floor(tonumber(note) or -1), 0, 127)
    channelNumber = math.Clamp(math.floor(tonumber(channelNumber) or 0), 0, 15)
    local key = tostring(channelNumber) .. ":" .. tostring(note)
    local stack = self.ActiveNotes[key]
    if not stack or #stack == 0 then return false end

    local record = table.remove(stack)
    if #stack == 0 then self.ActiveNotes[key] = nil end
    record.keyReleased = true

    -- release_key bypasses sustain so release-triggered hammer sounds play immediately.
    self:_TriggerNoteRegions(record.note, record.velocity, record.channel, "release_key", record)

    if self:_IsSustainDown() then
        self.SustainedNotes[#self.SustainedNotes + 1] = record
        return true
    end

    self:_ReleaseNoteRecord(record, true)
    return true
end

function meta:AllNotesOff()
    local wasSustained = self:_IsSustainDown()
    local released = {}

    for _, stack in pairs(self.ActiveNotes) do
        for _, record in ipairs(stack) do
            self:_TriggerNoteRegions(record.note, record.velocity, record.channel, "release_key", record)
            if wasSustained then
                released[#released + 1] = record
            else
                self:_ReleaseNoteRecord(record, true)
            end
        end
    end

    self.ActiveNotes = {}
    if wasSustained then
        for _, record in ipairs(released) do
            self.SustainedNotes[#self.SustainedNotes + 1] = record
        end
    end

    self._legatoCount = 0
    return true
end

function meta:ControlChange(controller, value, channelNumber)
    if not self.Loaded then return false end

    controller = math.Clamp(math.floor(tonumber(controller) or -1), 0, 127)
    value = math.Clamp(math.floor(tonumber(value) or 0), 0, 127)
    channelNumber = math.Clamp(math.floor(tonumber(channelNumber) or 0), 0, 15)

    local oldValue = self:_GetControllerValue(controller)
    self.Controllers[controller] = value

    if controller == 64 then
        local threshold = self:_GetSustainThreshold()
        if oldValue < threshold and value >= threshold then
            self:_PlayPedalNoise("down")
        elseif oldValue >= threshold and value < threshold then
            self:_PlayPedalNoise("up")
            self:_FlushSustainedNotes()
        end
    elseif controller == 120 then
        self:StopAll()
    elseif controller == 123 then
        self:AllNotesOff()
    elseif controller == 121 then
        local oldSustain = self:_GetControllerValue(64)
        self.Controllers = copyTable(self.InitialControllers)
        local newSustain = self:_GetControllerValue(64)
        if oldSustain >= self:_GetSustainThreshold() and newSustain < self:_GetSustainThreshold() then
            self:_FlushSustainedNotes()
            self:_PlayPedalNoise("up")
        end
        if oldSustain ~= newSustain then
            self:_TriggerControllerRegions(64, oldSustain, newSustain)
        end
    end

    self:_TriggerControllerRegions(controller, oldValue, value)
    return true
end

function meta:SetPitchBend(value, channelNumber, range)
    channelNumber = math.Clamp(math.floor(tonumber(channelNumber) or 0), 0, 15)
    value = math.Clamp(tonumber(value) or 0, -8192, 8191)
    range = tonumber(range) or 2
    self.PitchBends[channelNumber] = (value / 8192) * range
    return true
end

function meta:PolyAftertouch(note, pressure, channelNumber)
    -- Keep the pressure value available for future modulation; the current bank does not use it.
    self.LastAftertouch = self.LastAftertouch or {}
    self.LastAftertouch[tostring(channelNumber or 0) .. ":" .. tostring(note)] = pressure
end

