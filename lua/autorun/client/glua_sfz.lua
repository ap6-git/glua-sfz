SFZ = SFZ or {}
SFZ.Version = "0.8.5"

include("glua_sfz/cl_parser.lua")
include("glua_sfz/cl_instrument.lua")
include("glua_sfz/cl_rtmidi.lua")
include("glua_sfz/cl_network.lua")
include("glua_sfz/cl_bloom.lua")
include("glua_sfz/cl_settings.lua")
include("glua_sfz/cl_piano_menu.lua")

MsgC(Color(120, 210, 150), "[glua-sfz] ", color_white, "Loaded v", SFZ.Version, " (clientside networking enabled)\n")
