-- test piano spawner: sfz_spawn_piano (player) / sfz_spawn_piano <player_entity_index> [model] (server console)

if not SERVER then return end

AddCSLuaFile("autorun/client/sfz_test_piano.lua")

local DEFAULT_MODEL = "models/props_furniture/piano.mdl"
local FALLBACK_MODEL = "models/props_c17/FurnitureTable001a.mdl"
local TEST_MARKER = "glua_sfz_test_piano"
local pianosByPlayer = setmetatable({}, {__mode = "k"})

local function report(recipient, message)
    if IsValid(recipient) and recipient:IsPlayer() then
        recipient:ChatPrint(message)
    else
        print("[glua-sfz test] " .. message)
    end
end

local function resolvePlayer(caller, args)
    if IsValid(caller) and caller:IsPlayer() then
        if not caller:IsAdmin() then
            report(caller, "You must be an admin to spawn a test piano.")
            return nil
        end

        return caller, args[1]
    end

    local index = tonumber(args[1])
    local target = index and Entity(math.floor(index)) or nil
    if not IsValid(target) or not target:IsPlayer() then
        report(NULL, "Usage from server console: sfz_spawn_piano <player_entity_index> [model]")
        return nil
    end

    return target, args[2]
end

local function removePlayersPiano(ply)
    local piano = pianosByPlayer[ply]
    pianosByPlayer[ply] = nil
    if not IsValid(piano) then return end

    if SFZ and SFZ.Network and SFZ.Network.ClearPerformer then
        SFZ.Network.ClearPerformer(piano, ply)
    end

    piano:Remove()
end

concommand.Add("sfz_spawn_piano", function(caller, _, args)
    if not SFZ or not SFZ.Network or not isfunction(SFZ.Network.SetPerformer) then
        report(caller, "glua-sfz server networking is not loaded.")
        return
    end

    local performer, requestedModel = resolvePlayer(caller, args)
    if not IsValid(performer) then return end

    local trace = performer:GetEyeTrace()
    if not trace.Hit or trace.HitSky then
        report(caller, "Your eye trace did not hit a usable surface.")
        return
    end

    local model = requestedModel and requestedModel ~= "" and requestedModel or DEFAULT_MODEL
    if not util.IsValidModel(model) then
        if model ~= DEFAULT_MODEL then
            report(caller, "Invalid model '" .. tostring(model) .. "'; trying the default piano model.")
        end
        model = DEFAULT_MODEL
    end

    if not util.IsValidModel(model) then
        model = FALLBACK_MODEL
        report(caller, "Piano model is not mounted; using a table placeholder. Install a piano model to change its appearance.")
    end

    if not util.IsValidModel(model) then
        report(caller, "Neither the piano model nor the fallback model is available on this server.")
        return
    end

    removePlayersPiano(performer)

    local piano = ents.Create("prop_dynamic")
    if not IsValid(piano) then
        report(caller, "Could not create prop_dynamic.")
        return
    end

    local position = trace.HitPos + (trace.HitNormal * 2)
    local angles = Angle(0, performer:EyeAngles().y, 0)

    piano:SetModel(model)
    piano:SetPos(position)
    piano:SetAngles(angles)
    piano:Spawn()
    piano:Activate()
    piano:SetSolid(SOLID_VPHYSICS)
    piano:SetNW2Bool(TEST_MARKER, true)
    piano:SetNW2Entity("glua_sfz_test_owner", performer)

    -- follow the prop it was placed on, but never the world or a player
    local target = trace.Entity
    if IsValid(target) and target ~= game.GetWorld() and not target:IsPlayer() then
        local localPosition = target:WorldToLocal(position)
        local localAngles = target:WorldToLocalAngles(angles)
        piano:SetParent(target)
        piano:SetLocalPos(localPosition)
        piano:SetLocalAngles(localAngles)
    end

    local assigned, err = SFZ.Network.SetPerformer(piano, performer)
    if not assigned then
        piano:Remove()
        report(caller, "Could not assign performer: " .. tostring(err))
        return
    end

    pianosByPlayer[performer] = piano

    report(caller, string.format(
        "Spawned test piano (entity %d) for %s. Clients with the Moonlight soundfont will bind automatically.",
        piano:EntIndex(),
        performer:Nick()
    ))
end)

concommand.Add("sfz_remove_piano", function(caller, _, args)
    local performer = IsValid(caller) and caller:IsPlayer() and caller or nil

    if not performer and args[1] then
        local target = Entity(tonumber(args[1]) or -1)
        if IsValid(target) and target:IsPlayer() then
            performer = target
        end
    end

    if not IsValid(performer) then
        report(caller, "Usage: sfz_remove_piano (player console) or sfz_remove_piano <player_entity_index> (server console).")
        return
    end

    if IsValid(caller) and caller:IsPlayer() and not caller:IsAdmin() then
        report(caller, "You must be an admin to remove a test piano.")
        return
    end

    removePlayersPiano(performer)
    report(caller, "Removed " .. performer:Nick() .. "'s test piano, if one existed.")
end)

hook.Add("PlayerDisconnected", "glua_sfz_test_piano_cleanup", function(ply)
    removePlayersPiano(ply)
end)
