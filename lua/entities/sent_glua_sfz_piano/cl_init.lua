
include("shared.lua")

ENT.WantsTranslucency = true

local SOUNDFONT_FOLDER = "moonlight"
local SOUNDFONT_FILE = "Moonlight-SalamanderGrandPiano.txt"

local KEY_PRESSED_ANGLE = 10
local KEY_PRESS_SPEED = 120
local KEY_RELEASE_SPEED = 65

local DEFAULT_GRADIENT_COLOR1 = 80 * 65536 + 190 * 256 + 255
local DEFAULT_GRADIENT_COLOR2 = 255 * 65536 + 110 * 256 + 190

local DYNAMIC_LIGHT_CONVAR = "glua_sfz_dynamic_lighting"
local CONTACT_EFFECT_CONVAR = "glua_sfz_contact_effects"
local WATERFALL_PARTICLE_CONVAR = "glua_sfz_waterfall_particles"
local PERFORMANCE_VISUALS_CONVAR = "glua_sfz_performance_visuals"
local DYNAMIC_LIGHT_SIZE = 128
local DYNAMIC_LIGHT_BRIGHTNESS = 1.15
local CONTACT_EFFECT_LIFETIME = 0.42
local CONTACT_EFFECT_MAX_BURSTS = 16
local CONTACT_EFFECT_SPARK_COUNT = 5
local CONTACT_RING_SEGMENTS = 16
local WATERFALL_PARTICLE_MAX_COUNT = 40
local WATERFALL_PARTICLE_EMIT_MIN_INTERVAL = 0.07
local WATERFALL_PARTICLE_EMIT_MAX_INTERVAL = 0.12
local WATERFALL_PARTICLE_LIFETIME_MIN = 0.32
local WATERFALL_PARTICLE_LIFETIME_MAX = 0.62

surface.CreateFont("SFZ.Piano.KeyLegend", {font = "Roboto", size = 64, weight = 900, extended = true})

local contactRingMaterial = Material("sprites/physbeam")
local contactSparkMaterial = Material("sprites/light_glow02_add")
local waterfallParticleMaterial = Material("sprites/light_glow02_add")

local function clientToggleEnabled(convarName, defaultValue)
    local convar = GetConVar(convarName)
    if not convar then return defaultValue end

    return convar:GetBool()
end

local function unpackGradientColor(packedColor, alpha)
    return Color(
        math.floor(packedColor / 65536) % 256,
        math.floor(packedColor / 256) % 256,
        packedColor % 256,
        math.Clamp(tonumber(alpha) or 255, 0, 255)
    )
end

local function makeGradientVertexColor(color, alpha)
    local colorAlpha = color.a or 255
    local vertexAlpha = math.Clamp(tonumber(alpha) or 255, 0, 255)

    return Color(
        color.r,
        color.g,
        color.b,
        math.floor(vertexAlpha * colorAlpha / 255 + 0.5)
    )
end

local function blendGradientColors(color1, color2, fraction)
    fraction = math.Clamp(fraction, 0, 1)

    return Color(
        math.floor(Lerp(fraction, color1.r, color2.r) + 0.5),
        math.floor(Lerp(fraction, color1.g, color2.g) + 0.5),
        math.floor(Lerp(fraction, color1.b, color2.b) + 0.5),
        math.floor(Lerp(fraction, color1.a or 255, color2.a or 255) + 0.5)
    )
end

local function getGradientColors(entity)
    local isServerPlayback = entity.SFZServerPlayback or entity:GetNWBool("glua_sfz_server_playback", false)
    local performer = entity.GetNW2Entity and entity:GetNW2Entity("glua_sfz_performer") or NULL

    -- Server playlists stay white; personal arrangements use the performer's colors.
    if isServerPlayback and not IsValid(performer) then
        local white = Color(255, 255, 255, 255)
        return white, white
    end

    return
        unpackGradientColor(
            entity:GetNWInt("glua_sfz_gradient_color1", DEFAULT_GRADIENT_COLOR1),
            entity:GetNWInt("glua_sfz_gradient_color1_alpha", 255)
        ),
        unpackGradientColor(
            entity:GetNWInt("glua_sfz_gradient_color2", DEFAULT_GRADIENT_COLOR2),
            entity:GetNWInt("glua_sfz_gradient_color2_alpha", 255)
        )
end

local function loadOptions()
    return {
        sampleExtension = ".mp3",
        spatialMinDistance = 64,
        spatialMaxDistance = 800,
        spatialRolloff = 2.0,
        spatialPanStrength = 0.9,
        sourceSampleRate = 48000,
        volume = 20,
        polyphony = 96,
        noteRetriggerFade = 0.06,
        voiceTimeCheckInterval = 0.05,
        sampleChannelCacheLimit = 48,
        -- High undamped Salamander notes can ring for several seconds after key-off.
        releaseGain = 1.0,
        releaseMinimumGain = 0.0,
        releaseCurve = 1.0,
        maxReleaseTime = 8.0,
        masterGainDB = 0,
        controllers = {
            [20] = 0,
            [21] = 0,
            [22] = 84,
            [23] = 0,
            [24] = 10,
            [64] = 0,
            [72] = 100,
            [99] = 0
        }
    }
end

function ENT:Initialize()
    self.SFZRetryAt = 0
    self.SFZNextMIDIAttempt = 0
    self.SFZNextThink = 0
    self.SFZInstrument = nil
    self.SFZLastMIDIError = nil
    self.SFZNextMIDIWarning = 0

    self.SFZNoteHistory = {}
    self.SFZActiveNotes = {}
    self.SFZNoteHistoryLimit = 1000

    self.KeyBones = {}

    for note = 21, 108 do
        local boneName = "Key_" .. string.format("%03d", note)

        self.KeyBones[note] = {
            name = boneName,
            bone = self:LookupBone(boneName),
            currentAngle = 0,
            targetAngle = 0,
            overlayAlpha = 0,
            overlayTarget = 0,
            overlayVelocity = 0
        }
    end

    self.Waterfall = {
        TraceDistance = 2048,
        TraceClearance = 3,
        MaxHeight = 512,
        TraceMask = MASK_NPCWORLDSTATIC,

        Speed = 80,
        MinHeight = 3,

        Width = 1,
        BlackWidthScale = 0.25,

        MaxNotes = 256,

        Color = Color(255, 255, 255, 255),

        BoneOffset = Vector(-3, 0, 0),
        StartOffset = Vector(0, 0, 3),

        Up = self:GetUp(),
        ZeroAngle = Angle(0, 0, 0),

        WidthAxis = "forward",

        FadeInDuration = 0.06,

        BlackKeyPitchClasses = {
            [1] = true,
            [3] = true,
            [6] = true,
            [8] = true,
            [10] = true
        }
    }

    -- Place each overlay on its key bone, starting at the back-center of the keytop and facing the player.
    self.KeyOverlay = {
        WhiteLength = 7.6,
        BlackLength = 4.5,
        ForwardOffset = 0,
        SurfaceOffset = 0.2,
        BlackSurfaceOffset = 0.65,
        -- Rotation is relative to the key bone.
        RelativeAngle = Angle(0, 90, 90),
        -- Zero keeps the overlay level; one follows the key tilt.
        PressAngleScale = 0.5,
        WidthScale = 0.5,
        BlackWidthScale = 0.1,
        FallbackWhiteWidth = 2,
        FadeInSpeed = 18,
        FadeOutSpeed = 8
    }

    self.SFZWaterfallNotes = {}
    self.SFZWaterfallParticles = {}
    self.SFZContactEffects = {}
    self.SFZDynamicLightStates = {nil, nil}
    self.SFZDynamicLightActive = {false, false}

    local mins, maxs = self:GetRenderBounds()

    self.SFZBaseRenderMins = Vector(mins.x, mins.y, mins.z)
    self.SFZBaseRenderMaxs = Vector(maxs.x, maxs.y, maxs.z)
