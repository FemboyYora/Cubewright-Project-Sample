-- main.lua：场景入口、状态机与玩法调度
local Config = scriptImport("scripts/config.lua")
local B = scriptImport("scripts/blocks.lua")
local Items = scriptImport("scripts/items.lua")
local Recipes = scriptImport("scripts/recipes.lua")
local World = scriptImport("scripts/world.lua")
local Mesher = scriptImport("scripts/mesher.lua")
local Player = scriptImport("scripts/player.lua")
local Inv = scriptImport("scripts/inventory.lua")
local Drops = scriptImport("scripts/drops.lua")
local Sky = scriptImport("scripts/sky.lua")
local Audio = scriptImport("scripts/audio.lua")
local HUD = scriptImport("scripts/hud.lua")
local InvUI = scriptImport("scripts/inventory_ui.lua")
local MenuUI = scriptImport("scripts/menu_ui.lua")

local P = Config.PLAYER
local W = Config.WORLD

local S = {
    state = "menu",          -- menu / playing / dead
    invOpen = false,
    uiTime = 0,
    meshState = {},
    meshRev = 0,
    world = nil,
    sky = nil,
    player = nil,
    inv = nil,
    drops = {},
    target = nil,
    targetName = nil,
    targetHint = nil,
    targetMult = 1.0,
    mining = { key = nil, progress = 0.0, cooldown = 0.0 },
    selectedName = nil,
    selectedNameTimer = 0.0,
    toast = nil,
    toastTimer = 0.0,
    hintTimer = 0.0,
    prevLeft = false,
    prevRight = false,
    lastWPress = -100.0,
    doubleSprint = false,
    suppressClickUntil = 0.0,
    lookLockUntil = 0.0,
    lastFullMsg = -100.0,
    wasNight = false,
    runCounter = 0,
    menuAngle = 0.62,
    menuAnchor = nil,
    menuRadius = 15.5,
    menuHeight = 7.2,
    demoForceMiningProgress = nil,
    demo = nil,
}

-- ============================================================================
-- 基础辅助
-- ============================================================================
local function setToast(msg, dur)
    S.toast = msg
    S.toastTimer = dur or Config.GAME.TOAST_TIME
end

-- 重建世界网格（卸载旧模型 -> 构建新模型 -> 扫描火把）
local function buildMeshes(world)
    if S.meshState and S.meshState.models then
        Mesher.destroy(S.meshState.models)
    end
    S.meshState = { rev = S.meshRev or 0 }
    Mesher.rebuild(world, S.meshState)
    S.meshRev = S.meshState.rev
    world:scanTorches()
    return S.meshState
end

local function dropNearPlayerList(list)
    local p = S.player
    if not p or not list then return end
    local yawRad = math.rad(p.yaw)
    local fx, fz = math.cos(yawRad), math.sin(yawRad)
    for i, d in ipairs(list) do
        Drops.spawn(S.drops, p.x + fx * 0.8 + (i - 1) * 0.12, p.y + 1.15, p.z + fz * 0.8,
            d.id, d.count, { vx = fx * 1.4, vy = 1.6, vz = fz * 1.4 })
    end
end

-- ============================================================================
-- 菜单相机与入口
-- ============================================================================
local function updateMenuCamera(dt)
    S.menuAngle = S.menuAngle + (dt or 0) * 0.030
    local a = S.menuAnchor
    local r = S.menuRadius
    local cx = a.x + math.cos(S.menuAngle) * r
    local cz = a.z + math.sin(S.menuAngle) * r
    local cy = a.y + S.menuHeight
    local dx, dz = a.x - cx, a.z - cz
    local yaw = math.deg(math.atan(dz, dx))
    local pitch = math.deg(math.atan(a.y - cy, math.sqrt(dx * dx + dz * dz)))
    Camera.setPose(cx, cy, cz, yaw, pitch)
    Camera.setFov(64.0)
end

