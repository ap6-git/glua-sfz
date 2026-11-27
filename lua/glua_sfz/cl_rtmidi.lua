SFZ = SFZ or {}
SFZ.MIDI = SFZ.MIDI or {}

local midi = SFZ.MIDI
local MIDI_COMMANDS = {[128] = true, [144] = true, [160] = true, [176] = true, [224] = true}
local activeConnections = midi._connections or setmetatable({}, {__mode = "k"})
local instrumentConnections = midi._instrumentConnections or setmetatable({}, {__mode = "k"})
local connectionSerial = midi._connectionSerial or 0
midi._connections = activeConnections
midi._instrumentConnections = instrumentConnections

local function isValidInput(input)
    return input ~= nil and input ~= false
        and isfunction(input.GetPortCount)
        and isfunction(input.GetPortName)
        and isfunction(input.OpenPort)
        and isfunction(input.GetMessage)
        and isfunction(input.ClosePort)
end

local function reportError(message)
    ErrorNoHalt("[glua-sfz] MIDI: " .. tostring(message) .. "\n")
end

-- Check again when the player opens the port list so a newly installed module is detected.
function midi.LoadModule()
    if istable(rtmidi) and isfunction(rtmidi.CreateInput) then
        midi.ModuleAvailable = true
        midi.ModuleError = nil
        return true
    end

    if not isfunction(require) then
        midi.ModuleAvailable = false
        midi.ModuleError = "Lua module loading is unavailable in this client."
        return false, midi.ModuleError
    end

    local ok, err = pcall(require, "rtmidi")
    if not ok or not istable(rtmidi) or not isfunction(rtmidi.CreateInput) then
        midi.ModuleAvailable = false
        midi.ModuleError = tostring(err or "gmcl_rtmidi did not expose the RtMidi API.")
        return false, midi.ModuleError
    end

    midi.ModuleAvailable = true
    midi.ModuleError = nil
    return true
end

function midi.IsAvailable()
    return midi.LoadModule()
end

local function invoke(instrument, methodName, ...)
    local method = instrument and instrument[methodName]
    if not isfunction(method) then return false end

    local ok, err = pcall(method, instrument, ...)
    if not ok then reportError(methodName .. " failed: " .. tostring(err)) end
    return ok
end

local function createInput(options)
    local loaded, loadError = midi.LoadModule()
    if not loaded then
        return nil, "gmcl_rtmidi is unavailable: " .. tostring(loadError) .. " Install the matching client binary in garrysmod/lua/bin/."
    end

    local ok, input
    local api = options and options.api
    if api == nil and istable(rtmidi.API) then
        api = rtmidi.API.UNSPECIFIED
    end

    if api ~= nil then
        ok, input = pcall(rtmidi.CreateInput, api, options.clientName or "glua-sfz", options.queueSize or 1024)
    else
        ok, input = pcall(rtmidi.CreateInput)
    end

    if not ok then return nil, input end
    if not isValidInput(input) then
        return nil, "RtMidi could not create a valid input."
    end

    return input
end

local function closeInput(input)
    if input and input.ClosePort then
        pcall(input.ClosePort, input)
    end
end

local function noteKey(channel, note)
    return tostring(channel) .. ":" .. tostring(note)
end

local function releaseTrackedNote(instrument, state, channel, note, velocity)
    local key = noteKey(channel, note)
    local held = state.activeNotes[key]
    if not held or held.count <= 0 then return end

    invoke(instrument, "NoteOff", note, velocity, channel)
    held.count = held.count - 1
    if held.count <= 0 then state.activeNotes[key] = nil end
end

