-- maze.lua：地牢迷宫的程序化生成（纯逻辑，无渲染依赖）
--   · 递归回溯生成完美迷宫，再随机打通部分隔墙形成环路
--   · 随机挖出2x2逻辑格的房间（供领域守卫驻守）
--   · 沿起点→终点的最短路径开凿单格跑酷深坑（需要助跑跳跃跨越），并附带少量场外坑
local Config = scriptImport("scripts/config.lua")

local Maze = {}
Maze.__index = Maze

local WALL = 1
local FLOOR = 0
local DIRS = { {1, 0}, {-1, 0}, {0, 1}, {0, -1} }

function Maze.new(N, rng)
    local self = setmetatable({}, Maze)
    self.N = N
    self.cols = 2 * N + 1
    self.rows = 2 * N + 1
    self.P = Config.CELL
    self.rng = rng
    self.T = {}
    for z = 0, self.rows - 1 do
        self.T[z] = {}
        for x = 0, self.cols - 1 do self.T[z][x] = WALL end
    end
    self.pits = {}
    self.rooms = {}
    -- 起点与终点都放在3x3瓦片的小型石室中央（给第三人称相机留出活动空间，也让终点更有仪式感）
    self.start = { x = 2, z = 2 }
    self.goal = { x = 2 * N - 1, z = 2 * N - 1 }
    self.startRoom = { x0 = 1, z0 = 1, x1 = 3, z1 = 3 }
    self.goalRoom = { x0 = 2 * N - 3, z0 = 2 * N - 3, x1 = 2 * N - 1, z1 = 2 * N - 1 }
    self:carve(rng)
    self:carveChamber(self.startRoom)
    self:carveChamber(self.goalRoom)
    self:addLoops(rng, 0.14)
    self:addRooms(rng, Config.ROOM_COUNT)
    self:addPits(rng, Config.PIT_COUNT)
    self:computeBlocked()
    return self
end

function Maze:setFloor(tx, tz)
    if tx >= 0 and tx < self.cols and tz >= 0 and tz < self.rows then
        self.T[tz][tx] = FLOOR
    end
end

