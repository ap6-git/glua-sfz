if not CLIENT then return end

SFZ = SFZ or {}
SFZ.PianoMenu = SFZ.PianoMenu or {}

local MENU_MESSAGE = "glua_sfz_piano_menu"
local ACTION_MESSAGE = "glua_sfz_piano_action"
local PLAY_GRANTED_MESSAGE = "glua_sfz_piano_play_granted"
local LOCAL_MIDI_UPLOAD_MESSAGE = "glua_sfz_local_midi_upload"
local LOCAL_MIDI_STATUS_MESSAGE = "glua_sfz_local_midi_status"
local LOCAL_MIDI_FINISHED_MESSAGE = "glua_sfz_local_midi_finished"
local LOCAL_MIDI_DIRECTORY = "glua_sfz/midi"
local LOCAL_MIDI_MAX_SIZE = 1024 * 1024
local LOCAL_MIDI_CHUNK_SIZE = 48 * 1024
local DRUM_CHANNEL_CONVAR = "glua_sfz_enable_drum_channel"

CreateClientConVar(DRUM_CHANNEL_CONVAR, "0", true, false, "Include MIDI channel 10 (drums) in personal MIDI arrangements.")

local ACTION_PLAY = 0
local ACTION_START_AUTOPLAY = 1
local ACTION_DISABLE_AUTOPLAY = 2
local ACTION_SKIP_SONG = 3
local ACTION_LEAVE = 4
local ACTION_PLAY_LOCAL_MIDI = 5

local activeFrame
local pendingLocalMIDI
local activeKeyboardPiano
local pendingKeyboardPiano
local activeArrangementPiano
local arrangementTabWasDown = false
local keyboardTabWasDown = false
local heldKeyboardKeys = {}
local heldKeyboardNotes = {}
local showPersonalMIDIContinue
local showPersonalMIDIPlaying

file.CreateDir("glua_sfz")
file.CreateDir(LOCAL_MIDI_DIRECTORY)

local COLORS = {
    background = Color(13, 16, 23, 248),
    header = Color(21, 25, 35, 255),
    panel = Color(27, 33, 45, 255),
    panelHover = Color(38, 47, 63, 255),
    border = Color(62, 74, 96, 180),
    text = Color(239, 243, 250),
    muted = Color(151, 164, 184),
    accent = Color(143, 124, 255),
    accentHover = Color(165, 151, 255),
    green = Color(104, 210, 166),
    red = Color(235, 105, 121),
    disabled = Color(50, 56, 68, 220)
}

surface.CreateFont("SFZ.Piano.Title", {font = "Roboto", size = 25, weight = 900, extended = true})
surface.CreateFont("SFZ.Piano.Subtitle", {font = "Roboto", size = 14, weight = 500, extended = true})
surface.CreateFont("SFZ.Piano.Button", {font = "Roboto", size = 17, weight = 800, extended = true})
surface.CreateFont("SFZ.Piano.Description", {font = "Roboto", size = 12, weight = 500, extended = true})
surface.CreateFont("SFZ.Piano.Tag", {font = "Roboto", size = 10, weight = 800, extended = true})
surface.CreateFont("SFZ.Piano.Hint", {font = "Roboto", size = 16, weight = 700, extended = true})

-- This follows the advanced key layout; Shift selects the alternate note.
local KEYBOARD_LAYOUT = {
    [KEY_1] = {36, 37}, [KEY_2] = {38, 39}, [KEY_3] = {40}, [KEY_4] = {41, 42},
    [KEY_5] = {43, 44}, [KEY_6] = {45, 46}, [KEY_7] = {47}, [KEY_8] = {48, 49},
    [KEY_9] = {50, 51}, [KEY_0] = {52},
    [KEY_Q] = {53, 54}, [KEY_W] = {55, 56}, [KEY_E] = {57, 58}, [KEY_R] = {59},
    [KEY_T] = {60, 61}, [KEY_Y] = {62, 63}, [KEY_U] = {64}, [KEY_I] = {65, 66},
    [KEY_O] = {67, 68}, [KEY_P] = {69, 70},
    [KEY_A] = {71}, [KEY_S] = {72, 73}, [KEY_D] = {74, 75}, [KEY_F] = {76},
    [KEY_G] = {77, 78}, [KEY_H] = {79, 80}, [KEY_J] = {81, 82}, [KEY_K] = {83},
    [KEY_L] = {84, 85},
    [KEY_Z] = {86, 87}, [KEY_X] = {88}, [KEY_C] = {89, 90}, [KEY_V] = {91, 92},
    [KEY_B] = {93, 94}, [KEY_N] = {95}, [KEY_M] = {96}
}