local function enterMenu()
    if S.meshState and S.meshState.models then
        Mesher.destroy(S.meshState.models)
        S.meshState.models = nil
    end
    Game.clearLights()
    S.state = "menu"
    S.invOpen = false
    S.player = nil
    S.inv = nil
    S.drops = {}
    S.target = nil
    S.targetName = nil
    S.targetHint = nil
    S.mining = { key = nil, progress = 0.0, cooldown = 0.0 }
    S.demoForceMiningProgress = nil

    -- 固定种子的展示世界作为主菜单实时 3D 背景
    S.world = World.new(W.SPAWN_SEED)
    buildMeshes(S.world)
    S.sky = Sky.new()
    S.sky:setMenuNoon()
    S.sky:compute(0)
    S.sky:applyVisuals()
    S.sky:updateLights(nil, nil, nil, false)

    S.menuAngle = 0.62
    S.menuAnchor = { x = S.world.spawn.x - 1.5, y = S.world.spawn.y + 1.8, z = S.world.spawn.z + 0.8 }
    updateMenuCamera(0)

    Game.setGameplayMode(true)
    Game.setCursorMode("normal")
    Audio.music("menu")
    log(string.format("[方块世界] 主菜单就绪 · 展示世界 seed=%d · 网格 %.0fms / %d 面", S.world.seed, S.meshState.buildMs or 0, S.meshState.quads or 0))
end

-- ============================================================================
-- 开局 / 重生 / 死亡
-- ============================================================================
local function startGameWithSeed(seed)
    if S.meshState and S.meshState.models then
        Mesher.destroy(S.meshState.models)
        S.meshState.models = nil
    end
    Game.clearLights()
    S.state = "playing"
    S.invOpen = false
    S.demoForceMiningProgress = nil

    local t0 = os.clock()
    S.world = World.new(seed)
    local t1 = os.clock()
    local ms = buildMeshes(S.world)
    local t2 = os.clock()

    S.sky = Sky.new()
    S.sky:compute(0)
    S.sky:applyVisuals()
    S.inv = Inv.new()
    S.player = Player.new(S.world)
    S.drops = {}
    S.target = nil
    S.targetName = nil
    S.targetHint = nil
    S.targetMult = 1.0
    S.mining = { key = nil, progress = 0.0, cooldown = 0.0 }
    S.selectedName = nil
    S.selectedNameTimer = 0.0
    S.hintTimer = Config.GAME.HINT_TIME
    S.toast = "第 1 天 · 先砍树制作工作台，再找煤矿做火把"
    S.toastTimer = 5.0
    S.lastWPress = -100.0
    S.doubleSprint = false
    S.wasNight = false
    S.lastFullMsg = -100.0
    S.suppressClickUntil = S.uiTime + 0.25
    S.lookLockUntil = S.uiTime + 0.20

    Game.setGameplayMode(true)
    Game.setCursorMode("captured")
    S.sky:updateLights(S.player, S.world, S.inv:selectedItemId(), true)
    Audio.music("day")

    log(string.format("[方块世界] 新世界 seed=%d · 生成 %.0fms · 网格 %.0fms (%d 面/%d 模型) · 树 %d · 煤 %d · 出生点 (%.1f, %.1f, %.1f) 朝向 %.0f°",
        seed, (t1 - t0) * 1000, (t2 - t1) * 1000, ms.quads or 0, #(ms.models or {}),
        S.world.stats.trees, S.world.stats.coal, S.world.spawn.x, S.world.spawn.y, S.world.spawn.z, S.world.spawn.yaw))
end

local function startGame()
    S.runCounter = S.runCounter + 1
    local seed = (os.time() + math.floor(os.clock() * 100000) + S.runCounter * 7919) % 2147483647
    if seed <= 0 then seed = seed + 2147483646 end
    startGameWithSeed(seed)
end

local function enterDead()
    S.state = "dead"
    S.invOpen = false
    S.target = nil
    S.targetName = nil
    S.targetHint = nil
    S.mining.progress = 0.0
    S.mining.key = nil
    Game.setCursorMode("normal")
    Audio.stopMusic()
    log(string.format("[方块世界] 玩家死亡：原因=%s 天数=%d 挖掘=%d 种子=%d",
        tostring(S.player.lastDamageCause), S.sky.day, S.player.stats.blocksMined, S.world.seed))
end