end

function ENT:CreateSFZInstrument()
    if not SFZ or not isfunction(SFZ.LoadWorkshopSoundfont) then return end
    if CurTime() < (self.SFZRetryAt or 0) then return end

    local instrument, loadError = SFZ.LoadWorkshopSoundfont(SOUNDFONT_FILE, SOUNDFONT_FOLDER, loadOptions())

    if not instrument then
        self.SFZRetryAt = CurTime() + 5
        ErrorNoHalt("[glua-sfz piano] Could not load Moonlight: " .. tostring(loadError) .. "\n")
        return
    end

    local bound, bindError = instrument:BindEntity(self, {pitchBendRange = 2})

    if not bound then
        instrument:Unload()
        self.SFZRetryAt = CurTime() + 5
        ErrorNoHalt("[glua-sfz piano] Could not bind instrument: " .. tostring(bindError) .. "\n")
        return
    end

    local originalNoteOn = instrument.NoteOn
    local originalNoteOff = instrument.NoteOff
    local originalAllNotesOff = instrument.AllNotesOff
    local originalStopAll = instrument.StopAll

    instrument.NoteOn = function(inst, note, velocity, channel)
        local success = originalNoteOn(inst, note, velocity, channel)

        if success and IsValid(self) then
            self:OnSFZNoteOn(note, velocity, channel)
        end

        return success
    end

    instrument.NoteOff = function(inst, note, velocity, channel)
        local success = originalNoteOff(inst, note, velocity, channel)

        if success and IsValid(self) then
            self:OnSFZNoteOff(note, velocity, channel)
        end

        return success
    end

    instrument.AllNotesOff = function(inst, ...)
        local success = originalAllNotesOff(inst, ...)

        if IsValid(self) then
            self:OnSFZAllNotesOff()
        end

        return success
    end

    instrument.StopAll = function(inst, ...)
        local success = originalStopAll(inst, ...)

        if IsValid(self) then
            self:OnSFZAllNotesOff()
        end

        return success
    end

    self.SFZInstrument = instrument

    print("[glua-sfz piano] Loaded Moonlight for entity " .. self:EntIndex() .. ".")
end

function ENT:UpdateMIDIConnection()
    local instrument = self.SFZInstrument
    if not instrument or not instrument:IsValid() then return end

    local isPerformer = SFZ.Network
        and SFZ.Network.IsPerformer
        and SFZ.Network.IsPerformer(self, LocalPlayer())

    if not isPerformer then
        if instrument.MIDIConnection then
            instrument:DisconnectMIDI()
            print("[glua-sfz piano] MIDI disconnected; this client is no longer the performer.")
        end

        self.SFZLastMIDIError = nil
        return
    end

    if self.SFZLocalInputMode ~= "midi" or not isnumber(self.SFZSelectedMIDIPort) then
        if instrument.MIDIConnection then
            instrument:DisconnectMIDI()
        end
        return
    end

    if IsValid(instrument.MIDIConnection) then return end
    if CurTime() < self.SFZNextMIDIAttempt then return end

    self.SFZNextMIDIAttempt = CurTime() + 3

    local newConnection, midiError = instrument:ConnectMIDI(self.SFZSelectedMIDIPort, {
        pitchBendRange = 2,
        queueSize = 1024,
        maxMessagesPerTick = 128
    })

    if not newConnection then
        local errorText = tostring(midiError)

        if errorText ~= self.SFZLastMIDIError or CurTime() >= self.SFZNextMIDIWarning then
            ErrorNoHalt("[glua-sfz piano] MIDI connection failed: " .. errorText .. "\n")
            self.SFZLastMIDIError = errorText
            self.SFZNextMIDIWarning = CurTime() + 15
        end

        return
    end

    self.SFZLastMIDIError = nil
    print("[glua-sfz piano] MIDI connected: " .. tostring(newConnection.portName))
end

function ENT:UpdateKeyAnimations()
    local frameTime = FrameTime()

    for _, key in pairs(self.KeyBones) do
        if key.bone == nil then
            key.bone = self:LookupBone(key.name)
        end

        if key.bone ~= nil and key.currentAngle ~= key.targetAngle then
            local speed = key.targetAngle == 0 and KEY_RELEASE_SPEED or KEY_PRESS_SPEED
            local previousAngle = key.currentAngle

            key.currentAngle = math.Approach(key.currentAngle, key.targetAngle, speed * frameTime)

            if key.currentAngle ~= previousAngle then
                self:ManipulateBoneAngles(key.bone, Angle(0, key.currentAngle, 0))
            end
        end

        if key.overlayAlpha ~= key.overlayTarget then
            local overlaySpeed = key.overlayTarget > key.overlayAlpha
                and self.KeyOverlay.FadeInSpeed
                or self.KeyOverlay.FadeOutSpeed

            key.overlayAlpha = math.Approach(
                key.overlayAlpha,
                key.overlayTarget,
                overlaySpeed * frameTime
            )
        end
    end
end

function ENT:GetWaterfallWidthAxis()
    local waterfall = self.Waterfall
    local widthAxis

    if waterfall.WidthAxis == "forward" then
        widthAxis = self:GetForward()
    else
        widthAxis = self:GetRight()
    end

    if widthAxis:LengthSqr() < 0.0001 then
        widthAxis = self:GetForward()
    end

    widthAxis:Normalize()

    return widthAxis
end

function ENT:GetWaterfallDepthAxis()
    local depthAxis = self.Waterfall.WidthAxis == "forward" and self:GetRight() or self:GetForward()
    if depthAxis:LengthSqr() < 0.0001 then
        depthAxis = self:GetRight()
    end

    depthAxis:Normalize()

    return depthAxis
end

function ENT:GetKeyMatrix(note)
    local key = self.KeyBones[note]
    if not key then return nil end

    if key.bone == nil then
        key.bone = self:LookupBone(key.name)
    end

    if key.bone == nil then return nil end

    self:SetupBones()

    return self:GetBoneMatrix(key.bone)
end

function ENT:GetWaterfallBoneOrigin(note)
    local matrix = self:GetKeyMatrix(note)
    if not matrix then return nil end

    local waterfall = self.Waterfall

    local position = LocalToWorld(
        waterfall.BoneOffset,
        waterfall.ZeroAngle,
        matrix:GetTranslation(),
        matrix:GetAngles()
    )

    local startOffset = self:LocalToWorld(waterfall.StartOffset) - self:GetPos()
    return position + startOffset
end

function ENT:GetKeyContactPosition(note)
    local matrix = self:GetKeyMatrix(note)
    if not matrix then return nil end

    local overlay = self.KeyOverlay
    local isBlackKey = self.Waterfall.BlackKeyPitchClasses[note % 12] == true
    local keyLength = isBlackKey and overlay.BlackLength or overlay.WhiteLength
    local surfaceOffset = isBlackKey and overlay.BlackSurfaceOffset or overlay.SurfaceOffset
    local contactLocal = Vector(
        (overlay.ForwardOffset or 0) + keyLength * 0.5,
        0,
        surfaceOffset
    )

    contactLocal:Rotate(overlay.RelativeAngle)

    return LocalToWorld(
        contactLocal,
        self.Waterfall.ZeroAngle,
        matrix:GetTranslation(),
        matrix:GetAngles()
    )
