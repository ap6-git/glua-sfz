AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/sfz_piano/sfz_piano.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self.NextCrashSound = 0

    local physics = self:GetPhysicsObject()
    if IsValid(physics) then
        self:SetMoveType(MOVETYPE_VPHYSICS)
        self:SetSolid(SOLID_VPHYSICS)
        physics:EnableMotion(false)
        physics:Sleep()
    else
        self:SetMoveType(MOVETYPE_NONE)
        self:SetSolid(SOLID_BBOX)
        self:SetCollisionBounds(self:OBBMins(), self:OBBMaxs())
    end

    self:CreateBench()
    self.ServerMIDIEnabled = false
    self.ServerMIDIPlaylist = nil
    self.ServerMIDIPlaylistIndex = nil
    self:SetNWBool("glua_sfz_server_playback", false)
    self.NextPerformerCheck = CurTime() + 0.5

    timer.Simple(0, function()
        if IsValid(self) and SFZ and SFZ.Autoplay and SFZ.Autoplay.AutoStartPiano then
            local started, err = SFZ.Autoplay.AutoStartPiano(self)
            if started == false and err then
                ErrorNoHalt("[glua-sfz] Automatic piano autoplay: " .. tostring(err) .. "\n")
            end
        end
    end)
end

function ENT:PhysicsCollide(data, physicsObject)
    -- Use relative impact speed; either object's velocity alone can make a soft contact look severe.
    if data.Speed < 300 or CurTime() < self.NextCrashSound then return end

    self.NextCrashSound = CurTime() + 1
    self:EmitSound("glua_sfz/pianocrash.wav", 115, 100, 2, CHAN_BODY)
end

function ENT:CreateBench()
    if not util.IsValidModel(self.BenchModel) then
        ErrorNoHalt("[glua-sfz piano] Missing bench model: " .. tostring(self.BenchModel) .. "\n")
        return
    end

    local pianoMins = self:OBBMins()
    local pianoMaxs = self:OBBMaxs()
    local localAngles = Angle(0, self.BenchYawOffset, 0)

    local bench = ents.Create("prop_dynamic")
    if not IsValid(bench) then return end

    bench:SetModel(self.BenchModel)
    bench:SetPos(self:GetPos())
    bench:SetAngles(self:GetAngles())
    bench:Spawn()
    bench:Activate()

    local benchMins = bench:OBBMins()
    local localPosition = Vector(
        pianoMaxs.x - benchMins.x + self.BenchForwardOffset,
        ((pianoMins.y + pianoMaxs.y) * 0.5) + self.BenchRightOffset,
        pianoMins.z - benchMins.z + self.BenchHeightOffset
    )

    bench:SetParent(self)
    bench:SetLocalPos(localPosition)
    bench:SetLocalAngles(localAngles)
    bench:SetMoveType(MOVETYPE_NONE)
    bench:SetSolid(SOLID_NONE)

    self.Bench = bench

    local seat = ents.Create("prop_vehicle_prisoner_pod")
    if not IsValid(seat) then return end

    seat:SetModel("models/nova/airboat_seat.mdl")
    seat:SetKeyValue("vehiclescript", "scripts/vehicles/prisoner_pod.txt")
    seat:SetKeyValue("limitview", "0")

    seat:SetPos(bench:LocalToWorld(Vector(0, 0, bench:OBBMaxs().z-5)))
    seat:SetAngles(bench:LocalToWorldAngles(Angle(0,-90,0)))

    seat:Spawn()
    seat:Activate()
    seat:SetNoDraw(true)

    seat:SetParent(bench)

    seat.Piano = self
    self.BenchSeat = seat
    self:DeleteOnRemove(seat)
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end

    if not SFZ or not SFZ.Network or not SFZ.Autoplay then
        activator:ChatPrint("The glua-sfz piano library is not loaded on this server.")
        return
    end

    local currentPerformer = SFZ.Network.GetPerformer(self)
    if currentPerformer == activator then
        SFZ.Network.ClearPerformer(self, activator)
        if activator:InVehicle() then
            activator:ExitVehicle()
        end
        activator:ChatPrint("You stopped playing the piano.")
        return
    end

    if IsValid(currentPerformer) then
        activator:ChatPrint("This piano is currently being played by " .. currentPerformer:Nick() .. ".")
        return
    end

    if not SFZ.Autoplay.OpenMenu(activator, self) then
        activator:ChatPrint("Move closer to the piano to interact with it.")
    end
end

function ENT:Think()
    self:NextThink(CurTime() + 0.25)

    if CurTime() < self.NextPerformerCheck then return true end
    self.NextPerformerCheck = CurTime() + 0.5

    local performer = SFZ and SFZ.Network and SFZ.Network.GetPerformer(self)
    if not IsValid(performer) then return true end

    local seat = self.BenchSeat
    local outOfRange = performer:GetPos():DistToSqr(self:GetPos()) > self.PerformerRange ^ 2
    local seated = IsValid(seat) and performer:InVehicle() and performer:GetVehicle() == seat

    -- Leaving the bench ends the performance.
    if performer:Alive() and not outOfRange and seated then return true end

    SFZ.Network.ClearPerformer(self, performer)

    if IsValid(performer) then
        if performer:InVehicle() and performer:GetVehicle() == seat then
            performer:ExitVehicle()
        end
        performer:ChatPrint("You are no longer controlling the piano.")
    end

    return true
end

function ENT:OnRemove()
    if SFZ and SFZ.Autoplay and SFZ.Autoplay.Stop then
        SFZ.Autoplay.Stop(self)
    end

    if SFZ and SFZ.Network and SFZ.Network.ClearPerformer then
        SFZ.Network.ClearPerformer(self)
    end

    if IsValid(self.Bench) then
        self.Bench:Remove()
    end
end

function ENT:SpawnFunction(ply, trace, className)
    if not trace.Hit or trace.HitSky then return end

    local piano = ents.Create(className)
    if not IsValid(piano) then return end

    piano:SetAngles(Angle(0, ply:EyeAngles().y + 180, 0))
    piano:Spawn()
    piano:Activate()

    local mins = piano:OBBMins()
    piano:SetPos(trace.HitPos - Vector(0, 0, mins.z))

    return piano
end

hook.Add("PlayerLeaveVehicle", "GLUASFZ_PianoSeatRelease", function(ply, vehicle)
    if not IsValid(vehicle) or not IsValid(vehicle.Piano) then return end

    local piano = vehicle.Piano
    if SFZ and SFZ.Network and SFZ.Network.GetPerformer(piano) == ply then
        SFZ.Network.ClearPerformer(piano, ply)
        ply:ChatPrint("You left the piano bench and stopped playing.")
    end
end)

hook.Add("PlayerUse", "GLUASFZ_PianoSeatUse", function(ply, ent)
    if not IsValid(ent) or ent:GetClass() ~= "prop_vehicle_prisoner_pod" or not IsValid(ent.Piano) then
        return
    end

    ent.Piano:Use(ply, ply, USE_ON, 1)

    return false
end)
