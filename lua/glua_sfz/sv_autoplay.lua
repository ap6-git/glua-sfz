SFZ = SFZ or {}
SFZ.Autoplay = SFZ.Autoplay or {}

local autoplay = SFZ.Autoplay
local MIDI_DIRECTORY = "data_static/glua_sfz/midi"
local CUSTOM_MIDI_DIRECTORY = "glua_sfz/midi"
local MENU_MESSAGE = "glua_sfz_piano_menu"
local ACTION_MESSAGE = "glua_sfz_piano_action"
local PLAY_GRANTED_MESSAGE = "glua_sfz_piano_play_granted"
local LOCAL_MIDI_UPLOAD_MESSAGE = "glua_sfz_local_midi_upload"
local LOCAL_MIDI_STATUS_MESSAGE = "glua_sfz_local_midi_status"
local LOCAL_MIDI_FINISHED_MESSAGE = "glua_sfz_local_midi_finished"
local AUTO_START_CONTROL_MESSAGE = "glua_sfz_autoplay_control"
local AUTO_START_STATE_MESSAGE = "glua_sfz_autoplay_state"
local DRUM_CHANNEL_CONTROL_MESSAGE = "glua_sfz_drum_channel_control"
local DRUM_CHANNEL_STATE_MESSAGE = "glua_sfz_drum_channel_state"
local AUTO_START_CONVAR = CreateConVar("glua_sfz_autoplay_on_spawn", "0", FCVAR_ARCHIVE, "Automatically start the server MIDI playlist on every GLua-SFZ piano.")
local AUTO_DISABLE_DRUM_CHANNEL_CONVAR = CreateConVar("glua_sfz_auto_disable_drum_channel", "1", FCVAR_ARCHIVE, "Ignore MIDI channel 10 in server playlist arrangements.")
local LOCAL_MIDI_MAX_SIZE = 1024 * 1024
local LOCAL_MIDI_CHUNK_SIZE = 48 * 1024

local activePlayback = setmetatable({}, {__mode = "k"})
local uploadsByPlayer = setmetatable({}, {__mode = "k"})
local uploadCooldowns = setmetatable({}, {__mode = "k"})
local rejectedUploadsByPlayer = setmetatable({}, {__mode = "k"})

util.AddNetworkString(MENU_MESSAGE)
util.AddNetworkString(ACTION_MESSAGE)
util.AddNetworkString(PLAY_GRANTED_MESSAGE)
util.AddNetworkString(LOCAL_MIDI_UPLOAD_MESSAGE)
util.AddNetworkString(LOCAL_MIDI_STATUS_MESSAGE)
util.AddNetworkString(LOCAL_MIDI_FINISHED_MESSAGE)
util.AddNetworkString(AUTO_START_CONTROL_MESSAGE)
util.AddNetworkString(AUTO_START_STATE_MESSAGE)
util.AddNetworkString(DRUM_CHANNEL_CONTROL_MESSAGE)
util.AddNetworkString(DRUM_CHANNEL_STATE_MESSAGE)

local function hasUnsafeFilenameCharacters(filename)
    return string.find(filename, "/", 1, true) ~= nil
        or string.find(filename, "\\", 1, true) ~= nil
        or string.find(filename, ":", 1, true) ~= nil
end

local function findMIDIFiles(directory, pathID)
    local files = file.Find(directory .. "/*", pathID, "nameasc") or {}
    local results = {}

    for _, filename in ipairs(files) do
        local extension = string.lower(string.GetExtensionFromFilename(filename) or "")
        if (extension == "dat" or extension == "mid" or extension == "midi")
            and not string.find(filename, "..", 1, true)
            and not hasUnsafeFilenameCharacters(filename) then
            results[#results + 1] = {
                filename = filename,
                path = directory .. "/" .. filename,
                pathID = pathID
            }
        end
    end

    return results
end

local function getMIDIFileList()
    local custom = findMIDIFiles(CUSTOM_MIDI_DIRECTORY, "DATA")
    if #custom > 0 then return custom end

    return findMIDIFiles(MIDI_DIRECTORY, "GAME")
end

local ACTION_PLAY = 0
local ACTION_START_AUTOPLAY = 1
local ACTION_DISABLE_AUTOPLAY = 2
local ACTION_SKIP_SONG = 3
local ACTION_PLAY_LOCAL_MIDI = 5

local function hasPerformer(piano)
    return IsValid(SFZ.Network and SFZ.Network.GetPerformer and SFZ.Network.GetPerformer(piano))
