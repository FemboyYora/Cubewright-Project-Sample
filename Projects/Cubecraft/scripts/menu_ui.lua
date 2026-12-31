-- menu_ui.lua：小游戏主菜单与死亡/重生界面
local Config = scriptImport("scripts/config.lua")
local UIx = {}

local C = Config.COLORS

local function shadowText(text, x, y, size, color, align, sh)
    local a = color[4] or 1.0
    UI.text(text, x + (sh or 3), y + (sh or 3), size, { 0.0, 0.0, 0.0, 0.62 * a }, align)
    UI.text(text, x, y, size, color, align)
end

function UIx.drawMenu(S)
    -- 3D 世界作为动态背景，叠一层左侧压暗渐变
    UI.image("textures/ui_menu_fade.png", 0, 0, 1920, 1080, 1.0)

    local t = S.uiTime or 0
    -- 顶部小字
    UI.circle(103, 60, 5, { 0.66, 0.92, 0.48, 0.95 })
    UI.text("CUBEWRIGHT 引擎  ·  LUA 场景小游戏", 118, 45, 22, { 0.88, 0.92, 0.82, 0.74 }, "left")

    -- 标题区
    local logoBob = math.sin(t * 1.1) * 4.0
    UI.image("textures/ui_logo.png", 80, 108 + logoBob, 760, 218, 1.0)
    shadowText("方寸方块", 96, 330, 82, { 1.0, 0.94, 0.78, 1.0 }, "left", 4)
    shadowText("在方寸之间，建造你的生存世界", 100, 434, 30, { 0.86, 0.94, 0.80, 0.96 }, "left", 2)
    UI.rect(84, 340, 6, 132, { 0.74, 0.90, 0.50, 0.70 }, 3)

    -- 装饰分隔线
    UI.rect(100, 490, 470, 3, { 0.72, 0.88, 0.52, 0.75 }, 2)
    UI.rect(100, 496, 150, 2, { 0.98, 0.85, 0.52, 0.55 }, 1)

    -- 主按钮
    UI.button("menu_start", "开始游戏", 96, 540, 430, 92, {
        color = { 0.19, 0.43, 0.15, 0.97 },
        hover = { 0.28, 0.61, 0.22, 1.0 },
        fontSize = 40,
    })
    UI.image("textures/icon_wooden_pickaxe.png", 116, 555, 62, 62, 1.0)
    UI.text("创建随机世界 · 生存模式", 100, 642, 21, { 0.82, 0.86, 0.78, 0.62 }, "left")

    UI.button("menu_exit", "退出游戏", 96, 692, 430, 78, {
        color = { 0.13, 0.115, 0.10, 0.93 },
        hover = { 0.27, 0.215, 0.17, 1.0 },
        fontSize = 30,
    })
    UI.text("按 Enter 快速开始      F5 返回标题", 100, 788, 21, { 0.88, 0.86, 0.78, 0.55 }, "left")

    -- 右下角「生存指南」卡片
    local cx, cy, cw, ch = 1222, 822, 618, 186
    UI.rect(cx + 6, cy + 8, cw, ch, { 0.0, 0.0, 0.0, 0.30 }, 18)
    UI.rect(cx, cy, cw, ch, { 0.055, 0.05, 0.042, 0.80 }, 18)
    UI.rectOutline(cx, cy, cw, ch, { 0.82, 0.69, 0.44, 0.42 }, 2, 18)
    UI.text("生 存 指 南", cx + 24, cy + 16, 25, { 1.0, 0.87, 0.55, 1.0 }, "left")
    local lines = {
        "· 空手砍树 → 合成木板、木棍与工作台",
        "· 工作台解锁 3×3 合成：木镐、木斧、木剑、木锹、木锄",
        "· 煤矿石 + 木棍 = 火把；夜晚与矿洞会变得很黑",
        "· 超过 3 格高度的坠落会掉血，潜行可防止从边缘滑落",
    }
    for i, line in ipairs(lines) do
        UI.text(line, cx + 24, cy + 54 + (i - 1) * 30, 21, { 0.90, 0.86, 0.77, 0.90 }, "left")
    end

    -- 底部信息
    UI.text("v" .. Config.VERSION .. "  ·  80×80 随机岛屿  ·  十颗爱心  ·  昼夜交替  ·  边境空气墙",
        98, 1024, 20, { 0.90, 0.88, 0.80, 0.55 }, "left")
    UI.text("ESC 暂停  ·  E 背包  ·  1-9 / 滚轮 切换快捷栏", 1890, 1024, 20, { 0.90, 0.88, 0.80, 0.50 }, "right")
end

function UIx.drawDeath(S)
    local p = S.player
    UI.image("textures/ui_death_vignette.png", 0, 0, 1920, 1080, 1.0)
    UI.rect(0, 0, 1920, 1080, { 0.12, 0.0, 0.015, 0.45 }, 0)

    -- 顶部大标题
    UI.text("你死了！", 964, 196, 116, { 0.0, 0.0, 0.0, 0.75 }, "center")
    UI.text("你死了！", 960, 190, 116, { 1.0, 0.35, 0.32, 1.0 }, "center")
    local sub = (p.lastDamageCause == "fall") and "你从高处摔了下来。" or "你的生存之旅暂时画上了句号。"
    shadowText(sub, 960, 338, 34, { 0.98, 0.90, 0.86, 0.95 }, "center")

    -- 统计面板
    local px, py, pw, ph = 560, 424, 800, 250
    UI.rect(px + 6, py + 8, pw, ph, { 0.0, 0.0, 0.0, 0.35 }, 20)
    UI.rect(px, py, pw, ph, { 0.075, 0.055, 0.05, 0.90 }, 20)
    UI.rectOutline(px, py, pw, ph, { 0.72, 0.46, 0.36, 0.65 }, 2, 20)
    local days = S.sky.day
    local mined = p.stats.blocksMined
    local placed = p.stats.blocksPlaced
    local dist = math.floor(p.stats.distance)
    local stats = {
        { "存活天数", tostring(days) .. " 天" },
        { "挖掘方块", tostring(mined) .. " 个" },
        { "放置方块", tostring(placed) .. " 个" },
        { "行走距离", tostring(dist) .. " 米" },
    }
    for i, st in ipairs(stats) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local sx = px + 54 + col * 376
        local sy = py + 42 + row * 96
        UI.text(st[1], sx, sy, 24, { 0.80, 0.73, 0.66, 0.82 }, "left")
        UI.text(st[2], sx, sy + 32, 38, { 1.0, 0.88, 0.60, 1.0 }, "left")
    end

    UI.button("dead_respawn", "重生（回到出生点）", 610, 722, 700, 84, {
        color = { 0.19, 0.43, 0.15, 0.97 },
        hover = { 0.28, 0.61, 0.22, 1.0 },
        fontSize = 34,
    })
    UI.button("dead_menu", "返回主菜单", 610, 824, 700, 70, {
        color = { 0.15, 0.125, 0.105, 0.95 },
        hover = { 0.29, 0.23, 0.18, 1.0 },
        fontSize = 28,
    })
    UI.text("按 R 快速重生  ·  背包与已建造的世界会保留", 960, 920, 22, { 0.92, 0.86, 0.78, 0.68 }, "center")
end

return UIx
