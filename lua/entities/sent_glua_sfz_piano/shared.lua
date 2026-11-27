ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Moonlight Grand Piano"
ENT.Category = "Music"
ENT.Spawnable = true
ENT.AdminOnly = false
ENT.RenderGroup = RENDERGROUP_BOTH
ENT.AutomaticFrameAdvance = true

ENT.BenchModel = "models/sfz_piano/piano_prop1_bench.mdl"

-- The bench sits just beyond the piano's local +X edge; adjust this for differently oriented models.
ENT.BenchForwardOffset = -52
ENT.BenchRightOffset = -50
ENT.BenchHeightOffset = 0
ENT.BenchYawOffset = 90

-- Release the performer if they die or move beyond this distance.
ENT.PerformerRange = 240
