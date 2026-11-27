SFZ = SFZ or {}
SFZ.Settings = SFZ.Settings or {}

local settings = SFZ.Settings
local SETTINGS_NET = "glua_sfz_gradient_settings"
local SEND_TIMER = "glua_sfz_gradient_settings_send"
local MODE_CONVAR = "glua_sfz_gradient_mode"
local BLOOM_CONVAR = "glua_sfz_bloom_enabled"
local VELOCITY_GLOW_CONVAR = "glua_sfz_velocity_glow"
local DYNAMIC_LIGHT_CONVAR = "glua_sfz_dynamic_lighting"
local CONTACT_EFFECT_CONVAR = "glua_sfz_contact_effects"
local WATERFALL_PARTICLE_CONVAR = "glua_sfz_waterfall_particles"
local PERFORMANCE_VISUALS_CONVAR = "glua_sfz_performance_visuals"

local COLOR_CONVARS = {
    {
        r = "glua_sfz_gradient_color1_r",
        g = "glua_sfz_gradient_color1_g",
        b = "glua_sfz_gradient_color1_b",
        a = "glua_sfz_gradient_color1_a"
    },
    {
        r = "glua_sfz_gradient_color2_r",
        g = "glua_sfz_gradient_color2_g",
        b = "glua_sfz_gradient_color2_b",
        a = "glua_sfz_gradient_color2_a"
    }
}

CreateClientConVar(MODE_CONVAR, "0", true, false, "Piano waterfall gradient mode (0=horizontal, 1=vertical, 2=velocity).")
CreateClientConVar(VELOCITY_GLOW_CONVAR, "0", true, false, "Scale piano glow intensity by note velocity for other clients.")
CreateClientConVar(DYNAMIC_LIGHT_CONVAR, "0", true, false, "Enable clientside dynamic lighting around active piano keys. High performance cost.")
CreateClientConVar(CONTACT_EFFECT_CONVAR, "1", true, false, "Enable clientside piano key contact ripples and sparks.")
CreateClientConVar(WATERFALL_PARTICLE_CONVAR, "0", true, false, "Enable optional clientside particles along piano waterfalls.")
CreateClientConVar(PERFORMANCE_VISUALS_CONVAR, "1", true, false, "Enable piano waterfall notes and illuminated key-note overlays. Disable to reduce client rendering cost.")

CreateClientConVar(COLOR_CONVARS[1].r, "80", true, false)
CreateClientConVar(COLOR_CONVARS[1].g, "190", true, false)
CreateClientConVar(COLOR_CONVARS[1].b, "255", true, false)
CreateClientConVar(COLOR_CONVARS[1].a, "255", true, false)

CreateClientConVar(COLOR_CONVARS[2].r, "255", true, false)
CreateClientConVar(COLOR_CONVARS[2].g, "110", true, false)
CreateClientConVar(COLOR_CONVARS[2].b, "190", true, false)
CreateClientConVar(COLOR_CONVARS[2].a, "255", true, false)

local function readChannel(convarName)
    return math.Clamp(GetConVar(convarName):GetInt(), 0, 255)
end

local function getColor(convars)
    return Color(
        readChannel(convars.r),
        readChannel(convars.g),
        readChannel(convars.b),
        readChannel(convars.a)
    )
end

function settings.SendGradientSettings()
    if not IsValid(LocalPlayer()) then return end

    local mode = math.Clamp(GetConVar(MODE_CONVAR):GetInt(), 0, 2)
    local color1 = getColor(COLOR_CONVARS[1])
    local color2 = getColor(COLOR_CONVARS[2])

    net.Start(SETTINGS_NET)
    net.WriteUInt(mode, 2)
    net.WriteUInt(color1.r, 8)
    net.WriteUInt(color1.g, 8)
    net.WriteUInt(color1.b, 8)
    net.WriteUInt(color2.r, 8)
    net.WriteUInt(color2.g, 8)
    net.WriteUInt(color2.b, 8)
    net.WriteUInt(color1.a, 8)
    net.WriteUInt(color2.a, 8)
    net.WriteBool(GetConVar(VELOCITY_GLOW_CONVAR):GetBool())
    net.SendToServer()
