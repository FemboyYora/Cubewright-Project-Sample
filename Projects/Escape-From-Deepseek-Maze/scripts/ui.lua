-- ui.lua：2D界面绘制（主菜单 / 游戏HUD / 通关与失败结算），全部通过UI.* 指令绘制
local Config = scriptImport("scripts/config.lua")

local UIx = {}

local function fmtTime(sec)
    sec = math.max(0, math.ceil(sec))
    local m = math.floor(sec / 60)
    local s = sec % 60
    return string.format("%02d:%02d", m, s)
end

UIx.fmtTime = fmtTime

local function buttonStyle(kind)
    if kind == "primary" then
        -- 苔藓绿主按钮
        return {
            fontSize = 42,
            color = { 0.10, 0.21, 0.13, 0.94 },
            hover = { 0.22, 0.46, 0.25, 0.98 },
            textColor = { 1, 1, 1, 1 },
        }
    elseif kind == "danger" then
        -- 暗红棕危险按钮
        return {
            fontSize = 42,
            color = { 0.20, 0.10, 0.07, 0.94 },
            hover = { 0.52, 0.19, 0.12, 0.98 },
            textColor = { 1, 1, 1, 1 },
        }
    end
    return {
        fontSize = 40,
        color = { 0.11, 0.13, 0.09, 0.94 },
        hover = { 0.24, 0.36, 0.22, 0.98 },
        textColor = { 1, 1, 1, 1 },
    }
end

-- 主菜单
function UIx.buildMenu(time, bestTime)
    UI.background("textures/menu_bg.png", 1.0)
    UI.rect(0, 700, 1920, 380, { 0.02, 0.02, 0.015, 0.36 }, 0)
    local pulse = 0.5 + 0.5 * math.sin(time * 2.2)
    if bestTime and bestTime > 0 then
        UI.text(string.format("最佳通关记录  %s", fmtTime(bestTime)), 960, 706, 24,
            { 0.86, 0.80, 0.60, 0.92 }, "center")
    end
    UI.button("menu_start", "开 始 游 戏", 750, 742, 420, 92, buttonStyle("primary"))
    UI.button("menu_exit", "退 出 游 戏", 750, 854, 420, 92, buttonStyle("danger"))
    UI.text("WASD奔跑  ·  鼠标转动视角  ·  空格 跳跃", 960, 966, 25, { 0.90, 0.88, 0.78, 0.88 }, "center")
    UI.text("逃离随机生成的地牢迷宫，在15分钟内找到发光的传送门", 960, 1004, 25, { 0.72 + 0.15 * pulse, 0.82, 0.62, 0.92 }, "center")
end