end

function ENT:GetWaterfallKeyboardGradientFraction(noteData)
    if not self.SFZKeyboardGradientStart or not self.SFZKeyboardGradientAxis then
        local lowestKey = self:GetWaterfallBoneOrigin(21)
        local highestKey = self:GetWaterfallBoneOrigin(108)

        if lowestKey and highestKey then
            local startPosition = self:WorldToLocal(lowestKey)
            local endPosition = self:WorldToLocal(highestKey)
            local axis = endPosition - startPosition

            if axis:LengthSqr() > 0.0001 then
                self.SFZKeyboardGradientStart = startPosition
                self.SFZKeyboardGradientAxis = axis
            end
        end
    end

    local axis = self.SFZKeyboardGradientAxis
    local startPosition = self.SFZKeyboardGradientStart

    if axis and startPosition then
        local axisLengthSqr = axis:LengthSqr()
        if axisLengthSqr > 0.0001 then
            return math.Clamp((noteData.localOrigin - startPosition):Dot(axis) / axisLengthSqr, 0, 1)
        end
    end

    -- The model doesn't have bones for the end keys.
    return math.Clamp((noteData.note - 21) / (108 - 21), 0, 1)
end

function ENT:GetNoteVisualColor(note, velocity, localOrigin)
    local color1, color2 = getGradientColors(self)
    local mode = math.Clamp(self:GetNWInt("glua_sfz_gradient_mode", 0), 0, 2)
    local fraction = 0

    if mode == 0 then
        fraction = self:GetWaterfallKeyboardGradientFraction({
            note = note,
            localOrigin = localOrigin or self:WorldToLocal(self:GetKeyContactPosition(note) or self:GetPos())
        })
    elseif mode == 2 then
        fraction = math.Clamp((tonumber(velocity) or 0) / 127, 0, 1)
    end

    return blendGradientColors(color1, color2, fraction)
end

function ENT:UpdateWaterfallRenderBounds()
    local waterfall = self.Waterfall

    local mins = Vector(
        self.SFZBaseRenderMins.x,
        self.SFZBaseRenderMins.y,
        self.SFZBaseRenderMins.z
    )

    local maxs = Vector(
        self.SFZBaseRenderMaxs.x,
        self.SFZBaseRenderMaxs.y,
        self.SFZBaseRenderMaxs.z
    )

    if #self.SFZWaterfallNotes == 0 then
        self:SetRenderBounds(mins, maxs)
        return
    end

    local widthAxis = self:GetWaterfallWidthAxis()

    local function includePosition(position)
        local localPosition = self:WorldToLocal(position)

        mins.x = math.min(mins.x, localPosition.x)
        mins.y = math.min(mins.y, localPosition.y)
        mins.z = math.min(mins.z, localPosition.z)

        maxs.x = math.max(maxs.x, localPosition.x)
        maxs.y = math.max(maxs.y, localPosition.y)
        maxs.z = math.max(maxs.z, localPosition.z)
    end

    for _, note in ipairs(self.SFZWaterfallNotes) do
        local origin = self:LocalToWorld(note.localOrigin)
        local endpoint = origin + waterfall.Up * note.maxHeight
        local halfWidth = note.width * 0.5

        includePosition(origin - widthAxis * halfWidth)
        includePosition(origin + widthAxis * halfWidth)
        includePosition(endpoint - widthAxis * halfWidth)
        includePosition(endpoint + widthAxis * halfWidth)
    end

    if self.SFZWaterfallParticles and #self.SFZWaterfallParticles > 0 then
        -- Leave space for the sprite halos and their movement.
        local particleMargin = Vector(5, 5, 5)
        mins = mins - particleMargin
        maxs = maxs + particleMargin
    end

    self:SetRenderBounds(mins, maxs)
end

function ENT:CreateWaterfallNote(note, velocity)
    local waterfall = self.Waterfall
    local origin = self:GetWaterfallBoneOrigin(note)

    if not origin then return nil end

    -- Read the entity basis here so traces stay aligned if the piano rotates between Think updates.
    local up = self:GetUp()
    waterfall.Up = up

    local trace = util.TraceLine({
        start = origin,
        endpos = origin + up * waterfall.TraceDistance,
        mask = waterfall.TraceMask,
        filter = function(entity)
            return entity:IsWorld()
        end
    })

    local availableHeight = waterfall.TraceDistance

    if trace.Hit and not trace.HitSky then
        availableHeight = origin:Distance(trace.HitPos)
    end

    availableHeight = math.max(0, availableHeight - waterfall.TraceClearance)
    availableHeight = math.min(availableHeight, waterfall.MaxHeight or availableHeight)

    if availableHeight <= 0 then return nil end

    local isBlackKey = waterfall.BlackKeyPitchClasses[note % 12] == true
    local width = waterfall.Width
    local startHeightOffset = 0

    if isBlackKey then
        width = width * waterfall.BlackWidthScale
        -- This only affects visibility; note timing is unchanged.
        startHeightOffset = math.max(
            0,
            (self.KeyOverlay.BlackSurfaceOffset or 0) - (self.KeyOverlay.SurfaceOffset or 0)
        )
    end

    local noteData = {
        note = note,
        velocity = math.Clamp(tonumber(velocity) or 0, 0, 127),
        startTime = CurTime(),
        endTime = nil,
        localOrigin = self:WorldToLocal(origin),
        maxHeight = availableHeight,
        startHeightOffset = startHeightOffset,
        width = width
    }

    if #self.SFZWaterfallNotes >= waterfall.MaxNotes then
        table.remove(self.SFZWaterfallNotes, 1)
    end

    table.insert(self.SFZWaterfallNotes, noteData)

    self:UpdateWaterfallRenderBounds()

    return noteData
end

function ENT:UpdateWaterfallNotes()
    local waterfall = self.Waterfall
    local now = CurTime()
    local notes = self.SFZWaterfallNotes
    local removedNote = false

    for i = #notes, 1, -1 do
        local note = notes[i]

        if note.endTime then
            local travel = (now - note.endTime) * waterfall.Speed

            -- Remove the ribbon after its lower edge passes the top of the effect area.
            if travel >= note.maxHeight then
                table.remove(notes, i)
                removedNote = true
            end
        end
    end

    if removedNote and #notes == 0 then
        self:UpdateWaterfallRenderBounds()
    end
end


function ENT:GetWaterfallParticleColor(noteData, heightFraction)
    local color1, color2 = getGradientColors(self)
    local mode = math.Clamp(self:GetNWInt("glua_sfz_gradient_mode", 0), 0, 2)
    local fraction = 0

    if mode == 0 then
        fraction = self:GetWaterfallKeyboardGradientFraction(noteData)
    elseif mode == 1 then
        fraction = math.Clamp(heightFraction or 0, 0, 1)
    else
        fraction = math.Clamp((noteData.velocity or 0) / 127, 0, 1)
    end

    return blendGradientColors(color1, color2, fraction)
end

