SFZ = SFZ or {}
SFZ.Network = SFZ.Network or {}

local network = SFZ.Network
local EVENT_NAME = "glua_sfz_midi_event"
local RESET_NAME = "glua_sfz_midi_reset"
local GRADIENT_SETTINGS_NAME = "glua_sfz_gradient_settings"
local SERVER_PLAYBACK_STATE_NAME = "glua_sfz_server_midi_state"
local performerByEntity = setmetatable({}, {__mode = "k"})
local rateBuckets = setmetatable({}, {__mode = "k"})
local gradientSettingsByPlayer = setmetatable({}, {__mode = "k"})
local serverPlaybackByEntity = setmetatable({}, {__mode = "k"})
local gradientUpdateAt = setmetatable({}, {__mode = "k"})

local DEFAULT_GRADIENT_SETTINGS = {
    mode = 0,
    color1 = 80 * 65536 + 190 * 256 + 255,
    color1Alpha = 255,
    color2 = 255 * 65536 + 110 * 256 + 190,
    color2Alpha = 255,
    velocityGlow = false
}

util.AddNetworkString(EVENT_NAME)
util.AddNetworkString(RESET_NAME)
util.AddNetworkString(GRADIENT_SETTINGS_NAME)
util.AddNetworkString(SERVER_PLAYBACK_STATE_NAME)

local function isValidPlayer(ply)
    return IsValid(ply) and ply:IsPlayer()
end

local MIDI_COMMANDS = {[128] = true, [144] = true, [160] = true, [176] = true, [224] = true}

local function isSupportedStatus(status)
    return MIDI_COMMANDS[status - status % 16] == true
end

local function consumeEventToken(ply, cost)
    local now = SysTime()
    local bucket = rateBuckets[ply]

    if not bucket then
        bucket = {tokens = 180, updatedAt = now}
        rateBuckets[ply] = bucket
    end

    bucket.tokens = math.min(180, bucket.tokens + ((now - bucket.updatedAt) * 300))
    bucket.updatedAt = now

    cost = cost or 1
    if bucket.tokens < cost then return false end

    bucket.tokens = bucket.tokens - cost
    return true
end

local function broadcastResetToClients(entity)
    if not IsValid(entity) then return end

    -- A listener may leave the PAS while a voice is releasing. Broadcast the reset so clients that already received notes can clear them.
    net.Start(RESET_NAME)
    net.WriteEntity(entity)
    net.Broadcast()
end

function network.SetServerPlaybackVisual(entity, enabled)
    if not IsValid(entity) then return false end

    enabled = enabled == true

    if enabled then
        broadcastResetToClients(entity)
        serverPlaybackByEntity[entity] = true
    else
        serverPlaybackByEntity[entity] = nil
    end

    entity:SetNWBool("glua_sfz_server_playback", enabled)

    local recipients = RecipientFilter()
    recipients:AddPAS(entity:GetPos())
    if recipients:GetCount() > 0 then
        net.Start(SERVER_PLAYBACK_STATE_NAME)
        net.WriteEntity(entity)
        net.WriteBool(enabled)
        net.Send(recipients)
    end

    if not enabled then
        broadcastResetToClients(entity)
    end

    return true
end

function network.BroadcastServerMIDI(entity, status, data1, data2, pitchBendRange, allowPerformer)
    if not IsValid(entity) or not serverPlaybackByEntity[entity] then return false end
    if IsValid(network.GetPerformer(entity)) and allowPerformer ~= true then return false end

    status = tonumber(status)
    data1 = tonumber(data1)
    data2 = tonumber(data2)
    if not status or status < 128 or status > 255 then return false end
    if not data1 or data1 < 0 or data1 > 127 or not data2 or data2 < 0 or data2 > 127 then return false end
    if not isSupportedStatus(status) then return false end

    local recipients = RecipientFilter()
    recipients:AddPAS(entity:GetPos())
    if recipients:GetCount() <= 0 then return false end

    net.Start(EVENT_NAME)
    net.WriteEntity(entity)
    net.WriteUInt(math.floor(status), 8)
    net.WriteUInt(math.floor(data1), 7)
    net.WriteUInt(math.floor(data2), 7)
    net.WriteUInt(math.Clamp(math.floor((tonumber(pitchBendRange) or 2) * 10 + 0.5), 0, 255), 8)
    net.Send(recipients)
    return true
