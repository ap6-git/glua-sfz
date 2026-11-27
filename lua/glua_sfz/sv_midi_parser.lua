SFZ = SFZ or {}
SFZ.MIDIFile = SFZ.MIDIFile or {}

local MIDIFile = SFZ.MIDIFile
local MAX_FILE_SIZE = 32 * 1024 * 1024
local MAX_MIDI_EVENTS = 50000
local MAX_MIDI_DURATION = 1800
local MIDI_COMMANDS = {[128] = true, [144] = true, [160] = true, [176] = true, [224] = true}

MIDIFile.Limits = {
    maxFileSize = MAX_FILE_SIZE,
    maxEvents = MAX_MIDI_EVENTS,
    maxDuration = MAX_MIDI_DURATION
}

-- MIDI channel numbers are shown as 1-16, but the status byte stores 0-15. Channel 10 is nibble 9.
function MIDIFile.IsDrumChannelEvent(event)
    local status = tonumber(event and event.status)
    return status ~= nil and status >= 0x80 and status < 0xF0 and status % 16 == 9
end

function MIDIFile.WithoutDrumChannel(events)
    local filtered = {}
    for _, event in ipairs(events or {}) do
        if not MIDIFile.IsDrumChannelEvent(event) then
            filtered[#filtered + 1] = event
        end
    end
    return filtered
end

local function readUInt16(data, position)
    local a, b = string.byte(data, position, position + 1)
    if not a or not b then return nil end
    return a * 256 + b
end

local function readUInt32(data, position)
    local a, b, c, d = string.byte(data, position, position + 3)
    if not a or not b or not c or not d then return nil end
    return a * 16777216 + b * 65536 + c * 256 + d
end

local function readVariableLength(data, position)
    local value = 0

    for _ = 1, 4 do
        local byte = string.byte(data, position)
        if not byte then return nil, position, "unexpected end of MIDI data" end

        position = position + 1
        value = value * 128 + (byte % 128)

        if byte < 128 then
            return value, position
        end
    end

    return nil, position, "invalid MIDI variable-length quantity"
end

local function parseTrack(trackData, trackIndex, events)
    local position = 1
    local trackLength = #trackData
    local absoluteTick = 0
    local runningStatus
    local eventOrder = 0

    while position <= trackLength do
        local delta, nextPosition, deltaError = readVariableLength(trackData, position)
        if not delta then return nil, deltaError end

        position = nextPosition
        absoluteTick = absoluteTick + delta

        local firstByte = string.byte(trackData, position)
        if not firstByte then break end

        local status
        if firstByte >= 128 then
            status = firstByte
            position = position + 1
        else
            status = runningStatus
            if not status then
                return nil, "MIDI track uses running status without a preceding channel status"
            end
        end

        if status == 255 then
            runningStatus = nil

            local metaType = string.byte(trackData, position)
            if not metaType then return nil, "truncated MIDI meta event" end
            position = position + 1

            local metaLength, afterLength, lengthError = readVariableLength(trackData, position)
            if not metaLength then return nil, lengthError end
            position = afterLength

            local metaEnd = position + metaLength - 1
            if metaEnd > trackLength then return nil, "truncated MIDI meta payload" end

            if metaType == 81 and metaLength == 3 then
                local a, b, c = string.byte(trackData, position, position + 2)
                if not a or not b or not c then return nil, "invalid MIDI tempo event" end
                local tempo = a * 65536 + b * 256 + c

                if tempo > 0 then
                    eventOrder = eventOrder + 1
                    events[#events + 1] = {
                        tick = absoluteTick,
                        tempo = tempo,
                        track = trackIndex,
                        order = eventOrder
                    }
                end
            end

            position = metaEnd + 1
        elseif status == 240 or status == 247 then
            runningStatus = nil

            local sysexLength, afterLength, lengthError = readVariableLength(trackData, position)
            if not sysexLength then return nil, lengthError end
            position = afterLength + sysexLength
            if position > trackLength + 1 then return nil, "truncated MIDI system-exclusive event" end
        elseif status >= 128 and status < 240 then
            runningStatus = status

            local command = status - (status % 16)
            local dataLength = (command == 192 or command == 208) and 1 or 2
            local data1 = string.byte(trackData, position)
            if not data1 or data1 >= 128 then return nil, "invalid MIDI channel event data" end
            position = position + 1

            local data2 = 0
            if dataLength == 2 then
                data2 = string.byte(trackData, position)
                if not data2 or data2 >= 128 then return nil, "invalid MIDI channel event data" end
                position = position + 1
            end

            if MIDI_COMMANDS[command] then
                eventOrder = eventOrder + 1
                events[#events + 1] = {
                    tick = absoluteTick,
                    status = status,
                    data1 = data1,
                    data2 = data2,
                    track = trackIndex,
                    order = eventOrder
                }
            end
        else
            return nil, "unsupported system event in MIDI track"
        end

        if #events > MAX_MIDI_EVENTS then
            return nil, "MIDI contains too many events (limit: " .. MAX_MIDI_EVENTS .. ")"
        end
    end

    return absoluteTick
end

function MIDIFile.Parse(contents)
    if type(contents) ~= "string" or #contents < 14 then
        return nil, "file is too small to be a Standard MIDI File"
    end
    if #contents > MAX_FILE_SIZE then
        return nil, "MIDI file exceeds the 32 MiB safety limit"
    end
    if string.sub(contents, 1, 4) ~= "MThd" then
        return nil, "file does not start with an MThd MIDI header"
    end

    local headerLength = readUInt32(contents, 5)
    if not headerLength or headerLength < 6 or 8 + headerLength > #contents then
        return nil, "invalid MIDI header length"
    end

    local format = readUInt16(contents, 9)
    local trackCount = readUInt16(contents, 11)
    local division = readUInt16(contents, 13)

    if format ~= 0 and format ~= 1 then
        return nil, "only MIDI formats 0 and 1 are supported"
    end
    if not trackCount or trackCount < 1 or trackCount > 128 then
        return nil, "MIDI track count is outside the supported range"
    end
    if not division or division == 0 or division >= 32768 then
        return nil, "SMPTE-timed MIDI files are not supported; use PPQN timing"
    end

    local events = {}
    local maxTick = 0
    local position = 9 + headerLength
    local tracksParsed = 0

    while position + 7 <= #contents and tracksParsed < trackCount do
        local chunkName = string.sub(contents, position, position + 3)
        local chunkLength = readUInt32(contents, position + 4)
        if not chunkLength then return nil, "invalid MIDI chunk length" end

        local chunkStart = position + 8
        local chunkEnd = chunkStart + chunkLength - 1
        if chunkEnd > #contents then return nil, "MIDI chunk extends beyond the end of the file" end

        if chunkName == "MTrk" then
            tracksParsed = tracksParsed + 1
            local trackData = string.sub(contents, chunkStart, chunkEnd)
            local trackEndTick, trackError = parseTrack(trackData, tracksParsed, events)
            if not trackEndTick then return nil, trackError end
            maxTick = math.max(maxTick, trackEndTick)
        end

        position = chunkEnd + 1
    end

    if tracksParsed ~= trackCount then
        return nil, "MIDI header track count does not match the available tracks"
    end

    table.sort(events, function(a, b)
        if a.tick ~= b.tick then return a.tick < b.tick end
        if (a.tempo ~= nil) ~= (b.tempo ~= nil) then return a.tempo ~= nil end
        if a.track ~= b.track then return a.track < b.track end
        return a.order < b.order
    end)

    local convertedEvents = {}
    local previousTick = 0
    local elapsed = 0
    local tempo = 500000

    for _, event in ipairs(events) do
        local deltaTicks = event.tick - previousTick
        elapsed = elapsed + (deltaTicks * tempo) / (division * 1000000)
        previousTick = event.tick

        if elapsed > MAX_MIDI_DURATION then
            return nil, "MIDI exceeds the 30-minute playback limit"
        end

        if event.tempo then
            tempo = event.tempo
        elseif event.status then
            convertedEvents[#convertedEvents + 1] = {
                time = elapsed,
                status = event.status,
                data1 = event.data1,
                data2 = event.data2
            }
        end
    end

    elapsed = elapsed + (math.max(0, maxTick - previousTick) * tempo) / (division * 1000000)
    local duration = elapsed
    if duration > MAX_MIDI_DURATION then
        return nil, "MIDI exceeds the 30-minute playback limit"
    end
    if duration <= 0 or #convertedEvents == 0 then
        return nil, "MIDI contains no playable note or controller events"
    end

    return {
        events = convertedEvents,
        duration = duration
    }
end