function ENT:UpdateWaterfallParticles()
    local particles = self.SFZWaterfallParticles
    if not particles then return end

    if not clientToggleEnabled(WATERFALL_PARTICLE_CONVAR, false) then
        self.SFZWaterfallParticles = {}

        for _, noteData in ipairs(self.SFZWaterfallNotes) do
            noteData.nextParticleAt = nil
        end

        return
    end

    local now = CurTime()
    local waterfall = self.Waterfall
    local hadParticles = #particles > 0

    -- Remove expired particles before enforcing the cap.
    for i = #particles, 1, -1 do
        local particle = particles[i]
        local noteData = particle.noteData
        local travel = noteData.endTime and (now - noteData.endTime) * waterfall.Speed or 0

        if now - particle.startTime >= particle.lifetime or travel >= noteData.maxHeight then
            table.remove(particles, i)
        end
    end

    if hadParticles and #particles == 0 then
        self:UpdateWaterfallRenderBounds()
    end

    if #particles >= WATERFALL_PARTICLE_MAX_COUNT then return end

    local wasEmpty = #particles == 0
    local widthAxis = self:GetWaterfallWidthAxis()
    local depthAxis = self:GetWaterfallDepthAxis()

    for _, noteData in ipairs(self.SFZWaterfallNotes) do
        if #particles >= WATERFALL_PARTICLE_MAX_COUNT then break end

        if not noteData.nextParticleAt then
            noteData.nextParticleAt = now + math.Rand(0, WATERFALL_PARTICLE_EMIT_MAX_INTERVAL)
        end

        if now < noteData.nextParticleAt then continue end
        noteData.nextParticleAt = now + math.Rand(
            WATERFALL_PARTICLE_EMIT_MIN_INTERVAL,
            WATERFALL_PARTICLE_EMIT_MAX_INTERVAL
        )

        local height
        local travel = 0

        if noteData.endTime then
            local duration = math.max(0, noteData.endTime - noteData.startTime)
            height = math.min(
                math.max(duration * waterfall.Speed, waterfall.MinHeight),
                noteData.maxHeight
            )
            travel = (now - noteData.endTime) * waterfall.Speed
        else
            height = math.min((now - noteData.startTime) * waterfall.Speed, noteData.maxHeight)
        end

        local visibleBottom = math.max(travel, noteData.startHeightOffset or 0)
        local visibleTop = math.min(travel + height, noteData.maxHeight)
        local visibleHeight = visibleTop - visibleBottom

        if visibleHeight <= 0 then continue end

        local relativeHeight = Lerp(math.Rand(0.12, 0.88), visibleBottom, visibleTop) - travel
        local heightFraction = math.Clamp((travel + relativeHeight) / noteData.maxHeight, 0, 1)
        local color = self:GetWaterfallParticleColor(noteData, heightFraction)

        if (color.a or 255) <= 0 then continue end

        local baseWorld = self:LocalToWorld(noteData.localOrigin)
        local localHeightAxis = self:WorldToLocal(baseWorld + waterfall.Up) - noteData.localOrigin
        local lateralWidth = math.Rand(-noteData.width * 0.45, noteData.width * 0.45)
        local lateralDepth = math.Rand(-0.7, 0.7)
        local worldPosition = baseWorld
            + waterfall.Up * (travel + relativeHeight)
            + widthAxis * lateralWidth
            + depthAxis * lateralDepth
        local localPosition = self:WorldToLocal(worldPosition)
        local localOffset = localPosition - noteData.localOrigin - localHeightAxis * (travel + relativeHeight)

        local driftWorld = widthAxis * math.Rand(-4.5, 4.5) + depthAxis * math.Rand(-2.8, 2.8)
        local localDrift = self:WorldToLocal(worldPosition + driftWorld) - localPosition
        local wanderWorld = widthAxis * math.Rand(-0.9, 0.9) + depthAxis * math.Rand(-0.65, 0.65)
        local localWander = self:WorldToLocal(worldPosition + wanderWorld) - localPosition

        particles[#particles + 1] = {
            noteData = noteData,
            localHeightAxis = localHeightAxis,
            localOffset = localOffset,
            localDrift = localDrift,
            localWander = localWander,
            wanderFrequency = math.Rand(3.5, 6.0),
            wanderPhase = math.Rand(0, math.pi * 2),
            relativeHeight = relativeHeight,
            riseSpeed = math.Rand(4, 10),
            startTime = now,
            lifetime = math.Rand(WATERFALL_PARTICLE_LIFETIME_MIN, WATERFALL_PARTICLE_LIFETIME_MAX),
            size = math.Rand(0.5, 0.9),
            phase = math.Rand(0, math.pi * 2),
            color = Color(color.r, color.g, color.b, color.a or 255)
        }
    end

    if wasEmpty and #particles > 0 then
        self:UpdateWaterfallRenderBounds()
    end
end

function ENT:DrawWaterfallParticles()
    if not clientToggleEnabled(PERFORMANCE_VISUALS_CONVAR, true) then return end

    local particles = self.SFZWaterfallParticles
    if not particles or #particles == 0 then return end
    if not clientToggleEnabled(WATERFALL_PARTICLE_CONVAR, false) then return end

    local now = CurTime()
    local waterfall = self.Waterfall

    render.SetMaterial(waterfallParticleMaterial)

    for _, particle in ipairs(particles) do
        local age = now - particle.startTime
        local progress = math.Clamp(age / particle.lifetime, 0, 1)
        local noteData = particle.noteData
        local travel = noteData.endTime and (now - noteData.endTime) * waterfall.Speed or 0

        if progress < 1 and travel < noteData.maxHeight then
            local currentHeight = travel + particle.relativeHeight + age * particle.riseSpeed
            local localPosition = noteData.localOrigin
                + particle.localHeightAxis * currentHeight
                + particle.localOffset
                + particle.localDrift * age
                + particle.localWander * math.sin(age * particle.wanderFrequency + particle.wanderPhase)
            local position = self:LocalToWorld(localPosition)
            local heightFraction = math.Clamp(currentHeight / noteData.maxHeight, 0, 1)
            local color = self:GetWaterfallParticleColor(noteData, heightFraction)

            local noteFade = math.Clamp(
                (now - noteData.startTime) / waterfall.FadeInDuration,
                0,
                1
            )
            local heightFade = math.Clamp(1 - heightFraction, 0, 1)
            local waterfallAlpha = math.Clamp((waterfall.Color.a or 255) / 255, 0, 1)
            local lifeFade = math.min(age / 0.06, 1) * ((1 - progress) ^ 1.15)
            local twinkle = 0.72 + math.sin(age * 23 + particle.phase) * 0.28
            local alpha = math.floor((color.a or 255) * noteFade * heightFade * waterfallAlpha * lifeFade * twinkle)
            local size = particle.size * (0.82 + math.sin(age * 17 + particle.phase) * 0.18)

            if alpha > 0 then
                render.DrawSprite(position, size * 2.0, size * 2.0, Color(
                    color.r,
                    color.g,
                    color.b,
                    math.floor(alpha * 0.28)
                ))
                render.DrawSprite(position, size * 0.78, size * 0.78, Color(
                    color.r,
                    color.g,
                    color.b,
                    alpha
                ))
            end
        end
    end
end

function ENT:CreateContactEffect(note, velocity)
    if not clientToggleEnabled(CONTACT_EFFECT_CONVAR, true) then return end

    local origin = self:GetKeyContactPosition(note)
    if not origin then return end

    local localOrigin = self:WorldToLocal(origin)
    local color = self:GetNoteVisualColor(note, velocity, localOrigin)
    if (color.a or 255) <= 0 then return end

    local widthAxis = self:GetWaterfallWidthAxis()
    local depthAxis = self:GetWaterfallDepthAxis()

    local sparks = {}

    for i = 1, CONTACT_EFFECT_SPARK_COUNT do
        local angle = math.Rand(0, math.pi * 2)
        local direction = widthAxis * math.cos(angle) + depthAxis * math.sin(angle)
        local velocityWorld = direction * math.Rand(4, 10) + self.Waterfall.Up * math.Rand(7, 15)
        local localVelocity = self:WorldToLocal(origin + velocityWorld) - localOrigin

        sparks[#sparks + 1] = {
            velocity = localVelocity,
            size = math.Rand(1.8, 3.2),
            phase = math.Rand(0, math.pi * 2)
        }
    end

    local effects = self.SFZContactEffects
    if #effects >= CONTACT_EFFECT_MAX_BURSTS then
        table.remove(effects, 1)
    end

    effects[#effects + 1] = {
        localOrigin = localOrigin,
        startTime = CurTime(),
        color = Color(color.r, color.g, color.b, color.a or 255),
        sparks = sparks
    }
