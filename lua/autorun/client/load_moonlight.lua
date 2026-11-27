concommand.Add("sfz_load", function()
    local loaded, err = SFZ.MIDI.LoadModule()
    if not loaded then
        print("[SFZ] RtMidi is unavailable: " .. tostring(err))
        return
    end
    hook.Remove("Think", "GLuaSFZ_MIDI")

    if midiInput and midiInput.ClosePort then
        pcall(midiInput.ClosePort, midiInput)
        midiInput = nil
    end

    if IsValid(piano) then
        piano:DisconnectMIDI()
        piano:Unload()
    end

    local loadedPiano, loadError = SFZ.LoadWorkshopSoundfont("Moonlight-SalamanderGrandPiano.txt", "moonlight", {
        sampleExtension = ".mp3",
        sourceSampleRate = 48000,
        volume = 1,
        polyphony = 96,
        noteRetriggerFade = 0.06,
        voiceTimeCheckInterval = 0.05,
        controllers = {
            [20] = 0,
            [21] = 0,
            [22] = 84,
            [23] = 0,
            [24] = 10,
            [64] = 0,
            [72] = 100,
            [99] = 0
        }
    })

    if not loadedPiano then
        print("[SFZ] Failed to load Moonlight: " .. tostring(loadError))
        return
    end

    piano = loadedPiano

    local connection, midiError = piano:ConnectMIDI(1, {
        pitchBendRange = 2,
        queueSize = 1024,
        maxMessagesPerTick = 128
    })

    if not connection then
        print("[SFZ] MIDI connection failed: " .. tostring(midiError))
        piano:Unload()
        piano = nil
        return
    end

    midiConnection = connection

    print("[SFZ] Moonlight loaded!")
    print("[SFZ] MIDI connected: " .. tostring(connection.portName))
end)

concommand.Add("sfz_midi_diag", function()
    local loaded, err = SFZ.MIDI.LoadModule()
    if not loaded then
        print("[SFZ DIAG] RtMidi is unavailable: " .. tostring(err))
        return
    end

    if piano and piano.DisconnectMIDI then piano:DisconnectMIDI() end
    if piano and piano.StopAll then piano:StopAll() end

    hook.Remove("Think", "GLuaSFZ_MIDI")

    if midiInput and midiInput.ClosePort then
        pcall(midiInput.ClosePort, midiInput)
    end

    midiInput = rtmidi.CreateInput()

    if not midiInput then
        print("[SFZ DIAG] Could not create MIDI input.")
        return
    end

    local opened, openError = pcall(midiInput.OpenPort, midiInput, 1)
    if not opened or openError == false then
        print("[SFZ DIAG] Could not open MIDI port:", openError)
        return
    end

    local stats = {
        lastThink = SysTime(),
        nextReport = SysTime() + 5,
        maxThinkGap = 0,
        maxMessageTime = 0,
        messages = 0
    }

    hook.Remove("Think", "SFZ_MIDI_DIAGNOSTIC")

    hook.Add("Think", "SFZ_MIDI_DIAGNOSTIC", function()
        local now = SysTime()
        local frameGap = now - stats.lastThink

        stats.lastThink = now
        stats.maxThinkGap = math.max(stats.maxThinkGap, frameGap)

        for i = 1, 512 do
            local started = SysTime()
            local event = midiInput:GetMessage()
            local elapsed = SysTime() - started

            stats.maxMessageTime = math.max(stats.maxMessageTime, elapsed)

            local bytes = event and event.message
            if not istable(bytes) or #bytes == 0 then break end

            stats.messages = stats.messages + 1
        end

        if now >= stats.nextReport then
            print(
                "[SFZ DIAG]",
                "Messages:", stats.messages,
                "Max Think gap:", string.format("%.3f s", stats.maxThinkGap),
                "Max GetMessage:", string.format("%.6f s", stats.maxMessageTime)
            )

            stats.messages = 0
            stats.maxThinkGap = 0
            stats.maxMessageTime = 0
            stats.nextReport = now + 5
        end
    end)

    print("[SFZ DIAG] Listening on port 1 WITHOUT playing audio. Play your keyboard for 20 seconds.")
end)

