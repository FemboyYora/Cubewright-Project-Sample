-- main.lua：逃离DeepSeek迷宫 —— 场景入口与关卡状态机
-- 状态：editing（引擎编辑态）→ menu（按F5呼出的主菜单）→ playing（限定时间逃脱）→ win / lose
local Config = scriptImport("scripts/config.lua")
local Level = scriptImport("scripts/level.lua")
local Player = scriptImport("scripts/player.lua")
local Enemies = scriptImport("scripts/enemies.lua")
local UIx = scriptImport("scripts/ui.lua")
local Audio = scriptImport("scripts/audio.lua")

local S = {
    state = "editing",
    actor = nil,
    level = nil,
    player = nil,
    enemies = {},
    seed = 0,
    runCounter = 0,
    timeLeft = 0,
    elapsed = 0,
    animTime = 0,
    fpsSmooth = 0,
    fps = 0,
    loseReason = nil,
    goalDist = 0,
    bestTime = 0,
    wins = 0,
    newRecord = false,
}

local ENEMY_MODEL_IDS = {
    "enemy_sentinel_1", "enemy_sentinel_2", "enemy_sentinel_3",
    "enemy_wraith_1", "enemy_wraith_2", "enemy_wraith_3", "enemy_wraith_4", "enemy_wraith_5",
}

-- 模型显隐统一走setVisible：不再用缩放到0.001或把模型挪到y=-100/-200的方式“藏”模型
local function hideActor()
    if S.actor then S.actor:setVisible(false) end
end

-- 场景预加载的敌人专属骨骼模型：未开局时全部隐藏（同时从光栅、路径追踪与碰撞中排除）
local function hideEnemyModels()
    for _, id in ipairs(ENEMY_MODEL_IDS) do
        local m = Project.findModel(id)
        if m then m:setVisible(false) end
    end
end

-- 渲染默认：路径追踪+关闭景深（退出场景时引擎自动恢复用户设置）
local function applyRenderDefaults()
    Game.setRenderPipeline(Config.PIPELINE)
    Game.setDepthOfField(Config.DOF)
    Game.setExposure(Config.EXPOSURE)
end

local function cleanupLevel()
    if S.enemies and #S.enemies > 0 then Enemies.destroy(S.enemies) end
    S.enemies = {}
    if S.level then
        S.level:destroy()
        S.level = nil
    end
    S.player = nil
    Physics.reset()
    hideEnemyModels()
end

local function enterMenu()
    cleanupLevel()
    hideActor()
    S.state = "menu"
    S.animTime = 0
    Game.setGameplayMode(true)
    Game.setCursorCaptured(false)
    Audio.menuMusic()
    log("[迷宫] 进入主菜单")
end

local function leaveToEditor()
    cleanupLevel()
    hideActor()
    S.state = "editing"
    S.animTime = 0
    Audio.stopMusic()
    Game.setGameplayMode(false)
    Game.setCursorCaptured(false)
    Game.setBackground(0.1, 0.1, 0.1)
    UI.clear()
    log("[迷宫] 返回引擎编辑视图")
end

local function exitToMainMenu()
    cleanupLevel()
    hideActor()
    Audio.stopMusic()
    Audio.play("click", 0.5)
    S.state = "editing"
    UI.clear()
    log("[迷宫] 退出到Cubewright主菜单")
    Game.exitToMainMenu()
end