local function respawnPlayer()
    if not S.player or not S.world then return end
    S.player:respawn(S.world.spawn.yaw)
    S.state = "playing"
    S.invOpen = false
    S.target = nil
    S.targetName = nil
    S.targetHint = nil
    S.mining = { key = nil, progress = 0.0, cooldown = 0.0 }
    S.hintTimer = 0
    S.suppressClickUntil = S.uiTime + 0.25
    S.lookLockUntil = S.uiTime + 0.20
    S.wasNight = S.sky.isNight
    S.sky.lightKey = ""
    Game.setCursorMode("captured")
    setToast("你在出生点重生了 · 生命值已恢复", 3.0)
    Audio.play("pop", 0.6)
    Audio.music(S.sky.isNight and "night" or "day")
    log("[方块世界] 玩家已在出生点重生")
end

local function quitToEngine()
    if S.meshState and S.meshState.models then
        Mesher.destroy(S.meshState.models)
        S.meshState.models = nil
    end
    Game.clearLights()
    Audio.stopAll()
    Game.setCursorMode("normal")
    Game.setGameplayMode(false)
    UI.clear()
    log("[方块世界] 退出到 Cubewright 主菜单")
    Game.exitToMainMenu()
end

-- ============================================================================
-- 目标选取 / 挖掘 / 放置 / 进食
-- ============================================================================
local function computeTarget()
    local p = S.player
    if not p or not p.alive then S.target = nil; S.targetName = nil; S.targetHint = nil; return nil end
    local yawR, pitchR = math.rad(p.yaw), math.rad(p.pitch)
    local dx = math.cos(yawR) * math.cos(pitchR)
    local dy = math.sin(pitchR)
    local dz = math.sin(yawR) * math.cos(pitchR)
    local ex, ey, ez = p:eyePosition()
    local hit = S.world:raycast(ex, ey, ez, dx, dy, dz, P.REACH)
    S.target = hit
    if hit then
        local def = B.def(hit.id)
        S.targetName = def and def.name or "?"
        local selId = S.inv:selectedItemId()
        local mult, matched = Items.miningMultiplier(selId, def.category)
        S.targetMult = mult
        if not def.breakable then
            S.targetHint = "· 无法破坏"
        elseif matched then
            S.targetHint = string.format("· %s ×%.1f", Items.name(selId), mult)
        else
            S.targetHint = nil
        end
    else
        S.targetName = nil
        S.targetHint = nil
        S.targetMult = 1.0
    end
    return hit
end

local function onSelectedChanged()
    local id = S.inv:selectedItemId()
    S.selectedName = id and Items.name(id) or "空手"
    S.selectedNameTimer = 1.8
end

local function breakTarget(hit)
    local world = S.world
    local id, def = hit.id, B.def(hit.id)
    if not def or not def.breakable then return end
    local x, y, z = hit.x, hit.y, hit.z
    -- 高草丛上下两格一起处理
    if id == B.TALL_GRASS_BOTTOM then
        world:set(x, y + 1, z, 0)
    elseif id == B.TALL_GRASS_TOP then
        world:set(x, y - 1, z, 0)
    end
    world:set(x, y, z, 0)
    S.player.stats.blocksMined = S.player.stats.blocksMined + 1

    -- 失去支撑的依附物（火把、草）掉落
    local aboveId = world:get(x, y + 1, z)
    local adef = B.def(aboveId)
    if aboveId ~= 0 and adef and (aboveId == B.TORCH or aboveId == B.SHORT_GRASS or aboveId == B.TALL_GRASS_BOTTOM) then
        if aboveId == B.TALL_GRASS_BOTTOM then world:set(x, y + 2, z, 0) end
        world:set(x, y + 1, z, 0)
        if adef.drops then Drops.spawnBlockDrops(S.drops, adef, x, y + 1, z) end
    end

    if def.drops then
        Drops.spawnBlockDrops(S.drops, def, x, y, z)
    end
    local snd = def.sound or "dirt"
    Audio.play("break_" .. snd, 0.74)
    buildMeshes(world)
end

local function blockOverlapsPlayer(px, py, pz)
    local p = S.player
    local hw = P.HALF_W
    return (px + 1 > p.x - hw + 0.001) and (px < p.x + hw - 0.001)
       and (pz + 1 > p.z - hw + 0.001) and (pz < p.z + hw - 0.001)
       and (py + 1 > p.y + 0.001) and (py < p.y + P.HEIGHT - 0.001)
