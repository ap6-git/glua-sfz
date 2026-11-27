if SERVER then
    local crashSound = "sound/glua_sfz/pianocrash.wav"
    if file.Exists(crashSound, "GAME") then
        resource.AddFile(crashSound)
        util.PrecacheSound("glua_sfz/pianocrash.wav")
    end

    AddCSLuaFile("autorun/client/glua_sfz.lua")
    AddCSLuaFile("glua_sfz/cl_parser.lua")
    AddCSLuaFile("glua_sfz/cl_instrument.lua")
    AddCSLuaFile("glua_sfz/cl_rtmidi.lua")
    AddCSLuaFile("glua_sfz/cl_network.lua")
    AddCSLuaFile("glua_sfz/cl_settings.lua")
    AddCSLuaFile("glua_sfz/cl_piano_menu.lua")
    AddCSLuaFile("glua_sfz/cl_bloom.lua")
    AddCSLuaFile("glua_sfz/instrument/spatial.lua")
    AddCSLuaFile("glua_sfz/instrument/voice_management.lua")
    AddCSLuaFile("glua_sfz/instrument/sample_pool.lua")
    AddCSLuaFile("glua_sfz/instrument/events.lua")
    AddCSLuaFile("glua_sfz/instrument/lifecycle.lua")

    include("glua_sfz/sv_midi_parser.lua")
    include("glua_sfz/sv_network.lua")
    include("glua_sfz/sv_autoplay.lua")
end