-- 游戏HUD：左上角血量条（名称/数值在上、血条在下，互不重叠）+顶部倒计时
function UIx.buildHUD(state)
    local player = state.player
    local t = state.animTime

    -- 受伤/低血量红屏反馈
    local hurt = player.hurtFlash or 0
    local hpRatio = math.max(0, player.hp / player.maxHp)
    if hurt > 0.01 then
        UI.rect(0, 0, 1920, 1080, { 0.9, 0.07, 0.05, 0.24 * hurt }, 0)
    end
    if hpRatio < 0.3 and player.alive then
        local a = 0.07 + 0.05 * math.sin(t * 5.0)
        UI.rect(0, 0, 1920, 150, { 0.85, 0.05, 0.05, a }, 0)
        UI.rect(0, 930, 1920, 150, { 0.85, 0.05, 0.05, a }, 0)
    end

    -- ------ 左上角：生命值 ------
    local px, py, pw, ph = 28, 22, 440, 116
    UI.rect(px, py, pw, ph, { 0.055, 0.050, 0.040, 0.80 }, 16)
    UI.rectOutline(px, py, pw, ph, { 0.86, 0.73, 0.46, 0.42 }, 2, 16)
    -- 名字与数值在上一行（数值靠右对齐，不再压在绿色血条上）
    UI.rect(px + 14, py + 16, 8, ph - 32, { 0.66, 0.84, 0.46, 0.95 }, 4)
    UI.text("Horiz", px + 34, py + 13, 30, { 0.97, 0.96, 0.90, 1.0 }, "left")
    UI.text("生命", px + 138, py + 20, 23, { 0.80, 0.78, 0.68, 0.95 }, "left")
    UI.text(string.format("%d / %d", math.floor(player.hp + 0.5), player.maxHp), px + pw - 24, py + 11, 29,
        { 0.98, 0.97, 0.92, 1.0 }, "right")

    -- 血条占据面板下半部整行
    local bx, by, bw, bh = px + 34, py + 76, pw - 68, 26
    local r, g, b = 0.30, 0.86, 0.40
    if hpRatio <= 0.25 then r, g, b = 1.0, 0.28, 0.24
    elseif hpRatio <= 0.5 then r, g, b = 1.0, 0.74, 0.22 end
    if player.invuln > 0.0 then
        local flick = 0.5 + 0.5 * math.sin(t * 30.0)
        r = r * (0.6 + 0.4 * flick) + 0.4 * flick
        g = g * (0.6 + 0.4 * flick) + 0.25 * flick
        b = b * (0.6 + 0.4 * flick) + 0.25 * flick
    end
    UI.bar(bx, by, bw, bh, hpRatio, { r, g, b, 1 }, { 0.10, 0.10, 0.085, 0.92 }, 13)
    UI.rectOutline(bx - 2, by - 2, bw + 4, bh + 4, { 0.78, 0.72, 0.56, 0.40 }, 2, 14)

    -- ------ 左上角（生命面板右侧）：实时帧率 ------
    local fps = state.fps or 0
    local fx, fy, fw, fh = px + pw + 14, py, 176, 46
    UI.rect(fx, fy, fw, fh, { 0.055, 0.050, 0.040, 0.80 }, 12)
    UI.rectOutline(fx, fy, fw, fh, { 0.86, 0.73, 0.46, 0.42 }, 2, 12)
    local fr, fg, fb = 0.62, 0.88, 0.55
    if fps < 25 then fr, fg, fb = 1.0, 0.36, 0.30
    elseif fps < 45 then fr, fg, fb = 1.0, 0.78, 0.36 end
    UI.rect(fx + 12, fy + 11, 5, fh - 22, { fr, fg, fb, 0.92 }, 2)
    UI.text(string.format("%d", math.floor(fps + 0.5)), fx + 30, fy + 7, 28, { fr, fg, fb, 1.0 }, "left")
    UI.text("FPS", fx + fw - 16, fy + 13, 21, { 0.84, 0.82, 0.72, 0.90 }, "right")

    -- ------ 顶部居中：倒计时 ------
    local tw, th = 420, 96
    local tx = 960 - tw / 2
    UI.rect(tx, 22, tw, th, { 0.055, 0.050, 0.040, 0.80 }, 16)
    UI.rectOutline(tx, 22, tw, th, { 0.86, 0.73, 0.46, 0.42 }, 2, 16)
    UI.text("剩余时间", 960, 30, 24, { 0.82, 0.79, 0.68, 0.95 }, "center")
    local tr, tg, tb, ta = 0.98, 0.95, 0.86, 1.0
    if state.timeLeft <= 60 then
        local flick = 0.62 + 0.38 * math.abs(math.sin(t * 6.5))
        tr, tg, tb = 1.0, 0.30, 0.26
        ta = flick
    elseif state.timeLeft <= 180 then
        tr, tg, tb = 1.0, 0.80, 0.36
    end
    UI.text(fmtTime(state.timeLeft), 960, 56, 46, { tr, tg, tb, ta }, "center")

    -- 距终点距离提示
    local dist = math.floor(state.goalDist + 0.5)
    UI.text(string.format("距终点  %d m", dist), 960, 124, 25, { 0.92, 0.90, 0.80, 0.92 }, "center")

    -- 右上角：迷宫种子
    UI.text(string.format("迷宫种子#%d", state.seed), 1892, 32, 23, { 0.84, 0.82, 0.72, 0.78 }, "right")

    -- 终点信标：把世界空间的传送门位置投影到1920x1080设计坐标（相机投影API）
    if state.level and state.level.goalPos then
        local gp = state.level.goalPos
        local s = Camera.worldToScreen(gp.x, gp.y + 0.95, gp.z)
        if s.onScreen and s.x > 70 and s.x < 1850 and s.y > 110 and s.y < 960 then
            local pulse = 0.5 + 0.5 * math.sin(t * 3.2)
            local r = 9 + 3.5 * pulse
            local c = { 0.55, 1.0, 0.86, 0.90 }
            UI.circleOutline(s.x, s.y, r, c, 2.5)
            UI.circle(s.x, s.y, 3.2, { 0.84, 1.0, 0.93, 0.96 })
            UI.line(s.x - r - 7, s.y, s.x - r + 2, s.y, { 0.55, 1.0, 0.86, 0.80 }, 2)
            UI.line(s.x + r - 2, s.y, s.x + r + 7, s.y, { 0.55, 1.0, 0.86, 0.80 }, 2)
            UI.line(s.x, s.y - r - 7, s.x, s.y - r + 2, { 0.55, 1.0, 0.86, 0.80 }, 2)
            UI.line(s.x, s.y + r - 2, s.x, s.y + r + 7, { 0.55, 1.0, 0.86, 0.80 }, 2)
            UI.text("终点", s.x, s.y + r + 9, 20, { 0.82, 1.0, 0.90, 0.95 }, "center")
        end
    end

    -- 左下角：操作提示（面板宽度用measureText按文字实际宽度自适应）
    local hint = "WASD奔跑  ·  空格 跳跃  ·  鼠标 视角  ·  滚轮 缩放  ·  F5菜单"
    local hintW = UI.measureText(hint, 23)
    UI.rect(28, 1006, hintW + 36, 48, { 0.05, 0.045, 0.035, 0.58 }, 12)
    UI.text(hint, 46, 1016, 23, { 0.90, 0.88, 0.78, 0.94 }, "left")