end

local function setPlaybackVisual(piano, enabled)
    if SFZ.Network and SFZ.Network.SetServerPlaybackVisual then
        SFZ.Network.SetServerPlaybackVisual(piano, enabled)
    end
end

local function sendLocalMIDIStatus(ply, success, message)
    if not IsValid(ply) then return end

    net.Start(LOCAL_MIDI_STATUS_MESSAGE)
    net.WriteBool(success == true)
    net.WriteString(string.sub(tostring(message or ""), 1, 240))
    net.Send(ply)
end

local function sendAutoStartState(ply)
    if not IsValid(ply) then return end

    net.Start(AUTO_START_STATE_MESSAGE)
    net.WriteBool(AUTO_START_CONVAR:GetBool())
    net.Send(ply)
end

local function sendDrumChannelState(ply)
    if not IsValid(ply) then return end

    net.Start(DRUM_CHANNEL_STATE_MESSAGE)
    net.WriteBool(AUTO_DISABLE_DRUM_CHANNEL_CONVAR:GetBool())
    net.Send(ply)
end

local function isValidLocalMIDIName(filename)
    if not isstring(filename) or #filename < 5 or #filename > 128 then return false end
    if string.find(filename, "..", 1, true)
        or string.find(filename, "/", 1, true)
        or string.find(filename, "\\", 1, true)
        or string.find(filename, ":", 1, true)
        or string.find(filename, "[%z\1-\31]") then
        return false
    end

    local extension = string.lower(string.GetExtensionFromFilename(filename) or "")
    return extension == "mid" or extension == "midi" or extension == "dat"
end

local function isSeatedAtPiano(ply, piano)
    return IsValid(ply) and IsValid(piano) and IsValid(piano.BenchSeat)
        and ply:InVehicle() and ply:GetVehicle() == piano.BenchSeat
end

local function startPersonalMIDI(ply, piano, filename, contents, includeDrumChannel)
    local parsed, err = SFZ.MIDIFile.Parse(contents)
    if not parsed then
        return false, "That MIDI file could not be played: " .. tostring(err)
    end

    local events = includeDrumChannel == true and parsed.events
        or SFZ.MIDIFile.WithoutDrumChannel(parsed.events)
    if #events == 0 then
        return false, "This arrangement only contains MIDI channel 10. Enable 'Enable drum channel' to play it."
    end

    autoplay.Stop(piano)
    activePlayback[piano] = {
        filename = filename,
        events = events,
        duration = parsed.duration,
        startedAt = CurTime() + 0.15,
        eventIndex = 1,
        personal = true,
        includeDrumChannel = includeDrumChannel == true,
        performer = ply
    }

    setPlaybackVisual(piano, true)

    return true
end

local function isPiano(piano)
    return IsValid(piano) and piano:GetClass() == "sent_glua_sfz_piano"
end

local function canUsePiano(ply, piano)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or not isPiano(piano) then
        return false
    end

    local range = tonumber(piano.PerformerRange) or 240
    return ply:GetPos():DistToSqr(piano:GetPos()) <= math.max(range, 300) ^ 2
end

