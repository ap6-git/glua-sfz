SFZ = SFZ or {}
SFZ.Instrument = SFZ.Instrument or {}
SFZ._Instruments = SFZ._Instruments or setmetatable({}, {__mode = "k"})

local meta = SFZ.Instrument
meta.__index = meta

local function dbToGain(db)
    return 10 ^ ((tonumber(db) or 0) / 20)
end

local function copyTable(source)
    local result = {}
    for key, value in pairs(source or {}) do
        result[key] = value
    end
    return result
end

local function getCurveValue(curves, curveIndex, value)
    local normalized = math.Clamp((tonumber(value) or 0) / 127, 0, 1)
    curveIndex = tonumber(curveIndex) or 0

    -- Curves 1-4 are reserved for the built-in shapes.
    if curveIndex == 1 then return (normalized * 2) - 1 end
    if curveIndex == 2 then return 1 - normalized end
    if curveIndex == 3 then return 1 - (normalized * 2) end
    if curveIndex == 4 then return math.sqrt(normalized) end -- concave approximation

    local curve = curves[curveIndex]
    if curve and curve.points then
        local points = curve._orderedPoints
        if not points then
            points = {}
            for point, pointValue in pairs(curve.points) do
                points[#points + 1] = {x = tonumber(point), y = tonumber(pointValue)}
            end

            table.sort(points, function(a, b) return a.x < b.x end)
            curve._orderedPoints = points
        end

        if #points > 0 then
            local x = normalized * 127
            if x <= points[1].x then return points[1].y end
            if x >= points[#points].x then return points[#points].y end

            for index = 1, #points - 1 do
                local left = points[index]
                local right = points[index + 1]
                if x >= left.x and x <= right.x then
                    local span = right.x - left.x
                    if span <= 0 then return right.y end
                    local fraction = (x - left.x) / span
                    return left.y + (right.y - left.y) * fraction
                end
            end
        end
    end

    return normalized
end

local function regionNumber(region, key, default)
    local value = tonumber(region[key])
    if value == nil then return default end
    return value
end

local function readUInt16LE(data, index)
    local first, second = string.byte(data, index, index + 1)
    if not first or not second then return nil end
    return first + second * 256
end

local function readUInt32LE(data, index)
    local first, second, third, fourth = string.byte(data, index, index + 3)
    if not first or not second or not third or not fourth then return nil end
    return first + second * 256 + third * 65536 + fourth * 16777216
end

local function readWaveInfo(path)
    local handle = file.Open(path, "rb", "GAME")
    if not handle then return nil, "file could not be opened through GAME" end

    local fileSize = handle:Size()
    local header = handle:Read(12)
    if not header or #header ~= 12 or string.sub(header, 1, 4) ~= "RIFF" or string.sub(header, 9, 12) ~= "WAVE" then
        handle:Close()
        return nil, "not a RIFF/WAVE file"
    end

    local info = {}
    while handle:Tell() + 8 <= fileSize do
        local chunkHeader = handle:Read(8)
        if not chunkHeader or #chunkHeader ~= 8 then break end

        local chunkID = string.sub(chunkHeader, 1, 4)
        local chunkSize = readUInt32LE(chunkHeader, 5) or 0
        local chunkStart = handle:Tell()

        if chunkID == "fmt " then
            local format = handle:Read(math.min(chunkSize, 40)) or ""
            info.format = readUInt16LE(format, 1)
            info.channels = readUInt16LE(format, 3)
            info.sampleRate = readUInt32LE(format, 5)
            info.byteRate = readUInt32LE(format, 9)
            info.blockAlign = readUInt16LE(format, 13)
            info.bitsPerSample = readUInt16LE(format, 15)
        elseif chunkID == "data" then
            info.dataSize = chunkSize
        end

        handle:Seek(chunkStart + chunkSize + (chunkSize % 2))
        if info.format and info.dataSize then break end
    end

    handle:Close()

    if not info.format or not info.sampleRate or not info.byteRate or not info.dataSize then
        return nil, "WAV is missing required fmt/data metadata"
    end

    if info.byteRate <= 0 then return nil, "invalid WAV byte rate" end
    info.duration = info.dataSize / info.byteRate
    return info
end

local function getControllerIndex(key, prefix)
    local number = string.match(key, "^" .. prefix .. "(%d+)$")
    return number and tonumber(number) or nil
end

local function prepareRegionCaches(regions)
    for _, region in ipairs(regions) do
        local controllerRanges = {}
        local volumeMods = {}
        local amplitudeMods = {}
        local controllerSet = {}

        region._controllerTriggered = false

        for key, value in pairs(region) do
            if string.match(key, "^on_locc%d+$") or string.match(key, "^on_hicc%d+$") then
                region._controllerTriggered = true
            end

            local controller = getControllerIndex(key, "locc") or getControllerIndex(key, "hicc")
            if controller and not controllerSet[controller] then
                controllerSet[controller] = true
                controllerRanges[#controllerRanges + 1] = {
                    controller = controller,
                    low = tonumber(region["locc" .. controller]) or 0,
                    high = tonumber(region["hicc" .. controller]) or 127
                }
            end

            controller = getControllerIndex(key, "volume_oncc")
            if controller then
                volumeMods[#volumeMods + 1] = {
                    controller = controller,
                    amount = tonumber(value) or 0,
                    curve = tonumber(region["volume_curvecc" .. controller]) or 0
                }
            end

            controller = getControllerIndex(key, "amplitude_oncc")
            if controller then
                amplitudeMods[#amplitudeMods + 1] = {
                    controller = controller,
                    amount = tonumber(value) or 0,
                    curve = tonumber(region["amplitude_curvecc" .. controller]) or 0
                }
            end
        end

        region._controllerRanges = controllerRanges
        region._volumeMods = volumeMods
        region._amplitudeMods = amplitudeMods
        region._panModAmount = tonumber(region.pan_oncc10) or 0
        region._panModCurve = tonumber(region.pan_curvecc10) or 1
    end
end

function SFZ.Load(path, options)
    options = options or {}

    if not isstring(path) or path == "" then
        return nil, "SFZ.Load expects a non-empty SFZ path."
    end

    local pathID = options.pathID or "GAME"
    local contents = file.Read(path, pathID)
    if not contents then
        return nil, "Could not read SFZ file '" .. path .. "' using path ID '" .. pathID .. "'."
    end

    local parsed = SFZ.ParseText(contents, path, options)
    if not parsed or parsed.regionCount == 0 then
        return nil, "The SFZ file did not contain any playable sample regions."
    end

    local instrument = setmetatable({
        Name = options.name or string.StripExtension(string.GetFileFromFilename(path)),
        Path = path,
        Data = parsed,
        Options = options,
        Controllers = copyTable(parsed.controllers),
        InitialControllers = {},
        PitchBends = {},
        ActiveNotes = {},
        SustainedNotes = {},
        PedalChannels = {},
        PedalChannelLimit = 4,
        PedalNoiseVolume = math.Clamp(tonumber(options.pedalNoiseVolume) or 0.025, 0, 1),
        PedalNoiseEnabled = options.pedalNoise ~= false,
        Voices = {},
        SamplePools = {},
        CachedSampleChannelCount = 0,
        SampleChannelLimitPerSample = tonumber(options.sampleChannelLimitPerSample),
        SampleChannelLimitIsAutomatic = options.sampleChannelLimitPerSample == nil,
        SampleChannelCacheLimit = math.max(0, math.floor(tonumber(options.sampleChannelCacheLimit) or 48)),
        Volume = tonumber(options.volume) or 15,
        MasterGainDB = math.Clamp(tonumber(options.masterGainDB) or 0, -60, 36),
        ReleaseGain = math.Clamp(tonumber(options.releaseGain) or 0.20, 0, 1),
        ReleaseMinimumGain = math.Clamp(tonumber(options.releaseMinimumGain) or 0.0005, 0, 0.02),
        ReleaseCurve = math.Clamp(tonumber(options.releaseCurve) or 0.75, 0.25, 2),
        MaxReleaseTime = math.Clamp(tonumber(options.maxReleaseTime) or 0.5, 0.005, 8),
        Polyphony = math.max(1, math.floor(tonumber(options.polyphony) or 96)),
        SourceSampleRate = tonumber(options.sourceSampleRate) or 48000,
        SpatialMinDistance = math.max(0, tonumber(options.spatialMinDistance) or 64),
        SpatialMaxDistance = math.max(1, tonumber(options.spatialMaxDistance) or 800),
        SpatialRolloff = math.Clamp(tonumber(options.spatialRolloff) or 2.0, 0.1, 4),
        SpatialPanStrength = math.Clamp(tonumber(options.spatialPanStrength) or 0.9, 0, 1),
        SustainThreshold = tonumber(options.sustainThreshold) or tonumber(parsed.global.sustain_cc) or 64,
        NoteRetriggerFade = math.Clamp(tonumber(options.noteRetriggerFade) or 0.06, 0.01, 0.25),
        VoiceTimeCheckInterval = math.Clamp(tonumber(options.voiceTimeCheckInterval) or 0.05, 0.02, 0.25),
        Position = options.position,
        Loaded = true,
        _nextVoiceID = 0,
        _legatoCount = 0
    }, meta)

    if instrument.SampleChannelLimitIsAutomatic then
        instrument.SampleChannelLimitPerSample = instrument.Polyphony
    else
        instrument.SampleChannelLimitPerSample = math.Clamp(math.floor(instrument.SampleChannelLimitPerSample or instrument.Polyphony), 1, instrument.Polyphony)
    end

    for controller, value in pairs(options.controllers or {}) do
        instrument.Controllers[tonumber(controller) or controller] = math.Clamp(tonumber(value) or 0, 0, 127)
    end
    instrument.InitialControllers = copyTable(instrument.Controllers)
    prepareRegionCaches(parsed.regions)

    for _, region in ipairs(parsed.regions) do
        if string.match(string.lower(region.sample or ""), "%.flac$") and not options.sampleExtension then
            parsed.warnings[#parsed.warnings + 1] = "This instrument references FLAC samples. Convert them to 44.1 kHz MP3 and pass sampleExtension='.mp3' to SFZ.Load, SFZ.LoadSoundfont, or SFZ.LoadWorkshopSoundfont."
            break
        end
    end

    SFZ._Instruments[instrument] = true

    if #parsed.warnings > 0 and options.printWarnings ~= false then
        for _, warning in ipairs(parsed.warnings) do
            MsgC(Color(235, 185, 95), "[glua-sfz] ", color_white, warning, "\n")
        end
    end

    MsgC(Color(120, 210, 150), "[glua-sfz] ", color_white, "Loaded ", instrument.Name, " (", parsed.regionCount, " regions).\n")
    return instrument
end

local function validateRelativePath(path, label)
    if not isstring(path) or path == "" then
        return nil, label .. " must be a non-empty relative path."
    end

    path = string.gsub(path, "\\", "/")
    if string.sub(path, 1, 1) == "/" or string.find(path, ":", 1, true) then
        return nil, label .. " must not be absolute."
    end

    for segment in string.gmatch(path, "[^/]+") do
        if segment == "." or segment == ".." then
            return nil, label .. " must not contain '.' or '..' path segments."
        end
    end

    path = string.gsub(path, "/+", "/")
    path = string.gsub(path, "/+$", "")
    if path == "" then
        return nil, label .. " must not be empty."
    end

    return path
end

-- Loads a mounted soundfont folder. Sample paths default to that folder; leading ../ segments are normalized by the parser.
function SFZ.LoadSoundfont(folder, sfzFile, options)
    local safeFolder, folderError = validateRelativePath(folder, "Soundfont folder")
    if not safeFolder then return nil, folderError end

    sfzFile = sfzFile or "instrument.sfz"
    local safeSFZFile, sfzError = validateRelativePath(sfzFile, "SFZ filename")
    if not safeSFZFile then return nil, sfzError end

    local loadOptions = copyTable(options)

    local soundfontRoot = "sound/soundfonts/" .. safeFolder
    loadOptions.pathID = loadOptions.pathID or "GAME"
    loadOptions.sampleRoot = loadOptions.sampleRoot or soundfontRoot
    loadOptions.name = loadOptions.name or safeFolder

    return SFZ.Load(soundfontRoot .. "/" .. safeSFZFile, loadOptions)
end

-- Loads a Workshop definition from data_static/ and samples from sound/soundfonts/<folder>/.
function SFZ.LoadWorkshopSoundfont(definitionFile, folder, options)
    local safeDefinitionFile, definitionError = validateRelativePath(definitionFile, "Workshop SFZ filename")
    if not safeDefinitionFile then return nil, definitionError end
    if string.find(safeDefinitionFile, "/", 1, true) then
        return nil, "Workshop SFZ definitions must be placed directly inside data_static/."
    end
    if not string.match(string.lower(safeDefinitionFile), "%.txt$") then
        return nil, "Workshop SFZ definitions must use the .txt extension."
    end

    local safeFolder, folderError = validateRelativePath(folder, "Soundfont folder")
    if not safeFolder then return nil, folderError end

    local loadOptions = copyTable(options)

    loadOptions.pathID = loadOptions.pathID or "GAME"
    loadOptions.sampleRoot = loadOptions.sampleRoot or ("sound/soundfonts/" .. safeFolder)
    loadOptions.sampleExtension = loadOptions.sampleExtension or ".mp3"
    loadOptions.name = loadOptions.name or safeFolder

    return SFZ.Load("data_static/" .. safeDefinitionFile, loadOptions)
end

SFZ._InstrumentInternal = {
    dbToGain = dbToGain,
    copyTable = copyTable,
    getCurveValue = getCurveValue,
    regionNumber = regionNumber
}

include("glua_sfz/instrument/spatial.lua")
include("glua_sfz/instrument/voice_management.lua")
include("glua_sfz/instrument/sample_pool.lua")
include("glua_sfz/instrument/events.lua")
include("glua_sfz/instrument/lifecycle.lua")
