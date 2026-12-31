-- hud.lua：游戏内 HUD（生命、时钟、快捷栏、准星、选中框、手持物品、提示）
local Config = scriptImport("scripts/config.lua")
local Items = scriptImport("scripts/items.lua")
local Drops = scriptImport("scripts/drops.lua")

local HUD = {}
local C = Config.COLORS

local function clamp(v, a, b)
    if v < a then return a elseif v > b then return b end
    return v
end

local function shadowText(text, x, y, size, color, align)
    local a = color[4] or 1.0
    UI.text(text, x + 2, y + 2, size, { 0.0, 0.0, 0.0, 0.65 * a }, align)
    UI.text(text, x, y, size, color, align)
end

-- 昼夜/水下/受伤的整屏色调叠加（在 3D 场景之上、HUD 之下）
function HUD.drawTint(S)
    local sky = S.sky
    local p = S.player
    if sky.nightAlpha > 0.005 then
        UI.rect(0, 0, 1920, 1080, { 0.012, 0.028, 0.095, sky.nightAlpha }, 0)
    end
    if sky.twilightAlpha > 0.005 then
        UI.rect(0, 0, 1920, 1080, { 1.0, 0.43, 0.16, sky.twilightAlpha }, 0)
    end
    if p.headInWater then
        UI.rect(0, 0, 1920, 1080, { 0.03, 0.22, 0.48, 0.34 }, 0)
        -- 水下暗角
        UI.rect(0, 0, 1920, 70, { 0.0, 0.05, 0.14, 0.35 }, 0)
        UI.rect(0, 1010, 1920, 70, { 0.0, 0.05, 0.14, 0.35 }, 0)
    end
    if p.hurtFlash > 0.01 then
        UI.rect(0, 0, 1920, 1080, { 0.78, 0.05, 0.05, 0.30 * p.hurtFlash }, 0)
    end
end

-- 选中方块的线框（把 8 个角投影到屏幕）
function HUD.drawSelection(S)
    local t = S.target
    if not t then return end
    local e = 0.004
    local x0, y0, z0 = t.x - e, t.y - e, t.z - e
    local x1, y1, z1 = t.x + 1 + e, t.y + 1 + e, t.z + 1 + e
    local pts = {
        { x0, y0, z0 }, { x1, y0, z0 }, { x0, y1, z0 }, { x1, y1, z0 },
        { x0, y0, z1 }, { x1, y0, z1 }, { x0, y1, z1 }, { x1, y1, z1 },
    }
    local sp = {}
    for i = 1, 8 do
        local s = Camera.worldToScreen(pts[i][1], pts[i][2], pts[i][3])
        if not s or not s.visible or s.depth < 0.05 then return end
        sp[i] = s
    end
    local edges = {
        { 1, 2 }, { 3, 4 }, { 5, 6 }, { 7, 8 }, { 1, 3 }, { 2, 4 }, { 5, 7 }, { 6, 8 },
        { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 },
    }
    for _, ed in ipairs(edges) do
        local a, b = sp[ed[1]], sp[ed[2]]
        UI.line(a.x, a.y, b.x, b.y, { 0.0, 0.0, 0.0, 0.62 }, 5)
    end
    for _, ed in ipairs(edges) do
        local a, b = sp[ed[1]], sp[ed[2]]
        UI.line(a.x, a.y, b.x, b.y, { 1.0, 0.97, 0.86, 0.82 }, 2)
    end
end

local function drawHearts(S)
    local p = S.player
    local x0, y0, step, size = 32, 26, 42, 42
    UI.rect(x0 - 10, y0 - 8, step * 10 + 12, size + 12, { 0.03, 0.025, 0.02, 0.34 }, 14)
    for i = 1, 10 do
        local hp = p.health - (i - 1) * 2
        local icon
        if hp >= 2 then
            icon = "textures/ui_heart_full.png"
        elseif hp >= 1 then
            icon = "textures/ui_heart_half.png"
        else
            icon = "textures/ui_heart_empty.png"
        end
        local beat = 0
        if hp >= 2 and p.health <= 4 and p.alive then
            beat = math.sin(S.uiTime * 9.0 + i * 0.8) * 1.5
        end
        UI.image(icon, x0 + (i - 1) * step, y0 + beat, size, size, 1.0)
    end
end