-- 递归回溯（迭代版）
function Maze:carve(rng)
    local N = self.N
    local visited = {}
    local stack = { { 0, 0 } }
    visited[0] = true
    self:setFloor(1, 1)
    while #stack > 0 do
        local top = stack[#stack]
        local cx, cz = top[1], top[2]
        local cands = {}
        for _, d in ipairs(DIRS) do
            local nx, nz = cx + d[1], cz + d[2]
            if nx >= 0 and nx < N and nz >= 0 and nz < N and not visited[nz * N + nx] then
                cands[#cands + 1] = { nx, nz, d[1], d[2] }
            end
        end
        if #cands == 0 then
            table.remove(stack)
        else
            local c = cands[rng:int(1, #cands)]
            local nx, nz, dx, dz = c[1], c[2], c[3], c[4]
            self:setFloor(cx * 2 + 1 + dx, cz * 2 + 1 + dz)
            self:setFloor(nx * 2 + 1, nz * 2 + 1)
            visited[nz * N + nx] = true
            stack[#stack + 1] = { nx, nz }
        end
    end
end

function Maze:carveChamber(r)
    for tz = r.z0, r.z1 do
        for tx = r.x0, r.x1 do self.T[tz][tx] = FLOOR end
    end
end

function Maze:inChamber(tx, tz)
    for _, r in ipairs({ self.startRoom, self.goalRoom }) do
        if tx >= r.x0 and tx <= r.x1 and tz >= r.z0 and tz <= r.z1 then return true end
    end
    return false
end

-- 随机打通部分隔墙，让迷宫出现环路（减少死胡同，增加探索选择）
function Maze:addLoops(rng, p)
    for tz = 2, self.rows - 3 do
        for tx = 2, self.cols - 3 do
            if self.T[tz][tx] == WALL and ((tx + tz) % 2 == 1) then
                local a, b
                if tx % 2 == 0 then -- 左右两格之间的隔墙
                    a, b = self.T[tz][tx - 1], self.T[tz][tx + 1]
                else               -- 上下两格之间的隔墙
                    a, b = self.T[tz - 1][tx], self.T[tz + 1][tx]
                end
                if a == FLOOR and b == FLOOR and rng:next() < p then
                    self.T[tz][tx] = FLOOR
                end
            end
        end
    end
end

function Maze:inRoom(tx, tz)
    for _, r in ipairs(self.rooms) do
        if tx >= r.x0 and tx <= r.x1 and tz >= r.z0 and tz <= r.z1 then return true end
    end
    return false
end

-- 挖出2x2逻辑格的房间（对应3x3瓦片的开阔地）
function Maze:addRooms(rng, count)
    local N = self.N
    local cands = {}
    for cz = 2, N - 4 do
        for cx = 2, N - 4 do
            cands[#cands + 1] = { cx, cz }
        end
    end
    -- 洗牌
    for i = #cands, 2, -1 do
        local j = rng:int(1, i)
        cands[i], cands[j] = cands[j], cands[i]
    end
    for _, c in ipairs(cands) do
        if #self.rooms >= count then break end
        local cx, cz = c[1], c[2]
        local nearStart = (cx <= 2 and cz <= 2)
        local nearGoal = (cx >= N - 4 and cz >= N - 4)
        if not nearStart and not nearGoal then
            local ok = true
            for _, r in ipairs(self.rooms) do
                -- 两个房间在横纵方向至少间隔3个逻辑格（不重叠且留有通道空间）
                if math.abs(cx - r.cx) < 3 and math.abs(cz - r.cz) < 3 then ok = false break end
            end
            if ok then
                local x0, z0, x1, z1 = 2 * cx + 1, 2 * cz + 1, 2 * cx + 3, 2 * cz + 3
                for tz = z0, z1 do
                    for tx = x0, x1 do self.T[tz][tx] = FLOOR end
                end
                self.rooms[#self.rooms + 1] = {
                    cx = cx, cz = cz,
                    x0 = x0, z0 = z0, x1 = x1, z1 = z1,
                    center = { x = 2 * cx + 2, z = 2 * cz + 2 },
                }
            end
        end
    end
end

-- 瓦片网格上的BFS最短路径（返回 {x=,z=} 列表）
function Maze:bfsPath(sx, sz, gx, gz)
    local cols, rows = self.cols, self.rows
    local prev = {}
    local q = { { sx, sz } }
    prev[sz * cols + sx] = -1
    local head = 1
    while head <= #q do
        local cur = q[head]; head = head + 1
        if cur[1] == gx and cur[2] == gz then break end
        for _, d in ipairs(DIRS) do
            local nx, nz = cur[1] + d[1], cur[2] + d[2]
            if nx >= 0 and nx < cols and nz >= 0 and nz < rows and self.T[nz][nx] ~= WALL then
                local k = nz * cols + nx
                if prev[k] == nil then
                    prev[k] = cur[2] * cols + cur[1]
                    q[#q + 1] = { nx, nz }
                end
            end
        end
    end
    local path = {}
    local k = gz * cols + gx
    if prev[k] == nil then return path end
    while k ~= -1 do
        path[#path + 1] = { x = k % cols, z = math.floor(k / cols) }
        k = prev[k]
    end
    local i, j = 1, #path
    while i < j do path[i], path[j] = path[j], path[i]; i = i + 1; j = j - 1 end
    return path
end

function Maze:pitKey(tx, tz) return tz * self.cols + tx end
function Maze:isPit(tx, tz) return self.pits[self:pitKey(tx, tz)] == true end

-- 沿最短路径选择跑酷深坑位置；保证路径不会被坑洞完全截断（单格坑可助跑跳过）
function Maze:addPits(rng, count)
    local path = self:bfsPath(self.start.x, self.start.z, self.goal.x, self.goal.z)
    local chosen = {}
    local lastIdx = -100
    if #path > 0 then
        for i, t in ipairs(path) do
            if #chosen >= count - 1 then break end
            local isPassage = ((t.x + t.z) % 2 == 1)
            if isPassage and i >= 10 and i <= #path - 10 and (i - lastIdx) >= 6 and not self:inRoom(t.x, t.z) and not self:inChamber(t.x, t.z) then
                local far = true
                for _, c in ipairs(chosen) do
                    if math.abs(c.x - t.x) + math.abs(c.z - t.z) < 4 then far = false break end
                end
                if far and rng:next() < 0.75 then
                    chosen[#chosen + 1] = { x = t.x, z = t.z }
                    lastIdx = i
                end
            end
        end
    end
    -- 至少保证路径上有一个坑
    if #chosen == 0 and #path > 0 then
        for i = 10, #path - 10 do
            local t = path[i]
            if ((t.x + t.z) % 2 == 1) and not self:inRoom(t.x, t.z) and not self:inChamber(t.x, t.z) then
                chosen[#chosen + 1] = { x = t.x, z = t.z }
                lastIdx = i
                break
            end
        end
    end
    -- 再补一个不在主路径附近的“场外坑”，让跑酷分布更随机
    local extra = {}
    if #chosen < count then
        for tz = 2, self.rows - 3 do
            for tx = 2, self.cols - 3 do
                if self.T[tz][tx] == FLOOR and ((tx + tz) % 2 == 1) and not self:inRoom(tx, tz) and not self:inChamber(tx, tz) then
                    local ok = true
                    if math.abs(tx - self.start.x) + math.abs(tz - self.start.z) < 7 then ok = false end
                    if math.abs(tx - self.goal.x) + math.abs(tz - self.goal.z) < 7 then ok = false end
                    for _, c in ipairs(chosen) do
                        if math.abs(c.x - tx) + math.abs(c.z - tz) < 4 then ok = false end
                    end
                    if ok then extra[#extra + 1] = { x = tx, z = tz } end
                end
            end
        end
    end
    if #extra > 0 and #chosen < count then
        local pick = extra[rng:int(1, #extra)]
        chosen[#chosen + 1] = pick
    end
    self.pitList = chosen
    for _, c in ipairs(chosen) do
        self.pits[self:pitKey(c.x, c.z)] = true
    end
end

function Maze:computeBlocked()
    local cols, rows = self.cols, self.rows
    self.blocked = {}
    for z = 0, rows - 1 do
        for x = 0, cols - 1 do
            self.blocked[z * cols + x + 1] = (self.T[z][x] == WALL) and 1 or 0
        end
    end
end

-- 供寻路使用：瓦片坐标序列 -> 网格A*（C++侧实现）
function Maze:findPath(sx, sz, gx, gz)
    return Pathfind.astar(self.cols, self.rows, self.blocked, sx, sz, gx, gz)
end

function Maze:isWall(tx, tz)
    if tx < 0 or tx >= self.cols or tz < 0 or tz >= self.rows then return true end
    return self.T[tz][tx] == WALL
end

function Maze:center(tx, tz)
    return (tx + 0.5) * self.P, (tz + 0.5) * self.P
end

function Maze:worldToTile(wx, wz)
    local tx = math.floor(wx / self.P)
    local tz = math.floor(wz / self.P)
    if tx < 0 then tx = 0 elseif tx >= self.cols then tx = self.cols - 1 end
    if tz < 0 then tz = 0 elseif tz >= self.rows then tz = self.rows - 1 end
    return tx, tz
end

-- 收集所有可站立的非坑地板块（用于随机出生点/安全点等）
function Maze:collectStandable()
    local list = {}
    for tz = 1, self.rows - 2 do
        for tx = 1, self.cols - 2 do
            if self.T[tz][tx] == FLOOR and not self:isPit(tx, tz) then
                list[#list + 1] = { x = tx, z = tz }
            end
        end
    end
    return list
end

return Maze