end

local function queueSettingsSend()
    -- Apply the color components together; the mixer updates them one at a time.
    timer.Create(SEND_TIMER, 0.15, 1, settings.SendGradientSettings)
end

cvars.AddChangeCallback(MODE_CONVAR, queueSettingsSend, "glua_sfz.gradient_mode")
cvars.AddChangeCallback(VELOCITY_GLOW_CONVAR, queueSettingsSend, "glua_sfz.velocity_glow")

for _, convars in ipairs(COLOR_CONVARS) do
    for _, channel in ipairs({"r", "g", "b", "a"}) do
        local convarName = convars[channel]
        cvars.AddChangeCallback(convarName, queueSettingsSend, convarName .. ".sync")
    end
end

hook.Add("InitPostEntity", "glua_sfz.gradient_initial_sync", function()
    timer.Simple(1, settings.SendGradientSettings)
end)

hook.Add("PopulateToolMenu", "glua_sfz.gradient_settings_menu", function()
    spawnmenu.AddToolMenuOption(
        "Utilities",
        "User",
        "GLUASFZPianoVisualizer",
        "Piano Visualizer",
        "",
        "",
        function(panel)
            panel:ClearControls()

            panel:Help("PERFORMER SETTINGS")
            panel:Help("These settings belong to you while you perform. Nearby listeners will see the same colors and velocity response.")

            for index, convars in ipairs(COLOR_CONVARS) do
                panel:ColorPicker("Gradient color " .. index, convars.r, convars.g, convars.b, convars.a)
            end

            local mode = panel:ComboBox("Gradient mode", MODE_CONVAR)
            mode:AddChoice("Horizontal (keyboard)", "0")
            mode:AddChoice("Vertical (waterfall)", "1")
            mode:AddChoice("Velocity (per note)", "2")

            panel:Help("Horizontal spreads color 1 to color 2 across the keyboard. Vertical spreads color 1 to color 2 over each waterfall's height. Velocity assigns each note a blended color based on MIDI velocity. Alpha controls transparency and glow intensity.")
            panel:CheckBox("Scale glow intensity by note velocity", VELOCITY_GLOW_CONVAR)
            panel:Help("When enabled, harder notes produce a stronger glow and softer notes produce a weaker glow. This changes bloom intensity only, not the visible waterfall or key-overlay brightness.")

            panel:Help("CLIENT SETTINGS")
            panel:Help("These options affect only your own client and are not shared with other players.")
            panel:CheckBox("Enable piano waterfall and note overlays", PERFORMANCE_VISUALS_CONVAR)
            panel:Help("Disable this to hide the moving waterfall notes and illuminated key-note overlays on your client. Audio, MIDI input, and other players' performance are unaffected. This is a useful performance option on lower-end systems.")
            panel:CheckBox("Enable selective piano glow", BLOOM_CONVAR)
            panel:Help("Disable this to skip the bloom capture and post-processing passes if they are too demanding for your PC.")

            panel:Help("WARNING: Dynamic piano lighting has a MASSIVE performance impact. It creates a real Source dynamic light that illuminates nearby world geometry and models. It is disabled by default; enable it only if your PC can comfortably handle dynamic lights.")
            panel:CheckBox("Enable dynamic piano lighting", DYNAMIC_LIGHT_CONVAR)

            panel:CheckBox("Enable piano contact ripples and sparks", CONTACT_EFFECT_CONVAR)
            panel:Help("Draws a brief expanding light ripple and a few small sparks whenever a key is struck. This effect is local to you and does not affect note timing or other players' settings.")

            panel:CheckBox("Enable waterfall particles", WATERFALL_PARTICLE_CONVAR)
            panel:Help("Adds a restrained stream of small, gradient-colored motes that drift along visible waterfall notes. This is an optional clientside effect and is disabled by default. Particle count is capped per piano to keep the performance cost predictable.")
        end
    )
end)