local function startGame()
    cleanupLevel()
    S.runCounter = S.runCounter + 1
    local seed = (os.time() + S.runCounter * 7919 + math.floor(os.clock() * 100000)) % 1000000000
    S.seed = seed
    applyRenderDefaults()
    S.level = Level.build(seed)
    if S.actor then S.actor:setVisible(true) end
    S.player = Player.new(S.level, S.actor)
    S.enemies = Enemies.populate(S.level)
    S.timeLeft = Config.TIME_LIMIT
    S.elapsed = 0
    S.animTime = 0
    S.loseReason = nil
    S.newRecord = false
    S.goalDist = Player.dist2D(S.player.x, S.player.z, S.level.goalPos.x, S.level.goalPos.z)
    S.state = "playing"
    Game.setGameplayMode(true)
    Game.setCursorCaptured(true)
    S.player:snapCamera()
    Audio.gameMusic()
    Audio.play("click", 0.6)
    local maze = S.level.maze
    log(string.format("[迷宫] 新的一局：种子=%d瓦片=%dx%d房间=%d深坑=%d守卫=%d幽影=%d火盆=%d",
        seed, maze.cols, maze.rows, #maze.rooms, #maze.pitList, #S.level.spawns.sentinels, #S.level.spawns.wraiths,
        #S.level.braziers))
end

local function winGame()
    local used = Config.TIME_LIMIT - S.timeLeft
    S.newRecord = (S.bestTime <= 0) or (used < S.bestTime)
    if S.newRecord then S.bestTime = used end
    S.wins = S.wins + 1
    Storage.set("bestTime", S.bestTime)
    Storage.set("wins", S.wins)
    Storage.save()
    S.state = "win"
    S.animTime = 0
    Game.setCursorCaptured(false)
    Audio.stopMusic()
    Audio.play("win", 0.9)
    log(string.format("[迷宫] 通关！用时%.1fs最佳%.1fs%s剩余生命%d种子=%d",
        used, S.bestTime, S.newRecord and "（新纪录）" or "", math.floor(S.player.hp + 0.5), S.seed))
end

local function loseGame(reason)
    S.state = "lose"
    S.loseReason = reason
    S.animTime = 0
    Game.setCursorCaptured(false)
    Audio.stopMusic()
    Audio.play("lose", 0.9)
    log(string.format("[迷宫] 失败：%s用时%.1fs种子=%d", reason,
        Config.TIME_LIMIT - S.timeLeft, S.seed))
end

-- F5钩子：由引擎在按下F5时调用（场景脚本接管F5）
function on_f5()
    if S.state == "editing" then
        enterMenu()
    elseif S.state == "menu" then
        leaveToEditor()
    else
        enterMenu()
    end
end

local function updatePlaying(dt)
    -- 帧率平滑（指数滑动平均），供左上角HUD显示
    if dt > 1e-5 then
        local inst = 1.0 / dt
        if S.fpsSmooth <= 0 then S.fpsSmooth = inst else S.fpsSmooth = S.fpsSmooth * 0.90 + inst * 0.10 end
        S.fps = S.fpsSmooth
    end
    S.elapsed = S.elapsed + dt
    S.animTime = S.animTime + dt
    S.timeLeft = S.timeLeft - dt
    if S.timeLeft <= 0 then
        S.timeLeft = 0
        loseGame("time")
        return
    end
    local player = S.player
    if not player or not player.alive then
        loseGame("dead")
        return
    end

    player:update(dt, true)
    if not player.alive then
        loseGame("dead")
        return
    end
    player:updateCamera(dt)

    Enemies.update(S.enemies, dt, player, S.elapsed)
    if not player.alive then
        loseGame("dead")
        return
    end
    if S.level then S.level:updateAmbient(dt, S.elapsed) end
    Audio.setListener(player.x, player.z)

    S.goalDist = Player.dist2D(player.x, player.z, S.level.goalPos.x, S.level.goalPos.z)
    if S.goalDist < 1.15 and math.abs(player.y) < 1.6 then
        winGame()
    end
end

-- ============================================================================
-- 生命周期
-- ============================================================================
function on_start()
    S.actor = Project.findModel("horiz")
    if S.actor then
        local anims = S.actor:getAnimationNames()
        log("[迷宫] Horiz就绪：包围球半径=" .. string.format("%.2f", S.actor:getBoundsRadius()),
            "动画=" .. table.concat(anims, ","))
    else
        log("[迷宫] 警告：未找到Horiz模型")
    end
    hideActor()
    hideEnemyModels()
    S.bestTime = tonumber(Storage.get("bestTime", 0)) or 0
    S.wins = tonumber(Storage.get("wins", 0)) or 0
    Audio.init()
    -- 渲染默认：路径追踪+关闭景深（退出场景时引擎自动恢复用户设置）
    applyRenderDefaults()
    Game.setBackground(0.018, 0.020, 0.024)
    Game.setGameplayMode(false)
    for _, id in ipairs({ "enemy_sentinel_1", "enemy_wraith_1" }) do
        local em = Project.findModel(id)
        if em then
            log("[迷宫] 敌人模型 " .. id .. " 动画: " .. table.concat(em:getAnimationNames(), ", "))
        else
            log("[迷宫] 警告：未找到敌人模型 " .. id)
        end
    end
    if Project.launchedFromMainMenu() then
        -- 从主菜单加载场景时直接进入小游戏主界面
        enterMenu()
        log("[迷宫] 从主菜单进入：已直接打开小游戏主界面")
    else
        Game.setGameplayMode(false)
        S.state = "editing"
        log("[迷宫] 场景脚本已加载：按F5呼出主菜单")
    end
end

function on_shutdown()
    cleanupLevel()
    Audio.stopAll()
    UI.clear()
    log("[迷宫] 场景脚本结束")
end

function on_update(dt)
    if dt > 0.1 then dt = 0.1 end

    -- 读取上一帧按钮点击
    if S.state == "menu" then
        if UI.clicked("menu_start") then startGame(); return end
        if UI.clicked("menu_exit") then exitToMainMenu(); return end
    elseif S.state == "win" then
        if UI.clicked("win_retry") then startGame(); return end
        if UI.clicked("win_exit") then exitToMainMenu(); return end
    elseif S.state == "lose" then
        if UI.clicked("lose_retry") then startGame(); return end
        if UI.clicked("lose_exit") then exitToMainMenu(); return end
    end

    UI.clear()
    if S.state == "menu" then
        S.animTime = S.animTime + dt
        UIx.buildMenu(S.animTime, S.bestTime)
    elseif S.state == "playing" then
        updatePlaying(dt)
        if S.state == "playing" then
            UIx.buildHUD(S)
        elseif S.state == "win" then
            UIx.buildWin(S)
        elseif S.state == "lose" then
            UIx.buildLose(S, S.loseReason, S.animTime)
        end
    elseif S.state == "win" then
        S.animTime = S.animTime + dt
        if S.level then S.level:updateAmbient(dt, S.animTime) end
        UIx.buildWin(S)
    elseif S.state == "lose" then
        S.animTime = S.animTime + dt
        if S.level then S.level:updateAmbient(dt, S.animTime) end
        UIx.buildLose(S, S.loseReason, S.animTime)
    end
end