end

function ENT:UpdateContactEffects()
    local effects = self.SFZContactEffects
    if not effects then return end

    if not clientToggleEnabled(CONTACT_EFFECT_CONVAR, true) then
        self.SFZContactEffects = {}
        return
    end

    local now = CurTime()

    for i = #effects, 1, -1 do
        if now - effects[i].startTime >= CONTACT_EFFECT_LIFETIME then
            table.remove(effects, i)
        end
    end
end

function ENT:DrawContactEffects()
    local effects = self.SFZContactEffects
    if not effects or #effects == 0 then return end
    if not clientToggleEnabled(CONTACT_EFFECT_CONVAR, true) then return end

    local now = CurTime()
    local up = self.Waterfall.Up
    local widthAxis = self:GetWaterfallWidthAxis()
    local depthAxis = self:GetWaterfallDepthAxis()

    render.SetMaterial(contactRingMaterial)

    for _, effect in ipairs(effects) do
        local age = now - effect.startTime
        local progress = math.Clamp(age / CONTACT_EFFECT_LIFETIME, 0, 1)

        if progress < 1 then
            local center = self:LocalToWorld(effect.localOrigin) + up * 0.12
            local radius = Lerp(progress, 1.3, 8.5)
            local alpha = math.floor((effect.color.a or 255) * (1 - progress) * 0.72)
            local ringColor = Color(effect.color.r, effect.color.g, effect.color.b, alpha)
            local beamWidth = Lerp(progress, 0.85, 0.18)

            local previousPosition

            for segment = 0, CONTACT_RING_SEGMENTS do
                local angle = (segment / CONTACT_RING_SEGMENTS) * math.pi * 2
                local ringPosition = center
                    + widthAxis * (math.cos(angle) * radius)
                    + depthAxis * (math.sin(angle) * radius)

                if previousPosition then
                    render.DrawBeam(previousPosition, ringPosition, beamWidth, 0, 1, ringColor)
                end

                previousPosition = ringPosition
            end

            render.SetMaterial(contactSparkMaterial)

            local flashAlpha = math.floor(alpha * 0.8)
            render.DrawSprite(center, Lerp(progress, 5.5, 0.5), Lerp(progress, 5.5, 0.5), Color(
                effect.color.r,
                effect.color.g,
                effect.color.b,
                flashAlpha
            ))

            for _, spark in ipairs(effect.sparks) do
                local position = self:LocalToWorld(effect.localOrigin + spark.velocity * age)
                local flicker = 0.8 + math.sin(age * 34 + spark.phase) * 0.2
                local size = spark.size * (1 - progress) * flicker
                local sparkAlpha = math.floor(alpha * (1 - progress) * 1.2)

                if size > 0.1 and sparkAlpha > 0 then
                    render.DrawSprite(position, size, size, Color(
                        effect.color.r,
                        effect.color.g,
                        effect.color.b,
                        sparkAlpha
                    ))
                end
            end

            render.SetMaterial(contactRingMaterial)
        end
    end
end

function ENT:UpdateDynamicLighting()
    local now = CurTime()
    local entityIndex = self:EntIndex()
    local lightKeys = {entityIndex * 2, entityIndex * 2 + 1}

    local function extinguishLight(index)
        if self.SFZDynamicLightActive[index] then
            local light = DynamicLight(lightKeys[index])
            if light then light.dieTime = now + 0.01 end
        end

        self.SFZDynamicLightActive[index] = false
        self.SFZDynamicLightStates[index] = nil
    end

    if not clientToggleEnabled(DYNAMIC_LIGHT_CONVAR, false) then
        extinguishLight(1)
        extinguishLight(2)
        return
    end

    local localPlayer = LocalPlayer()
    if IsValid(localPlayer) and self:GetPos():DistToSqr(localPlayer:GetPos()) > 1600 * 1600 then
        extinguishLight(1)
        extinguishLight(2)
        return
    end

    -- MIDI note 60 is C4; use separate lights for the bass and treble registers.
    local bestNotes = {nil, nil}

    for _, activeNotes in pairs(self.SFZActiveNotes) do
        for _, noteData in ipairs(activeNotes) do
            local index = noteData.note < 60 and 1 or 2
            local currentBest = bestNotes[index]
            if not currentBest or noteData.startTime > currentBest.startTime then
                bestNotes[index] = noteData
            end
        end
    end

    local frameTime = math.max(FrameTime(), 0)

    for index = 1, 2 do
        local bestNoteData = bestNotes[index]
        local state = self.SFZDynamicLightStates[index]
        local targetBrightness = 0

        if bestNoteData then
            local note = bestNoteData.note
            local position = self:GetKeyContactPosition(note)

            if position then
                local localOrigin = self:WorldToLocal(position)
                local color = self:GetNoteVisualColor(note, bestNoteData.velocity, localOrigin)
                local alphaScale = math.Clamp((color.a or 255) / 255, 0, 1)

                targetBrightness = DYNAMIC_LIGHT_BRIGHTNESS * alphaScale

                if self:GetNWBool("glua_sfz_velocity_glow", false) then
                    targetBrightness = targetBrightness * math.Clamp((bestNoteData.velocity or 0) / 127, 0.15, 1)
                end

                if not state then
                    state = {
                        position = Vector(position.x, position.y, position.z),
                        r = color.r,
                        g = color.g,
                        b = color.b,
                        brightness = 0
                    }
                    self.SFZDynamicLightStates[index] = state
                end

                state.targetPosition = position
                state.targetR = color.r
                state.targetG = color.g
                state.targetB = color.b
            end
        end

        if not state then continue end

        -- Smooth position and color changes; let brightness fall off more quickly.
        local positionFraction = 1 - math.exp(-frameTime * 16)
        local colorFraction = 1 - math.exp(-frameTime * 14)
        local brightnessSpeed = targetBrightness > state.brightness and 14 or 28
        local brightnessFraction = 1 - math.exp(-frameTime * brightnessSpeed)

        if state.targetPosition then
            state.position = LerpVector(positionFraction, state.position, state.targetPosition)
            state.r = Lerp(colorFraction, state.r, state.targetR)
            state.g = Lerp(colorFraction, state.g, state.targetG)
            state.b = Lerp(colorFraction, state.b, state.targetB)
        end

        state.brightness = Lerp(brightnessFraction, state.brightness, targetBrightness)

        if state.brightness < 0.025 and targetBrightness <= 0 then
            extinguishLight(index)
            continue
        end

        local light = DynamicLight(lightKeys[index])
        if not light then continue end

        light.pos = state.position
        light.r = math.Clamp(math.floor(state.r + 0.5), 0, 255)
        light.g = math.Clamp(math.floor(state.g + 0.5), 0, 255)
        light.b = math.Clamp(math.floor(state.b + 0.5), 0, 255)
        light.brightness = state.brightness
        light.decay = 1200
        light.size = DYNAMIC_LIGHT_SIZE
        light.dieTime = now + 0.2
        light.noworld = false
        light.nomodel = false

        self.SFZDynamicLightActive[index] = true
    end
end