end

local function tryPlaceBlock(itemId, hit)
    local idef = Items.def(itemId)
    if not idef or not idef.block then return false end
    local world = S.world
    local bid = idef.block
    local bdef = B.def(bid)
    local px, py, pz = hit.prevX, hit.prevY, hit.prevZ
    if px < 0 or px >= W.NX or pz < 0 or pz >= W.NZ or py < 0 or py >= W.NY then return false end
    local cur = world:get(px, py, pz)
    local cdef = B.def(cur)
    if not (cur == 0 or (cdef and cdef.replaceableByPlace)) then return false end
    if bdef.solid and blockOverlapsPlayer(px, py, pz) then
        setToast("这里放不下，会挡住自己", 1.6)
        return false
    end
    if bid == B.TORCH then
        if not B.isSolid(world:get(px, py - 1, pz)) then
            setToast("火把只能放在方块顶部", 1.8)
            Audio.play("close", 0.4)
            return false
        end
    end
    -- 替换高草丛时清理另一半
    if cur == B.TALL_GRASS_BOTTOM then
        world:set(px, py + 1, pz, 0)
    elseif cur == B.TALL_GRASS_TOP then
        world:set(px, py - 1, pz, 0)
    end
    world:set(px, py, pz, bid)

    local stack = S.inv.slots[S.inv.selected]
    if stack and stack.id == itemId then
        stack.count = stack.count - 1
        if stack.count <= 0 then S.inv.slots[S.inv.selected] = nil end
    end
    S.player.stats.blocksPlaced = S.player.stats.blocksPlaced + 1
    local snd
    if bid == B.TORCH then
        snd = "torch"
    elseif idef.sound == "stone" then
        snd = "place_stone"
    elseif idef.sound == "wood" then
        snd = "place_wood"
    elseif idef.sound == "sand" then
        snd = "place_sand"
    else
        snd = "place_dirt"
    end
    Audio.play(snd, 0.66)
    S.player:triggerSwing(6.0)
    buildMeshes(world)
    S.sky.lightKey = ""
    return true
end

local function handleEatApple(selId)
    if selId ~= "apple" then return end
    local p = S.player
    if p.health >= p.maxHealth then
        setToast("生命值已满，不需要进食", 1.6)
        return
    end
    local stack = S.inv.slots[S.inv.selected]
    if not stack or stack.id ~= "apple" then return end
    stack.count = stack.count - 1
    if stack.count <= 0 then S.inv.slots[S.inv.selected] = nil end
    p:heal(Items.def("apple").food or 4)
    Audio.play("eat", 0.72)
    p:triggerSwing(4.2)
    setToast("吃掉了苹果 · 恢复了 2 颗爱心", 1.8)
end

-- ============================================================================
-- 背包界面开关
-- ============================================================================
local function openInventory(n)
    if S.invOpen or not S.inv then return end
    S.invOpen = true
    S.inv:openCrafting(n)
    S.target = nil
    S.mining.key = nil
    S.mining.progress = 0.0
    Game.setCursorMode("normal")
    Audio.play("open", 0.5)
    S.suppressClickUntil = S.uiTime + 0.22
end

local function closeInventory()
    if not S.invOpen then return end
    local left = S.inv:collectLeftovers()
    if #left > 0 then dropNearPlayerList(left) end
    S.invOpen = false
    S.inv.recipeMsg = nil
    S.inv.recipeMsgTimer = 0
    Game.setCursorMode("captured")
    Audio.play("close", 0.48)
    S.lookLockUntil = S.uiTime + 0.18
    S.suppressClickUntil = S.uiTime + 0.20
end

local function handleClearGrid()
    local inv = S.inv
    local had = false
    for i = 1, inv.gridN * inv.gridN do
        if inv.grid[i] then had = true break end
    end
    if not had then
        inv.recipeMsg = "合成格已经是空的"
        inv.recipeMsgOk = true
        inv.recipeMsgTimer = 1.8
        return
    end
    local left = inv:returnGrid()
    if #left > 0 then
        inv.recipeMsg = "背包已满，放不回全部材料"
        inv.recipeMsgOk = false
    else
        inv.recipeMsg = "已清空合成格，材料已放回背包"
        inv.recipeMsgOk = true
    end
    inv.recipeMsgTimer = 2.2
    Audio.play("click", 0.48)
