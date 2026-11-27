SFZ = SFZ or {}

local function trim(value)
    return string.match(value, "^%s*(.-)%s*$")
end

local function stripComment(line)
    local quoted = false
    local quoteChar
    local i = 1

    while i <= #line do
        local char = string.sub(line, i, i)

        if quoted then
            if char == quoteChar then
                quoted = false
            elseif char == "\\" then
                i = i + 1
            end
        elseif char == '"' or char == "'" then
            quoted = true
            quoteChar = char
        elseif char == "/" and string.sub(line, i + 1, i + 1) == "/" then
            return string.sub(line, 1, i - 1)
        end

        i = i + 1
    end

    return line
end

local function tokenize(line)
    local tokens = {}
    local buffer = ""
    local quoted = false
    local quoteChar
    local i = 1

    while i <= #line do
        local char = string.sub(line, i, i)

        if quoted then
            if char == quoteChar then
                quoted = false
            elseif char == "\\" and i < #line then
                local nextChar = string.sub(line, i + 1, i + 1)
                if nextChar == quoteChar or nextChar == "\\" then
                    buffer = buffer .. nextChar
                    i = i + 1
                else
                    buffer = buffer .. char
                end
            else
                buffer = buffer .. char
            end
        elseif char == '"' or char == "'" then
            quoted = true
            quoteChar = char
        elseif string.match(char, "%s") then
            if buffer ~= "" then
                tokens[#tokens + 1] = buffer
                buffer = ""
            end
        else
            buffer = buffer .. char
        end

        i = i + 1
    end

    if buffer ~= "" then
        tokens[#tokens + 1] = buffer
    end

    return tokens
end

local function parseValue(value)
    value = trim(value)
    local number = tonumber(value)

    if number ~= nil then
        return number
    end

    if value == "true" then return true end
    if value == "false" then return false end

    return value
end

local function copyInto(target, source)
    for key, value in pairs(source or {}) do
        target[key] = value
    end
end

local function mergedScopes(globalScope, masterScope, groupScope)
    local result = {}
    copyInto(result, globalScope)
    copyInto(result, masterScope)
    copyInto(result, groupScope)
    return result
end

local function normalizePath(path)
    path = string.gsub(path, "\\", "/")
    path = string.gsub(path, "/+", "/")

    local segments = {}
    for segment in string.gmatch(path, "[^/]+") do
        if segment == ".." then
            if #segments > 0 and segments[#segments] ~= ".." then
                table.remove(segments)
            else
                segments[#segments + 1] = segment
            end
        elseif segment ~= "." and segment ~= "" then
            segments[#segments + 1] = segment
        end
    end

    return table.concat(segments, "/")
end

local function getDirectory(path)
    path = string.gsub(path, "\\", "/")
    return string.match(path, "^(.*)/[^/]*$") or ""
end

local function resolveSample(sfzPath, sample, options)
    sample = string.gsub(sample, "\\", "/")

    if options.sampleExtension and options.sampleExtension ~= "" then
        local extension = string.match(sample, "(%.[^./]+)$")
        if extension then
            sample = string.sub(sample, 1, #sample - #extension) .. options.sampleExtension
        end
    end

    local resolved
    if options.sampleRoot then
        while string.sub(sample, 1, 3) == "../" do
            sample = string.sub(sample, 4)
        end
        sample = string.gsub(sample, "^/", "")
        resolved = normalizePath(options.sampleRoot .. "/" .. sample)
    else
        resolved = normalizePath(getDirectory(sfzPath) .. "/" .. sample)
    end

    local soundIndex = string.find(resolved, "sound/", 1, true)
    if soundIndex then
        resolved = string.sub(resolved, soundIndex)
    elseif string.sub(resolved, 1, 6) ~= "sound/" then
        resolved = "sound/" .. resolved
    end

    return resolved
end

function SFZ.ParseText(contents, sfzPath, options)
    options = options or {}
    sfzPath = sfzPath or "instrument.sfz"

    local parsed = {
        path = sfzPath,
        global = {},
        control = {},
        controllers = {},
        curves = {},
        regions = {},
        warnings = {},
        warningSet = {}
    }

    local scope
    local globalScope = {}
    local masterScope = {}
    local groupScope = {}
    local currentRegion
    local currentCurve

    local function warn(message)
        if not parsed.warningSet[message] then
            parsed.warningSet[message] = true
            parsed.warnings[#parsed.warnings + 1] = message
        end
    end

    local function processAssignments(text)
        if not scope or text == "" then return end

        local target
        if scope == "control" then
            target = parsed.control
        elseif scope == "global" then
            target = globalScope
        elseif scope == "master" then
            target = masterScope
        elseif scope == "group" then
            target = groupScope
        elseif scope == "region" then
            target = currentRegion
        elseif scope == "curve" then
            target = currentCurve
        end

        if not target then return end

        local tokens = tokenize(text)
        for _, token in ipairs(tokens) do
            local equals = string.find(token, "=", 1, true)
            if equals and equals > 1 then
                local key = string.lower(string.sub(token, 1, equals - 1))
                local value = parseValue(string.sub(token, equals + 1))

                if scope == "curve" then
                    if key == "curve_index" then
                        currentCurve.index = tonumber(value) or 0
                        parsed.curves[currentCurve.index] = currentCurve
                    else
                        local point = string.match(key, "^v(%d+)$")
                        if point then
                            currentCurve.points[tonumber(point)] = tonumber(value) or 0
                        else
                            target[key] = value
                        end
                    end
                else
                    target[key] = value

                    local cc = string.match(key, "^set_cc(%d+)$")
                    if cc then
                        parsed.controllers[tonumber(cc)] = tonumber(value) or 0
                    end
                end
            end
        end
    end

    local function beginHeader(header)
        header = string.lower(trim(header))
        scope = header

        if header == "control" then
            return
        elseif header == "global" then
            globalScope = {}
            masterScope = {}
            groupScope = {}
            parsed.global = globalScope
        elseif header == "master" then
            masterScope = {}
            groupScope = {}
        elseif header == "group" then
            groupScope = {}
        elseif header == "region" then
            currentRegion = mergedScopes(globalScope, masterScope, groupScope)
            parsed.regions[#parsed.regions + 1] = currentRegion
        elseif header == "curve" then
            currentCurve = {index = 0, points = {}}
        else
            scope = nil
        end
    end

    local lineNumber = 0
    for line in string.gmatch(contents .. "\n", "(.-)\n") do
        lineNumber = lineNumber + 1
        line = trim(stripComment(line))

        if line ~= "" then
            local position = 1
            while position <= #line do
                local startIndex, endIndex, header = string.find(line, "<([^>]+)>", position)

                if not startIndex then
                    processAssignments(string.sub(line, position))
                    break
                end

                if startIndex > position then
                    processAssignments(string.sub(line, position, startIndex - 1))
                end

                beginHeader(header)
                position = endIndex + 1
            end
        end
    end

    local validRegions = {}
    for _, region in ipairs(parsed.regions) do
        if type(region.sample) == "string" and region.sample ~= "" then
            region._samplePath = resolveSample(sfzPath, region.sample, options)
            validRegions[#validRegions + 1] = region
        else
            warn("Ignored a region without a sample opcode.")
        end
    end

    parsed.regions = validRegions
    parsed.global = globalScope
    parsed.regionCount = #validRegions
    parsed.options = options

    local unsupported = {
        rt_decay = "rt_decay is not implemented; release-trigger sample decay is not modeled.",
        loop_start = "loop_start is not implemented; arbitrary sample loop points are unavailable.",
        loop_end = "loop_end is not implemented; arbitrary sample loop points are unavailable.",
        loop_mode = "SFZ loop modes are not implemented by this audio backend.",
        ampeg_dynamic = "ampeg_dynamic is approximated, not sample-accurate.",
        fil_type = "SFZ filters are not implemented by this audio backend.",
        cutoff = "SFZ filter cutoff is not implemented by this audio backend.",
        eq1_freq = "SFZ EQ opcodes are not implemented by this audio backend.",
        width = "Stereo width processing is not implemented by this audio backend."
    }

    for _, region in ipairs(parsed.regions) do
        for opcode, warning in pairs(unsupported) do
            if region[opcode] ~= nil then warn(warning) end
        end
    end

    return parsed
end

function SFZ.Parse(contents, sfzPath, options)
    if type(contents) ~= "string" then
        return nil, "SFZ.Parse expects SFZ source text."
    end

    return SFZ.ParseText(contents, sfzPath, options)
end

SFZ._NormalizePath = normalizePath
