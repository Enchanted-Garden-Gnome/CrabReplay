-- Pictures of the symbols that float in the portals, which the game only has as 3D models. Off-screen.
-- PICS=folder: where the pictures go. Also takes screenshots of real portals with every reward, to compare.
local drive = require("drive")
local valid = drive.valid
local NAMES = { "Anvil_Temp", "Boss", "CrabIsland", "Critical", "Damage", "DoubleReward", "Economy", "Elemental", "Elite", "Greed", "Health", "Loop", "Luck", "NewRun", "Parkour", "Random", "Relic", "Shop", "Skill", "Speed", "Spiked", "Upgrade" }
local function load(path)
    local full = path .. "." .. path:match("[^/]+$")
    local o = StaticFindObject(full)
    if not valid(o) then pcall(LoadAsset, path) o = StaticFindObject(full) end
    return o
end
local lib = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
local model, camera, extent
local function setup(name)
    local world = drive.pc():GetWorld()
    local mesh = load("/Game/Geometry/Placeholder/Icon/S_Icon_" .. name)
    if not valid(mesh) then drive.log("no model %s", name) return end
    local at = { X = 0, Y = 0, Z = 60000 }
    if not model then
        model = world:SpawnActor(StaticFindObject("/Script/Engine.StaticMeshActor"), at, { Pitch = 0, Yaw = 0, Roll = 0 })
        model.StaticMeshComponent:SetMobility(2)
        camera = world:SpawnActor(StaticFindObject("/Script/Engine.SceneCapture2D"), at, { Pitch = 0, Yaw = 0, Roll = 0 })
        local c = camera.CaptureComponent2D
        c.bCaptureEveryFrame, c.bCaptureOnMovement = false, false
        c.PrimitiveRenderMode = 2
        c.ProjectionType = 1
        c:ShowOnlyActorComponents(model, false)
    end
    model.StaticMeshComponent:SetStaticMesh(mesh)
    local b = mesh:GetBounds()
    extent = math.max(b.BoxExtent.X, b.BoxExtent.Y, b.BoxExtent.Z)
    local mat = mesh:GetMaterial(0)
    drive.log("MODEL %s extent %.0f %.0f %.0f origin %.0f %.0f %.0f material %s", name, b.BoxExtent.X, b.BoxExtent.Y, b.BoxExtent.Z, b.Origin.X, b.Origin.Y, b.Origin.Z, valid(mat) and mat:GetFName():ToString() or "nil")
    model:K2_SetActorLocation({ X = -b.Origin.X, Y = -b.Origin.Y, Z = 60000 - b.Origin.Z }, false, {}, true)
end
local function photo(name)
    local world, c = drive.pc():GetWorld(), camera.CaptureComponent2D
    c.OrthoWidth = extent * 2.15
    camera:K2_SetActorLocationAndRotation({ X = 1000, Y = 0, Z = 60000 }, { Pitch = 0, Yaw = 180, Roll = 0 }, false, {}, true)
    -- the outline (0: what is empty, in the alpha channel) and which way the surface faces (6: red = to the camera)
    for _, source in ipairs{ 0, 6 } do
        local target = lib:CreateRenderTarget2D(world, 512, 512, 2, { R = 0, G = 0, B = 0, A = 1 }, false)
        c.CaptureSource, c.TextureTarget = source, target
        c:CaptureScene()
        lib:ExportRenderTarget(world, target, drive.options.PICS, string.format("%s_%d.png", name, source))
    end
end
local real
local function portals() real = {} for _, p in ipairs(drive.all("CrabPortal")) do if p:HasAuthority() then real[#real + 1] = p end end return real end
drive.run{
    { "lobby", drive.inLobby, 90 }, { "settle", function(t) return t >= 2 end },
    { "models", function(t)
        local i = math.floor(t) + 1
        local name = NAMES[i]
        if not name then return true end
        if t % 1 == 0 then setup(name) else photo(name) end
    end, 40 },
    { "run", drive.newRun },
    { "island 1", function(t) drive.protect() return drive.gs() and drive.gs().CurrentIsland == 1 and drive.isStarted() and t >= 2 end, 40 },
    { "clear", drive.clearIsland, 60 },
    { "loot", function(t) drive.protect() if t % 2 == 1 then drive.pawn():ServerAutoLoot() end return t > 3 and #portals() > 1 end, 30 },
    { "real portals", function(t)
        drive.protect()
        local round, phase = math.floor(t / 2), t % 2
        if round * #real >= 18 then return true end
        if phase == 0 then
            for n, p in ipairs(real) do
                p.PortalInfo.RewardLootPool = round * #real + n
                p:OnRep_PortalInfo()
                drive.log("round %d portal %d pool %d", round, n, round * #real + n)
            end
            local o = real[math.ceil(#real / 2)]
            local l, f = o:K2_GetActorLocation(), o:GetActorForwardVector()
            drive.pawn():K2_SetActorLocation({ X = l.X + f.X * 1500, Y = l.Y + f.Y * 1500, Z = l.Z + 100 }, false, {}, true)
            drive.pc():SetControlRotation({ Pitch = 0, Yaw = math.deg(math.atan(-f.Y, -f.X)), Roll = 0 })
        elseif phase == 1.5 then
            for n, p in ipairs(real) do drive.log("TINT pool %d: %.3f %.3f %.3f", p.PortalInfo.RewardLootPool, p.Tint.R, p.Tint.G, p.Tint.B) end
            drive.shot("real" .. round) end
    end, 30 },
    { "done", function() drive.check(true, "pictures taken") return true end },
}