end

-- ============================================================================
-- 状态更新
-- ============================================================================
local function updateMenu(dt, edges, clicks)
    if clicks.menu_start or input.isKeyPressed("ENTER") then
        Audio.play("click", 0.55)
        startGame()
        return
    end
    if clicks.menu_exit then
        quitToEngine()
        return
    end
    updateMenuCamera(dt)
    S.sky:compute(0)
    S.sky:applyVisuals()
    S.sky:updateLights(nil, nil, nil, false)
end

local function updateInventory(dt, edges, clicks)
    local inv = S.inv
    local p = S.player
    if clicks.inv_clear then handleClearGrid() end
    if inv.recipeMsgTimer and inv.recipeMsgTimer > 0 then
        inv.recipeMsgTimer = math.max(0, inv.recipeMsgTimer - dt)
    end
    if input.isKeyPressed("E") then
        closeInventory()
    else
        p:updateTimers(dt)
        if (edges.leftClick or edges.rightClick) and S.uiTime >= S.suppressClickUntil then
            local mx, my = UI.mouseX(), UI.mouseY()
            local shift = input.isKeyDown("SHIFT") or input.isKeyDown("LEFTSHIFT") or input.isKeyDown("RIGHTSHIFT")
            local drop = InvUI.handleClick(S, mx, my, edges.leftClick and 0 or 1, shift)
            if type(drop) == "table" and drop.id then
                local yawRad = math.rad(p.yaw)
                local fx, fz = math.cos(yawRad), math.sin(yawRad)
                Drops.spawn(S.drops, p.x + fx * 0.9, p.y + p.eyeHeight - 0.25, p.z + fz * 0.9,
                    drop.id, drop.count, { vx = fx * 1.6, vy = 1.2, vz = fz * 1.6 })
            end
        end
    end
    S.target = nil
    S.targetName = nil
    S.targetHint = nil
    S.sky:compute(0)
    S.sky:applyVisuals()
    S.sky:updateLights(p, S.world, inv:selectedItemId(), true)
end