end

local function applyGradientSettings(entity, settings)
    if not IsValid(entity) then return end

    settings = settings or DEFAULT_GRADIENT_SETTINGS

    -- Use regular NW vars here; NW2 values have been unreliable on SENTs.
    entity:SetNWInt("glua_sfz_gradient_mode", settings.mode)
    entity:SetNWInt("glua_sfz_gradient_color1", settings.color1)
    entity:SetNWInt("glua_sfz_gradient_color1_alpha", settings.color1Alpha or 255)
    entity:SetNWInt("glua_sfz_gradient_color2", settings.color2)
    entity:SetNWInt("glua_sfz_gradient_color2_alpha", settings.color2Alpha or 255)
    entity:SetNWBool("glua_sfz_velocity_glow", settings.velocityGlow == true)
end

function network.SetPerformer(entity, ply)
    if not IsValid(entity) then return false, "entity must be valid" end
    if ply ~= nil and not isValidPlayer(ply) then return false, "performer must be a valid player or nil" end

    local previous = performerByEntity[entity]
    if previous == ply then return true end

    if isValidPlayer(ply) and entity:GetNWBool("glua_sfz_server_playback", false)
        and SFZ.Autoplay and SFZ.Autoplay.Stop then
        SFZ.Autoplay.Stop(entity)
    end

    -- Clear any notes still held by the previous performer.
    if previous ~= nil then
        broadcastResetToClients(entity)
    end

    if isValidPlayer(ply) then
        performerByEntity[entity] = ply
        if entity.SetNW2Entity then
            entity:SetNW2Entity("glua_sfz_performer", ply)
        end
        applyGradientSettings(entity, gradientSettingsByPlayer[ply])
    else
        performerByEntity[entity] = nil
        if entity.SetNW2Entity then
            entity:SetNW2Entity("glua_sfz_performer", NULL)
        end
    end

    return true
end

function network.ClearPerformer(entity, ply)
    if not IsValid(entity) then return false end

    local current = performerByEntity[entity]
    if not current then return false end
    if ply ~= nil and current ~= ply then return false end

    if SFZ.Autoplay and SFZ.Autoplay.StopPersonalForPerformer then
        SFZ.Autoplay.StopPersonalForPerformer(entity, current)
    end

    performerByEntity[entity] = nil
    if entity.SetNW2Entity then
        entity:SetNW2Entity("glua_sfz_performer", NULL)
    end

    broadcastResetToClients(entity)

    if SFZ.Autoplay and SFZ.Autoplay.TryStart then
        SFZ.Autoplay.TryStart(entity)
    end

    return true
end

function network.GetPerformer(entity)
    if not IsValid(entity) then return nil end
    return performerByEntity[entity]
end

net.Receive(GRADIENT_SETTINGS_NAME, function(len, ply)
    if not isValidPlayer(ply) then return end

    -- The stock client batches picker changes; this also handles custom clients.
    local now = SysTime()
    if now - (gradientUpdateAt[ply] or 0) < 0.05 then return end
    gradientUpdateAt[ply] = now

    local mode = math.Clamp(net.ReadUInt(2), 0, 2)

    local color1R = net.ReadUInt(8)
    local color1G = net.ReadUInt(8)
    local color1B = net.ReadUInt(8)

    local color2R = net.ReadUInt(8)
    local color2G = net.ReadUInt(8)
    local color2B = net.ReadUInt(8)

    -- Older clients may omit the alpha values and glow flag.
    local color1Alpha = 255
    local color2Alpha = 255
    local velocityGlow = false

    if len >= 66 then
        color1Alpha = net.ReadUInt(8)
        color2Alpha = net.ReadUInt(8)
    end

    if len >= 67 then
        velocityGlow = net.ReadBool()
    end

    local settings = {
        mode = mode,
        color1 = color1R * 65536 + color1G * 256 + color1B,
        color1Alpha = color1Alpha,
        color2 = color2R * 65536 + color2G * 256 + color2B,
        color2Alpha = color2Alpha,
        velocityGlow = velocityGlow
    }

    -- Keep these values until SetPerformer assigns the player.
    gradientSettingsByPlayer[ply] = settings

    for entity, performer in pairs(performerByEntity) do
        if performer == ply and IsValid(entity) then
            applyGradientSettings(entity, settings)
        end
    end
end)

