-- demo.lua：自动化演示/截图模式（环境变量 CUBECRAFT_DEMO 指定模式）
-- 仅用于开发与验证：menu / play / mine / torch / inv2 / inv3 / drops / dead / overview
local Config = scriptImport("scripts/config.lua")
local B = scriptImport("scripts/blocks.lua")
local Recipes = scriptImport("scripts/recipes.lua")
local Drops = scriptImport("scripts/drops.lua")

local Demo = {}
local SEED = 20261231

local function round(v) return math.floor(v + 0.5) end

local function findRecipe(id)
    for _, rec in ipairs(Recipes.LIST) do
        if rec.id == id then return rec end
    end
    return nil
end

local function setSky(S, phase, day)
    S.sky.phase = phase
    if day then S.sky.day = day end
    S.sky:compute(0)
    S.sky:applyVisuals()
end

local function fillHotbar(S)
    local inv = S.inv
    inv.slots[1] = { id = "wooden_pickaxe", count = 1 }
    inv.slots[2] = { id = "oak_planks", count = 24 }
    inv.slots[3] = { id = "cobblestone", count = 32 }
    inv.slots[4] = { id = "torch", count = 12 }
    inv.slots[5] = { id = "oak_log", count = 8 }
    inv.slots[6] = { id = "coal", count = 6 }
    inv.slots[7] = { id = "wooden_axe", count = 1 }
    inv.slots[8] = { id = "crafting_table", count = 1 }
    inv.slots[9] = { id = "sand", count = 16 }
    -- 背包主区
    inv.slots[10] = { id = "grass_block", count = 10 }
    inv.slots[11] = { id = "dirt", count = 24 }
    inv.slots[12] = { id = "oak_leaves", count = 16 }
    inv.slots[13] = { id = "stick", count = 12 }
    inv.slots[14] = { id = "wooden_sword", count = 1 }
    inv.slots[15] = { id = "wooden_shovel", count = 1 }
    inv.slots[16] = { id = "wooden_hoe", count = 1 }
    inv.slots[17] = { id = "apple", count = 2 }
    inv.slots[18] = { id = "stone", count = 20 }
    inv.selected = 1
end

-- 在玩家前方放置若干方块（dx/dz 为相对偏移，y 取该列地表）
local function putOnGround(S, dx, dz, id, lift)
    local p, world = S.player, S.world
    local bx, bz = math.floor(p.x + dx), math.floor(p.z + dz)
    local gy = world:topSolidY(bx, bz)
    local y = gy + (lift or 0)
    if bx < 1 or bx >= Config.WORLD.NX - 1 or bz < 1 or bz >= Config.WORLD.NZ - 1 then return nil end
    local cur = world:get(bx, y, bz)
    if cur ~= 0 and cur ~= B.SHORT_GRASS and cur ~= B.TALL_GRASS_BOTTOM and cur ~= B.TALL_GRASS_TOP then
        return nil
    end
    world:set(bx, y, bz, id)
    return bx, y, bz
end

local function aimAtBlock(S, x, y, z)
    local p = S.player
    local ex, ey, ez = p:eyePosition()
    local dx, dy, dz = x + 0.5 - ex, y + 0.5 - ey, z + 0.5 - ez
    p.yaw = math.deg(math.atan(dz, dx))
    p.pitch = math.deg(math.atan(dy, math.sqrt(dx * dx + dz * dz)))
    p:syncCamera(0, true)
end

local function forwardDelta(S, dist)
    local r = math.rad(S.player.yaw)
    return math.cos(r) * dist, math.sin(r) * dist
end

