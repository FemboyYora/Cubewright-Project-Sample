-- main.lua：霓虹幸存者 —— 场景入口与状态机（开始界面 / 游戏中 / 失败界面 / 重开）
local Config = scriptImport("scripts/config.lua")
local Audio = scriptImport("scripts/audio.lua")
local GameCore = scriptImport("scripts/game.lua")
local Render = scriptImport("scripts/render.lua")
local UIx = scriptImport("scripts/ui.lua")

local S = {
    mode = "menu",      -- menu / playing / gameover
    time = 0,
    game = nil,
    bestScore = 0,
    newRecord = false,
    autoFire = true,
    runCounter = 0,
}

local function seedNow()
    S.runCounter = S.runCounter + 1
    local seed = (os.time() + math.floor(os.clock() * 100000) + S.runCounter * 7919) % 2147483647
    if seed <= 0 then seed = seed + 2147483646 end
    return seed
end

local function toggleAutoFire(showTip)
    S.autoFire = not S.autoFire
    Storage.set("autoFire", S.autoFire)
    Audio.play("sfx_click", 0.55)
    if showTip and S.game then
        S.game:addText(S.game.player.x, S.game.player.y - 46, "自动射击: " .. (S.autoFire and "开" or "关"),
            Config.COLORS.cyan, 22)
    end
end

local function startGame()
    S.game = GameCore.new(seedNow())
    S.game.autoFire = S.autoFire
    S.newRecord = false
    S.mode = "playing"
    Game.setCursorHidden(true)
    Audio.gameMusic()
    Audio.play("sfx_click", 0.6)
end

local function finishGame()
    local g = S.game
    if not g then return end
    S.mode = "gameover"
    S.newRecord = g.score > S.bestScore
    if S.newRecord then
        S.bestScore = g.score
        Storage.set("bestScore", S.bestScore)
        Storage.save()
    end
    Game.setCursorHidden(false)
    Audio.stopMusic()
    Audio.play("sfx_gameover", 0.8)
end

local function enterMenu()
    S.mode = "menu"
    S.game = nil
    S.newRecord = false
    Game.setCursorHidden(false)
    Audio.menuMusic()
end

local function quitToMainMenu()
    Audio.stopAll()
    Game.setCursorHidden(false)
    Game.setCursorCaptured(false)
    Game.setGameplayMode(false)
    UI.clear()
    Game.exitToMainMenu()
end

-- F5：游戏中/结算界面返回标题（避免引擎玩家控制器接管）
function on_f5()
    if S.mode ~= "menu" then
        Audio.play("sfx_click", 0.5)
        enterMenu()
    end
end

function on_start()
    Audio.init()
    -- 2D覆盖层游戏：空3D场景走最轻量的光栅管线，所有画面由UI层绘制
    Game.setRenderPipeline(0)
    Game.setDepthOfField(false)
    Game.setExposure(1.0)
    Game.setBackground(0.015, 0.018, 0.045)
    Game.clearLights()
    Game.setGameplayMode(true)
    Game.setCursorCaptured(false)
    Game.setCursorHidden(false)
    -- 跨启动存档：历史最高分与自动射击设置
    S.bestScore = tonumber(Storage.get("bestScore", 0)) or 0
    S.autoFire = Storage.get("autoFire", true) ~= false
    S.mode = "menu"
    S.game = nil
    Audio.menuMusic()
    log("[霓虹幸存者] 场景已加载：按开始按钮或Enter开始")
end

function on_shutdown()
    Audio.stopAll()
    Game.setCursorHidden(false)
    Game.setCursorCaptured(false)
    Game.setGameplayMode(false)
    UI.clear()
    log("[霓虹幸存者] 场景脚本结束")
end

function on_update(dt)
    if dt > 0.08 then dt = 0.08 end
    S.time = S.time + dt
    local mode = S.mode
    local C = Config.COLORS

    -- ---------------- 输入与状态推进 ----------------
    if mode == "menu" then
        if UI.clicked("menu_start") or input.isKeyPressed("ENTER") then
            startGame()
        elseif UI.clicked("menu_quit") then
            quitToMainMenu()
            return
        elseif UI.clicked("menu_auto") or input.isKeyPressed("F") then
            toggleAutoFire(false)
        end
    elseif mode == "playing" then
        local g = S.game
        if input.isKeyPressed("F") then
            toggleAutoFire(true)
        end
        g.autoFire = S.autoFire
        local mx, my = UI.mouseX(), UI.mouseY()
        local mvx = ((input.isKeyDown("D") or input.isKeyDown("RIGHT")) and 1 or 0)
                 - ((input.isKeyDown("A") or input.isKeyDown("LEFT")) and 1 or 0)
        local mvy = ((input.isKeyDown("S") or input.isKeyDown("DOWN")) and 1 or 0)
                 - ((input.isKeyDown("W") or input.isKeyDown("UP")) and 1 or 0)
        local inp = {
            mx = mx, my = my, mvx = mvx, mvy = mvy,
            dash = input.isKeyPressed("SPACE") or input.isKeyPressed("LEFT_SHIFT"),
            shootHeld = input.isMouseDown(0),
        }
        g:update(dt, inp)
        if g.player.hp <= 0 then
            finishGame()
        end
    elseif mode == "gameover" then
        if UI.clicked("over_retry") or input.isKeyPressed("R") or input.isKeyPressed("ENTER") then
            startGame()
        elseif UI.clicked("over_quit") then
            quitToMainMenu()
            return
        end
    end

    -- ---------------- 按最终状态绘制 ----------------
    if S.mode == "playing" then
        local g = S.game
        Game.setCursorHidden(true)
        UI.clear()
        Render.world(g, S.time)
        UIx.hud(g, S.time)
        Render.crosshair(S.time)
    elseif S.mode == "gameover" then
        local g = S.game
        Game.setCursorHidden(false)
        UI.clear()
        Render.world(g, S.time)
        UIx.gameover(g, S, S.time)
    else
        Game.setCursorHidden(false)
        UI.clear()
        UIx.menu(S)
    end
end