-- Use the character the key actually produces, including shifted number-row symbols.
local KEYBOARD_KEY_LABELS = {
    [KEY_1] = {"1", "!"}, [KEY_2] = {"2", "@"}, [KEY_3] = {"3"}, [KEY_4] = {"4", "$"},
    [KEY_5] = {"5", "%"}, [KEY_6] = {"6", "^"}, [KEY_7] = {"7"}, [KEY_8] = {"8", "*"},
    [KEY_9] = {"9", "("}, [KEY_0] = {"0"},
    [KEY_Q] = {"q", "Q"}, [KEY_W] = {"w", "W"}, [KEY_E] = {"e", "E"}, [KEY_R] = {"r"},
    [KEY_T] = {"t", "T"}, [KEY_Y] = {"y", "Y"}, [KEY_U] = {"u"}, [KEY_I] = {"i", "I"},
    [KEY_O] = {"o", "O"}, [KEY_P] = {"p", "P"},
    [KEY_A] = {"a"}, [KEY_S] = {"s", "S"}, [KEY_D] = {"d", "D"}, [KEY_F] = {"f"},
    [KEY_G] = {"g", "G"}, [KEY_H] = {"h", "H"}, [KEY_J] = {"j", "J"}, [KEY_K] = {"k"},
    [KEY_L] = {"l", "L"},
    [KEY_Z] = {"z", "Z"}, [KEY_X] = {"x"}, [KEY_C] = {"c", "C"}, [KEY_V] = {"v", "V"},
    [KEY_B] = {"b", "B"}, [KEY_N] = {"n"}, [KEY_M] = {"m"}
}

local KEYBOARD_NOTE_LABELS = {}
for keyCode, notes in pairs(KEYBOARD_LAYOUT) do
    local labels = KEYBOARD_KEY_LABELS[keyCode]
    if labels then
        if notes[1] then KEYBOARD_NOTE_LABELS[notes[1]] = labels[1] end
        if notes[2] then KEYBOARD_NOTE_LABELS[notes[2]] = labels[2] end
    end
end

SFZ.PianoMenu.KeyboardLayout = KEYBOARD_LAYOUT
SFZ.PianoMenu.KeyboardNoteLabels = KEYBOARD_NOTE_LABELS

local function isLocalPerformer(piano)
    return SFZ.Network and SFZ.Network.IsPerformer and SFZ.Network.IsPerformer(piano, LocalPlayer())
end

local function sendMIDI(instrument, message)
    if SFZ.Network and SFZ.Network.SendMIDI then
        SFZ.Network.SendMIDI(instrument, message, 2)
    end
end

local function sendAction(piano, action, inputMode, portIndex)
    if not IsValid(piano) then return end

    net.Start(ACTION_MESSAGE)
    net.WriteEntity(piano)
    net.WriteUInt(action, 3)

    if action == ACTION_PLAY then
        net.WriteUInt(inputMode or 1, 1)
        net.WriteUInt(math.Clamp(math.floor(tonumber(portIndex) or 0), 0, 255), 8)
    end

    net.SendToServer()
end

local function releaseKeyboardNotes(piano)
    if not IsValid(piano) then
        heldKeyboardKeys = {}
        heldKeyboardNotes = {}
        return
    end

    local instrument = piano.SFZInstrument
    if IsValid(instrument) then
        for _, note in pairs(heldKeyboardKeys) do
            instrument:NoteOff(note, 0, 0)
            sendMIDI(instrument, {128, note, 0})
        end
    end

    heldKeyboardKeys = {}
    heldKeyboardNotes = {}
end

local function isKeyboardPerformer(piano)
    return IsValid(piano) and piano.SFZLocalInputMode == "keyboard" and isLocalPerformer(piano)
end

local function keyboardHasFocusBlocker()
    if gui.IsGameUIVisible() or gui.IsConsoleVisible() then return true end

    -- Poll keys directly so the performance controls don't capture the mouse or break mouselook.
    return IsValid(vgui.GetKeyboardFocus())
end