function autoplay.OpenMenu(ply, piano)
    if not canUsePiano(ply, piano) then return false end

    local playback = activePlayback[piano]

    net.Start(MENU_MESSAGE)
    net.WriteEntity(piano)
    net.WriteBool(playback ~= nil)
    net.WriteBool(playback ~= nil and playback.personal == true)
    net.WriteBool(piano.ServerMIDIEnabled == true)
    net.WriteBool(ply:IsAdmin())
    net.WriteString(playback and playback.filename or "")
    net.WriteUInt(math.min(#getMIDIFileList(), 255), 8)
    net.Send(ply)
    return true
end

function autoplay.Stop(piano)
    if not isPiano(piano) then return false end

    local wasPlaying = activePlayback[piano] ~= nil
        or piano:GetNWBool("glua_sfz_server_playback", false)
    activePlayback[piano] = nil

    if wasPlaying then
        setPlaybackVisual(piano, false)
    end

    return true
end

function autoplay.StopPersonalForPerformer(piano, ply)
    local playback = activePlayback[piano]
    if not playback or not playback.personal then return false end
    if ply ~= nil and playback.performer ~= ply then return false end
    return autoplay.Stop(piano)
end

local function loadPlaylist(piano)
    local playlist = {}
    local files = getMIDIFileList()

    for _, entry in ipairs(files) do
        local filename = entry.filename
        local contents = file.Read(entry.path, entry.pathID)
        if contents then
            local parsed, err = SFZ.MIDIFile.Parse(contents)
            if parsed then
                playlist[#playlist + 1] = {
                    filename = filename,
                    events = parsed.events,
                    duration = parsed.duration
                }
            else
                ErrorNoHalt("[glua-sfz] Skipping invalid server MIDI '" .. filename .. "': " .. tostring(err) .. "\n")
            end
        end
    end

    piano.ServerMIDIPlaylist = playlist
    piano.ServerMIDIPlaylistIndex = 1
    return playlist
end

local function playNext(piano)
    if not isPiano(piano) or piano.ServerMIDIEnabled ~= true then return false end
    if hasPerformer(piano) then return false end

    local playlist = piano.ServerMIDIPlaylist
    if not istable(playlist) or #playlist == 0 then
        playlist = loadPlaylist(piano)
    end
    if #playlist == 0 then
        piano.ServerMIDIEnabled = false
        autoplay.Stop(piano)
        ErrorNoHalt("[glua-sfz] Autoplay has no playable MIDI files in data/" .. CUSTOM_MIDI_DIRECTORY .. " or " .. MIDI_DIRECTORY .. ".\n")
        return false
    end

    local index = math.Clamp(piano.ServerMIDIPlaylistIndex or 1, 1, #playlist)
    local song = playlist[index]
    piano.ServerMIDIPlaylistIndex = index % #playlist + 1

    autoplay.Stop(piano)
    activePlayback[piano] = {
        filename = song.filename,
        events = song.events,
        duration = song.duration,
        startedAt = CurTime() + 0.1,
        eventIndex = 1,
        disableDrumChannel = AUTO_DISABLE_DRUM_CHANNEL_CONVAR:GetBool()
    }

    setPlaybackVisual(piano, true)

    print(string.format("[glua-sfz] Server playlist started on piano #%d: %s", piano:EntIndex(), song.filename))
    return true
end

function autoplay.EnablePlaylist(piano, startedByGlobal)
    if not isPiano(piano) then return false, "invalid piano entity" end

    piano.ServerMIDIEnabled = true
    piano.ServerMIDIStartedByGlobal = startedByGlobal == true

    local playlist = loadPlaylist(piano)
    if #playlist == 0 then
        piano.ServerMIDIEnabled = false
        piano.ServerMIDIStartedByGlobal = false
        return false, "no playable MIDI files were found in data/" .. CUSTOM_MIDI_DIRECTORY .. " or " .. MIDI_DIRECTORY
    end

    if hasPerformer(piano) then return true end

    playNext(piano)
    return true
end

function autoplay.AutoStartPiano(piano)
    if not AUTO_START_CONVAR:GetBool() or not isPiano(piano) then return false end
    return autoplay.EnablePlaylist(piano, true)
end

function autoplay.SetAutoStartEnabled(enabled)
    enabled = enabled == true
    AUTO_START_CONVAR:SetBool(enabled)

    for _, piano in ipairs(ents.FindByClass("sent_glua_sfz_piano")) do
        if enabled then
            if piano.ServerMIDIEnabled ~= true then
                local started, startError = autoplay.EnablePlaylist(piano, true)
                if not started and startError then
                    ErrorNoHalt("[glua-sfz] Could not enable global autoplay on piano #" .. piano:EntIndex() .. ": " .. tostring(startError) .. "\n")
                end
            end
        elseif piano.ServerMIDIStartedByGlobal == true then
            autoplay.Disable(piano)
        end
    end

    for _, ply in ipairs(player.GetAll()) do
        sendAutoStartState(ply)
    end

    return true
end

function autoplay.SetAutoDisableDrumChannel(enabled)
    AUTO_DISABLE_DRUM_CHANNEL_CONVAR:SetBool(enabled == true)

    for _, ply in ipairs(player.GetAll()) do
        sendDrumChannelState(ply)
    end

    return true
end

function autoplay.TryStart(piano)
    if not isPiano(piano) or piano.ServerMIDIEnabled ~= true then return false end
    if hasPerformer(piano) then return false end
    if activePlayback[piano] then return true end
    return playNext(piano)
end

function autoplay.Disable(piano)
    if not isPiano(piano) then return false end

    piano.ServerMIDIEnabled = false
    piano.ServerMIDIStartedByGlobal = false
    piano.ServerMIDIPlaylist = nil
    piano.ServerMIDIPlaylistIndex = nil

    -- Turning off the server playlist should not interrupt a player's own arrangement.
    local playback = activePlayback[piano]
    if not playback or not playback.personal then
        autoplay.Stop(piano)
    end

    return true
end

function autoplay.Skip(piano)
    if not isPiano(piano) or not activePlayback[piano] or activePlayback[piano].personal then
        return false, "there is no server playlist song playing right now"
    end

    autoplay.Stop(piano)
    return playNext(piano)
end

hook.Add("Think", "glua_sfz.server_midi_autoplay", function()
    local now = CurTime()

    for piano, playback in pairs(activePlayback) do
        if not IsValid(piano) then
            activePlayback[piano] = nil
        else
            local performer = SFZ.Network and SFZ.Network.GetPerformer and SFZ.Network.GetPerformer(piano)
            if playback.personal then
                if not IsValid(playback.performer) or performer ~= playback.performer or not isSeatedAtPiano(playback.performer, piano) then
                    autoplay.Stop(piano)
                    autoplay.TryStart(piano)
                end
            elseif IsValid(performer) then
                autoplay.Stop(piano)
            end

            if activePlayback[piano] == playback then
                local events = playback.events
                local processed = 0

                while events[playback.eventIndex]
                    and playback.startedAt + events[playback.eventIndex].time <= now
                    and processed < 1024 do
                    local event = events[playback.eventIndex]

                    local isFilteredDrumEvent = not playback.personal
                        and playback.disableDrumChannel == true
                        and SFZ.MIDIFile.IsDrumChannelEvent(event)

                    if not isFilteredDrumEvent and SFZ.Network and SFZ.Network.BroadcastServerMIDI then
                        SFZ.Network.BroadcastServerMIDI(piano, event.status, event.data1, event.data2, 2, playback.personal == true)
                    end

                    playback.eventIndex = playback.eventIndex + 1
                    processed = processed + 1
                end

                local finishAt = playback.startedAt + playback.duration + (playback.personal and 0.5 or 1)
                if now >= finishAt and playback.eventIndex > #events then
                    local finishedPerformer = playback.personal and playback.performer or nil
                    autoplay.Stop(piano)

                    if IsValid(finishedPerformer) and SFZ.Network.GetPerformer(piano) == finishedPerformer then
                        net.Start(LOCAL_MIDI_FINISHED_MESSAGE)
                        net.WriteEntity(piano)
                        net.Send(finishedPerformer)
                    elseif not playback.personal then
                        autoplay.TryStart(piano)
                    end
                end
            end
        end
    end
end)

net.Receive(ACTION_MESSAGE, function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local piano = net.ReadEntity()
    local action = net.ReadUInt(3)
    if not canUsePiano(ply, piano) then
        if action == ACTION_PLAY_LOCAL_MIDI then
            sendLocalMIDIStatus(ply, false, "Move closer to the piano and try again.")
        end
        return
    end

    if action == ACTION_PLAY or action == ACTION_PLAY_LOCAL_MIDI then
        local inputMode = 2
        local portIndex = 0
        if action == ACTION_PLAY then
            inputMode = net.ReadUInt(1)
            portIndex = net.ReadUInt(8)
            if inputMode > 1 then return end
        end

        local currentPerformer = SFZ.Network.GetPerformer(piano)
        local alreadyPerformer = currentPerformer == ply
        if IsValid(currentPerformer) and not alreadyPerformer then
            ply:ChatPrint("[glua-sfz] Someone else has already taken this piano.")
            if action == ACTION_PLAY_LOCAL_MIDI then
                sendLocalMIDIStatus(ply, false, "Someone else has already taken this piano.")
            end
            return
        end

        if not alreadyPerformer then
            for _, otherPiano in ipairs(ents.FindByClass("sent_glua_sfz_piano")) do
                if otherPiano ~= piano and SFZ.Network.GetPerformer(otherPiano) == ply then
                    ply:ChatPrint("[glua-sfz] You are already playing another piano. Press E there to leave first.")
                    if action == ACTION_PLAY_LOCAL_MIDI then
                        sendLocalMIDIStatus(ply, false, "You are already playing another piano. Leave it before choosing a local arrangement.")
                    end
                    return
                end
            end

            local assigned, assignError = SFZ.Network.SetPerformer(piano, ply)
            if not assigned then
                ply:ChatPrint("[glua-sfz] Could not take control of the piano: " .. tostring(assignError))
                if action == ACTION_PLAY_LOCAL_MIDI then sendLocalMIDIStatus(ply, false, tostring(assignError)) end
                return
            end

            if IsValid(piano.BenchSeat) then
                ply:EnterVehicle(piano.BenchSeat)
            end
        elseif activePlayback[piano] and activePlayback[piano].personal then
            autoplay.Stop(piano)
        end

        -- EnterVehicle may finish on the next tick. Wait until the player is seated before accepting an upload.
        timer.Simple(0.1, function()
            if not IsValid(ply) or not IsValid(piano) then return end
            if SFZ.Network.GetPerformer(piano) ~= ply or not canUsePiano(ply, piano)
                or not isSeatedAtPiano(ply, piano) then
                if SFZ.Network.GetPerformer(piano) == ply then
                    SFZ.Network.ClearPerformer(piano, ply)
                end
                if action == ACTION_PLAY_LOCAL_MIDI then
                    sendLocalMIDIStatus(ply, false, "Could not take the piano bench. Please try again.")
                else
                    ply:ChatPrint("[glua-sfz] Could not take the piano bench. Please try again.")
                end
                return
            end

            net.Start(PLAY_GRANTED_MESSAGE)
            net.WriteEntity(piano)
            net.WriteUInt(inputMode, 2)
            net.WriteUInt(portIndex, 8)
            net.Send(ply)

            if action == ACTION_PLAY_LOCAL_MIDI then
                ply:ChatPrint("[glua-sfz] Uploading your local MIDI arrangement...")
            else
                ply:ChatPrint(inputMode == 0
                    and "[glua-sfz] MIDI input selected. Your controller is ready."
                    or "[glua-sfz] Keyboard input selected. Use Shift for the alternate notes.")
            end
        end)
        return
    end

    if action == ACTION_LEAVE then
        if SFZ.Network.GetPerformer(piano) == ply then
            SFZ.Network.ClearPerformer(piano, ply)
            if ply:InVehicle() then ply:ExitVehicle() end
        end
        return
    end

    if action == ACTION_START_AUTOPLAY then
        if not ply:IsAdmin() then return end
        local enabled, enableError = autoplay.EnablePlaylist(piano)
        if not enabled then
            ply:ChatPrint("[glua-sfz] " .. tostring(enableError))
        end
        return
    end

    if action == ACTION_DISABLE_AUTOPLAY then
        if not ply:IsAdmin() then return end
        autoplay.Disable(piano)
        return
    end

    if action == ACTION_SKIP_SONG then
        local skipped, skipError = autoplay.Skip(piano)
        if not skipped and skipError then
            ply:ChatPrint("[glua-sfz] " .. tostring(skipError))
        end
    end
end)

local function rejectLocalMIDIUpload(ply, transferID, message)
    uploadsByPlayer[ply] = nil
    if rejectedUploadsByPlayer[ply] == transferID then return end

    rejectedUploadsByPlayer[ply] = transferID
    sendLocalMIDIStatus(ply, false, message)
end

net.Receive(LOCAL_MIDI_UPLOAD_MESSAGE, function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local piano = net.ReadEntity()
    local transferID = net.ReadUInt(16)
    local chunkIndex = net.ReadUInt(8)
    local chunkCount = net.ReadUInt(8)
    local totalSize = net.ReadUInt(32)
    local chunkLength = net.ReadUInt(16)
    local filename = net.ReadString()
    local includeDrumChannel = net.ReadBool()

    if not isPiano(piano) then return end
    if SFZ.Network.GetPerformer(piano) ~= ply or not canUsePiano(ply, piano) then
        rejectLocalMIDIUpload(ply, transferID, "Your piano performance ended before the upload completed.")
        return
    end
    if not isSeatedAtPiano(ply, piano) then
        rejectLocalMIDIUpload(ply, transferID, "You must be seated at the piano to upload an arrangement.")
        return
    end
    if not isValidLocalMIDIName(filename) then
        rejectLocalMIDIUpload(ply, transferID, "The selected MIDI filename is invalid.")
        return
    end
    if totalSize < 14 or totalSize > LOCAL_MIDI_MAX_SIZE then
        rejectLocalMIDIUpload(ply, transferID, "Local MIDI files must be between 14 bytes and 1 MiB.")
        return
    end

    local expectedChunks = math.ceil(totalSize / LOCAL_MIDI_CHUNK_SIZE)
    if chunkCount ~= expectedChunks or chunkCount < 1 or chunkCount > 32 or chunkIndex < 1 or chunkIndex > chunkCount then return end

    local expectedLength = chunkIndex < chunkCount and LOCAL_MIDI_CHUNK_SIZE
        or (totalSize - LOCAL_MIDI_CHUNK_SIZE * (chunkCount - 1))
    if chunkLength ~= expectedLength or chunkLength <= 0 or chunkLength > LOCAL_MIDI_CHUNK_SIZE then return end

    local chunk = net.ReadData(chunkLength)
    if not isstring(chunk) or #chunk ~= chunkLength then return end

    local now = SysTime()
    local upload = uploadsByPlayer[ply]
    if not upload then
        if chunkIndex ~= 1 then return end
        local lastUpload = uploadCooldowns[ply]
        if lastUpload and now - lastUpload < 0.5 then
            sendLocalMIDIStatus(ply, false, "Please wait a moment before uploading another arrangement.")
            return
        end
        uploadCooldowns[ply] = now
        rejectedUploadsByPlayer[ply] = nil
        upload = {
            piano = piano,
            transferID = transferID,
            chunkCount = chunkCount,
            totalSize = totalSize,
            filename = filename,
            includeDrumChannel = includeDrumChannel,
            chunks = {},
            received = 0,
            startedAt = now
        }
        uploadsByPlayer[ply] = upload
    end

    if upload.piano ~= piano or upload.transferID ~= transferID or upload.chunkCount ~= chunkCount
        or upload.totalSize ~= totalSize or upload.filename ~= filename
        or upload.includeDrumChannel ~= includeDrumChannel then
        return
    end
    if upload.chunks[chunkIndex] then return end

    upload.chunks[chunkIndex] = chunk
    upload.received = upload.received + #chunk

    if upload.received ~= upload.totalSize then return end

    local contents = table.concat(upload.chunks)
    uploadsByPlayer[ply] = nil
    if #contents ~= totalSize then
        sendLocalMIDIStatus(ply, false, "The MIDI upload was incomplete. Please try again.")
        return
    end

    if not isSeatedAtPiano(ply, piano) or SFZ.Network.GetPerformer(piano) ~= ply then
        sendLocalMIDIStatus(ply, false, "Your piano performance ended before the upload completed.")
        return
    end

    local started, startError = startPersonalMIDI(ply, piano, filename, contents, upload.includeDrumChannel)
    if not started then
        rejectLocalMIDIUpload(ply, transferID, startError)
        return
    end

    rejectedUploadsByPlayer[ply] = nil
    sendLocalMIDIStatus(ply, true, "Now playing " .. filename .. ". Everyone nearby can hear your arrangement.")
    print(string.format("[glua-sfz] %s started a personal MIDI arrangement on piano #%d: %s", ply:Nick(), piano:EntIndex(), filename))
end)

net.Receive(AUTO_START_CONTROL_MESSAGE, function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local setValue = net.ReadBool()
    if not setValue then
        sendAutoStartState(ply)
        return
    end

    local enabled = net.ReadBool()
    if not ply:IsAdmin() then
        sendAutoStartState(ply)
        return
    end

    autoplay.SetAutoStartEnabled(enabled)
end)

net.Receive(DRUM_CHANNEL_CONTROL_MESSAGE, function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local setValue = net.ReadBool()
    if not setValue then
        sendDrumChannelState(ply)
        return
    end

    local enabled = net.ReadBool()
    if not ply:IsAdmin() then
        sendDrumChannelState(ply)
        return
    end

    autoplay.SetAutoDisableDrumChannel(enabled)
end)

hook.Add("Think", "glua_sfz.local_midi_upload_timeout", function()
    local now = SysTime()
    for ply, upload in pairs(uploadsByPlayer) do
        if not IsValid(ply) or now - upload.startedAt > 20 or not IsValid(upload.piano)
            or SFZ.Network.GetPerformer(upload.piano) ~= ply then
            if IsValid(ply) and IsValid(upload.piano) and SFZ.Network.GetPerformer(upload.piano) == ply then
                sendLocalMIDIStatus(ply, false, "The MIDI upload timed out. Please try again.")
            end
            uploadsByPlayer[ply] = nil
        end
    end
end)

hook.Add("PlayerDisconnected", "glua_sfz.local_midi_upload_cleanup", function(ply)
    uploadsByPlayer[ply] = nil
    uploadCooldowns[ply] = nil
    rejectedUploadsByPlayer[ply] = nil
end)

hook.Add("EntityRemoved", "glua_sfz.server_midi_autoplay_removed", function(entity)
    activePlayback[entity] = nil
    for ply, upload in pairs(uploadsByPlayer) do
        if upload.piano == entity then uploadsByPlayer[ply] = nil end
    end
end)