local function drawClock(S)
    local sky = S.sky
    local x, y, w, h = 1688, 20, 208, 96
    UI.rect(x, y, w, h, { 0.03, 0.03, 0.045, 0.42 }, 20)
    UI.rectOutline(x, y, w, h, { 0.85, 0.74, 0.52, 0.22 }, 2, 20)
    shadowText("第 " .. sky.day .. " 天", x + 98, y + 12, 24, { 0.93, 0.89, 0.78, 1.0 }, "right")
    shadowText(sky.timeText, x + 98, y + 42, 36, { 1.0, 0.88, 0.52, 1.0 }, "right")
    local cx, cy, r = x + 164, y + 48, 33
    UI.circle(cx, cy, r, { 0.05, 0.07, 0.13, 0.92 })
    UI.circleOutline(cx, cy, r, { 0.80, 0.72, 0.55, 0.55 }, 2)
    UI.line(cx - r + 4, cy, cx + r - 4, cy, { 0.65, 0.60, 0.50, 0.22 }, 2)
    local ang = sky.phase * math.pi * 2.0 - math.pi
    local ox, oy = math.cos(ang) * 21, math.sin(ang) * 21
    local isSun = sky.elev > -0.04
    local icon = isSun and "textures/ui_sun.png" or "textures/ui_moon.png"
    UI.imageRot(icon, cx + ox, cy + oy, 28, 28, 0, 1.0)
    -- 小指针
    UI.line(cx, cy, cx + ox * 0.72, cy + oy * 0.72, { 0.95, 0.88, 0.7, 0.35 }, 1.5)
    UI.circle(cx, cy, 2.5, { 0.95, 0.88, 0.7, 0.85 })
end

local function drawHotbar(S)
    local inv = S.inv
    local cell, gap = 76, 5
    local total = 9 * cell + 8 * gap
    local x0 = math.floor((1920 - total) / 2)
    local y0 = 976
    UI.rect(x0 - 9, y0 - 9, total + 18, cell + 18, { 0.045, 0.035, 0.028, 0.58 }, 16)
    UI.rectOutline(x0 - 9, y0 - 9, total + 18, cell + 18, { 0.78, 0.65, 0.42, 0.25 }, 2, 16)
    for i = 1, 9 do
        local x = x0 + (i - 1) * (cell + gap)
        local selected = (inv.selected == i)
        UI.rect(x, y0, cell, cell, selected and { 0.20, 0.165, 0.125, 0.95 } or { 0.115, 0.095, 0.078, 0.88 }, 9)
        UI.rectOutline(x, y0, cell, cell, selected and { 1.0, 0.87, 0.52, 0.98 } or { 0.42, 0.34, 0.24, 0.55 }, selected and 3 or 1.5, 9)
        local s = inv.slots[i]
        if s then
            local icon = Items.icon(s.id)
            UI.circle(x + cell / 2, y0 + cell - 12, 22, { 0.0, 0.0, 0.0, 0.18 })
            UI.image(icon, x + 8, y0 + 7, cell - 16, cell - 16, 1.0)
            if s.count > 1 then
                local txt = tostring(s.count)
                local w = UI.measureText(txt, 21)
                UI.text(txt, x + cell - 7 - w + 1.5, y0 + cell - 27 + 1.5, 21, { 0, 0, 0, 0.8 }, "left")
                UI.text(txt, x + cell - 7 - w, y0 + cell - 27, 21, { 1.0, 0.98, 0.92, 1.0 }, "left")
            end
        end
    end
    return x0, y0, total
end

local function drawHeldItem(S)
    local inv = S.inv
    local s = inv.slots[inv.selected]
    if not s then return end
    local icon = Items.icon(s.id)
    local p = S.player
    local bob = math.sin(p.bobPhase) * 7.0 * p.bobAmp + math.sin(S.uiTime * 1.6) * 2.5
    local sw = p.swing
    local swing = 0.0
    if sw < 1.0 then swing = math.sin(sw * math.pi) end
    local cx = 1706 + swing * 54
    local cy = 928 + bob - swing * 34
    local ang = -0.24 - swing * 0.62
    -- 手持物品的柔和阴影
    UI.circle(cx - 6, cy + 22, 95, { 0.0, 0.0, 0.0, 0.10 })
    UI.imageRot(icon, cx, cy, 250, 250, ang, 0.97)
end

local function drawCrosshair(S)
    local cx, cy = 960, 540
    local col = { 1.0, 1.0, 1.0, 0.92 }
    local out = { 0.0, 0.0, 0.0, 0.55 }
    -- 外描边
    UI.line(cx - 12, cy, cx - 5, cy, out, 5)
    UI.line(cx + 5, cy, cx + 12, cy, out, 5)
    UI.line(cx, cy - 12, cx, cy - 5, out, 5)
    UI.line(cx, cy + 5, cx, cy + 12, out, 5)
    UI.line(cx - 11, cy, cx - 5, cy, col, 2.2)
    UI.line(cx + 5, cy, cx + 11, cy, col, 2.2)
    UI.line(cx, cy - 11, cx, cy - 5, col, 2.2)
    UI.line(cx, cy + 5, cx, cy + 11, col, 2.2)
