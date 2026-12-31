-- inventory.lua：36 格背包 + 9 格快捷栏 + 2×2 / 3×3 合成格的数据操作
local Items = scriptImport("scripts/items.lua")
local Recipes = scriptImport("scripts/recipes.lua")

local Inv = {}
Inv.__index = Inv

function Inv.new()
    local self = setmetatable({}, Inv)
    self.slots = {}         -- 1..9 快捷栏，10..36 背包主区
    self.selected = 1
    self.gridN = 2
    self.grid = {}          -- 1..gridN*gridN
    self.cursor = nil       -- {id=,count=}
    return self
end

function Inv:clearAll()
    self.slots = {}
    self.grid = {}
    self.cursor = nil
    self.selected = 1
    self.gridN = 2
end

function Inv:countItem(id)
    local n = 0
    for i = 1, 36 do
        local s = self.slots[i]
        if s and s.id == id then n = n + s.count end
    end
    return n
end

-- 还能容纳多少个 id 物品
function Inv:capacityFor(id)
    local cap = 0
    local maxStack = Items.maxStack(id)
    for i = 1, 36 do
        local s = self.slots[i]
        if not s then
            cap = cap + maxStack
        elseif s.id == id and s.count < maxStack then
            cap = cap + (maxStack - s.count)
        end
    end
    return cap
end

function Inv:addItem(id, count)
    if not id or not count or count <= 0 then return 0 end
    local maxStack = Items.maxStack(id)
    local left = count
    -- 先合并已有堆叠
    for i = 1, 36 do
        if left <= 0 then break end
        local s = self.slots[i]
        if s and s.id == id and s.count < maxStack then
            local add = math.min(maxStack - s.count, left)
            s.count = s.count + add
            left = left - add
        end
    end
    -- 再放入空格（优先快捷栏，然后背包）
    for i = 1, 36 do
        if left <= 0 then break end
        if not self.slots[i] then
            local add = math.min(maxStack, left)
            self.slots[i] = { id = id, count = add }
            left = left - add
        end
    end
    return left
end

function Inv:removeItem(id, count)
    if count <= 0 then return true end
    if self:countItem(id) < count then return false end
    local left = count
    -- 先从背包后部扣除，尽量保留快捷栏里的工具
    for i = 36, 1, -1 do
        if left <= 0 then break end
        local s = self.slots[i]
        if s and s.id == id then
            local take = math.min(s.count, left)
            s.count = s.count - take
            left = left - take
            if s.count <= 0 then self.slots[i] = nil end
        end
    end
    return left == 0
end

function Inv:selectedStack()
    return self.slots[self.selected]
end

function Inv:selectedItemId()
    local s = self.slots[self.selected]
    return s and s.id or nil
end

function Inv:select(index)
    index = ((index - 1) % 9) + 1
    local changed = self.selected ~= index
    self.selected = index
    return changed
end

function Inv:cycleSelected(dir)
    local idx = self.selected + dir
    if idx < 1 then idx = 9 elseif idx > 9 then idx = 1 end
    return self:select(idx)
end

-- --------------------------- 合成格 ---------------------------------------
function Inv:openCrafting(n)
    self.gridN = n
    self.grid = {}
    self.recipeMsg = nil
    self.recipeMsgTimer = 0
end

function Inv:gridIndex(r, c)
    return (r - 1) * self.gridN + c
end

function Inv:resultPreview()
    return Recipes.matchGrid(self.grid, self.gridN)
end

-- 消耗一次合成材料（调用前请确认产物去处）
function Inv:consumeCraft()
    local n = self.gridN
    for i = 1, n * n do
        local s = self.grid[i]
        if s then
            s.count = s.count - 1
            if s.count <= 0 then self.grid[i] = nil end
        end
    end
end

-- 将合成格里的物品放回背包；返回放不下的列表 {{id,count},...} 并保留在合成格中
function Inv:returnGrid()
    local leftovers = {}
    local n = self.gridN
    for i = 1, n * n do
        local s = self.grid[i]
        if s then
            local left = self:addItem(s.id, s.count)
            if left <= 0 then
                self.grid[i] = nil
            else
                s.count = left
            end
        end
    end
    for i = 1, n * n do
        local s = self.grid[i]
        if s then leftovers[#leftovers + 1] = { id = s.id, count = s.count } end
    end
    return leftovers
end

function Inv:returnCursor()
    if not self.cursor then return 0 end
    local left = self:addItem(self.cursor.id, self.cursor.count)
    if left <= 0 then
        self.cursor = nil
    else
        self.cursor.count = left
    end
    return left
end

-- 关闭背包时回收光标与合成格物品；放不下的作为掉落物返回（调用后清空）
function Inv:collectLeftovers()
    local drops = {}
    if self.cursor then
        local left = self:addItem(self.cursor.id, self.cursor.count)
        if left > 0 then drops[#drops + 1] = { id = self.cursor.id, count = left } end
        self.cursor = nil
    end
    local n = self.gridN
    for i = 1, n * n do
        local s = self.grid[i]
        if s then
            local left = self:addItem(s.id, s.count)
            if left > 0 then drops[#drops + 1] = { id = s.id, count = left } end
            self.grid[i] = nil
        end
    end
    self.grid = {}
    return drops
end

function Inv:canCraftFromInventory(rec)
    for _, req in ipairs(rec.reqs) do
        if self:countItem(req.id) < req.count then return false end
    end
    return true
end

-- 配方书一键摆放：把材料从背包放进合成格（每种材料每格 1 个，即一份配方）
function Inv:autoFillRecipe(rec)
    local pat = Recipes.placeablePattern(rec, self.gridN)
    if not pat then return false, "需要工作台（3×3 合成格）" end
    if not self:canCraftFromInventory(rec) then return false, "材料不足" end
    -- 整理背包里的光标与旧合成格物品
    if self.cursor then
        if self:returnCursor() > 0 then return false, "背包已满，先腾出空间" end
    end
    local old = self:returnGrid()
    if #old > 0 then return false, "背包已满，放不回旧材料" end
    -- 扣除材料
    for _, req in ipairs(rec.reqs) do
        if not self:removeItem(req.id, req.count) then
            -- 理论上不会发生（前面已检查），若发生则尽量返还
            return false, "材料不足"
        end
    end
    self.grid = {}
    for r = 1, #pat do
        for c = 1, #pat[r] do
            local id = pat[r][c]
            if id then
                self.grid[(r - 1) * self.gridN + c] = { id = id, count = 1 }
            end
        end
    end
    return true, "已按配方摆放，点击结果格完成合成"
end

return Inv