local function playKeyboardNote(piano, keyCode, note)
    local instrument = piano.SFZInstrument
    if not IsValid(instrument) then return end

    instrument:NoteOn(note, 100, 0)
    sendMIDI(instrument, {144, note, 100})
    heldKeyboardKeys[keyCode] = note
    heldKeyboardNotes[note] = (heldKeyboardNotes[note] or 0) + 1
end

local function stopKeyboardNote(piano, keyCode)
    local note = heldKeyboardKeys[keyCode]
    if not note then return end

    local instrument = piano.SFZInstrument
    if IsValid(instrument) then
        instrument:NoteOff(note, 0, 0)
        sendMIDI(instrument, {128, note, 0})
    end

    heldKeyboardKeys[keyCode] = nil
    heldKeyboardNotes[note] = math.max((heldKeyboardNotes[note] or 1) - 1, 0)
    if heldKeyboardNotes[note] <= 0 then heldKeyboardNotes[note] = nil end
end

hook.Add("Think", "glua_sfz_keyboard_piano_input", function()
    if IsValid(pendingKeyboardPiano) and isLocalPerformer(pendingKeyboardPiano) then
        activeKeyboardPiano = pendingKeyboardPiano
        pendingKeyboardPiano = nil
        keyboardTabWasDown = false
    end

    local piano = activeKeyboardPiano
    if not isKeyboardPerformer(piano) then
        if IsValid(piano) and next(heldKeyboardKeys) then releaseKeyboardNotes(piano) end
        activeKeyboardPiano = nil
        keyboardTabWasDown = false
        return
    end

    if keyboardHasFocusBlocker() then
        if next(heldKeyboardKeys) then releaseKeyboardNotes(piano) end
        return
    end

    local tabDown = input.IsKeyDown(KEY_TAB)
    if tabDown and not keyboardTabWasDown then
        sendAction(piano, ACTION_LEAVE)
        releaseKeyboardNotes(piano)
        activeKeyboardPiano = nil
        keyboardTabWasDown = false
        return
    end
    keyboardTabWasDown = tabDown

    local shiftDown = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)

    for keyCode, notes in pairs(KEYBOARD_LAYOUT) do
        local isDown = input.IsKeyDown(keyCode)
        local wasDown = heldKeyboardKeys[keyCode] ~= nil

        if isDown and not wasDown then
            local note = shiftDown and notes[2] or notes[1]
            if note then playKeyboardNote(piano, keyCode, note) end
        elseif not isDown and wasDown then
            stopKeyboardNote(piano, keyCode)
        end
    end
end)

hook.Add("PlayerBindPress", "glua_sfz_keyboard_piano_block_game_binds", function(ply, bind, pressed, code)
    -- Consume only the piano keys; mouse binds must continue to work.
    if ply ~= LocalPlayer() then return end

    if IsValid(activeArrangementPiano) and isLocalPerformer(activeArrangementPiano) and code == KEY_TAB then
        return true
    end

    if not isKeyboardPerformer(activeKeyboardPiano) then return end
    if code == KEY_TAB or code == KEY_LSHIFT or code == KEY_RSHIFT or KEYBOARD_LAYOUT[code] then
        return true
    end
end)