local function updatePlaying(dt, edges, clicks)
    local inv, p, world = S.inv, S.player, S.world

    if S.invOpen then
        updateInventory(dt, edges, clicks)
        return
    end

    -- E 打开随身 2×2 合成
    if input.isKeyPressed("E") then
        openInventory(2)
        S.target = nil
        S.targetName = nil
        S.targetHint = nil
        S.sky:compute(0)
        S.sky:applyVisuals()
        S.sky:updateLights(p, world, inv:selectedItemId(), true)
        return
    end

    -- 读取按键（边沿键每帧只读一次）
    local wPressed = input.isKeyPressed("W")
    local spacePressed = input.isKeyPressed("SPACE")
    local digitPressed = nil
    for i = 1, 9 do
        -- GLFW 键码：GLFW_KEY_1..GLFW_KEY_9 = 49..57（直接传数字字符串会报 Invalid key）
        if input.isKeyPressed(48 + i) then
            digitPressed = i
            break
        end
    end
    local fwd = input.isKeyDown("W") or input.isKeyDown("UP")
    local back = input.isKeyDown("S") or input.isKeyDown("DOWN")
    local left = input.isKeyDown("A") or input.isKeyDown("LEFT")
    local right = input.isKeyDown("D") or input.isKeyDown("RIGHT")
    local forward = (fwd and 1 or 0) - (back and 1 or 0)
    local strafe = (right and 1 or 0) - (left and 1 or 0)
    local sneak = input.isKeyDown("SHIFT") or input.isKeyDown("LEFTSHIFT") or input.isKeyDown("RIGHTSHIFT")
    local ctrl = input.isKeyDown("CTRL") or input.isKeyDown("LEFTCTRL") or input.isKeyDown("RIGHTCTRL")
    local jumpHeld = input.isKeyDown("SPACE")

    -- Ctrl+W 或双击 W 疾跑
    if wPressed then
        if S.uiTime - S.lastWPress <= P.DOUBLE_TAP_TIME then
            S.doubleSprint = true
        else
            S.doubleSprint = false
        end
        S.lastWPress = S.uiTime
    end
    if forward <= 0 then S.doubleSprint = false end
    local wantSprint = (ctrl or S.doubleSprint) and forward > 0 and not sneak

    local mdx, mdy = input.mouseDelta()
    if S.uiTime < S.lookLockUntil then mdx, mdy = 0, 0 end

    local inp = {
        forward = forward, strafe = strafe,
        jumpPressed = spacePressed, jumpHeld = jumpHeld, sneakHeld = sneak,
        wantSprint = wantSprint, lookDX = mdx, lookDY = mdy,
    }
    p:update(dt, inp, world)
    if not p.alive then
        enterDead()
        return
    end

    if S.hintTimer > 0 then S.hintTimer = math.max(0, S.hintTimer - dt) end

    -- 目标方块
    local hit = computeTarget()
    local key = hit and (hit.x .. "," .. hit.y .. "," .. hit.z .. "," .. hit.id) or nil
    if key ~= S.mining.key then
        S.mining.key = key
        S.mining.progress = 0.0
    end
    if S.mining.cooldown > 0 then S.mining.cooldown = math.max(0, S.mining.cooldown - dt) end

    -- 长按左键挖掘
    if hit and edges.leftDown and S.uiTime >= S.suppressClickUntil and S.mining.cooldown <= 0 then
        local def = B.def(hit.id)
        if def and def.breakable and def.hardness then
            local mult = S.targetMult or 1.0
            local breakTime = math.max(0.06, def.hardness / mult)
            if p.swing >= 1.0 then p:triggerSwing(6.8) end
            S.mining.progress = S.mining.progress + dt / breakTime
            if S.mining.progress >= 1.0 then
                S.mining.cooldown = 0.16
                breakTarget(hit)
                S.mining.key = nil
                S.mining.progress = 0.0
                computeTarget()
            end
        else
            S.mining.progress = 0.0
        end
    elseif not (hit and edges.leftDown) then
        S.mining.progress = math.max(0.0, S.mining.progress - dt * 5.0)
    end
    if S.demoForceMiningProgress then
        S.mining.progress = S.demoForceMiningProgress
    end

    -- 滚轮 / 数字键切换快捷栏
    local wheel = input.mouseWheel()
    if wheel ~= 0 and S.uiTime >= S.suppressClickUntil then
        if inv:cycleSelected(wheel > 0 and -1 or 1) then onSelectedChanged() end
    end
    if digitPressed and inv:select(digitPressed) then
        onSelectedChanged()
    end

    -- 右键：打开工作台 / 放置方块 / 吃苹果
    if edges.rightClick and S.uiTime >= S.suppressClickUntil then
        local t = S.target
        if t then
            local def = B.def(t.id)
            if def and def.interact == "crafting_table" then
                openInventory(3)
                S.sky:compute(0)
                S.sky:applyVisuals()
                S.sky:updateLights(p, world, inv:selectedItemId(), true)
                return
            end
            local selId = inv:selectedItemId()
            local idef = selId and Items.def(selId)
            if idef and idef.food then
                handleEatApple(selId)
            elseif idef and idef.block then
                tryPlaceBlock(selId, t)
            end
        end
    end

    -- 掉落物更新与拾取
    Drops.update(S.drops, dt, world, inv, p, function(id, count)
        setToast("获得 " .. Items.name(id) .. " ×" .. count, 1.8)
    end, function(id)
        if S.uiTime - S.lastFullMsg > 2.6 then
            S.lastFullMsg = S.uiTime
            setToast("背包已满，无法拾取 " .. Items.name(id), 2.0)
        end
    end)

    -- 昼夜、光照与音乐
    S.sky:compute(dt)
    S.sky:applyVisuals()
    S.sky:updateLights(p, world, inv:selectedItemId(), true)
    Audio.music(S.sky.isNight and "night" or "day")
    if S.sky.dayChanged then
        setToast("第 " .. S.sky.day .. " 天 · 新的一天开始了", 3.6)
    elseif S.sky.isNight and not S.wasNight then
        setToast("夜幕降临 · 火把与月光会陪你度过长夜", 4.0)
    end
    S.wasNight = S.sky.isNight
end

