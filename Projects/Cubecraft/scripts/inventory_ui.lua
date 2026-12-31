-- inventory_ui.lua：背包/工作台界面（2×2 / 3×3 合成、配方书、光标拖放、提示）
local Config = scriptImport("scripts/config.lua")
local Items = scriptImport("scripts/items.lua")
local Recipes = scriptImport("scripts/recipes.lua")
local Audio = scriptImport("scripts/audio.lua")

local UIx = {}
local C = Config.COLORS

local CELL = 78
local GAP = 6

local function inside(r, x, y)
    return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

local function shadowText(text, x, y, size, color, align)
    local a = color[4] or 1.0
    UI.text(text, x + 2, y + 2, size, { 0.0, 0.0, 0.0, 0.6 * a }, align)
    UI.text(text, x, y, size, color, align)
end

-- 纯布局（绘制与点击命中共用）
function UIx.layout(gridN, selected)
    local L = {}
    L.panel = { x = 168, y = 52, w = 1584, h = 976 }
    L.craftCard = { x = 204, y = 146, w = 800, h = 406 }
    L.recipePanel = { x = 1016, y = 146, w = 708, h = 832 }
    L.clear = { x = 752, y = 330, w = 124, h = 46 }

    local n = gridN
    local total = n * CELL + (n - 1) * GAP
    local cx, cy = 366, 356
    local sx = cx - math.floor(total / 2)
    local sy = cy - math.floor(total / 2)
    L.gridX, L.gridY, L.gridTotal, L.gridCenterX, L.gridCenterY = sx, sy, total, cx, cy
    L.result = { x = 622, y = 308, w = 96, h = 96, kind = "result" }
    L.craft = {}
    for r = 1, n do
        for c = 1, n do
            L.craft[#L.craft + 1] = {
                x = sx + (c - 1) * (CELL + GAP), y = sy + (r - 1) * (CELL + GAP),
                w = CELL, h = CELL, kind = "craft", slot = (r - 1) * n + c,
            }
        end
    end
    L.arrow = { x1 = sx + total + 18, x2 = 622 - 22, y = cy }

    local invX, invY0, rowStep = 236, 612, 84
    L.invX, L.invY0, L.hotY = invX, invY0, 884
    L.inv = {}
    for r = 0, 2 do
        for c = 0, 8 do
            L.inv[#L.inv + 1] = {
                x = invX + c * (CELL + GAP), y = invY0 + r * rowStep,
                w = CELL, h = CELL, kind = "inv", slot = 10 + r * 9 + c,
            }
        end
    end
    L.hot = {}
    for i = 1, 9 do
        L.hot[#L.hot + 1] = {
            x = invX + (i - 1) * (CELL + GAP), y = L.hotY,
            w = CELL, h = CELL, kind = "inv", slot = i,
        }
    end
    L.recipes = {}
    local ry0, rh, rstep = 238, 72, 77
    for i = 1, #Recipes.LIST do
        L.recipes[#L.recipes + 1] = {
            x = 1030, y = ry0 + (i - 1) * rstep, w = 680, h = rh, idx = i,
        }
    end
    L.selected = selected
    L.gridN = n
    return L
end