local function dispatchMessage(instrument, message, state, pitchBendRange, channelFilter)
    if not istable(message) or #message < 1 then return false end

    local status = tonumber(message[1])
    if not status or status < 128 or status > 255 then return false end

    local channel = status % 16
    local command = status - channel
    if channelFilter ~= nil and channel ~= channelFilter then return false end
    if not MIDI_COMMANDS[command] then return false end

    local data1 = math.Clamp(math.floor(tonumber(message[2]) or 0), 0, 127)
    local data2 = math.Clamp(math.floor(tonumber(message[3]) or 0), 0, 127)

    if command == 144 then -- Note On; velocity zero is Note Off.
        if data2 <= 0 then
            releaseTrackedNote(instrument, state, channel, data1, 0)
        else
            invoke(instrument, "NoteOn", data1, data2, channel)
            local key = noteKey(channel, data1)
            local held = state.activeNotes[key] or {note = data1, channel = channel, count = 0}
            held.count = held.count + 1
            state.activeNotes[key] = held
        end
    elseif command == 128 then -- Note Off
        releaseTrackedNote(instrument, state, channel, data1, data2)
    elseif command == 176 then -- Control Change
        invoke(instrument, "ControlChange", data1, data2, channel)
        if data1 == 120 then -- All Sound Off
            instrument:StopAll()
            state.activeNotes = {}
        elseif data1 == 123 then -- All Notes Off
            instrument:AllNotesOff()
            state.activeNotes = {}
        end
    elseif command == 224 then -- Pitch Bend
        local value = ((data2 * 128) + data1) - 8192
        invoke(instrument, "SetPitchBend", value, channel, pitchBendRange or 2)
    elseif command == 160 then -- Polyphonic Aftertouch
        invoke(instrument, "PolyAftertouch", data1, data2, channel)
    end

    return true, channel
end

function midi.DispatchNetwork(instrument, message, pitchBendRange)
    if not IsValid(instrument) then return false end

    local state = instrument._NetworkMIDIState
    if not state then
        state = {activeNotes = {}}
        instrument._NetworkMIDIState = state
    end

    return dispatchMessage(instrument, message, state, pitchBendRange or state.pitchBendRange or 2)
end

function midi.ResetNetwork(instrument)
    if not instrument then return false end

    if IsValid(instrument) then
        local state = instrument._NetworkMIDIState
        if state and istable(state.activeNotes) then
            -- Also reset MIDI state; stopping voices alone doesn't clear held notes or sustain.
            for _, held in pairs(state.activeNotes) do
                for _ = 1, math.max(1, held.count or 1) do
                    dispatchMessage(instrument, {128 + (held.channel or 0), held.note, 0}, state, state.pitchBendRange or 2)
                end
            end
        end

        -- An interrupted arrangement may have left sustain enabled.
        for channel = 0, 15 do
            if state then
                dispatchMessage(instrument, {176 + channel, 64, 0}, state, state.pitchBendRange or 2)
            else
                invoke(instrument, "ControlChange", 64, 0, channel)
            end
        end

        if instrument.Controllers and instrument.InitialControllers then
            for controller in pairs(instrument.Controllers) do
                instrument.Controllers[controller] = instrument.InitialControllers[controller] or 0
            end
            for controller, value in pairs(instrument.InitialControllers) do
                instrument.Controllers[controller] = value
            end
        end
        instrument.PitchBends = {}
        instrument:StopAll()
    end

    instrument._NetworkMIDIState = nil
    return true
end