end

-- 通关结算
function UIx.buildWin(state)
    UI.background("textures/menu_bg.png", 1.0)
    UI.rect(0, 0, 1920, 1080, { 0.02, 0.02, 0.015, 0.60 }, 0)
    local x, y, w, h = 460, 200, 1000, 660
    UI.rect(x, y, w, h, { 0.05, 0.048, 0.036, 0.94 }, 26)
    UI.rectOutline(x, y, w, h, { 0.92, 0.78, 0.44, 0.85 }, 3, 26)
    UI.rect(x + 90, y - 2, w - 180, 5, { 0.70, 0.86, 0.46, 0.95 }, 3)

    local t = state.animTime
    local glow = 0.65 + 0.35 * math.sin(t * 2.4)
    UI.text("你已通关", 960, y + 46 + 4, 118, { 0.35, 0.72, 0.30, 0.35 * glow }, "center")
    UI.text("你已通关", 960, y + 46, 118, { 0.98, 0.96, 0.86, 1.0 }, "center")
    UI.text("你成功逃离了DeepSeek迷宫！", 960, y + 194, 34, { 0.78, 0.90, 0.62, 0.95 }, "center")
    UI.rect(x + 190, y + 256, w - 380, 2, { 0.86, 0.74, 0.44, 0.42 }, 1)

    local used = Config.TIME_LIMIT - state.timeLeft
    UI.text(string.format("通关用时   %s", fmtTime(used)), 960, y + 286, 40, { 1.0, 0.90, 0.66, 1.0 }, "center")
    UI.text(string.format("剩余生命   %d / %d      受到伤害   %d", math.floor(state.player.hp + 0.5),
        state.player.maxHp, state.player.stats.damage), 960, y + 352, 30, { 0.86, 0.86, 0.76, 0.95 }, "center")
    UI.text(string.format("迷宫种子   #%d", state.seed), 960, y + 402, 25, { 0.72, 0.74, 0.62, 0.8 }, "center")
    local bestLine = string.format("最佳通关记录   %s", fmtTime(state.bestTime or 0))
    if state.newRecord then bestLine = "★ 新纪录！  " .. bestLine .. "  ★" end
    UI.text(bestLine, 960, y + 438, 25,
        state.newRecord and { 1.0, 0.84, 0.46, 0.98 } or { 0.78, 0.80, 0.66, 0.88 }, "center")

    UI.button("win_retry", "再 玩 一 次", 560, y + 478, 390, 88, buttonStyle("primary"))
    UI.button("win_exit", "退 出 游 戏", 970, y + 478, 390, 88, buttonStyle("danger"))
end

-- 失败结算
function UIx.buildLose(state, reason, time)
    UI.background("textures/menu_bg.png", 1.0)
    UI.rect(0, 0, 1920, 1080, { 0.07, 0.01, 0.01, 0.66 }, 0)
    local x, y, w, h = 460, 210, 1000, 630
    UI.rect(x, y, w, h, { 0.07, 0.04, 0.035, 0.94 }, 26)
    UI.rectOutline(x, y, w, h, { 1.0, 0.42, 0.32, 0.82 }, 3, 26)

    local glow = 0.65 + 0.35 * math.sin(time * 3.0)
    UI.text("逃 脱 失 败", 960, y + 56 + 4, 104, { 1.0, 0.15, 0.1, 0.35 * glow }, "center")
    UI.text("逃 脱 失 败", 960, y + 56, 104, { 1.0, 0.88, 0.82, 1.0 }, "center")
    local reasonText = (reason == "time") and "时间耗尽 —— 你被深渊永远留在了迷宫中"
        or "生命耗尽 —— 你倒在了敌人的攻击之下"
    UI.text(reasonText, 960, y + 208, 34, { 1.0, 0.80, 0.72, 0.95 }, "center")
    UI.rect(x + 190, y + 270, w - 380, 2, { 1.0, 0.4, 0.34, 0.4 }, 1)

    local used = Config.TIME_LIMIT - state.timeLeft
    UI.text(string.format("坚持时间   %s", fmtTime(used)), 960, y + 302, 36, { 0.96, 0.90, 0.84, 1.0 }, "center")
    UI.text(string.format("剩余生命   %d / %d      迷宫种子   #%d", math.floor(state.player.hp + 0.5),
        state.player.maxHp, state.seed), 960, y + 362, 28, { 0.82, 0.76, 0.74, 0.95 }, "center")

    UI.button("lose_retry", "再 玩 一 次", 560, y + 456, 390, 88, buttonStyle("primary"))
    UI.button("lose_exit", "退 出 游 戏", 970, y + 456, 390, 88, buttonStyle("danger"))
end

return UIx
