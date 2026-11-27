-- Copy this file to garrysmod/lua/autorun/client/ to try a custom local instrument.
-- Provide data_static/ExampleInstrument.txt and samples under sound/soundfonts/example_instrument/.

if not CLIENT then return end

local instrument
local DEFAULT_DEFINITION = "ExampleInstrument.txt"
local DEFAULT_FOLDER = "example_instrument"

local function unloadInstrument()
    if instrument and instrument.IsValid and instrument:IsValid() then
        instrument:DisconnectMIDI()
        instrument:Unload()
    end
    instrument = nil
end

concommand.Add("sfz_example_load", function(_, _, args)
    unloadInstrument()

    local definition = args[1] or DEFAULT_DEFINITION
    local folder = args[2] or DEFAULT_FOLDER
    local loaded, loadError = SFZ.LoadWorkshopSoundfont(definition, folder, {
        name = folder,
        polyphony = 64,
        volume = 1,
        masterGainDB = 0,
        sampleExtension = ".mp3"
    })

    if not loaded then
        print("[sfz example] Load failed: " .. tostring(loadError))
        return
    end

    instrument = loaded
    instrument:SetPosition(function()
        local ply = LocalPlayer()
        return IsValid(ply) and ply:GetPos() or nil
    end)

    print("[sfz example] Loaded " .. tostring(instrument.Name))
end)

concommand.Add("sfz_example_ports", function()
    local ports, portError = SFZ.MIDI.GetPorts()
    if not ports then
        print("[sfz example] MIDI ports unavailable: " .. tostring(portError))
        return
    end

    if #ports == 0 then
        print("[sfz example] No MIDI input ports found.")
        return
    end

    for _, port in ipairs(ports) do
        print(string.format("[sfz example] %d: %s", port.index, port.name))
    end
end)

concommand.Add("sfz_example_connect", function(_, _, args)
    if not instrument or not instrument:IsValid() then
        print("[sfz example] Load an instrument first with sfz_example_load.")
        return
    end

    local portIndex = tonumber(args[1])
    if not portIndex then
        print("Usage: sfz_example_connect <zero_based_port_index>")
        return
    end

    local connection, connectError = instrument:ConnectMIDI(portIndex, {
        pitchBendRange = 2,
        maxMessagesPerTick = 256,
        queueSize = 1024
    })

    if not connection then
        print("[sfz example] MIDI connection failed: " .. tostring(connectError))
        return
    end

    print("[sfz example] Connected to " .. tostring(connection.portName or portIndex))
end)

concommand.Add("sfz_example_note_on", function(_, _, args)
    if not instrument or not instrument:IsValid() then return end
    local note = math.Clamp(math.floor(tonumber(args[1]) or 60), 0, 127)
    local velocity = math.Clamp(math.floor(tonumber(args[2]) or 100), 1, 127)
    instrument:NoteOn(note, velocity, 0)
    print(string.format("[sfz example] Note On %d velocity %d", note, velocity))
end)

concommand.Add("sfz_example_note_off", function(_, _, args)
    if not instrument or not instrument:IsValid() then return end
    local note = math.Clamp(math.floor(tonumber(args[1]) or 60), 0, 127)
    instrument:NoteOff(note, 0, 0)
    print("[sfz example] Note Off " .. note)
end)

concommand.Add("sfz_example_unload", unloadInstrument)