function midi.GetPorts(options)
    local input, inputError = createInput(options or {})
    if not input then return nil, inputError end

    local ok, count = pcall(input.GetPortCount, input)
    if not ok then
        closeInput(input)
        return nil, count
    end

    local ports = {}
    for index = 0, count - 1 do
        local named, name = pcall(input.GetPortName, input, index)
        if named then
            ports[#ports + 1] = {index = index, name = name}
        end
    end

    closeInput(input)
    return ports
end

function midi.Connect(instrument, portIndex, options)
    options = options or {}

    if not istable(instrument) or not IsValid(instrument) then
        return nil, "instrument must be a valid, loaded SFZ instrument."
    end

    if not isnumber(portIndex) or portIndex < 0 or portIndex % 1 ~= 0 then
        return nil, "portIndex must be a zero-based integer."
    end

    local existing = instrumentConnections[instrument]
    if existing and existing:IsValid() and existing.portIndex == portIndex and existing.channel == options.channel then
        return existing
    end

    local input, inputError = createInput(options)
    if not input then return nil, inputError end

    local ok, count = pcall(input.GetPortCount, input)
    if not ok then
        closeInput(input)
        return nil, count
    end
    if portIndex >= count then
        closeInput(input)
        return nil, "MIDI port index " .. portIndex .. " does not exist (" .. count .. " available)."
    end

    local opened, result = pcall(input.OpenPort, input, portIndex)
    if not opened or result == false then
        closeInput(input)
        return nil, opened and "RtMidi refused to open the selected MIDI port." or result
    end

    if existing then existing:Close() end

    connectionSerial = connectionSerial + 1
    midi._connectionSerial = connectionSerial

    local connection = {
        input = input,
        instrument = instrument,
        portIndex = portIndex,
        channel = options.channel,
        pitchBendRange = tonumber(options.pitchBendRange) or 2,
        maxMessagesPerTick = math.max(1, math.floor(tonumber(options.maxMessagesPerTick) or 256)),
        onMessage = options.onMessage,
        activeNotes = {},
        closed = false,
        hookID = "glua_sfz_midi_" .. connectionSerial
    }

    local named, portName = pcall(input.GetPortName, input, portIndex)
    if named then connection.portName = portName end

    instrument.NetworkPitchBendRange = connection.pitchBendRange

    local function dispatch(message)
        local accepted, channel = dispatchMessage(instrument, message, connection, connection.pitchBendRange, connection.channel)
        if not accepted then return end

        if isfunction(connection.onMessage) then
            local ok, err = pcall(connection.onMessage, message, channel, connection)
            if not ok then reportError("onMessage callback failed: " .. tostring(err)) end
        end

        if instrument.NetworkEntity and SFZ.Network and SFZ.Network.SendMIDI then
            SFZ.Network.SendMIDI(instrument, message, connection.pitchBendRange)
        end
    end

    function connection:Close()
        if self.closed then return end
        self.closed = true
        hook.Remove("Think", self.hookID)

        for _, held in pairs(self.activeNotes) do
            for _ = 1, held.count do
                invoke(self.instrument, "NoteOff", held.note, 0, held.channel)
            end
        end
        self.activeNotes = {}
        invoke(self.instrument, "ControlChange", 64, 0, 0)

        if self.instrument and self.instrument.NetworkEntity and SFZ.Network and SFZ.Network.SendReset then
            SFZ.Network.SendReset(self.instrument)
        end

        closeInput(self.input)
        self.input = nil
        activeConnections[self] = nil
        if instrumentConnections[self.instrument] == self then
            instrumentConnections[self.instrument] = nil
        end
        if self.instrument and self.instrument.MIDIConnection == self then
            self.instrument.MIDIConnection = nil
        end
    end

    function connection:IsValid()
        return not self.closed and isValidInput(self.input)
    end

    hook.Add("Think", connection.hookID, function()
        if connection.closed then return end
        if not isValidInput(connection.input) then
            connection:Close()
            return
        end

        for _ = 1, connection.maxMessagesPerTick do
            local ok, event = pcall(connection.input.GetMessage, connection.input)
            if not ok then
                reportError("GetMessage failed: " .. tostring(event))
                connection:Close()
                return
            end

            if not istable(event) or not istable(event.message) or #event.message == 0 then
                break
            end

            dispatch(event.message)
        end
    end)

    activeConnections[connection] = true
    instrumentConnections[instrument] = connection
    instrument.MIDIConnection = connection
    return connection
end

function midi.Detach(instrument)
    local connection = instrumentConnections[instrument]
    if not connection then return false end
    connection:Close()
    if instrument.MIDIConnection == connection then instrument.MIDIConnection = nil end
    return true
end

function midi.DisconnectAll()
    for connection in pairs(activeConnections) do
        connection:Close()
    end
end

if SFZ.Instrument then
    function SFZ.Instrument:ConnectMIDI(portIndex, options)
        return midi.Connect(self, portIndex, options)
    end

    function SFZ.Instrument:DisconnectMIDI()
        return midi.Detach(self)
    end
end

hook.Add("ShutDown", "glua_sfz_midi_cleanup", function()
    midi.DisconnectAll()
end)