hook.Add("HUDPaint", "glua_sfz_keyboard_piano_hint", function()
    if not isKeyboardPerformer(activeKeyboardPiano) then return end

    local width, height = 320, 66
    local x, y = 28, ScrH() - height - 28
    draw.RoundedBox(12, x, y, width, height, Color(13, 16, 23, 225))
    draw.RoundedBoxEx(12, x, y, 4, height, COLORS.accent, true, false, true, false)
    draw.SimpleText("KEYBOARD PERFORMANCE", "SFZ.Piano.Hint", x + 20, y + 17, COLORS.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText("Hold Shift for alternate notes  ·  TAB to leave", "SFZ.Piano.Description", x + 20, y + 43, COLORS.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end)

local function createFrame(entity, title, subtitle)
    if IsValid(activeFrame) then activeFrame:Close() end

    local frame = vgui.Create("DFrame")
    activeFrame = frame
    local frameWidth = math.min(560, ScrW() - 32)
    local frameHeight = math.min(520, ScrH() - 32)
    frame:SetSize(frameWidth, frameHeight)
    frame:Center()
    frame:SetTitle("")
    frame:ShowCloseButton(false)
    frame:SetDraggable(true)
    frame:MakePopup()
    frame.OnClose = function()
        if activeFrame == frame then activeFrame = nil end
    end
    frame.Paint = function(self, width, height)
        draw.RoundedBox(18, 0, 0, width, height, COLORS.background)
        draw.RoundedBoxEx(18, 0, 0, width, 108, COLORS.header, true, true, false, false)
        surface.SetDrawColor(COLORS.border)
        surface.DrawOutlinedRect(0, 0, width, height, 1)
        draw.SimpleText("GLUA / SFZ", "SFZ.Piano.Tag", 28, 21, COLORS.accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(title, "SFZ.Piano.Title", 28, 51, COLORS.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(subtitle or "", "SFZ.Piano.Subtitle", 29, 82, COLORS.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local closeButton = vgui.Create("DButton", frame)
    closeButton:SetText("")
    closeButton:SetSize(34, 34)
    closeButton:SetPos(frameWidth - 52, 18)
    closeButton.Paint = function(self, width, height)
        draw.RoundedBox(9, 0, 0, width, height, self:IsHovered() and Color(75, 49, 62) or Color(42, 47, 61))
        draw.SimpleText("×", "SFZ.Piano.Button", width * 0.5, height * 0.5 - 1, self:IsHovered() and COLORS.red or COLORS.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    closeButton.DoClick = function() frame:Close() end

    local content = vgui.Create("DPanel", frame)
    content:Dock(FILL)
    content:DockMargin(24, 118, 24, 20)
    content:DockPadding(0, 0, 0, 0)
    content.Paint = nil
    frame.Content = content

    return frame, content
end

local function addButton(parent, title, description, accent, disabled, callback, height)
    local button = vgui.Create("DButton", parent)
    button:Dock(TOP)
    button:DockMargin(0, 0, 0, 10)
    button:SetTall(height or 72)
    button:SetText("")
    button:SetEnabled(not disabled)
    button.Paint = function(self, width, panelHeight)
        local base = disabled and COLORS.disabled or (self:IsHovered() and COLORS.panelHover or COLORS.panel)
        draw.RoundedBox(12, 0, 0, width, panelHeight, base)
        surface.SetDrawColor(disabled and Color(76, 82, 96, 120) or COLORS.border)
        surface.DrawOutlinedRect(0, 0, width, panelHeight, 1)
        draw.RoundedBox(3, 14, 17, 3, panelHeight - 34, disabled and Color(112, 120, 135) or accent or COLORS.accent)
        draw.SimpleText(title, "SFZ.Piano.Button", 31, panelHeight * 0.5 - 9, disabled and Color(145, 151, 164) or COLORS.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(description or "", "SFZ.Piano.Description", 32, panelHeight * 0.5 + 14, disabled and Color(120, 128, 142) or COLORS.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if disabled then
            draw.SimpleText("UNAVAILABLE", "SFZ.Piano.Tag", width - 16, panelHeight * 0.5, Color(154, 160, 173), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end
    end
    button.DoClick = function()
        if not disabled and isfunction(callback) then callback() end
    end
    return button
end

local function addBackButton(parent, callback)
    local back = vgui.Create("DButton", parent)
    back:Dock(TOP)
    back:DockMargin(0, 4, 0, 0)
    back:SetTall(34)
    back:SetText("")
    back.Paint = function(self, width, height)
        draw.SimpleText("‹   BACK", "SFZ.Piano.Tag", 2, height * 0.5, self:IsHovered() and COLORS.accentHover or COLORS.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
    back.DoClick = callback
end

local function showMIDIPorts(entity, backCallback)
    local ports, portError
    if SFZ.MIDI and isfunction(SFZ.MIDI.GetPorts) then
        ports, portError = SFZ.MIDI.GetPorts()
    else
        portError = "The optional RtMidi loader is unavailable in this client."
    end

    local portFrame, portContent = createFrame(entity, "SELECT A MIDI PORT", "RtMidi is loaded only when you open this screen.")

    local portList = vgui.Create("DScrollPanel", portContent)
    portList:Dock(FILL)

    if not ports then
        local errorLabel = vgui.Create("DLabel", portList)
        errorLabel:Dock(TOP)
        errorLabel:SetTall(72)
        errorLabel:SetWrap(true)
        errorLabel:SetText(tostring(portError or "Could not enumerate MIDI ports."))
        errorLabel:SetFont("SFZ.Piano.Description")
        errorLabel:SetTextColor(COLORS.muted)
    elseif #ports == 0 then
        local empty = vgui.Create("DLabel", portList)
        empty:Dock(TOP)
        empty:SetTall(54)
        empty:SetText("No MIDI input ports were detected.")
        empty:SetFont("SFZ.Piano.Subtitle")
        empty:SetTextColor(COLORS.muted)
        empty:SetContentAlignment(5)
    else
        for _, port in ipairs(ports) do
            addButton(portList, port.name, "Input port " .. port.index, COLORS.green, false, function()
                sendAction(entity, ACTION_PLAY, 0, port.index)
                portFrame:Close()
            end, 58)
        end
    end

    addBackButton(portList, backCallback)
end

local function getLocalMIDIFileList()
    local filenames = file.Find(LOCAL_MIDI_DIRECTORY .. "/*", "DATA", "nameasc") or {}
    local results = {}

    for _, filename in ipairs(filenames) do
        local extension = string.lower(string.GetExtensionFromFilename(filename) or "")
        if (extension == "mid" or extension == "midi" or extension == "dat")
            and not string.find(filename, "..", 1, true)
            and not string.find(filename, "/", 1, true)
            and not string.find(filename, "\\", 1, true) then
            results[#results + 1] = filename
        end
    end

    return results
end

local function uploadPendingLocalMIDI(entity)
    local pending = pendingLocalMIDI
    if not pending or pending.entity ~= entity or not IsValid(entity) then return end

    local contents = pending.contents
    if not isstring(contents) or #contents < 14 or #contents > LOCAL_MIDI_MAX_SIZE then
        pendingLocalMIDI = nil
        chat.AddText(COLORS.red, "[glua-sfz] ", color_white, "That MIDI file is empty or larger than the 1 MiB upload limit.")
        return
    end

    local transferID = math.random(0, 65535)
    local totalSize = #contents
    local totalChunks = math.ceil(totalSize / LOCAL_MIDI_CHUNK_SIZE)
    local chunkIndex = 1
    local filename = pending.filename

    local function sendNextChunk()
        if not IsValid(entity) or pendingLocalMIDI ~= pending then
            pendingLocalMIDI = nil
            return
        end

        local startPosition = (chunkIndex - 1) * LOCAL_MIDI_CHUNK_SIZE + 1
        local chunk = string.sub(contents, startPosition, startPosition + LOCAL_MIDI_CHUNK_SIZE - 1)

        net.Start(LOCAL_MIDI_UPLOAD_MESSAGE)
        net.WriteEntity(entity)
        net.WriteUInt(transferID, 16)
        net.WriteUInt(chunkIndex, 8)
        net.WriteUInt(totalChunks, 8)
        net.WriteUInt(totalSize, 32)
        net.WriteUInt(#chunk, 16)
        net.WriteString(filename)
        net.WriteBool(pending.includeDrumChannel == true)
        net.WriteData(chunk, #chunk)
        net.SendToServer()

        chunkIndex = chunkIndex + 1
        if chunkIndex <= totalChunks then
            timer.Simple(0.04, sendNextChunk)
        end
    end

    sendNextChunk()
end

local function showLocalMIDIFiles(entity, backCallback)
    file.CreateDir("glua_sfz")
    file.CreateDir(LOCAL_MIDI_DIRECTORY)

    local frame, content = createFrame(entity, "YOUR MIDI LIBRARY", "Choose a Standard MIDI file stored on this client.")

    local drumChannelEnabled = GetConVar(DRUM_CHANNEL_CONVAR):GetBool()
    local drumToggle = vgui.Create("DButton", content)
    drumToggle:Dock(BOTTOM)
    drumToggle:DockMargin(0, 9, 0, 0)
    drumToggle:SetTall(58)
    drumToggle:SetText("")
    drumToggle.Paint = function(self, width, height)
        draw.RoundedBox(12, 0, 0, width, height, self:IsHovered() and COLORS.panelHover or COLORS.panel)
        surface.SetDrawColor(COLORS.border)
        surface.DrawOutlinedRect(0, 0, width, height, 1)
        draw.RoundedBox(3, 14, 15, 3, height - 30, drumChannelEnabled and COLORS.green or COLORS.accent)
        draw.SimpleText("ENABLE DRUM CHANNEL", "SFZ.Piano.Button", 29, height * 0.5 - 8, COLORS.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("Include MIDI channel 10 percussion in this arrangement.", "SFZ.Piano.Description", 30, height * 0.5 + 13, COLORS.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.RoundedBox(8, width - 68, height * 0.5 - 11, 52, 22, drumChannelEnabled and Color(43, 91, 75) or COLORS.disabled)
        draw.SimpleText(drumChannelEnabled and "ON" or "OFF", "SFZ.Piano.Tag", width - 42, height * 0.5, drumChannelEnabled and COLORS.green or COLORS.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    drumToggle.DoClick = function()
        drumChannelEnabled = not drumChannelEnabled
        RunConsoleCommand(DRUM_CHANNEL_CONVAR, drumChannelEnabled and "1" or "0")
    end

    local fileList = vgui.Create("DScrollPanel", content)
    fileList:Dock(FILL)

    local files = getLocalMIDIFileList()
    if #files == 0 then
        local empty = vgui.Create("DLabel", fileList)
        empty:Dock(TOP)
        empty:SetTall(100)
        empty:SetWrap(true)
        empty:SetContentAlignment(5)
        empty:SetText("No MIDI files found.\n\nPlace .mid, .midi, or .dat files in:\ngarrysmod/data/" .. LOCAL_MIDI_DIRECTORY .. "/")
        empty:SetFont("SFZ.Piano.Description")
        empty:SetTextColor(COLORS.muted)
    else
        for _, filename in ipairs(files) do
            local path = LOCAL_MIDI_DIRECTORY .. "/" .. filename
            local size = file.Size(path, "DATA") or 0
            local description = size > 0 and string.format("%.1f KB · Stored in your local data folder", size / 1024) or "Local MIDI arrangement"
            local tooLarge = size > LOCAL_MIDI_MAX_SIZE

            addButton(fileList, filename, tooLarge and "Larger than the 1 MiB upload limit." or description, COLORS.green, tooLarge, function()
                local contents = file.Read(path, "DATA")
                if not isstring(contents) then
                    chat.AddText(COLORS.red, "[glua-sfz] ", color_white, "Could not read that file from your data folder.")
                    return
                end
                if #contents < 14 then
                    chat.AddText(COLORS.red, "[glua-sfz] ", color_white, "That file is too small to be a Standard MIDI file.")
                    return
                end
                if #contents > LOCAL_MIDI_MAX_SIZE then
                    chat.AddText(COLORS.red, "[glua-sfz] ", color_white, "Local MIDI files are limited to 1 MiB.")
                    return
                end
                if string.sub(contents, 1, 4) ~= "MThd" then
                    chat.AddText(COLORS.red, "[glua-sfz] ", color_white, "That file does not appear to be a Standard MIDI file.")
                    return
                end

                pendingLocalMIDI = {
                    entity = entity,
                    filename = filename,
                    contents = contents,
                    includeDrumChannel = drumChannelEnabled
                }
                sendAction(entity, ACTION_PLAY_LOCAL_MIDI)
                frame:Close()
            end, 58)
        end
    end

    addBackButton(fileList, backCallback or function() frame:Close() end)
end

hook.Add("Think", "glua_sfz_personal_arrangement_tab_menu", function()
    local piano = activeArrangementPiano
    if not IsValid(piano) or not isLocalPerformer(piano) then
        activeArrangementPiano = nil
        arrangementTabWasDown = false
        return
    end

    local tabDown = input.IsKeyDown(KEY_TAB)
    if tabDown and not arrangementTabWasDown then
        showPersonalMIDIPlaying(piano)
    end
    arrangementTabWasDown = tabDown
end)

local function showPlayModes(entity, serverContext)
    local frame, content = createFrame(entity, "TAKE THE KEYS", "Choose how you want to perform.")

    addButton(content, "MIDI CONTROLLER", "Load the optional RtMidi module and scan connected input ports.", COLORS.accent, false, function()
        showMIDIPorts(entity, function() showPlayModes(entity, serverContext) end)
    end)

    addButton(content, "COMPUTER KEYBOARD", "Use your typing keyboard · Playable Piano advanced layout.", COLORS.green, false, function()
        sendAction(entity, ACTION_PLAY, 1, 0)
        frame:Close()
    end)

    addButton(content, "MY MIDI FILES", "Play an arrangement from your personal data folder; nearby players hear it too.", COLORS.green, false, function()
        showLocalMIDIFiles(entity, function() showPlayModes(entity, serverContext) end)
    end)

    addBackButton(content, function()
        if serverContext then
            SFZ.PianoMenu.Show(entity, serverContext)
        else
            frame:Close()
        end
    end)
end

function SFZ.PianoMenu.Show(entity, state)
    if not IsValid(entity) then return end

    local isPlaying = state.isPlaying == true
    local isPersonal = state.isPersonal == true
    local enabled = state.enabled == true
    local isAdmin = state.isAdmin == true
    local currentSong = state.currentSong or ""
    local midiCount = state.midiCount or 0

    local title = isPlaying and (isPersonal and "PLAYER ARRANGEMENT" or "NOW PLAYING") or (enabled and "AUTOPLAY ACTIVE" or "CHOOSE HOW TO PLAY")
    local subtitle = isPlaying and (currentSong ~= "" and currentSong or (isPersonal and "A player is performing a personal arrangement." or "The server is playing this piano."))
        or (enabled and "The playlist will resume when the piano is idle." or "Select an input method to start playing.")
    local frame, content = createFrame(entity, title, subtitle)

    if isPlaying and isPersonal then
        local status = vgui.Create("DLabel", content)
        status:Dock(TOP)
        status:SetTall(72)
        status:SetWrap(true)
        status:SetText("A player-selected MIDI arrangement is currently being performed. The performance will finish automatically; the seated performer will then be able to choose another song or input mode.")
        status:SetFont("SFZ.Piano.Description")
        status:SetTextColor(COLORS.muted)
        if isLocalPerformer(entity) then
            addButton(content, "PLAY ANOTHER ARRANGEMENT", "Stop the current arrangement and choose another local MIDI file.", COLORS.green, false, function()
                showPersonalMIDIPlaying(entity)
            end)
        end
        if isAdmin and enabled then
            addButton(content, "DISABLE SERVER PLAYLIST", "Turn off this piano's server playlist without interrupting the current personal arrangement.", COLORS.red, false, function()
                sendAction(entity, ACTION_DISABLE_AUTOPLAY)
                frame:Close()
            end)
        end
    elseif isPlaying then
        addButton(content, "PLAY THIS PIANO", "Take over with a MIDI controller or computer keyboard.", COLORS.green, false, function()
            showPlayModes(entity, state)
        end)
        addButton(content, "SKIP SONG", "Move to the next MIDI in the server playlist.", COLORS.accent, false, function()
            sendAction(entity, ACTION_SKIP_SONG)
            frame:Close()
        end)
        if isAdmin then
            addButton(content, "STOP AUTOPLAY", "Disable the server playlist for this piano.", COLORS.red, false, function()
                sendAction(entity, ACTION_DISABLE_AUTOPLAY)
                frame:Close()
            end)
        end
    else
        addButton(content, "MIDI CONTROLLER", "Load the optional RtMidi module and scan connected input ports.", COLORS.accent, false, function()
            showMIDIPorts(entity, function() SFZ.PianoMenu.Show(entity, state) end)
        end)
        addButton(content, "COMPUTER KEYBOARD", "Play with the classic Playable Piano advanced key layout.", COLORS.green, false, function()
            sendAction(entity, ACTION_PLAY, 1, 0)
            frame:Close()
        end)
        addButton(content, "MY MIDI FILES", "Play a local arrangement for everyone nearby.", COLORS.green, false, function()
            showLocalMIDIFiles(entity, function() SFZ.PianoMenu.Show(entity, state) end)
        end)
        if isAdmin and enabled then
            addButton(content, "STOP SERVER AUTOPLAY", "Disable the playlist for this piano.", COLORS.red, false, function()
                sendAction(entity, ACTION_DISABLE_AUTOPLAY)
                frame:Close()
            end)
        elseif isAdmin then
            addButton(content, "START SERVER AUTOPLAY", midiCount > 0 and (midiCount .. " MIDI file(s) found · rotate through the full folder.") or "No MIDI files found in data/glua_sfz/midi/ or data_static/glua_sfz/midi/.", COLORS.accent, midiCount == 0, function()
                sendAction(entity, ACTION_START_AUTOPLAY)
                frame:Close()
            end)
        end
    end
end

showPersonalMIDIPlaying = function(entity)
    if not IsValid(entity) then return end

    local frame, content = createFrame(entity, "ARRANGEMENT PLAYING", "Your current arrangement will keep playing while you choose another.")

    addButton(content, "PLAY ANOTHER MIDI", "Stop this arrangement and start another file from your local data folder.", COLORS.green, false, function()
        showLocalMIDIFiles(entity, function() showPersonalMIDIPlaying(entity) end)
    end)

    addButton(content, "GET UP", "Stop the arrangement and leave the piano bench.", COLORS.red, false, function()
        sendAction(entity, ACTION_LEAVE)
        activeArrangementPiano = nil
        arrangementTabWasDown = false
        frame:Close()
    end, 58)
end

showPersonalMIDIContinue = function(entity)
    if not IsValid(entity) then return end

    local frame, content = createFrame(entity, "ARRANGEMENT COMPLETE", "Your performance has finished. What would you like to play next?")

    addButton(content, "PLAY ANOTHER ARRANGEMENT", "Choose another MIDI file from your local data folder.", COLORS.green, false, function()
        showLocalMIDIFiles(entity, function() showPersonalMIDIContinue(entity) end)
    end)

    addButton(content, "MIDI CONTROLLER", "Load the optional RtMidi module and scan connected input ports.", COLORS.accent, false, function()
        showMIDIPorts(entity, function() showPersonalMIDIContinue(entity) end)
    end)

    addButton(content, "COMPUTER KEYBOARD", "Switch to live computer-keyboard performance.", COLORS.green, false, function()
        sendAction(entity, ACTION_PLAY, 1, 0)
        frame:Close()
    end)

    addButton(content, "GET UP", "Leave the bench and release the piano.", COLORS.red, false, function()
        sendAction(entity, ACTION_LEAVE)
        frame:Close()
    end, 58)
end

net.Receive(MENU_MESSAGE, function()
    local entity = net.ReadEntity()
    local state = {
        isPlaying = net.ReadBool(),
        isPersonal = net.ReadBool(),
        enabled = net.ReadBool(),
        isAdmin = net.ReadBool(),
        currentSong = net.ReadString(),
        midiCount = net.ReadUInt(8)
    }

    SFZ.PianoMenu.Show(entity, state)
end)

net.Receive(PLAY_GRANTED_MESSAGE, function()
    local entity = net.ReadEntity()
    local inputMode = net.ReadUInt(2)
    local portIndex = net.ReadUInt(8)
    if not IsValid(entity) then return end

    entity.SFZLocalInputMode = inputMode == 0 and "midi" or (inputMode == 1 and "keyboard" or "arrangement")
    activeArrangementPiano = inputMode == 2 and entity or nil
    arrangementTabWasDown = input.IsKeyDown(KEY_TAB)
    entity.SFZSelectedMIDIPort = inputMode == 0 and portIndex or nil
    entity.SFZNextMIDIAttempt = 0
    entity.SFZLastMIDIError = nil

    if inputMode == 1 then
        pendingKeyboardPiano = entity
        activeKeyboardPiano = nil
        heldKeyboardKeys = {}
        heldKeyboardNotes = {}
    else
        if pendingKeyboardPiano == entity then pendingKeyboardPiano = nil end
        if activeKeyboardPiano == entity then
            releaseKeyboardNotes(entity)
            activeKeyboardPiano = nil
            keyboardTabWasDown = false
        end
    end

    if inputMode == 2 then
        uploadPendingLocalMIDI(entity)
    else
        pendingLocalMIDI = nil
    end
end)

net.Receive(LOCAL_MIDI_STATUS_MESSAGE, function()
    local success = net.ReadBool()
    local message = net.ReadString()
    chat.AddText(success and COLORS.green or COLORS.red, "[glua-sfz] ", color_white, message)

    if not success and pendingLocalMIDI and IsValid(pendingLocalMIDI.entity) then
        local entity = pendingLocalMIDI.entity
        pendingLocalMIDI = nil
        if isLocalPerformer(entity) then
            timer.Simple(0, function()
                if IsValid(entity) then showLocalMIDIFiles(entity, function() showPersonalMIDIContinue(entity) end) end
            end)
        end
    elseif success then
        pendingLocalMIDI = nil
    end
end)

net.Receive(LOCAL_MIDI_FINISHED_MESSAGE, function()
    local entity = net.ReadEntity()
    if not IsValid(entity) then return end
    if activeArrangementPiano == entity then
        activeArrangementPiano = nil
        arrangementTabWasDown = false
    end
    if isLocalPerformer(entity) then
        showPersonalMIDIContinue(entity)
    end
end)

