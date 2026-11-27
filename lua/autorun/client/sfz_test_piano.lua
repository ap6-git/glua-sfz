if not CLIENT then return end

local SOUNDFONT_FOLDER = "moonlight"
local SOUNDFONT_FILE = "Moonlight-SalamanderGrandPiano.txt"
local MIDI_PORT = 1 -- zero-based
local TEST_MARKER = "glua_sfz_test_piano"
local instruments = setmetatable({}, {__mode = "k"})
local retryAt = setmetatable({}, {__mode = "k"})
local nextScan = 0

local function loadOptions()
    return {
        sampleExtension = ".mp3",
        spatialMinDistance = 64,
        spatialMaxDistance = 800,
        spatialRolloff = 2.0,
        spatialPanStrength = 0.9,
        sourceSampleRate = 48000,
        volume = 15,
        masterGainDB = 12,
        polyphony = 96,
        noteRetriggerFade = 0.06,
        voiceTimeCheckInterval = 0.05,
        sampleChannelCacheLimit = 48,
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
    }
end

local function createInstrument(entity)
    if not SFZ or not isfunction(SFZ.LoadWorkshopSoundfont) then return end
    if retryAt[entity] and CurTime() < retryAt[entity] then return end

    local instrument, err = SFZ.LoadWorkshopSoundfont(SOUNDFONT_FILE, SOUNDFONT_FOLDER, loadOptions())
    if not instrument then
        retryAt[entity] = CurTime() + 5
        ErrorNoHalt("[glua-sfz test] Could not load Moonlight: " .. tostring(err) .. "\n")
        return
    end

    local bound, err = instrument:BindEntity(entity, {pitchBendRange = 2})
    if not bound then
        instrument:Unload()
        retryAt[entity] = CurTime() + 5
        ErrorNoHalt("[glua-sfz test] Could not bind test piano: " .. tostring(err) .. "\n")
        return
    end

    instruments[entity] = {
        instrument = instrument,
        nextMIDIAttempt = 0,
        midiWarningShown = false
    }

    print(string.format("[glua-sfz test] Bound local Moonlight instrument to piano entity %d.", entity:EntIndex()))
end

local function updatePerformerConnection(entity, entry)
    local instrument = entry.instrument
    local isPerformer = SFZ.Network
        and SFZ.Network.IsPerformer
        and SFZ.Network.IsPerformer(entity, LocalPlayer())

    if not isPerformer then
        if instrument.MIDIConnection then
            instrument:DisconnectMIDI()
            print("[glua-sfz test] MIDI disconnected; this client is no longer the performer.")
        end
        entry.midiWarningShown = false
        return
    end

    if IsValid(instrument.MIDIConnection) then return end

    if CurTime() < entry.nextMIDIAttempt then return end
    entry.nextMIDIAttempt = CurTime() + 3

    local loaded, loadError = SFZ.MIDI.LoadModule()
    if not loaded then
        if not entry.midiWarningShown then
            ErrorNoHalt("[glua-sfz test] This performer needs gmcl_rtmidi installed. " .. tostring(loadError or "RtMidi API unavailable.") .. "\n")
            entry.midiWarningShown = true
        end
        return
    end

    local connection, err = instrument:ConnectMIDI(MIDI_PORT, {
        pitchBendRange = 2,
        queueSize = 1024,
        maxMessagesPerTick = 128
    })

    if not connection then
        ErrorNoHalt("[glua-sfz test] MIDI connection failed: " .. tostring(err) .. "\n")
        return
    end

    print("[glua-sfz test] MIDI connected: " .. tostring(connection.portName))
end

hook.Add("Think", "glua_sfz_test_piano_client", function()
    if CurTime() < nextScan then return end
    nextScan = CurTime() + 0.25

    if not SFZ or not SFZ.LoadSoundfont or not IsValid(LocalPlayer()) then return end

    for _, entity in ipairs(ents.FindByClass("prop_dynamic")) do
        if entity:GetNW2Bool(TEST_MARKER, false) then
            local entry = instruments[entity]
            if not entry then
                createInstrument(entity)
                entry = instruments[entity]
            end

            if entry then
                updatePerformerConnection(entity, entry)
            end
        end
    end
end)

hook.Add("EntityRemoved", "glua_sfz_test_piano_client_cleanup", function(entity)
    local entry = instruments[entity]
    if not entry then return end

    if IsValid(entry.instrument) then
        entry.instrument:Unload()
    end

    instruments[entity] = nil
    retryAt[entity] = nil
end)

concommand.Add("sfz_test_piano_status", function()
    local count = 0
    for entity, entry in pairs(instruments) do
        if IsValid(entity) and entry.instrument then
            count = count + 1
            local performer = SFZ.Network and SFZ.Network.GetPerformer and SFZ.Network.GetPerformer(entity)
            print(string.format(
                "[glua-sfz test] Entity %d | performer: %s | MIDI connected: %s",
                entity:EntIndex(),
                IsValid(performer) and performer:Nick() or "none",
                tostring(entry.instrument.MIDIConnection ~= nil)
            ))
        end
    end

    if count == 0 then
        print("[glua-sfz test] No test pianos are bound. Run sfz_spawn_piano on the server first.")
    end
end)
