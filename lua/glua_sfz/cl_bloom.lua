if not CLIENT then return end

SFZ = SFZ or {}
SFZ.Bloom = SFZ.Bloom or {}

local bloom = SFZ.Bloom
local MASK_NAME = "glua_sfz/selective_bloom_mask"
local SCENE_NAME = "glua_sfz/selective_bloom_scene"
local maskTexture, sceneTexture
local frameReady, maskReady = false, false
local capturedEntities = setmetatable({}, {__mode = "k"})
local copyMaterial = Material("pp/copy")
local downsampleMaterial = Material("pp/downsample")
local compositeMaterial = Material("pp/bloom")
local lastWidth, lastHeight = 0, 0

local enabledConVar = CreateClientConVar("glua_sfz_bloom_enabled", "1", true, false, "Enable selective glow on piano waterfalls and illuminated keys.")

local function isEnabled()
    return enabledConVar:GetBool() and render.SupportsPixelShaders_2_0()
end

local function getRenderTextures()
    local width = ScrW()
    local height = ScrH()

    if maskTexture and sceneTexture and width == lastWidth and height == lastHeight then
        return maskTexture, sceneTexture
    end

    lastWidth, lastHeight = width, height

    maskTexture = GetRenderTargetEx(
        MASK_NAME .. "_" .. width .. "x" .. height,
        1024,
        1024,
        RT_SIZE_FULL_FRAME_BUFFER,
        MATERIAL_RT_DEPTH_NONE,
        0,
        0,
        IMAGE_FORMAT_RGBA8888
    )

    sceneTexture = GetRenderTargetEx(
        SCENE_NAME .. "_" .. width .. "x" .. height,
        1024,
        1024,
        RT_SIZE_FULL_FRAME_BUFFER,
        MATERIAL_RT_DEPTH_NONE,
        0,
        0,
        IMAGE_FORMAT_RGBA8888
    )

    return maskTexture, sceneTexture
end

local function hasVisuals(entity)
    if entity.SFZWaterfallNotes and #entity.SFZWaterfallNotes > 0 then
        return true
    end

    for _, key in pairs(entity.KeyBones or {}) do
        if (key.overlayAlpha or 0) > 0.001 then
            return true
        end
    end

    return false
end

hook.Add("PreDrawTranslucentRenderables", "glua_sfz.selective_bloom_begin", function(isDrawingDepth, isDrawingSkybox, isDrawing3DSkybox)
    if isDrawingDepth or isDrawingSkybox or isDrawing3DSkybox then return end

    frameReady = isEnabled()
    maskReady = false
    capturedEntities = setmetatable({}, {__mode = "k"})
end)

function bloom.CapturePiano(entity)
    if not frameReady or not isEnabled() or not IsValid(entity) then return end
    if not hasVisuals(entity) then return end

    capturedEntities[entity] = true
end

hook.Add("PostDrawTranslucentRenderables", "glua_sfz.selective_bloom_capture", function(isDrawingDepth, isDrawingSkybox, isDrawing3DSkybox)
    if isDrawingDepth or isDrawingSkybox or isDrawing3DSkybox then return end
    if not frameReady or not isEnabled() then return end

    local anyCaptured = false
    for entity in pairs(capturedEntities) do
        if IsValid(entity) and hasVisuals(entity) then
            anyCaptured = true
            break
        end
    end

    frameReady = false
    if not anyCaptured then return end

    local target, scene = getRenderTextures()
    if not target or not scene then return end

    -- Clear color only; the depth buffer is still needed for the overlay test.
    render.CopyRenderTargetToTexture(scene)
    render.Clear(0, 0, 0, 0, false, false)

    local ok, err = pcall(function()
        for entity in pairs(capturedEntities) do
            if IsValid(entity) and hasVisuals(entity) then
                entity:DrawWaterfall(true)

                render.OverrideDepthEnable(true, false)
                entity:DrawKeyOverlays(true)
                render.OverrideDepthEnable(false)
            end
        end
    end)

    cam.IgnoreZ(false)
    render.OverrideDepthEnable(false)
    render.OverrideColorWriteEnable(false)
    render.SetStencilEnable(false)

    if ok then
        render.CopyRenderTargetToTexture(target)
    end

    copyMaterial:SetTexture("$basetexture", scene)
    copyMaterial:SetString("$color", "1 1 1")
    copyMaterial:SetString("$alpha", "1")
    cam.Start2D()
    render.SetMaterial(copyMaterial)
    render.DrawScreenQuad()
    cam.End2D()

    if not ok then
        ErrorNoHalt("[glua-sfz bloom] Mask capture failed: " .. tostring(err) .. "\n")
    end

    maskReady = ok
    capturedEntities = setmetatable({}, {__mode = "k"})
end)

hook.Add("RenderScreenspaceEffects", "glua_sfz.selective_bloom_composite", function()
    if not maskReady or not isEnabled() then return end

    local target = maskTexture
    local bloomTexture = render.GetBloomTex0()
    if not target or not bloomTexture then return end

    -- Restore the shared materials after drawing; the stock bloom uses them too.
    local oldFBTexture = downsampleMaterial:GetTexture("$fbtexture")
    local oldDarken = downsampleMaterial:GetFloat("$darken")
    local oldMultiply = downsampleMaterial:GetFloat("$multiply")

    local oldBaseTexture = compositeMaterial:GetTexture("$basetexture")
    local oldLevelR = compositeMaterial:GetFloat("$levelr")
    local oldLevelG = compositeMaterial:GetFloat("$levelg")
    local oldLevelB = compositeMaterial:GetFloat("$levelb")
    local oldColorMul = compositeMaterial:GetFloat("$colormul")

    downsampleMaterial:SetTexture("$fbtexture", target)
    downsampleMaterial:SetFloat("$darken", 0)
    downsampleMaterial:SetFloat("$multiply", 1)

    render.PushRenderTarget(bloomTexture)
    render.SetMaterial(downsampleMaterial)
    render.DrawScreenQuad()
    render.BlurRenderTarget(bloomTexture, 5, 5, 3)
    render.PopRenderTarget()

    compositeMaterial:SetTexture("$basetexture", bloomTexture)
    compositeMaterial:SetFloat("$levelr", 1)
    compositeMaterial:SetFloat("$levelg", 1)
    compositeMaterial:SetFloat("$levelb", 1)
    compositeMaterial:SetFloat("$colormul", 1.35)

    render.SetMaterial(compositeMaterial)
    render.DrawScreenQuad()

    if oldFBTexture then downsampleMaterial:SetTexture("$fbtexture", oldFBTexture) end
    if oldDarken then downsampleMaterial:SetFloat("$darken", oldDarken) end
    if oldMultiply then downsampleMaterial:SetFloat("$multiply", oldMultiply) end

    if oldBaseTexture then compositeMaterial:SetTexture("$basetexture", oldBaseTexture) end
    if oldLevelR then compositeMaterial:SetFloat("$levelr", oldLevelR) end
    if oldLevelG then compositeMaterial:SetFloat("$levelg", oldLevelG) end
    if oldLevelB then compositeMaterial:SetFloat("$levelb", oldLevelB) end
    if oldColorMul then compositeMaterial:SetFloat("$colormul", oldColorMul) end

    maskReady = false
end)