net.Receive(EVENT_NAME, function(_, ply)
    if not isValidPlayer(ply) then return end

    local entity = net.ReadEntity()
    local status = net.ReadUInt(8)
    local data1 = net.ReadUInt(7)
    local data2 = net.ReadUInt(7)
    local bendTenths = net.ReadUInt(8)

    if not IsValid(entity) or performerByEntity[entity] ~= ply then return end
    if not isSupportedStatus(status) then return end

    local command = status - status % 16
    local isRelease = command == 128
        or (command == 144 and data2 == 0)
        or (command == 176 and ((data1 == 64 and data2 < 64) or data1 == 120 or data1 == 123))
    -- Always allow releases through; dropping one can leave a note hanging.
    if not consumeEventToken(ply) and not isRelease then return end

    local recipients = RecipientFilter()
    recipients:AddPAS(entity:GetPos())
    recipients:RemovePlayer(ply)
    if recipients:GetCount() <= 0 then return end

    net.Start(EVENT_NAME)
    net.WriteEntity(entity)
    net.WriteUInt(status, 8)
    net.WriteUInt(data1, 7)
    net.WriteUInt(data2, 7)
    net.WriteUInt(bendTenths, 8)
    net.Send(recipients)
end)

net.Receive(RESET_NAME, function(_, ply)
    if not isValidPlayer(ply) then return end

    local entity = net.ReadEntity()
    if not IsValid(entity) or performerByEntity[entity] ~= ply then return end

    broadcastResetToClients(entity)
end)

hook.Add("PlayerDisconnected", "glua_sfz.network_player_disconnected", function(ply)
    local entities = {}
    for entity, performer in pairs(performerByEntity) do
        if performer == ply then
            entities[#entities + 1] = entity
        end
    end

    for _, entity in ipairs(entities) do
        network.ClearPerformer(entity, ply)
    end

    rateBuckets[ply] = nil
    gradientSettingsByPlayer[ply] = nil
    gradientUpdateAt[ply] = nil
end)

-- Add the origin to the PAS recipient set so listeners also have the entity in their PVS when they read it.
local visibilityCacheTime = -1
local visibilityCache = {}

hook.Add("SetupPlayerVisibility", "glua_sfz.network_audio_pvs", function(ply)
    if not isValidPlayer(ply) then return end

    local now = CurTime()
    if now ~= visibilityCacheTime then
        visibilityCacheTime = now
        visibilityCache = {}

        local audioEntities = {}
        for entity in pairs(performerByEntity) do
            if IsValid(entity) then audioEntities[entity] = true end
        end
        for entity in pairs(serverPlaybackByEntity) do
            if IsValid(entity) then audioEntities[entity] = true end
        end

        for entity in pairs(audioEntities) do
            local recipients = RecipientFilter()
            recipients:AddPAS(entity:GetPos())

            local listeners = {}
            for _, recipient in ipairs(recipients:GetPlayers()) do
                listeners[recipient] = true
            end
            visibilityCache[entity] = listeners
        end
    end

    for entity, listeners in pairs(visibilityCache) do
        if IsValid(entity) and listeners[ply] and not entity:TestPVS(ply) then
            AddOriginToPVS(entity:GetPos())
        end
    end
end)

hook.Add("EntityRemoved", "glua_sfz.network_entity_removed", function(entity)
    performerByEntity[entity] = nil
    serverPlaybackByEntity[entity] = nil
end)
