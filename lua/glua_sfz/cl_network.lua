SFZ = SFZ or {}
SFZ.Network = SFZ.Network or {}

local network = SFZ.Network
local EVENT_NAME = "glua_sfz_midi_event"
local RESET_NAME = "glua_sfz_midi_reset"
local SERVER_STATE_NAME = "glua_sfz_server_midi_state"
local MIDI_COMMANDS = {[128] = true, [144] = true, [160] = true, [176] = true, [224] = true}

network._instruments = network._instruments or setmetatable({}, {__mode = "k"})

local function bendRange(instrument, range)
    return math.Clamp(tonumber(range or instrument.NetworkPitchBendRange) or 2, 0, 25.5)
end

function network.GetPerformer(entity)
    if IsValid(entity) and entity.GetNW2Entity then
        local performer = entity:GetNW2Entity("glua_sfz_performer")
        if IsValid(performer) then return performer end
    end

    return nil
end

function network.IsPerformer(entity, ply)
    return IsValid(ply) and network.GetPerformer(entity) == ply
end

function network.SendMIDI(instrument, message, pitchBendRange)
    if not IsValid(instrument) then return false end

    local entity = instrument.NetworkEntity
    if not IsValid(entity) or not istable(message) or #message < 3 then return false end

    local status, data1, data2 = tonumber(message[1]), tonumber(message[2]), tonumber(message[3])
    if not status or status < 128 or status > 255 then return false end
    if not data1 or data1 < 0 or data1 > 127 then return false end
    if not data2 or data2 < 0 or data2 > 127 then return false end
    if not MIDI_COMMANDS[status - status % 16] then return false end

    net.Start(EVENT_NAME)
    net.WriteEntity(entity)
    net.WriteUInt(math.floor(status), 8)
    net.WriteUInt(math.floor(data1), 7)
    net.WriteUInt(math.floor(data2), 7)
    net.WriteUInt(math.floor(bendRange(instrument, pitchBendRange) * 10 + 0.5), 8)
    net.SendToServer()

    return true
end

function network.SendReset(instrument)
    if not instrument or not IsValid(instrument.NetworkEntity) then return false end

    net.Start(RESET_NAME)
    net.WriteEntity(instrument.NetworkEntity)
    net.SendToServer()

    return true
end

function network.Bind(instrument, entity, options)
    if not IsValid(instrument) then
        return false, "instrument must be a valid, loaded SFZ instrument"
    end
    if not IsValid(entity) then
        return false, "entity must be valid"
    end

    local existing = network._instruments[entity]
    if existing and existing ~= instrument and IsValid(existing) then
        return false, "an SFZ instrument is already bound to this entity on this client"
    end

    if instrument.NetworkEntity == entity then
        instrument.NetworkPitchBendRange = bendRange(instrument, options and options.pitchBendRange)
        if instrument._NetworkMIDIState then
            instrument._NetworkMIDIState.pitchBendRange = instrument.NetworkPitchBendRange
        end

        return true
    end

    if instrument.NetworkEntity then
        network.Unbind(instrument)
    end

    instrument._NetworkPreviousPosition = instrument.Position
    instrument.NetworkEntity = entity
    entity.SFZServerPlayback = entity:GetNWBool("glua_sfz_server_playback", false)
    instrument.NetworkPitchBendRange = bendRange(instrument, options and options.pitchBendRange)
    instrument.Position = entity
    instrument:StopAll()
    instrument._NetworkMIDIState = {activeNotes = {}, pitchBendRange = instrument.NetworkPitchBendRange}
    network._instruments[entity] = instrument

    return true
end

function network.Unbind(instrument, skipReset)
    if not instrument or not instrument.NetworkEntity then return false end

    if not skipReset then
        network.SendReset(instrument)
    end

    local entity = instrument.NetworkEntity
    if network._instruments[entity] == instrument then
        network._instruments[entity] = nil
    end

    instrument.NetworkEntity = nil
    if instrument.Position == entity then
        instrument.Position = instrument._NetworkPreviousPosition
    end
    instrument._NetworkPreviousPosition = nil
    instrument._NetworkMIDIState = nil

    if instrument.StopAll and IsValid(instrument) then
        instrument:StopAll()
    end

    return true
end

if SFZ.Instrument then
    function SFZ.Instrument:BindEntity(entity, options)
        return network.Bind(self, entity, options)
    end

    function SFZ.Instrument:UnbindEntity()
        return network.Unbind(self)
    end
end

net.Receive(EVENT_NAME, function()
    local entity = net.ReadEntity()
    local status = net.ReadUInt(8)
    local data1 = net.ReadUInt(7)
    local data2 = net.ReadUInt(7)
    local pitchBendRange = net.ReadUInt(8) / 10

    if not IsValid(entity) then return end

    local instrument = network._instruments[entity]
    if not IsValid(instrument) then return end

    if SFZ.MIDI and SFZ.MIDI.DispatchNetwork then
        SFZ.MIDI.DispatchNetwork(instrument, {status, data1, data2}, pitchBendRange)
    end
end)

net.Receive(SERVER_STATE_NAME, function()
    local entity = net.ReadEntity()
    local enabled = net.ReadBool()

    if IsValid(entity) then
        entity.SFZServerPlayback = enabled
    end
end)

net.Receive(RESET_NAME, function()
    local entity = net.ReadEntity()
    if not IsValid(entity) then return end

    local instrument = network._instruments[entity]
    if not instrument then return end

    if SFZ.MIDI and SFZ.MIDI.ResetNetwork then
        SFZ.MIDI.ResetNetwork(instrument)
    elseif IsValid(instrument) then
        instrument:StopAll()
    end
end)

hook.Add("EntityRemoved", "glua_sfz.network_client_entity_removed", function(entity)
    local instrument = network._instruments[entity]

    if instrument then
        network.Unbind(instrument, true)
    end
end)