concommand.Add("sfz_frame_diag", function()
    local stats = {
        lastThink = SysTime(),
        nextReport = SysTime() + 5,
        maxGap = 0,
        longGaps = 0
    }

    hook.Remove("Think", "SFZ_FRAME_DIAGNOSTIC")

    hook.Add("Think", "SFZ_FRAME_DIAGNOSTIC", function()
        local now = SysTime()
        local gap = now - stats.lastThink

        stats.lastThink = now
        stats.maxGap = math.max(stats.maxGap, gap)

        if gap >= 0.1 then
            stats.longGaps = stats.longGaps + 1
        end

        if now >= stats.nextReport then
            print(
                "[SFZ FRAME]",
                "Max gap:", string.format("%.3f s", stats.maxGap),
                "Long gaps:", stats.longGaps,
                "Active voices:", piano and piano.Voices and table.Count(piano.Voices) or 0
            )

            stats.maxGap = 0
            stats.longGaps = 0
            stats.nextReport = now + 5
        end
    end)

    print("[SFZ FRAME] Monitoring started.")
end)

concommand.Add("sfz_pipeline_diag", function()
    if not IsValid(piano) then
        print("[SFZ PIPE] Piano is not loaded.")
        return
    end

    local instrument = piano
    local stats = instrument._sfzPipelineDiag

    if not stats then
        stats = {
            noteOn = 0,
            noteOff = 0,
            cc = 0,
            sampleRequests = 0,
            lastMIDI = 0,
            maxNoteOnTime = 0,
            maxSampleRequestTime = 0
        }

        instrument._sfzPipelineDiag = stats

        local originalNoteOn = instrument.NoteOn
        instrument.NoteOn = function(self, ...)
            local started = SysTime()
            stats.noteOn = stats.noteOn + 1
            stats.lastMIDI = SysTime()

            local result = originalNoteOn(self, ...)
            stats.maxNoteOnTime = math.max(stats.maxNoteOnTime, SysTime() - started)

            return result
        end

        local originalNoteOff = instrument.NoteOff
        instrument.NoteOff = function(self, ...)
            stats.noteOff = stats.noteOff + 1
            stats.lastMIDI = SysTime()
            return originalNoteOff(self, ...)
        end

        local originalControlChange = instrument.ControlChange
        instrument.ControlChange = function(self, ...)
            stats.cc = stats.cc + 1
            stats.lastMIDI = SysTime()
            return originalControlChange(self, ...)
        end

        local originalPlayRegion = instrument._PlayRegion
        instrument._PlayRegion = function(self, ...)
            local started = SysTime()
            stats.sampleRequests = stats.sampleRequests + 1

            local result = originalPlayRegion(self, ...)
            stats.maxSampleRequestTime = math.max(stats.maxSampleRequestTime, SysTime() - started)

            return result
        end
    end

    local previous = {
        noteOn = stats.noteOn,
        noteOff = stats.noteOff,
        cc = stats.cc,
        requests = stats.sampleRequests
    }

    timer.Remove("SFZ_PIPELINE_DIAGNOSTIC")

    timer.Create("SFZ_PIPELINE_DIAGNOSTIC", 1, 20, function()
        if not instrument:IsValid() then
            timer.Remove("SFZ_PIPELINE_DIAGNOSTIC")
            return
        end

        local pending = 0
        local playing = 0
        local invalid = 0
        local oldestPending = 0

        for _, voice in pairs(instrument.Voices) do
            if not voice.channel then
                pending = pending + 1
                oldestPending = math.max(oldestPending, CurTime() - (voice.createdAt or CurTime()))
            elseif voice.channel.IsValid then
                local ok, valid = pcall(voice.channel.IsValid, voice.channel)
                if ok and valid then
                    playing = playing + 1
                else
                    invalid = invalid + 1
                end
            else
                playing = playing + 1
            end
        end

        local eventAge = stats.lastMIDI > 0 and SysTime() - stats.lastMIDI or -1

        print(
            "[SFZ PIPE]",
            "MIDI Δ on/off/cc:",
            stats.noteOn - previous.noteOn,
            stats.noteOff - previous.noteOff,
            stats.cc - previous.cc,
            "| Sample requests Δ:", stats.sampleRequests - previous.requests,
            "| Playing:", playing,
            "| Pending:", pending,
            "| Oldest pending:", string.format("%.2fs", oldestPending),
            "| Last MIDI:", string.format("%.2fs", eventAge),
            "| Max NoteOn:", string.format("%.4fs", stats.maxNoteOnTime),
            "| Max Request:", string.format("%.4fs", stats.maxSampleRequestTime)
        )

        previous.noteOn = stats.noteOn
        previous.noteOff = stats.noteOff
        previous.cc = stats.cc
        previous.requests = stats.sampleRequests
    end)

    print("[SFZ PIPE] Monitoring for 20 seconds. Play continuously, especially during a dropout.")
end)