end

function HUD.drawPlaying(S)
    HUD.drawTint(S)
    -- 3D 上的世界标记
    HUD.drawSelection(S)
    Drops.draw(S.drops, S.player, S.uiTime)
    drawHeldItem(S)

    local p = S.player
    local inv = S.inv

    drawCrosshair(S)
    drawHearts(S)
    drawClock(S)
    local hx, hy, hw = drawHotbar(S)

    -- 准星下方：目标方块名称 + 工具加成 + 挖掘进度
    if S.target and S.targetName then
        local cy = 562
        shadowText(S.targetName, 960, cy, 23, { 1.0, 0.97, 0.88, 0.92 }, "center")
        if S.targetHint then
            local nw = UI.measureText(S.targetName, 23)
            shadowText(S.targetHint, 960 + nw / 2 + 12, cy + 1, 21, { 1.0, 0.84, 0.42, 0.98 }, "left")
        end
        local mp = (S.mining and S.mining.progress) or 0
        if mp > 0.001 then
            UI.bar(960 - 84, 596, 168, 9, mp, { 0.98, 0.82, 0.42, 0.98 }, { 0.06, 0.05, 0.04, 0.82 }, 4)
        end
    end

    -- 当前选中物品名称（切换时淡出）
    if S.selectedNameTimer and S.selectedNameTimer > 0 and S.selectedName then
        local a = clamp(S.selectedNameTimer / 0.6, 0, 1)
        shadowText(S.selectedName, 960, 932, 28, { 1.0, 0.96, 0.86, a }, "center")
    end

    -- 顶部 toast 提示
    if S.toastTimer and S.toastTimer > 0 and S.toast then
        local a = clamp(S.toastTimer / 0.5, 0, 1)
        local w = UI.measureText(S.toast, 26) + 52
        UI.rect(960 - w / 2, 122, w, 48, { 0.06, 0.05, 0.04, 0.72 * a }, 24)
        UI.rectOutline(960 - w / 2, 122, w, 48, { 0.9, 0.76, 0.5, 0.35 * a }, 2, 24)
        shadowText(S.toast, 960, 132, 26, { 1.0, 0.93, 0.78, a }, "center")
    end

    -- 开局操作提示
    if S.hintTimer and S.hintTimer > 0 then
        local a = clamp(S.hintTimer / 1.8, 0, 1)
        local lines = {
            "WASD 移动  ·  空格 跳跃  ·  Shift 潜行  ·  双击 W / Ctrl+W 疾跑",
            "长按左键 挖掘  ·  右键 放置 / 使用  ·  E 打开背包  ·  1-9 / 滚轮 切换物品",
            "先砍树造工作台与木镐，再挖煤矿做火把；右键工作台可使用 3×3 合成",
        }
        local w = 760
        UI.rect(960 - w / 2, 190, w, 112, { 0.05, 0.045, 0.035, 0.52 * a }, 18)
        UI.rectOutline(960 - w / 2, 190, w, 112, { 0.9, 0.76, 0.5, 0.22 * a }, 2, 18)
        for i, line in ipairs(lines) do
            shadowText(line, 960, 200 + (i - 1) * 31, 22, { 0.98, 0.94, 0.85, 0.92 * a }, "center")
        end
    end

    -- 常驻按键提示
    UI.text("左键 挖掘 · 右键 放置/使用 · E 背包", 24, 1028, 20, { 0.0, 0.0, 0.0, 0.50 }, "left")
    UI.text("左键 挖掘 · 右键 放置/使用 · E 背包", 22, 1026, 20, { 1.0, 0.97, 0.9, 0.66 }, "left")
    UI.text("F5 返回标题", 1898, 1028, 20, { 0.0, 0.0, 0.0, 0.50 }, "right")
    UI.text("F5 返回标题", 1896, 1026, 20, { 1.0, 0.97, 0.9, 0.62 }, "right")

    -- 手持火把 / 夜晚提示（很小）
    if p.headInWater then
        UI.text("水下 · 按住 空格 上浮", 960, 102, 22, { 0.86, 0.95, 1.0, 0.9 }, "center")
    end
end

-- 死亡界面
function HUD.drawDeath(S)
    -- 世界已被暗红渐晕覆盖，HUD 不绘制
end

return HUD