function ENT:AddWaterfallMeshVertex(position, u, v, color)
    mesh.Position(position)
    mesh.TexCoord(0, u, v)
    mesh.Color(color.r, color.g, color.b, color.a)
    mesh.AdvanceVertex()
end

function ENT:AddWaterfallMeshQuad(bottomLeft, bottomRight, topRight, topLeft, bottomLeftColor, bottomRightColor, topRightColor, topLeftColor)
    -- Front face.
    self:AddWaterfallMeshVertex(bottomLeft, 0, 1, bottomLeftColor)
    self:AddWaterfallMeshVertex(bottomRight, 1, 1, bottomRightColor)
    self:AddWaterfallMeshVertex(topRight, 1, 0, topRightColor)
    self:AddWaterfallMeshVertex(topLeft, 0, 0, topLeftColor)

    -- Back face.
    self:AddWaterfallMeshVertex(topLeft, 0, 0, topLeftColor)
    self:AddWaterfallMeshVertex(topRight, 1, 0, topRightColor)
    self:AddWaterfallMeshVertex(bottomRight, 1, 1, bottomRightColor)
    self:AddWaterfallMeshVertex(bottomLeft, 0, 1, bottomLeftColor)
end


function ENT:DrawWaterfall(isBloomPass)
    if not clientToggleEnabled(PERFORMANCE_VISUALS_CONVAR, true) then return end

    local waterfall = self.Waterfall
    local notes = self.SFZWaterfallNotes

    if not notes or #notes == 0 then return end

    local now = CurTime()
    local widthAxis = self:GetWaterfallWidthAxis()
    local visibleNotes = {}
    local maxAlpha = waterfall.Color.a or 255

    local gradientMode = math.Clamp(self:GetNWInt("glua_sfz_gradient_mode", 0), 0, 2)
    local gradientColor1, gradientColor2 = getGradientColors(self)

    for _, note in ipairs(notes) do
        local height
        local travel = 0

        if note.endTime then
            local duration = math.max(0, note.endTime - note.startTime)

            height = math.min(
                math.max(duration * waterfall.Speed, waterfall.MinHeight),
                note.maxHeight
            )

            travel = (now - note.endTime) * waterfall.Speed
        else
            height = math.min(
                (now - note.startTime) * waterfall.Speed,
                note.maxHeight
            )
        end

        -- Black keys clip only at the bottom; their timing and travel stay the same.
        local visibleBottom = math.max(travel, note.startHeightOffset or 0)
        local visibleTop = math.min(travel + height, note.maxHeight)
        local visibleHeight = math.max(0, visibleTop - visibleBottom)

        if visibleHeight > 0 then
            local fadeIn = math.Clamp(
                (now - note.startTime) / waterfall.FadeInDuration,
                0,
                1
            )

            local bottomAlpha = math.floor(
                maxAlpha * math.Clamp(1 - (visibleBottom / note.maxHeight), 0, 1) * fadeIn
            )

            local topAlpha = math.floor(
                maxAlpha * math.Clamp(1 - (visibleTop / note.maxHeight), 0, 1) * fadeIn
            )

            local velocityGlowScale = 1
            if isBloomPass and self:GetNWBool("glua_sfz_velocity_glow", false) then
                velocityGlowScale = math.Clamp((note.velocity or 0) / 127, 0, 1)
                bottomAlpha = math.floor(bottomAlpha * velocityGlowScale + 0.5)
                topAlpha = math.floor(topAlpha * velocityGlowScale + 0.5)
            end

            if bottomAlpha > 0 or topAlpha > 0 then
                table.insert(visibleNotes, {
                    position = self:LocalToWorld(note.localOrigin) + waterfall.Up * visibleBottom,
                    height = visibleHeight,
                    halfWidth = note.width * 0.5,
                    note = note.note,
                    horizontalFraction = self:GetWaterfallKeyboardGradientFraction(note),
                    velocity = note.velocity or 0,
                    travel = visibleBottom,
                    maxHeight = note.maxHeight,
                    bottomAlpha = bottomAlpha,
                    topAlpha = topAlpha
                })
            end
        end
    end

    if #visibleNotes == 0 then return end

    render.SetStencilEnable(false)
    render.OverrideColorWriteEnable(false)
    render.OverrideDepthEnable(true, false)

    render.SetColorMaterial()
    mesh.Begin(MATERIAL_QUADS, #visibleNotes * 2)

    for _, note in ipairs(visibleNotes) do
        local left = widthAxis * -note.halfWidth
        local right = widthAxis * note.halfWidth

        local bottomLeft = note.position + left
        local bottomRight = note.position + right

        local topLeft = bottomLeft + waterfall.Up * note.height
        local topRight = bottomRight + waterfall.Up * note.height

        local bottomColor, topColor

        if gradientMode == 0 then
            local keyColor = blendGradientColors(gradientColor1, gradientColor2, note.horizontalFraction)
            bottomColor = makeGradientVertexColor(keyColor, note.bottomAlpha)
            topColor = makeGradientVertexColor(keyColor, note.topAlpha)
        elseif gradientMode == 1 then
            local bottomFraction = math.Clamp(note.travel / note.maxHeight, 0, 1)
            local topFraction = math.Clamp((note.travel + note.height) / note.maxHeight, 0, 1)
            bottomColor = makeGradientVertexColor(blendGradientColors(gradientColor1, gradientColor2, bottomFraction), note.bottomAlpha)
            topColor = makeGradientVertexColor(blendGradientColors(gradientColor1, gradientColor2, topFraction), note.topAlpha)
        else
            local velocityColor = blendGradientColors(gradientColor1, gradientColor2, math.Clamp(note.velocity / 127, 0, 1))
            bottomColor = makeGradientVertexColor(velocityColor, note.bottomAlpha)
            topColor = makeGradientVertexColor(velocityColor, note.topAlpha)
        end

        self:AddWaterfallMeshQuad(bottomLeft, bottomRight, topRight, topLeft, bottomColor, bottomColor, topColor, topColor)
    end

    mesh.End()

    render.OverrideDepthEnable(false)
end


function ENT:GetKeyOverlayWidth(note, matrix, boneMatrices)
    local waterfall = self.Waterfall
    local isBlackKey = waterfall.BlackKeyPitchClasses[note % 12] == true
    local boneAngles = matrix:GetAngles()
    local rightAxis = boneAngles:Right()
    local keyPosition = matrix:GetTranslation()

    local previousWhitePosition
    local nextWhitePosition

    for candidate = note - 1, 21, -1 do
        if not waterfall.BlackKeyPitchClasses[candidate % 12] then
            local candidateKey = self.KeyBones[candidate]
            local candidateMatrix = candidateKey and boneMatrices[candidate]

            if candidateMatrix then
                previousWhitePosition = candidateMatrix:GetTranslation()
                break
            end
        end
    end

    for candidate = note + 1, 108 do
        if not waterfall.BlackKeyPitchClasses[candidate % 12] then
            local candidateKey = self.KeyBones[candidate]
            local candidateMatrix = candidateKey and boneMatrices[candidate]

            if candidateMatrix then
                nextWhitePosition = candidateMatrix:GetTranslation()
                break
            end
        end
    end

    local whiteKeySpacing

    if isBlackKey and previousWhitePosition and nextWhitePosition then
        whiteKeySpacing = math.abs((nextWhitePosition - previousWhitePosition):Dot(rightAxis))
    else
        local distances = {}

        if previousWhitePosition then
            distances[#distances + 1] = math.abs((keyPosition - previousWhitePosition):Dot(rightAxis))
        end

        if nextWhitePosition then
            distances[#distances + 1] = math.abs((nextWhitePosition - keyPosition):Dot(rightAxis))
        end

        if #distances == 2 then
            whiteKeySpacing = (distances[1] + distances[2]) * 0.5
        elseif #distances == 1 then
            whiteKeySpacing = distances[1]
        end
    end

    whiteKeySpacing = whiteKeySpacing or self.KeyOverlay.FallbackWhiteWidth

    if whiteKeySpacing < 0.01 then
        whiteKeySpacing = self.KeyOverlay.FallbackWhiteWidth
    end

    if isBlackKey then
        return whiteKeySpacing * self.KeyOverlay.BlackWidthScale
    end

    return whiteKeySpacing * self.KeyOverlay.WidthScale
end

function ENT:DrawKeyOverlays(isBloomPass)
    if not clientToggleEnabled(PERFORMANCE_VISUALS_CONVAR, true) then return end

    local overlaySettings = self.KeyOverlay
    local gradientMode = math.Clamp(self:GetNWInt("glua_sfz_gradient_mode", 0), 0, 2)
    local gradientColor1, gradientColor2 = getGradientColors(self)
    local boneMatrices = {}
    local visibleKeys = {}

    self:SetupBones()

    -- Cache each matrix once per draw and use neighboring white keys to find the real width.
    for note, key in pairs(self.KeyBones) do
        if key.bone == nil then
            key.bone = self:LookupBone(key.name)
        end

        if key.bone ~= nil then
            local matrix = self:GetBoneMatrix(key.bone)
            boneMatrices[note] = matrix

            -- Capture the resting orientation before the key press animation runs.
            if matrix and not key.restLocalAngles and math.abs(key.currentAngle or 0) < 0.001 then
                local _, restLocalAngles = WorldToLocal(
                    vector_origin,
                    matrix:GetAngles(),
                    self:GetPos(),
                    self:GetAngles()
                )

                key.restLocalAngles = restLocalAngles
            end
        end
    end

    for note, key in pairs(self.KeyBones) do
        local matrix = boneMatrices[note]

        if matrix and key.overlayAlpha > 0.001 then
            local bonePosition = matrix:GetTranslation()
            local boneAngles = matrix:GetAngles()
            local overlayBoneAngles = boneAngles

            if key.restLocalAngles then
                local _, restWorldAngles = LocalToWorld(
                    vector_origin,
                    key.restLocalAngles,
                    self:GetPos(),
                    self:GetAngles()
                )

                overlayBoneAngles = LerpAngle(
                    math.Clamp(overlaySettings.PressAngleScale or 1, 0, 1),
                    restWorldAngles,
                    boneAngles
                )
            end

            local isBlackKey = self.Waterfall.BlackKeyPitchClasses[note % 12] == true
            local keyWidth = self:GetKeyOverlayWidth(note, matrix, boneMatrices)
            local keyLength = isBlackKey and overlaySettings.BlackLength or overlaySettings.WhiteLength
            local surfaceOffset = isBlackKey
                and overlaySettings.BlackSurfaceOffset
                or overlaySettings.SurfaceOffset
            local halfWidth = keyWidth * 0.5
            local alpha = math.floor(math.Clamp(key.overlayAlpha, 0, 1) * 255 + 0.5)

            if isBloomPass and self:GetNWBool("glua_sfz_velocity_glow", false) then
                alpha = math.floor(alpha * math.Clamp((key.overlayVelocity or 0) / 127, 0, 1) + 0.5)
            end

            local function toWorld(localPosition)
                -- Rotate around the bone origin so the overlay follows the animated key.
                localPosition:Rotate(overlaySettings.RelativeAngle)

                return LocalToWorld(localPosition, self.Waterfall.ZeroAngle, bonePosition, overlayBoneAngles)
            end

            -- Pivot at the back-center of the keytop and lift it slightly to avoid z-fighting.
            local backLeft = toWorld(Vector(
                overlaySettings.ForwardOffset,
                -halfWidth,
                surfaceOffset
            ))

            local backRight = toWorld(Vector(
                overlaySettings.ForwardOffset,
                halfWidth,
                surfaceOffset
            ))

            local frontLeft = toWorld(Vector(
                overlaySettings.ForwardOffset + keyLength,
                -halfWidth,
                surfaceOffset
            ))

            local frontRight = toWorld(Vector(
                overlaySettings.ForwardOffset + keyLength,
                halfWidth,
                surfaceOffset
            ))

            local leftColor
            local rightColor

            if gradientMode == 0 then
                -- Sample both sides of the key so the gradient stays continuous.
                local leftCenter = toWorld(Vector(
                    overlaySettings.ForwardOffset + keyLength * 0.5,
                    -halfWidth,
                    surfaceOffset
                ))

                local rightCenter = toWorld(Vector(
                    overlaySettings.ForwardOffset + keyLength * 0.5,
                    halfWidth,
                    surfaceOffset
                ))

                local leftFraction = self:GetWaterfallKeyboardGradientFraction({
                    note = note,
                    localOrigin = self:WorldToLocal(leftCenter)
                })

                local rightFraction = self:GetWaterfallKeyboardGradientFraction({
                    note = note,
                    localOrigin = self:WorldToLocal(rightCenter)
                })

                leftColor = blendGradientColors(gradientColor1, gradientColor2, leftFraction)
                rightColor = blendGradientColors(gradientColor1, gradientColor2, rightFraction)
            elseif gradientMode == 1 then
                leftColor = gradientColor1
                rightColor = gradientColor1
            else
                local velocityFraction = math.Clamp((key.overlayVelocity or 0) / 127, 0, 1)
                local velocityColor = blendGradientColors(gradientColor1, gradientColor2, velocityFraction)
                leftColor = velocityColor
                rightColor = velocityColor
            end

            leftColor = makeGradientVertexColor(leftColor, alpha)
            rightColor = makeGradientVertexColor(rightColor, alpha)

            visibleKeys[#visibleKeys + 1] = {
                backLeft = backLeft,
                backRight = backRight,
                frontLeft = frontLeft,
                frontRight = frontRight,
                leftColor = leftColor,
                rightColor = rightColor
            }
        end
    end

    if #visibleKeys == 0 then return end

    render.SetColorMaterial()
    mesh.Begin(MATERIAL_QUADS, #visibleKeys * 2)

    for _, key in ipairs(visibleKeys) do
        self:AddWaterfallMeshQuad(
            key.backLeft,
            key.backRight,
            key.frontRight,
            key.frontLeft,
            key.leftColor,
            key.rightColor,
            key.rightColor,
            key.leftColor
        )
    end

    mesh.End()
end

function ENT:DrawKeyboardKeyLabels()
    local localPlayer = LocalPlayer()
    if self.SFZLocalInputMode ~= "keyboard"
        or not IsValid(localPlayer)
        or not SFZ or not SFZ.Network or not SFZ.Network.GetPerformer
        or SFZ.Network.GetPerformer(self) ~= localPlayer then
        return
    end

    local noteLabels = SFZ.PianoMenu and SFZ.PianoMenu.KeyboardNoteLabels
    if not noteLabels then return end

    local overlaySettings = self.KeyOverlay
    self:SetupBones()

    for note, label in pairs(noteLabels) do
        local key = self.KeyBones[note]
        if not key then continue end

        if key.bone == nil then
            key.bone = self:LookupBone(key.name)
        end
        if key.bone == nil then continue end

        local matrix = self:GetBoneMatrix(key.bone)
        if not matrix then continue end

        local bonePosition = matrix:GetTranslation()
        local boneAngles = matrix:GetAngles()
        local overlayBoneAngles = boneAngles

        if key.restLocalAngles then
            local _, restWorldAngles = LocalToWorld(
                vector_origin,
                key.restLocalAngles,
                self:GetPos(),
                self:GetAngles()
            )

            overlayBoneAngles = LerpAngle(
                math.Clamp(overlaySettings.PressAngleScale or 1, 0, 1),
                restWorldAngles,
                boneAngles
            )
        end

        local isBlackKey = self.Waterfall.BlackKeyPitchClasses[note % 12] == true
        local keyLength = isBlackKey and overlaySettings.BlackLength or overlaySettings.WhiteLength
        local surfaceOffset = isBlackKey
            and overlaySettings.BlackSurfaceOffset
            or overlaySettings.SurfaceOffset
        local labelForward = overlaySettings.ForwardOffset + keyLength * 0.72

        local function toWorld(localPosition)
            localPosition:Rotate(overlaySettings.RelativeAngle)
            return LocalToWorld(localPosition, self.Waterfall.ZeroAngle, bonePosition, overlayBoneAngles)
        end

        local labelPosition = toWorld(Vector(labelForward, 0, surfaceOffset))
        local widthAxis = (toWorld(Vector(labelForward, 1, surfaceOffset)) - labelPosition):GetNormalized()
        local lengthAxis = (toWorld(Vector(labelForward + 1, 0, surfaceOffset)) - labelPosition):GetNormalized()
        local surfaceNormal = lengthAxis:Cross(widthAxis):GetNormalized()

        if surfaceNormal:LengthSqr() > 0.5 and widthAxis:LengthSqr() > 0.5 then
            local labelAngles = widthAxis:AngleEx(widthAxis:Cross(-lengthAxis))
            local backgroundColor = isBlackKey and Color(30, 35, 46, 210) or Color(233, 237, 244, 195)
            local textColor = isBlackKey and Color(248, 250, 255, 245) or Color(37, 43, 55, 245)
            local outlineColor = isBlackKey and Color(8, 11, 17, 235) or Color(255, 255, 255, 225)

            cam.Start3D2D(labelPosition + surfaceNormal * 0.12, labelAngles, 0.02)
                draw.RoundedBox(7, -23, -23, 46, 46, backgroundColor)
                draw.SimpleTextOutlined(label, "SFZ.Piano.KeyLegend", 0, 0, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 2, outlineColor)
            cam.End3D2D()
        end
    end
end

function ENT:Think()
    -- Refresh the waterfall basis when the piano rotates.
    self.Waterfall.Up = self:GetUp()

    self:UpdateKeyAnimations()

    local performanceVisualsEnabled = clientToggleEnabled(PERFORMANCE_VISUALS_CONVAR, true)
    if performanceVisualsEnabled then
        self:UpdateWaterfallNotes()
        self:UpdateWaterfallParticles()
    elseif self.SFZPerformanceVisualsWereEnabled ~= false then
        self.SFZWaterfallNotes = {}
        self.SFZWaterfallParticles = {}

        for _, key in pairs(self.KeyBones) do
            key.overlayTarget = 0
            key.overlayAlpha = 0
        end

        if self.SFZBaseRenderMins and self.SFZBaseRenderMaxs then
            self:SetRenderBounds(self.SFZBaseRenderMins, self.SFZBaseRenderMaxs)
        end
    end
    self.SFZPerformanceVisualsWereEnabled = performanceVisualsEnabled

    self:UpdateContactEffects()
    self:UpdateDynamicLighting()

    if CurTime() >= self.SFZNextThink then
        self.SFZNextThink = CurTime() + 0.25

        if IsValid(LocalPlayer()) then
            if not self.SFZInstrument then
                self:CreateSFZInstrument()
            end

            if self.SFZInstrument then
                self:UpdateMIDIConnection()
            end
        end

        if #self.SFZWaterfallNotes > 0 then
            self:UpdateWaterfallRenderBounds()
        end
    end

    self:NextThink(CurTime())
    return true
end

function ENT:OnRemove()
    for index = 1, 2 do
        if self.SFZDynamicLightActive and self.SFZDynamicLightActive[index] then
            local light = DynamicLight(self:EntIndex() * 2 + index - 1)
            if light then light.dieTime = CurTime() + 0.01 end
        end
    end
    self.SFZDynamicLightActive = {false, false}
    self.SFZDynamicLightStates = {nil, nil}
    self.SFZWaterfallParticles = {}
    self.SFZContactEffects = {}

    local instrument = self.SFZInstrument
    if not instrument then return end

    if instrument.MIDIConnection then
        instrument:DisconnectMIDI()
    end

    instrument:Unload()
    self.SFZInstrument = nil
end

function ENT:OnSFZNoteOn(note, vel, channel)
    local performanceVisualsEnabled = clientToggleEnabled(PERFORMANCE_VISUALS_CONVAR, true)
    local history = self.SFZNoteHistory

    local noteData = {
        note = note,
        velocity = vel,
        startTime = CurTime(),
        endTime = nil,
        waterfallNote = performanceVisualsEnabled and self:CreateWaterfallNote(note, vel) or nil
    }

    self:CreateContactEffect(note, vel)

    if performanceVisualsEnabled then
        if #history >= self.SFZNoteHistoryLimit then
            table.remove(history, 1)
        end
        table.insert(history, noteData)
    end

    self.SFZActiveNotes[note] = self.SFZActiveNotes[note] or {}
    table.insert(self.SFZActiveNotes[note], noteData)

    local key = self.KeyBones[note]

    if key then
        key.targetAngle = KEY_PRESSED_ANGLE
        key.overlayTarget = performanceVisualsEnabled and 1 or 0
        key.overlayVelocity = math.Clamp(tonumber(vel) or 0, 0, 127)
    end
end

function ENT:OnSFZNoteOff(note, vel, channel)
    local activeNotes = self.SFZActiveNotes[note]
    if not activeNotes or #activeNotes == 0 then return end

    local noteData = table.remove(activeNotes, 1)
    noteData.endTime = CurTime()

    if noteData.waterfallNote then
        noteData.waterfallNote.endTime = noteData.endTime
    end

    local key = self.KeyBones[note]

    if #activeNotes == 0 then
        self.SFZActiveNotes[note] = nil

        if key then
            key.targetAngle = 0
            key.overlayTarget = 0
        end
    elseif key then
        local latestActiveNote = activeNotes[#activeNotes]
        key.overlayVelocity = latestActiveNote.velocity or key.overlayVelocity or 0
    end
end

function ENT:OnSFZAllNotesOff()
    local now = CurTime()

    for note, activeNotes in pairs(self.SFZActiveNotes) do
        for _, noteData in ipairs(activeNotes) do
            noteData.endTime = now

            if noteData.waterfallNote then
                noteData.waterfallNote.endTime = now
            end
        end

        local key = self.KeyBones[note]

        if key then
            key.targetAngle = 0
            key.overlayTarget = 0
        end
    end

    self.SFZActiveNotes = {}
end

function ENT:Draw()
    self:DrawModel()
end

function ENT:DrawTranslucent()
    local performanceVisualsEnabled = clientToggleEnabled(PERFORMANCE_VISUALS_CONVAR, true)

    if performanceVisualsEnabled then
        self:DrawWaterfall()
        self:DrawWaterfallParticles()
        self:DrawKeyOverlays()

        if SFZ and SFZ.Bloom and SFZ.Bloom.CapturePiano then
            SFZ.Bloom.CapturePiano(self)
        end
    end

    -- Input labels are separate from the animated note overlay and stay visible to the performer.
    self:DrawKeyboardKeyLabels()
    self:DrawContactEffects()
end
