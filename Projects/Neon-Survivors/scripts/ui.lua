-- ui.lua：霓虹幸存者2D界面（开始界面 / HUD / 结束界面）
local Config = scriptImport("scripts/config.lua")

local UIx = {}

local C = Config.COLORS

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

function UIx.formatTime(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    return string.format("%02d:%02d", math.floor(sec / 60), sec % 60)
end

local function alphaColor(c, a)
    return { c[1], c[2], c[3], a }
end

local function rankFor(score)
    if score >= 30000 then return "星域传说", { 1.0, 0.86, 0.42 } end
    if score >= 15000 then return "王牌猎手", { 1.0, 0.52, 0.82 } end
    if score >= 7000 then return "精英战士", { 0.45, 0.94, 1.0 } end
    if score >= 2500 then return "见习守卫", { 0.55, 1.0, 0.66 } end
    return "新兵", { 0.72, 0.78, 0.9 }
end

local function neonButton(kind)
    if kind == "primary" then
        return {
            fontSize = 42,
            color = { 0.04, 0.20, 0.30, 0.95 },
            hover = { 0.08, 0.46, 0.62, 0.98 },
            textColor = { 1, 1, 1, 1 },
        }
    elseif kind == "pink" then
        return {
            fontSize = 36,
            color = { 0.24, 0.06, 0.22, 0.94 },
            hover = { 0.62, 0.16, 0.48, 0.98 },
            textColor = { 1, 1, 1, 1 },
        }
    elseif kind == "toggle" then
        return {
            fontSize = 32,
            color = { 0.08, 0.12, 0.22, 0.94 },
            hover = { 0.16, 0.26, 0.42, 0.98 },
            textColor = { 1, 1, 1, 1 },
        }
    end
    return {
        fontSize = 36,
        color = { 0.10, 0.12, 0.20, 0.94 },
        hover = { 0.22, 0.28, 0.44, 0.98 },
        textColor = { 1, 1, 1, 1 },
    }
end

function UIx.menu(state)
    local t = state.time
    local pulse = 0.5 + 0.5 * math.sin(t * 2.2)
    UI.background("textures/bg_menu.png", 1.0)

    -- 标题后方的光晕
    UI.circle(960, 178, 300, { 0.25, 0.75, 1.0, 0.05 + 0.02 * pulse })
    UI.circle(960, 178, 190, { 1.0, 0.25, 0.75, 0.05 + 0.02 * pulse })

    UI.text("S U R V I V A L   S H O O T E R   / /   2 D   T O P - D O W N", 960, 56, 24,
        alphaColor(C.cyan, 0.78), "center")
    UI.text("霓虹幸存者", 960, 102, 118, alphaColor(C.pink, 0.42), "center")
    UI.text("霓虹幸存者", 960, 96, 118, { 0.97, 0.99, 1.0, 1.0 }, "center")
    UI.text("N E O N   S U R V I V O R S", 960, 238, 38, alphaColor(C.gold, 0.95), "center")
    UI.text("俯视角 · 生存 · 射击  ——  在无尽星潮中活到最后", 960, 302, 26, alphaColor(C.dim, 0.95), "center")

    if state.bestScore > 0 then
        UI.text(string.format("历史最高分  %d", state.bestScore), 960, 348, 26, alphaColor(C.gold, 0.95), "center")
    end

    -- 主面板
    local x, y, w, h = 560, 394, 800, 466
    UI.rect(x, y, w, h, { 0.025, 0.035, 0.085, 0.88 }, 24)
    UI.rectOutline(x, y, w, h, alphaColor(C.cyan, 0.55), 2.5, 24)
    UI.rect(x + 100, y - 2, w - 200, 4, alphaColor(C.pink, 0.85), 2)

    UI.button("menu_start", "S T A R T", 690, 430, 540, 92, neonButton("primary"))
    local autoLabel = state.autoFire and "自动射击：开启 (点击或按F切换)" or "自动射击：关闭 (按住左键射击)"
    -- 文案随状态变化，用measureText自适应按钮宽度（保持居中）
    local autoW = clamp(UI.measureText(autoLabel, 32) + 96, 480, 740)
    UI.button("menu_auto", autoLabel, 960 - autoW * 0.5, 552, autoW, 70, neonButton("toggle"))
    UI.button("menu_quit", "E X I T", 720, 648, 480, 70, neonButton("pink"))

    UI.text("WASD移动  ·  鼠标瞄准  ·  左键射击  ·  空格冲刺", 960, 758, 25, alphaColor(C.dim, 0.95), "center")
    UI.text("击杀敌人得分，波次越高敌人越多越快，每5波迎战BOSS", 960, 794, 24, alphaColor(C.dim, 0.82), "center")

    UI.rect(0, 994, 1920, 86, { 0.015, 0.02, 0.05, 0.72 }, 0)
    UI.rect(0, 994, 1920, 2, alphaColor(C.cyan, 0.35), 0)
    UI.text("拾取维修包回血  ·  能量核心升级火力  ·  偏导护盾抵挡伤害", 960, 1006, 24, alphaColor(C.cyan, 0.86), "center")
    UI.text("ESC暂停  ·  F5返回标题", 960, 1042, 21, alphaColor(C.dim, 0.72), "center")
end

function UIx.hud(game, time)
    local p = game.player
    local hpRatio = clamp(p.hp / p.maxHp, 0, 1)
    local hpCol = C.green
    if hpRatio <= 0.25 then hpCol = C.red elseif hpRatio <= 0.55 then hpCol = C.gold end

    -- 低血量边缘红色警示
    if hpRatio < 0.32 and not p.dead then
        local a = 0.07 + 0.05 * math.sin(time * 6.0)
        UI.rect(0, 0, 1920, 64, { 0.95, 0.12, 0.12, a }, 0)
        UI.rect(0, 1016, 1920, 64, { 0.95, 0.12, 0.12, a }, 0)
        UI.rect(0, 0, 46, 1080, { 0.95, 0.12, 0.12, a * 0.8 }, 0)
        UI.rect(1874, 0, 46, 1080, { 0.95, 0.12, 0.12, a * 0.8 }, 0)
    end

    -- 顶部HUD栏
    UI.rect(0, 0, 1920, 94, { 0.018, 0.025, 0.065, 0.88 }, 0)
    UI.rect(0, 92, 1920, 2, alphaColor(C.cyan, 0.38), 0)

    -- 生命值
    UI.text(string.format("HP  %d / %d", math.ceil(p.hp), p.maxHp), 46, 12, 22, alphaColor(hpCol, 0.98), "left")
    UI.rect(44, 48, 304, 25, { 0.06, 0.08, 0.12, 0.95 }, 12)
    UI.bar(46, 50, 300, 21, hpRatio, alphaColor(hpCol, 1.0), { 0.045, 0.055, 0.09, 0.92 }, 10)
    UI.rectOutline(44, 48, 304, 25, alphaColor(hpCol, 0.45), 1.5, 12)
    -- 护盾
    if p.shield > 0 then
        local sRatio = clamp(p.shield / Config.PICKUP.maxShield, 0, 1)
        UI.text(string.format("护盾%d", math.ceil(p.shield)), 366, 12, 21, alphaColor(C.cyan, 0.96), "left")
        UI.rect(364, 48, 156, 25, { 0.05, 0.07, 0.12, 0.95 }, 12)
        UI.bar(366, 50, 152, 21, sRatio, { 0.38, 0.76, 1.0, 1.0 }, { 0.04, 0.05, 0.09, 0.92 }, 10)
        UI.rectOutline(364, 48, 156, 25, { 0.42, 0.78, 1.0, 0.42 }, 1.5, 12)
    end

    -- 分数
    UI.text("S C O R E", 960, 8, 18, alphaColor(C.dim, 0.85), "center")
    UI.text(tostring(game.score), 960, 28, 46, { 0.98, 0.99, 1.0, 1.0 }, "center")
    if game.combo >= 2 and game.comboTimer > 0 then
        local mult = 1 + math.min(1.5, game.combo * 0.025)
        UI.text(string.format("连击x%d  ·  得分x%.2f", game.combo, mult), 960, 76, 20,
            alphaColor(C.gold, 0.95), "center")
        UI.bar(860, 98, 200, 4, clamp(game.comboTimer / Config.COMBO_WINDOW, 0, 1),
            alphaColor(C.gold, 0.9), { 0.1, 0.1, 0.14, 0.6 }, 2)
    end

    -- 击杀 / 存活时间
    UI.text(string.format("击杀  %d", game.kills), 1460, 16, 22, alphaColor(C.dim, 0.95), "right")
    UI.text(string.format("存活  %s", UIx.formatTime(game.time)), 1460, 48, 22, alphaColor(C.dim, 0.95), "right")

    -- 波次与波次进度
    UI.text(string.format("W A V E  %d", game.wave), 1880, 10, 32, alphaColor(C.pink, 0.98), "right")
    local waveRatio = clamp(game.waveTime / game.waveDuration, 0, 1)
    UI.bar(1700, 56, 180, 10, waveRatio, alphaColor(C.cyan, 0.95), { 0.08, 0.1, 0.16, 0.85 }, 5)
    local remain = math.max(0, game.waveDuration - game.waveTime)
    if game.wave % Config.BOSS_EVERY == 0 then
        UI.text(string.format("BOSS波  ·  %.0fs", remain), 1880, 70, 17, alphaColor(C.red, 0.92), "right")
    else
        UI.text(string.format("下一波%.0fs", remain), 1880, 70, 17, alphaColor(C.dim, 0.82), "right")
    end

    -- BOSS血条
    if game.boss and not game.boss.dead then
        local b = game.boss
        local ratio = clamp(b.hp / b.maxHp, 0, 1)
        local bx, by, bw, bh = 560, 144, 800, 16
        UI.rect(bx - 12, 108, bw + 24, 68, { 0.03, 0.02, 0.05, 0.84 }, 12)
        UI.rectOutline(bx - 12, 108, bw + 24, 68, alphaColor(C.red, 0.5), 1.5, 12)
        UI.text("深 渊 母 舰   ·   B O S S", 572, 114, 19, alphaColor(C.gold, 0.96), "left")
        UI.text(string.format("%d / %d", math.ceil(b.hp), b.maxHp), 1348, 114, 17,
            alphaColor(C.white, 0.86), "right")
        UI.bar(bx, by, bw, bh, ratio, { 1.0, 0.34, 0.24, 1.0 }, { 0.10, 0.05, 0.07, 0.95 }, 8)
        for i = 1, 9 do
            local sx = bx + bw * i / 10
            UI.rect(sx - 1, by + 2, 2, bh - 4, { 0.05, 0.02, 0.03, 0.35 }, 0)
        end
    end

    -- 底部状态栏
    UI.rect(0, 1038, 1920, 42, { 0.018, 0.025, 0.065, 0.88 }, 0)
    UI.rect(0, 1038, 1920, 1, alphaColor(C.cyan, 0.28), 0)
    UI.text(string.format("火力Lv.%d", p.fireLevel), 48, 1047, 21, alphaColor(C.gold, 0.96), "left")
    for i = 1, #Config.WEAPONS do
        local on = i <= p.fireLevel
        UI.rect(164 + (i - 1) * 16, 1055, 11, 8, on and alphaColor(C.gold, 0.95) or { 0.16, 0.18, 0.24, 0.8 }, 3)
    end

    local dashReady = p.dashCd <= 0
    UI.text("冲刺", 298, 1047, 21, alphaColor(dashReady and C.cyan or C.dim, 0.95), "left")
    local dashRatio = dashReady and 1.0 or clamp(1 - p.dashCd / Config.PLAYER.dashCooldown, 0, 1)
    UI.bar(350, 1053, 120, 11, dashRatio, alphaColor(dashReady and C.cyan or { 0.5, 0.56, 0.66 }, 0.95),
        { 0.07, 0.09, 0.14, 0.9 }, 5)
    if dashReady then
        UI.text("就绪", 480, 1047, 20, alphaColor(C.cyan, 0.92), "left")
    else
        UI.text(string.format("%.1fs", p.dashCd), 480, 1047, 20, alphaColor(C.dim, 0.88), "left")
    end

    UI.text(string.format("自动射击: %s  (F)", game.autoFire and "开" or "关"), 574, 1047, 21,
        alphaColor(game.autoFire and C.cyan or C.dim, 0.92), "left")
    UI.text("WASD移动  ·  鼠标瞄准  ·  空格冲刺  ·  ESC暂停", 1872, 1047, 20, alphaColor(C.dim, 0.82), "right")

    -- 波次 / BOSS横幅
    if game.bannerTime > 0 and game.bannerDur > 0 then
        local fadeIn = clamp((game.bannerDur - game.bannerTime) / 0.2, 0, 1)
        local fadeOut = clamp(game.bannerTime / 0.35, 0, 1)
        local a = math.min(fadeIn, fadeOut)
        local c = game.bannerColor
        local by = game.boss and 210 or 300
        UI.rect(380, by, 1160, 126, { 0.02, 0.03, 0.075, 0.66 * a }, 20)
        UI.rectOutline(380, by, 1160, 126, alphaColor(c, 0.55 * a), 2.0, 20)
        UI.text(game.bannerText, 960, by + 16, 60, alphaColor(c, a), "center")
        UI.text(game.bannerSub, 960, by + 88, 24, alphaColor(C.dim, 0.92 * a), "center")
    end
end

function UIx.gameover(game, state, time)
    local p = game.player
    UI.rect(0, 0, 1920, 1080, { 0.01, 0.012, 0.045, 0.74 }, 0)

    local x, y, w, h = 440, 120, 1040, 840
    UI.rect(x, y, w, h, { 0.03, 0.035, 0.085, 0.94 }, 26)
    UI.rectOutline(x, y, w, h, alphaColor(C.red, 0.68), 3.0, 26)
    UI.rect(x + 120, y - 2, w - 240, 4, alphaColor(C.pink, 0.85), 2)

    local pulse = 0.6 + 0.4 * math.sin(time * 3.0)
    UI.text("任 务 失 败", 960, y + 34, 98, { 1.0, 0.18, 0.22, 0.32 * pulse }, "center")
    UI.text("任 务 失 败", 960, y + 30, 98, { 1.0, 0.93, 0.92, 1.0 }, "center")
    UI.text("G A M E   O V E R", 960, y + 142, 30, alphaColor(C.pink, 0.9), "center")

    UI.text("最终得分", 960, y + 192, 22, alphaColor(C.dim, 0.9), "center")
    UI.text(tostring(game.score), 960, y + 216, 76, alphaColor(C.gold, 1.0), "center")
    local bestLine = string.format("历史最高分  %d", state.bestScore)
    if state.newRecord then bestLine = "★ 新纪录！  " .. bestLine .. "  ★" end
    UI.text(bestLine, 960, y + 306, 24, alphaColor(state.newRecord and C.gold or C.dim, 0.95), "center")

    -- 统计卡片
    local stats = {
        { label = "存活时间", value = UIx.formatTime(game.time), color = C.cyan },
        { label = "击杀数", value = tostring(game.kills), color = C.pink },
        { label = "到达波次", value = tostring(game.wave), color = C.gold },
        { label = "最高连击", value = "x" .. tostring(game.maxCombo), color = C.green },
    }
    for i = 1, 4 do
        local sx = 520 + (i - 1) * 226
        local sy = y + 360
        UI.rect(sx, sy, 206, 112, { 0.05, 0.065, 0.125, 0.9 }, 16)
        UI.rectOutline(sx, sy, 206, 112, alphaColor(stats[i].color, 0.35), 1.5, 16)
        UI.text(stats[i].value, sx + 103, sy + 16, 42, alphaColor(stats[i].color, 1.0), "center")
        UI.text(stats[i].label, sx + 103, sy + 74, 21, alphaColor(C.dim, 0.9), "center")
    end

    local rank, rankCol = rankFor(game.score)
    UI.text(string.format("综合评级：%s", rank), 960, y + 502, 30, alphaColor(rankCol, 0.98), "center")
    if game.bossKilled > 0 then
        UI.text(string.format("击破BOSS × %d", game.bossKilled), 960, y + 544, 22, alphaColor(C.red, 0.9), "center")
    end

    UI.button("over_retry", "Try Again", 520, y + 628, 400, 88, neonButton("primary"))
    UI.button("over_quit", "E X I T", 1000, y + 628, 400, 88, neonButton("pink"))
    UI.text("按R或Enter快速重开  ·  ESC暂停菜单", 960, y + 752, 22, alphaColor(C.dim, 0.8), "center")
end

return UIx