local function hitSlot(L, mx, my)
    local slots = { L.result }
    for _, r in ipairs(L.craft) do slots[#slots + 1] = r end
    for _, r in ipairs(L.inv) do slots[#slots + 1] = r end
    for _, r in ipairs(L.hot) do slots[#slots + 1] = r end
    for _, r in ipairs(slots) do
        if inside(r, mx, my) then return r end
    end
    return nil
end

local function hitRecipe(L, mx, my)
    for _, r in ipairs(L.recipes) do
        if inside(r, mx, my) then return r end
    end
    return nil
end

-- 读取某格子的物品堆叠
local function stackAt(inv, hit)
    if hit.kind == "result" then
        local rec = inv:resultPreview()
        if rec then return { id = rec.result, count = rec.count } end
        return nil
    elseif hit.kind == "craft" then
        return inv.grid[hit.slot]
    else
        return inv.slots[hit.slot]
    end
end

local function setStack(inv, hit, stack)
    if hit.kind == "craft" then
        inv.grid[hit.slot] = stack
    else
        inv.slots[hit.slot] = stack
    end
end

local function quickMove(inv, hit)
    if hit.kind == "result" then
        local crafted = 0
        for _ = 1, 64 do
            local rec = inv:resultPreview()
            if not rec then break end
            if inv:capacityFor(rec.result) < rec.count then break end
            inv:consumeCraft()
            local left = inv:addItem(rec.result, rec.count)
            if left > 0 then
                inv:addItem(rec.result, left)
                break
            end
            crafted = crafted + 1
        end
        if crafted > 0 then Audio.play("craft", 0.72) end
        return
    end
    if hit.kind == "craft" then
        local s = inv.grid[hit.slot]
        if not s then return end
        local left = inv:addItem(s.id, s.count)
        if left <= 0 then inv.grid[hit.slot] = nil else s.count = left end
        if left < s.count or left <= 0 then Audio.play("click", 0.4) end
        return
    end
    local from = hit.slot
    local stack = inv.slots[from]
    if not stack then return end
    local orig = stack.count
    local id = stack.id
    local maxStack = Items.maxStack(id)
    local left = orig
    local lo, hi = (from <= 9) and 10 or 1, (from <= 9) and 36 or 9
    for i = lo, hi do
        if left <= 0 then break end
        local s = inv.slots[i]
        if s and s.id == id and s.count < maxStack then
            local add = math.min(maxStack - s.count, left)
            s.count = s.count + add
            left = left - add
        end
    end
    for i = lo, hi do
        if left <= 0 then break end
        if not inv.slots[i] then
            local add = math.min(maxStack, left)
            inv.slots[i] = { id = id, count = add }
            left = left - add
        end
    end
    if left <= 0 then
        inv.slots[from] = nil
        Audio.play("click", 0.4)
    else
        stack.count = left
        if left < orig then Audio.play("click", 0.4) end
    end
end

-- 返回 true 表示本次点击被界面消费
function UIx.handleClick(S, mx, my, button, shift)
    local inv = S.inv
    local L = UIx.layout(inv.gridN, inv.selected)
    if inside(L.clear, mx, my) then return false end -- 交给 UI.button("inv_clear")
    local hit = hitSlot(L, mx, my)

    if hit then
        if hit.kind == "result" then
            if button == 0 and shift then
                quickMove(inv, hit)
            else
                local rec = inv:resultPreview()
                if not rec then return true end
                local cur = inv.cursor
                if not cur then
                    inv:consumeCraft()
                    inv.cursor = { id = rec.result, count = rec.count }
                    Audio.play("craft", 0.72)
                elseif cur.id == rec.result and cur.count + rec.count <= Items.maxStack(rec.result) then
                    inv:consumeCraft()
                    cur.count = cur.count + rec.count
                    Audio.play("craft", 0.72)
                end
            end
            return true
        end

        if button == 0 and shift and not inv.cursor then
            quickMove(inv, hit)
            return true
        end

        local s = stackAt(inv, hit)
        local cur = inv.cursor
        if button == 0 then
            if not cur then
                if s then
                    inv.cursor = s
                    setStack(inv, hit, nil)
                    Audio.play("click", 0.38)
                end
            elseif not s then
                setStack(inv, hit, cur)
                inv.cursor = nil
                Audio.play("click", 0.42)
            elseif s.id == cur.id then
                local maxStack = Items.maxStack(s.id)
                if s.count < maxStack then
                    local move = math.min(maxStack - s.count, cur.count)
                    s.count = s.count + move
                    cur.count = cur.count - move
                    if cur.count <= 0 then inv.cursor = nil end
                    Audio.play("click", 0.42)
                end
            else
                setStack(inv, hit, cur)
                inv.cursor = s
                Audio.play("click", 0.42)
            end
        elseif button == 1 then
            if not cur then
                if s then
                    local take = math.ceil(s.count / 2)
                    inv.cursor = { id = s.id, count = take }
                    s.count = s.count - take
                    if s.count <= 0 then setStack(inv, hit, nil) end
                    Audio.play("click", 0.38)
                end
            elseif not s then
                setStack(inv, hit, { id = cur.id, count = 1 })
                cur.count = cur.count - 1
                if cur.count <= 0 then inv.cursor = nil end
                Audio.play("click", 0.4)
            elseif s.id == cur.id and s.count < Items.maxStack(s.id) then
                s.count = s.count + 1
                cur.count = cur.count - 1
                if cur.count <= 0 then inv.cursor = nil end
                Audio.play("click", 0.4)
            end
        end
        return true
    end

    local rr = hitRecipe(L, mx, my)
    if rr then
        if button == 0 then
            local rec = Recipes.LIST[rr.idx]
            local ok, msg = inv:autoFillRecipe(rec)
            inv.recipeMsg = msg
            inv.recipeMsgOk = ok
            inv.recipeMsgTimer = 2.6
            Audio.play(ok and "click" or "close", ok and 0.55 or 0.42)
        end
        return true
    end

    local inPanel = inside(L.panel, mx, my)
    if not inPanel and inv.cursor then
        -- 点击面板外：把光标物品丢到世界里
        if button == 0 then
            local drop = { id = inv.cursor.id, count = inv.cursor.count }
            inv.cursor = nil
            Audio.play("pop", 0.4)
            return drop
        elseif button == 1 then
            local drop = { id = inv.cursor.id, count = 1 }
            inv.cursor.count = inv.cursor.count - 1
            if inv.cursor.count <= 0 then inv.cursor = nil end
            Audio.play("pop", 0.35)
            return drop
        end
    end
    return not inPanel
end

-- ---------------------------------------------------------------------------
-- 绘制
-- ---------------------------------------------------------------------------
local function drawSlot(r, stack, opts)
    opts = opts or {}
    local hover = UI.hovered(r.x, r.y, r.w, r.h)
    local bg = hover and C.slotHover or C.slot
    if opts.selected then bg = { 0.23, 0.19, 0.14, 0.98 } end
    UI.rect(r.x, r.y, r.w, r.h, bg, 9)
    -- 内凹高光/阴影让格子更有立体感
    UI.rect(r.x + 3, r.y + 3, r.w - 6, 2, { 1.0, 0.95, 0.82, 0.06 }, 1)
    UI.rect(r.x + 3, r.y + r.h - 5, r.w - 6, 2, { 0.0, 0.0, 0.0, 0.25 }, 1)
    local border = opts.selected and { 1.0, 0.87, 0.52, 0.98 } or (hover and { 1.0, 0.86, 0.55, 0.9 } or { 0.38, 0.31, 0.22, 0.78 })
    UI.rectOutline(r.x, r.y, r.w, r.h, border, opts.selected and 3 or (hover and 2 or 1.5), 9)
    if stack then
        local pad = opts.big and 10 or 8
        local sz = opts.big and (r.w - 18) or (r.w - 16)
        UI.image(Items.icon(stack.id), r.x + pad, r.y + pad - (opts.big and 0 or 2), sz, sz, 1.0)
        if stack.count > 1 then
            local txt = tostring(stack.count)
            local tw = UI.measureText(txt, 21)
            UI.text(txt, r.x + r.w - 8 - tw + 1.5, r.y + r.h - 27 + 1.5, 21, { 0, 0, 0, 0.82 }, "left")
            UI.text(txt, r.x + r.w - 8 - tw, r.y + r.h - 27, 21, { 1.0, 0.98, 0.92, 1.0 }, "left")
        end
    end
    return hover
end

local function drawArrow(L)
    local y = L.arrow.y
    local x1, x2 = L.arrow.x1, L.arrow.x2
    local col = { 0.86, 0.74, 0.50, 0.9 }
    UI.line(x1, y, x2, y, col, 6)
    UI.line(x2, y, x2 - 14, y - 11, col, 6)
    UI.line(x2, y, x2 - 14, y + 11, col, 6)
    UI.line(x1 + 14, y, x2, y, { 1.0, 0.93, 0.76, 0.9 }, 2)
end

function UIx.draw(S)
    local inv = S.inv
    local n = inv.gridN
    local L = UIx.layout(n, inv.selected)
    local mx, my = UI.mouseX(), UI.mouseY()
    local isTable = (n == 3)
    local time = S.uiTime or 0

    -- 全屏压暗
    UI.rect(0, 0, 1920, 1080, { 0.012, 0.014, 0.022, 0.58 }, 0)

    -- 主面板
    local P = L.panel
    UI.rect(P.x + 8, P.y + 10, P.w, P.h, { 0.0, 0.0, 0.0, 0.35 }, 24)
    UI.rect(P.x, P.y, P.w, P.h, C.panel, 24)
    UI.rect(P.x + 16, P.y + 3, P.w - 32, 3, { 1.0, 0.93, 0.76, 0.16 }, 2)
    UI.rectOutline(P.x, P.y, P.w, P.h, C.border, 3, 24)
    UI.rectOutline(P.x + 6, P.y + 6, P.w - 12, P.h - 12, { 0.25, 0.20, 0.14, 0.7 }, 1.5, 20)

    -- 标题栏
    shadowText(isTable and "工作台" or "背包", 222, 76, 46, { 1.0, 0.92, 0.74, 1.0 }, "left")
    local sub = isTable and "3×3 合成台已就绪 · 按 E 关闭 · 点击格子拿起 / 放下，右键拆分" or "随身背包 · 按 E 关闭 · 点击格子拿起 / 放下，右键拆分"
    UI.text(sub, 430, 96, 23, { 0.83, 0.77, 0.66, 0.88 }, "left")
    local badgeText = isTable and "合成格  3 × 3" or "合成格  2 × 2"
    local bw = UI.measureText(badgeText, 24) + 44
    local bx = P.x + P.w - 34 - bw
    UI.rect(bx, 80, bw, 44, isTable and { 0.17, 0.29, 0.15, 0.95 } or { 0.24, 0.19, 0.14, 0.95 }, 22)
    UI.rectOutline(bx, 80, bw, 44, isTable and { 0.55, 0.84, 0.42, 0.8 } or C.border, 2, 22)
    UI.text(badgeText, bx + bw / 2, 87, 24, isTable and { 0.78, 0.98, 0.65, 1.0 } or C.text, "center")

    -- 合成卡片
    local CC = L.craftCard
    UI.rect(CC.x, CC.y, CC.w, CC.h, C.panelDark, 16)
    UI.rectOutline(CC.x, CC.y, CC.w, CC.h, { 0.36, 0.29, 0.20, 0.65 }, 1.5, 16)
    UI.text("合成", 228, 162, 30, { 1.0, 0.89, 0.66, 1.0 }, "left")
    UI.text(isTable and "3×3 工作台配方" or "2×2 随身配方（工具需要工作台）", 300, 169, 21, { 0.78, 0.72, 0.61, 0.78 }, "left")

    -- 合成格
    for _, r in ipairs(L.craft) do
        drawSlot(r, inv.grid[r.slot], {})
    end
    drawArrow(L)

    -- 结果格
    local rec = inv:resultPreview()
    local resultStack = rec and { id = rec.result, count = rec.count } or nil
    if rec then
        local pulse = 0.24 + 0.08 * math.sin(time * 4.2)
        UI.image("textures/ui_glow.png", L.result.x - 20, L.result.y - 20, 136, 136, pulse, { 1.0, 0.80, 0.36 })
    end
    drawSlot(L.result, resultStack, { big = true })
    if rec then
        UI.rectOutline(L.result.x - 3, L.result.y - 3, L.result.w + 6, L.result.h + 6, { 1.0, 0.86, 0.48, 0.55 + 0.2 * math.sin(time * 4.2) }, 2.5, 12)
    end

    -- 清空按钮 + 小提示
    UI.button("inv_clear", "清空合成格", L.clear.x, L.clear.y, L.clear.w, L.clear.h, {
        color = { 0.22, 0.18, 0.135, 0.96 }, hover = { 0.34, 0.275, 0.20, 1.0 }, fontSize = 21,
    })
    UI.text("点击右侧配方", 760, 398, 20, { 0.82, 0.76, 0.65, 0.78 }, "left")
    UI.text("自动摆放材料", 760, 424, 20, { 0.82, 0.76, 0.65, 0.78 }, "left")
    UI.text("点击结果格合成", 760, 450, 20, { 1.0, 0.86, 0.52, 0.86 }, "left")

    -- 配方反馈信息
    if inv.recipeMsg and inv.recipeMsgTimer and inv.recipeMsgTimer > 0 then
        local a = math.min(1.0, inv.recipeMsgTimer / 0.4)
        local col = inv.recipeMsgOk and { 0.68, 0.94, 0.52, a } or { 1.0, 0.58, 0.44, a }
        UI.circle(236, 525, 5, col)
        UI.text(inv.recipeMsg, 250, 511, 22, col, "left")
    end

    -- 背包标题
    UI.text("物品栏", 236, 572, 27, { 1.0, 0.89, 0.68, 1.0 }, "left")
    UI.rect(336, 589, 650, 1.5, { 0.55, 0.44, 0.28, 0.35 }, 1)

    -- 背包格子 & 快捷栏
    for _, r in ipairs(L.inv) do
        drawSlot(r, inv.slots[r.slot], {})
    end
    UI.text("快捷栏", 236, 860, 18, { 0.78, 0.72, 0.61, 0.65 }, "left")
    UI.rect(310, 871, 676, 1.5, { 0.55, 0.44, 0.28, 0.25 }, 1)
    for _, r in ipairs(L.hot) do
        drawSlot(r, inv.slots[r.slot], { selected = (r.slot == inv.selected) })
    end

    -- 配方书面板
    local RP = L.recipePanel
    UI.rect(RP.x, RP.y, RP.w, RP.h, C.panelDark, 16)
    UI.rectOutline(RP.x, RP.y, RP.w, RP.h, { 0.36, 0.29, 0.20, 0.65 }, 1.5, 16)
    UI.text("配方书", RP.x + 16, 160, 30, { 1.0, 0.89, 0.66, 1.0 }, "left")
    UI.text("点击可合成的配方，自动把材料摆进左侧合成格", RP.x + 104, 169, 20, { 0.78, 0.72, 0.61, 0.78 }, "left")

    for i, rr in ipairs(L.recipes) do
        local recipe = Recipes.LIST[rr.idx]
        local fits = Recipes.fitsGrid(recipe, n)
        local have = inv:canCraftFromInventory(recipe)
        local available = fits and have
        local hover = inside(rr, mx, my)
        local bg, border, statusText, statusCol
        if available then
            bg = hover and { 0.19, 0.25, 0.14, 0.96 } or { 0.12, 0.145, 0.095, 0.9 }
            border = hover and { 0.68, 0.94, 0.52, 0.9 } or { 0.42, 0.58, 0.30, 0.55 }
            statusText = "可合成"
            statusCol = { 0.68, 0.94, 0.52, 1.0 }
        else
            bg = hover and { 0.17, 0.14, 0.11, 0.96 } or { 0.105, 0.088, 0.072, 0.86 }
            border = hover and { 0.60, 0.50, 0.36, 0.8 } or { 0.30, 0.25, 0.19, 0.5 }
            if not fits then
                statusText = "需要工作台"
                statusCol = { 1.0, 0.63, 0.38, 0.95 }
            else
                statusText = "材料不足"
                statusCol = { 0.72, 0.67, 0.58, 0.85 }
            end
        end
        UI.rect(rr.x, rr.y, rr.w, rr.h, bg, 12)
        UI.rectOutline(rr.x, rr.y, rr.w, rr.h, border, hover and 2 or 1.5, 12)
        UI.image(Items.icon(recipe.result), rr.x + 12, rr.y + 9, 54, 54, available and 1.0 or 0.42)
        UI.text(recipe.name, rr.x + 78, rr.y + 8, 27, available and { 0.98, 0.94, 0.85, 1.0 } or { 0.78, 0.73, 0.64, 0.92 }, "left")
        UI.text(recipe.reqText, rr.x + 78, rr.y + 42, 19, { 0.80, 0.75, 0.65, available and 0.86 or 0.62 }, "left")
        local sw = UI.measureText(statusText, 21)
        local pillW = sw + 26
        UI.rect(rr.x + rr.w - pillW - 12, rr.y + 21, pillW, 31, { 0.0, 0.0, 0.0, 0.24 }, 15)
        UI.text(statusText, rr.x + rr.w - 25, rr.y + 24, 21, statusCol, "right")
    end

    -- 悬停提示（手里没拿东西时）
    local hovered = hitSlot(L, mx, my)
    if hovered and not inv.cursor then
        local st = stackAt(inv, hovered)
        if st then
            local def = Items.def(st.id)
            if def then
                local nw = UI.measureText(def.name, 25)
                local dw = UI.measureText(def.desc or "", 19)
                local tw = math.max(nw, dw) + 30
                local th = 76
                local tx = mx + 24
                local ty = my + 26
                if tx + tw > 1890 then tx = mx - tw - 14 end
                if ty + th > 1062 then ty = my - th - 12 end
                if tx < 10 then tx = 10 end
                if ty < 10 then ty = 10 end
                UI.rect(tx + 3, ty + 4, tw, th, { 0.0, 0.0, 0.0, 0.35 }, 10)
                UI.rect(tx, ty, tw, th, { 0.075, 0.062, 0.05, 0.97 }, 10)
                UI.rectOutline(tx, ty, tw, th, { 0.82, 0.68, 0.42, 0.8 }, 2, 10)
                UI.text(def.name, tx + 15, ty + 11, 25, { 1.0, 0.9, 0.65, 1.0 }, "left")
                UI.text(def.desc or "", tx + 15, ty + 44, 19, { 0.86, 0.81, 0.72, 0.95 }, "left")
            end
        end
    end

    -- 光标上的物品
    if inv.cursor then
        local s = inv.cursor
        UI.circle(mx + 4, my + 6, 36, { 0.0, 0.0, 0.0, 0.28 })
        UI.image(Items.icon(s.id), mx - 32, my - 34, 64, 64, 1.0)
        if s.count > 1 then
            local txt = tostring(s.count)
            local tw = UI.measureText(txt, 22)
            UI.text(txt, mx + 28 - tw + 2, my + 14, 22, { 0, 0, 0, 0.85 }, "left")
            UI.text(txt, mx + 28 - tw, my + 12, 22, { 1.0, 0.98, 0.92, 1.0 }, "left")
        end
    end

    -- 底部说明条
    UI.text("左键：拿起 / 放下整组   右键：拿起一半 / 放下一个   Shift+左键：快速移动 / 一键合成", 960, 1004, 20, { 0.86, 0.80, 0.69, 0.58 }, "center")
end

return UIx