local AUTO_START_CONTROL_MESSAGE = "glua_sfz_autoplay_control"
local AUTO_START_STATE_MESSAGE = "glua_sfz_autoplay_state"
local DRUM_CHANNEL_CONTROL_MESSAGE = "glua_sfz_drum_channel_control"
local DRUM_CHANNEL_STATE_MESSAGE = "glua_sfz_drum_channel_state"
local autoStartCheckbox
local updatingAutoStartCheckbox = false
local autoDisableDrumCheckbox
local updatingAutoDisableDrumCheckbox = false
SFZ.AutoDisableDrumChannel = true

local function requestAutoStartState()
    net.Start(AUTO_START_CONTROL_MESSAGE)
    net.WriteBool(false)
    net.SendToServer()
end

net.Receive(AUTO_START_STATE_MESSAGE, function()
    SFZ.AutoStartEnabled = net.ReadBool()
    if IsValid(autoStartCheckbox) then
        updatingAutoStartCheckbox = true
        autoStartCheckbox:SetValue(SFZ.AutoStartEnabled and 1 or 0)
        updatingAutoStartCheckbox = false
    end
end)

local function requestDrumChannelState()
    net.Start(DRUM_CHANNEL_CONTROL_MESSAGE)
    net.WriteBool(false)
    net.SendToServer()
end

net.Receive(DRUM_CHANNEL_STATE_MESSAGE, function()
    SFZ.AutoDisableDrumChannel = net.ReadBool()
    if IsValid(autoDisableDrumCheckbox) then
        updatingAutoDisableDrumCheckbox = true
        autoDisableDrumCheckbox:SetValue(SFZ.AutoDisableDrumChannel and 1 or 0)
        updatingAutoDisableDrumCheckbox = false
    end
end)

hook.Add("PopulateToolMenu", "glua_sfz.server_autoplay_settings_menu", function()
    spawnmenu.AddToolMenuOption(
        "Utilities",
        "Server",
        "GLUASFZServerAutoplay",
        "GLUA / SFZ Piano",
        "",
        "",
        function(panel)
            panel:ClearControls()
            panel:Help("SERVER SETTINGS")
            panel:Help("This saved setting controls whether every GLUA / SFZ piano automatically starts the server MIDI playlist when it spawns. Existing pianos are updated immediately.")

            if not IsValid(LocalPlayer()) or not LocalPlayer():IsAdmin() then
                panel:Help("Only server administrators can change these settings.")
                requestAutoStartState()
                requestDrumChannelState()
                return
            end

            autoStartCheckbox = vgui.Create("DCheckBoxLabel", panel)
            autoStartCheckbox:SetText("Automatically start server playlists on all pianos")
            autoStartCheckbox:SetValue(SFZ.AutoStartEnabled and 1 or 0)
            autoStartCheckbox:SizeToContents()
            panel:AddItem(autoStartCheckbox)
            autoStartCheckbox.OnChange = function(_, enabled)
                if updatingAutoStartCheckbox then return end
                net.Start(AUTO_START_CONTROL_MESSAGE)
                net.WriteBool(true)
                net.WriteBool(enabled == true)
                net.SendToServer()
            end

            panel:Help("When disabled, newly spawned or saved map pianos remain idle until an administrator starts their playlist manually. The setting is stored by the server and survives restarts.")

            panel:Help("SERVER MIDI PLAYBACK")
            autoDisableDrumCheckbox = vgui.Create("DCheckBoxLabel", panel)
            autoDisableDrumCheckbox:SetText("Automatically disable MIDI channel 10 (drums) in server playlists")
            autoDisableDrumCheckbox:SetValue(SFZ.AutoDisableDrumChannel == false and 0 or 1)
            autoDisableDrumCheckbox:SizeToContents()
            panel:AddItem(autoDisableDrumCheckbox)
            autoDisableDrumCheckbox.OnChange = function(_, enabled)
                if updatingAutoDisableDrumCheckbox then return end
                net.Start(DRUM_CHANNEL_CONTROL_MESSAGE)
                net.WriteBool(true)
                net.WriteBool(enabled == true)
                net.SendToServer()
            end
            panel:Help("Enabled by default. This filters channel 10 from server-managed playlist arrangements. Changes apply to the next playlist track so a song already in progress is not cut off. Players can still choose whether to include channel 10 when they play a personal MIDI arrangement from their own MIDI library.")

            requestAutoStartState()
            requestDrumChannelState()
        end
    )
end)