function Demo.apply(mode, S)
    local d = { mode = mode, frames = 0 }

    if mode == "menu" then
        return d
    end

    if mode == "overview" then
        S.startGameWithSeed(SEED)
        S.state = "spectate"
        Game.setCursorMode("normal")
        setSky(S, 0.135, 1)
        local a = S.world.spawn
        d.update = function(S2, dt)
            d.frames = d.frames + 1
            local ang = 0.55 + (d.frames * dt) * 0.035
            local r, h = 25.0, 17.0
            local cx, cz = a.x + math.cos(ang) * r, a.z + math.sin(ang) * r
            local cy = a.y + h
            local yaw = math.deg(math.atan(a.z - cz, a.x - cx))
            local pitch = math.deg(math.atan(a.y + 1.0 - cy, math.sqrt((a.x - cx) ^ 2 + (a.z - cz) ^ 2)))
            Camera.setPose(cx, cy, cz, yaw, pitch)
            Camera.setFov(62.0)
            setSky(S2, 0.135, 1)
        end
        return d
    end

    -- 其余模式都先开始一局游戏
    S.startGameWithSeed(SEED)
    local inv = S.inv

    if mode == "play" then
        fillHotbar(S)
        setSky(S, 0.105, 1)
        S.hintTimer = 9.0
        S.toast = "第 1 天 · 先砍树制作工作台，再找煤矿做火把"
        S.toastTimer = 6.0
        return d
    end

    if mode == "mine" or mode == "place" then
        fillHotbar(S)
        inv.selected = (mode == "mine") and 1 or 2
        setSky(S, 0.105, 1)
        S.hintTimer = 0.0
        -- 在面前摆一组方块：煤矿石、橡木、工作台、火把、圆石
        local fx, fz = forwardDelta(S, 3.0)
        local lx, lz = forwardDelta(S, 1.0)
        local rx, rz = -fz, fx
        local coalX, coalY, coalZ = putOnGround(S, fx, fz, B.COAL_ORE)
        local ox, oz = round(fx - rx * 1.6), round(fz - rz * 1.6)
        putOnGround(S, ox, oz, B.OAK_LOG)
        local tx, tz = round(fx + rx * 1.6), round(fz + rz * 1.6)
        local ctX, ctY, ctZ = putOnGround(S, tx, tz, B.CRAFTING_TABLE)
        putOnGround(S, round(fx + lx * 0.2), round(fz + lz * 0.2), B.GRASS_BLOCK)
        -- 几支火把与沙子、石头
        putOnGround(S, round(lx * 2.4 - rx * 1.2), round(lz * 2.4 - rz * 1.2), B.TORCH)
        local sx, sz = round(fx + rx * 0.2 + lx * 1.8), round(fz + rz * 0.2 + lz * 1.8)
        putOnGround(S, sx, sz, B.SAND)
        putOnGround(S, round(sx + rx), round(sz + rz), B.COBBLE)
        S.buildMeshes(S.world)
        if mode == "mine" and coalX then
            aimAtBlock(S, coalX, coalY, coalZ)
            S.demoForceMiningProgress = 0.58
            S.targetName = nil
        else
            S.computeTarget()
            S.toast = "右键放置方块 · 左键挖掘"
            S.toastTimer = 6.0
        end
        S.sky.lightKey = ""
        return d
    end

    if mode == "torch" or mode == "night" then
        fillHotbar(S)
        inv.selected = 4
        -- 在四周放置火把
        local places = { { 2.2, 0.6 }, { 3.6, -1.2 }, { 5.0, 1.4 }, { 1.2, -2.0 }, { 4.4, 3.2 }, { -0.6, 2.6 } }
        for _, off in ipairs(places) do
            local r = math.rad(S.player.yaw)
            local fx, fz = math.cos(r), math.sin(r)
            local rx, rz = -fz, fx
            local dx, dz = fx * off[1] + rx * off[2], fz * off[1] + rz * off[2]
            putOnGround(S, dx, dz, B.TORCH)
        end
        S.buildMeshes(S.world)
        S.sky.lightKey = ""
        if mode == "torch" then
            setSky(S, 0.66, 2)
            S.sky:updateLights(S.player, S.world, inv:selectedItemId(), true)
            S.toast = "火把能照亮周围的夜晚"
            S.toastTimer = 6.0
        else
            setSky(S, 0.70, 2)
            inv.selected = 1
            S.hintTimer = 0.0
        end
        return d
    end

    if mode == "inv2" or mode == "inv3" then
        fillHotbar(S)
        setSky(S, 0.105, 1)
        S.hintTimer = 0.0
        S.openInventory(mode == "inv2" and 2 or 3)
        local ok, msg
        if mode == "inv2" then
            ok, msg = inv:autoFillRecipe(findRecipe("torch"))
        else
            ok, msg = inv:autoFillRecipe(findRecipe("wooden_pickaxe"))
        end
        inv.recipeMsg = msg
        inv.recipeMsgOk = ok
        inv.recipeMsgTimer = 3.0
        log("[demo] " .. mode .. " autofill ok=" .. tostring(ok) .. " msg=" .. tostring(msg))
        return d
    end

    if mode == "drops" then
        fillHotbar(S)
        setSky(S, 0.105, 1)
        S.hintTimer = 0.0
        S.toast = "走近掉落物即可自动拾取"
        S.toastTimer = 6.0
        local r = math.rad(S.player.yaw)
        local fx, fz = math.cos(r), math.sin(r)
        local rx, rz = -fz, fx
        local list = { { "oak_log", 2 }, { "coal", 3 }, { "grass_block", 4 }, { "apple", 1 }, { "cobblestone", 6 }, { "torch", 4 }, { "stick", 5 } }
        for i, it in ipairs(list) do
            local dist = 3.6 + (i % 3) * 0.45
            local side = ((i % 2 == 0) and 1 or -1) * (0.6 + 0.35 * (i - 1))
            local dx, dz = fx * dist + rx * side, fz * dist + rz * side
            local bx, bz = math.floor(S.player.x + dx), math.floor(S.player.z + dz)
            local gy = S.world:topSolidY(bx, bz)
            -- 直接落在地表，快速静止
            Drops.spawn(S.drops, S.player.x + dx, gy + 0.25, S.player.z + dz, it[1], it[2], { vx = 0, vy = 0, vz = 0 })
        end
        return d
    end

    if mode == "dead" then
        fillHotbar(S)
        setSky(S, 0.60, 2)
        S.hintTimer = 0.0
        S.player.stats.blocksMined = 37
        S.player.stats.blocksPlaced = 14
        S.player.stats.distance = 186.4
        S.player:damage(20, "fall")
        return d
    end

    return d
end

return Demo