local function updateDead(dt, edges, clicks)
    local p = S.player
    if p then p:updateTimers(dt) end
    if clicks.dead_respawn or input.isKeyPressed("R") then
        respawnPlayer()
        return
    end
    if clicks.dead_menu then
        Audio.play("click", 0.5)
        enterMenu()
        return
    end
    S.sky:compute(0)
    S.sky:applyVisuals()
end

-- ============================================================================
-- 渲染
-- ============================================================================
local function render()
    if S.state == "menu" then
        MenuUI.drawMenu(S)
    elseif S.state == "playing" then
        if S.invOpen then
            HUD.drawTint(S)
            InvUI.draw(S)
        else
            HUD.drawPlaying(S)
        end
    elseif S.state == "dead" then
        HUD.drawTint(S)
        UI.rect(0, 0, 1920, 1080, { 0.0, 0.0, 0.0, 0.22 }, 0)
        MenuUI.drawDeath(S)
    end
end

-- ============================================================================
-- 生命周期
-- ============================================================================
function on_start()
    S.uiTime = 0
    S.prevLeft = false
    S.prevRight = false
    S.meshState = {}
    S.meshRev = 0
    Audio.init()
    -- 原生路径追踪管线（2=路径追踪），昼夜天空/曝光/火把点光源均由引擎实时渲染
    Game.setRenderPipeline(2)
    Game.setDepthOfField(false)
    Game.setGameplayMode(true)
    Game.setCursorMode("normal")
    Game.clearLights()
    enterMenu()

    -- 供 demo.lua 使用
    S.startGameWithSeed = startGameWithSeed
    S.buildMeshes = buildMeshes
    S.setToast = setToast
    S.openInventory = openInventory
    S.closeInventory = closeInventory
    S.computeTarget = computeTarget
    S.dropNearPlayerList = dropNearPlayerList

    local demoMode = os.getenv("CUBECRAFT_DEMO")
    if demoMode and demoMode ~= "" then
        local ok, Demo = pcall(scriptImport, "scripts/demo.lua")
        if ok and Demo then
            S.demo = Demo.apply(demoMode, S)
        else
            log("[方块世界] demo 模块加载失败: " .. tostring(Demo))
        end
    end
end

function on_shutdown()
    if S.meshState and S.meshState.models then
        Mesher.destroy(S.meshState.models)
        S.meshState.models = nil
    end
    Game.clearLights()
    Audio.stopAll()
    Game.setCursorMode("normal")
    Game.setGameplayMode(false)
    UI.clear()
    log("[方块世界] 场景脚本结束")
end

function on_f5()
    if S.state ~= "menu" then
        Audio.play("click", 0.5)
        enterMenu()
    end
end

function on_update(dt)
    if dt > 0.05 then dt = 0.05 end
    if dt < 0 then dt = 0 end
    S.uiTime = S.uiTime + dt
    if S.toastTimer and S.toastTimer > 0 then S.toastTimer = math.max(0, S.toastTimer - dt) end
    if S.selectedNameTimer and S.selectedNameTimer > 0 then S.selectedNameTimer = math.max(0, S.selectedNameTimer - dt) end

    local clicks = {
        menu_start = UI.clicked("menu_start"),
        menu_exit = UI.clicked("menu_exit"),
        dead_respawn = UI.clicked("dead_respawn"),
        dead_menu = UI.clicked("dead_menu"),
        inv_clear = UI.clicked("inv_clear"),
    }
    local leftDown = input.isMouseDown(0)
    local rightDown = input.isMouseDown(1)
    local edges = {
        leftDown = leftDown, rightDown = rightDown,
        leftClick = leftDown and not S.prevLeft,
        rightClick = rightDown and not S.prevRight,
    }

    if S.state == "menu" then
        updateMenu(dt, edges, clicks)
    elseif S.state == "playing" then
        updatePlaying(dt, edges, clicks)
    elseif S.state == "dead" then
        updateDead(dt, edges, clicks)
    end

    if S.demo and S.demo.update then S.demo.update(S, dt) end

    UI.clear()
    render()

    S.prevLeft = leftDown
    S.prevRight = rightDown
end

-- 供调试/演示模块读取
function _G.__cubecraft_state()
    return S
end