concommand.Add("sfz_callback_diag", function()
    if not IsValid(piano) then
        print("[SFZ CALLBACK] Load Moonlight first.")
        return
    end

    if SFZCallbackDiag and SFZCallbackDiag.restore then
        SFZCallbackDiag.restore()
    end

    local original = sound.PlayFile
    local stats = {
        requests = 0,
        callbacks = 0,
        errors = 0,
        pending = {},
        maxLatency = 0,
        intervalMaxLatency = 0,
        intervalRequests = 0,
        intervalCallbacks = 0
    }

    local requestID = 0
    local wrapper

    wrapper = function(path, flags, callback)
        requestID = requestID + 1

        local id = requestID
        local started = SysTime()

        stats.requests = stats.requests + 1
        stats.intervalRequests = stats.intervalRequests + 1
        stats.pending[id] = started

        local fired = false

        local function onLoaded(channel, errorCode, errorName)
            fired = true

            local latency = SysTime() - started

            stats.pending[id] = nil
            stats.callbacks = stats.callbacks + 1
            stats.intervalCallbacks = stats.intervalCallbacks + 1
            stats.maxLatency = math.max(stats.maxLatency, latency)
            stats.intervalMaxLatency = math.max(stats.intervalMaxLatency, latency)

            if not IsValid(channel) then
                stats.errors = stats.errors + 1
            end

            if callback then
                callback(channel, errorCode, errorName)
            end
        end

        local ok, result, err = pcall(original, path, flags, onLoaded)

        if not ok then
            if not fired then stats.pending[id] = nil end
            stats.errors = stats.errors + 1
            ErrorNoHalt("[SFZ CALLBACK] " .. tostring(result) .. "\n")
            return false, result
        end

        return result, err
    end

    sound.PlayFile = wrapper

    local diagnostic = {}

    function diagnostic.restore()
        if sound.PlayFile == wrapper then
            sound.PlayFile = original
        end

        timer.Remove("SFZ_CALLBACK_DIAGNOSTIC")
    end

    SFZCallbackDiag = diagnostic

    local reports = 0

    timer.Create("SFZ_CALLBACK_DIAGNOSTIC", 1, 20, function()
        local pending = 0
        local oldest = 0
        local now = SysTime()

        for _, started in pairs(stats.pending) do
            pending = pending + 1
            oldest = math.max(oldest, now - started)
        end

        print(
            "[SFZ CALLBACK]",
            "Requests:", stats.intervalRequests,
            "Callbacks:", stats.intervalCallbacks,
            "Pending:", pending,
            "Oldest:", string.format("%.3fs", oldest),
            "Max callback:", string.format("%.3fs", stats.intervalMaxLatency),
            "Total max:", string.format("%.3fs", stats.maxLatency),
            "Errors:", stats.errors
        )

        stats.intervalRequests = 0
        stats.intervalCallbacks = 0
        stats.intervalMaxLatency = 0

        reports = reports + 1

        if reports >= 20 then
            diagnostic.restore()
            print("[SFZ CALLBACK] Monitoring finished.")
        end
    end)

    print("[SFZ CALLBACK] Monitoring 20 seconds. Play through a dropout.")
end)

concommand.Add("sfz_voltest1", function()
    for _, ent in ipairs(ents.FindByClass("sent_glua_sfz_piano")) do
        local instrument = ent.SFZInstrument
        if instrument then
            print("Instrument:", instrument.Name)
            print("Current volume:", instrument.Volume)
            print("Loaded master gain:", instrument.Options.masterGainDB)
            instrument.Volume = 0.05
            print("Set volume to 0.05. Play a note now.")
        end
    end
end)

concommand.Add("sfz_voltest2", function()
    for _, ent in ipairs(ents.FindByClass("sent_glua_sfz_piano")) do
        if ent.SFZInstrument then
            ent.SFZInstrument.Volume = 100
            print("Volume changed to 10.")
        end
    end
end)