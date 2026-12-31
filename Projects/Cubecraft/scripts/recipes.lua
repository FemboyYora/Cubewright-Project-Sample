-- recipes.lua：2×2 / 3×3 合成配方与形状匹配
local Items = scriptImport("scripts/items.lua")
local R = {}

-- 图案：行数组；"" 表示空格。合成格匹配时自动裁掉四周的空行空列，因此配方可以放在任意位置。
R.LIST = {
    {
        id = "planks", result = "oak_planks", count = 4, gridLabel = "2×2 或 3×3",
        patterns = { { { "oak_log" } } },
    },
    {
        id = "stick", result = "stick", count = 4, gridLabel = "2×2 或 3×3",
        patterns = { { { "oak_planks" }, { "oak_planks" } } },
    },
    {
        id = "crafting_table", result = "crafting_table", count = 1, gridLabel = "2×2 或 3×3",
        patterns = { { { "oak_planks", "oak_planks" }, { "oak_planks", "oak_planks" } } },
    },
    {
        id = "torch", result = "torch", count = 4, gridLabel = "2×2 或 3×3",
        patterns = { { { "coal" }, { "stick" } } },
    },
    {
        id = "wooden_pickaxe", result = "wooden_pickaxe", count = 1, gridLabel = "3×3",
        patterns = { {
            { "oak_planks", "oak_planks", "oak_planks" },
            { "", "stick", "" },
            { "", "stick", "" },
        } },
    },
    {
        id = "wooden_axe", result = "wooden_axe", count = 1, gridLabel = "3×3",
        patterns = {
            { { "oak_planks", "oak_planks" }, { "oak_planks", "stick" }, { "", "stick" } },
            { { "oak_planks", "oak_planks" }, { "stick", "oak_planks" }, { "stick", "" } },
        },
    },
    {
        id = "wooden_shovel", result = "wooden_shovel", count = 1, gridLabel = "3×3",
        patterns = { { { "oak_planks" }, { "stick" }, { "stick" } } },
    },
    {
        id = "wooden_sword", result = "wooden_sword", count = 1, gridLabel = "3×3",
        patterns = { { { "oak_planks" }, { "oak_planks" }, { "stick" } } },
    },
    {
        id = "wooden_hoe", result = "wooden_hoe", count = 1, gridLabel = "3×3",
        patterns = {
            { { "oak_planks", "oak_planks" }, { "", "stick" }, { "", "stick" } },
            { { "oak_planks", "oak_planks" }, { "stick", "" }, { "stick", "" } },
        },
    },
}

-- 空格统一用 false 占位（而不是 nil），保证 #row 长度可靠
local function cellValue(v)
    if v == nil or v == "" or v == false then return false end
    return v
end

-- 把矩形图案裁掉四周空行空列
local function trimPattern(rows)
    local h = #rows
    local w = 0
    for r = 1, h do
        if #rows[r] > w then w = #rows[r] end
    end
    local minR, maxR, minC, maxC = h + 1, 0, w + 1, 0
    for r = 1, h do
        for c = 1, w do
            if cellValue(rows[r][c]) ~= false then
                if r < minR then minR = r end
                if r > maxR then maxR = r end
                if c < minC then minC = c end
                if c > maxC then maxC = c end
            end
        end
    end
    if maxR < minR then return nil end
    local out = {}
    for r = minR, maxR do
        local row = {}
        for c = minC, maxC do
            row[#row + 1] = cellValue(rows[r][c])
        end
        out[#out + 1] = row
    end
    return out
end

-- 预计算：裁好的图案、需求清单、描述文案
local function buildMeta()
    for _, rec in ipairs(R.LIST) do
        rec.name = Items.name(rec.result)
        rec.icon = Items.icon(rec.result)
        rec._trim = {}
        for i, pat in ipairs(rec.patterns) do
            rec._trim[i] = trimPattern(pat)
        end
        local counts, order = {}, {}
        local first = rec._trim[1]
        for r = 1, #first do
            for c = 1, #first[r] do
                local id = first[r][c]
                if id then
                    if not counts[id] then
                        counts[id] = 0
                        order[#order + 1] = id
                    end
                    counts[id] = counts[id] + 1
                end
            end
        end
        rec.reqs = {}
        local parts = {}
        for _, id in ipairs(order) do
            rec.reqs[#rec.reqs + 1] = { id = id, count = counts[id] }
            parts[#parts + 1] = Items.name(id) .. "×" .. counts[id]
        end
        rec.reqText = table.concat(parts, "  ")
        rec.gridSize = (#first <= 2 and #first[1] <= 2) and 2 or 3
        -- 记录一个可放置的最小包围尺寸（全部镜像图案中最小）
        local minW, minH = 99, 99
        for _, tp in ipairs(rec._trim) do
            if tp then
                if #tp < minH then minH = #tp end
                if #tp[1] < minW then minW = #tp[1] end
            end
        end
        -- 实际放置优先选能塞进当前格子的朝向
        rec.minW, rec.minH = minW, minH
    end
end
buildMeta()

-- 从合成格提取裁剪后的图案（合成格元素为 {id=,count=} 或 nil）
local function trimGrid(grid, n)
    local rows = {}
    for r = 1, n do
        local row = {}
        for c = 1, n do
            local slot = grid[(r - 1) * n + c]
            row[c] = (slot and slot.id) or false
        end
        rows[r] = row
    end
    return trimPattern(rows)
end

local function sameShape(a, b)
    if not a or not b then return false end
    if #a ~= #b or #a[1] ~= #b[1] then return false end
    for r = 1, #a do
        for c = 1, #a[r] do
            if a[r][c] ~= b[r][c] then return false end
        end
    end
    return true
end

function R.matchGrid(grid, n)
    local trimmed = trimGrid(grid, n)
    if not trimmed then return nil end
    for _, rec in ipairs(R.LIST) do
        for _, tp in ipairs(rec._trim) do
            if sameShape(tp, trimmed) then return rec end
        end
    end
    return nil
end

-- 返回能放进 n×n 合成格的第一个图案（裁剪后）
function R.placeablePattern(rec, n)
    for _, tp in ipairs(rec._trim) do
        if tp and #tp <= n and #tp[1] <= n then return tp end
    end
    return nil
end

-- 某配方在 n×n 格子下是否放得下
function R.fitsGrid(rec, n)
    return R.placeablePattern(rec, n) ~= nil
end

return R
