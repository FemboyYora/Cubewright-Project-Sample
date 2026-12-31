-- world.lua：体素世界存储、噪声地形生成、树木/草丛/煤矿、DDA 射线检测
local Blocks = scriptImport("scripts/blocks.lua")
local B = Blocks
local Config = scriptImport("scripts/config.lua")

local World = {}
World.__index = World

local NX, NZ, NY, SEA = Config.WORLD.NX, Config.WORLD.NZ, Config.WORLD.NY, Config.WORLD.SEA
local LAYER = NX * NZ

World.NX, World.NZ, World.NY, World.SEA, World.LAYER = NX, NZ, NY, SEA, LAYER

local function clamp(v, a, b)
    if v < a then return a elseif v > b then return b end
    return v
end

local function smooth(t)
    return t * t * (3.0 - 2.0 * t)
end

local function smoothstep(a, b, x)
    if a == b then return x >= b and 1.0 or 0.0 end
    local t = clamp((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)
end

-- 32 位整数哈希 -> [0,1)
local function hash2(ix, iz, seed)
    local h = (ix * 374761393 + iz * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    h = ((h ~ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = (h ~ (h >> 16)) & 0xFFFFFFFF
    return (h & 0xFFFFFF) / 16777216.0
end

local function hash3(ix, iy, iz, seed)
    local h = (ix * 374761393 + iy * 2246822519 + iz * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    h = ((h ~ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = (h ~ (h >> 16)) & 0xFFFFFFFF
    return (h & 0xFFFFFF) / 16777216.0
end

local function vnoise(x, z, seed)
    local x0 = math.floor(x)
    local z0 = math.floor(z)
    local fx = x - x0
    local fz = z - z0
    local a = hash2(x0, z0, seed)
    local b = hash2(x0 + 1, z0, seed)
    local c = hash2(x0, z0 + 1, seed)
    local d = hash2(x0 + 1, z0 + 1, seed)
    local u = smooth(fx)
    local v = smooth(fz)
    return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v
end

local function fbm(x, z, seed, oct)
    local amp, freq, sum, norm = 0.5, 1.0, 0.0, 0.0
    for i = 1, oct do
        sum = sum + amp * vnoise(x * freq, z * freq, seed + i * 101)
        norm = norm + amp
        amp = amp * 0.5
        freq = freq * 2.0
    end
    return sum / norm
end

-- 轻量 LCG 随机数（仅用于世界生成，保证同种子完全可复现）
local function lcg(seed)
    local s = seed & 0x7FFFFFFF
    if s == 0 then s = 0x1234567 end
    local r = {}
    function r:next()
        s = (s * 1103515245 + 12345) & 0x7FFFFFFF
        return s / 2147483648.0
    end
    function r:int(a, b)
        return a + math.floor(self:next() * (b - a + 1))
    end
    return r
end

local function idx(x, y, z)
    return 1 + x + z * NX + y * LAYER
end

function World.idx(x, y, z)
    return 1 + x + z * NX + y * LAYER
end

function World.new(seed)
    local self = setmetatable({
        seed = seed,
        blocks = {},
        heights = {},
        torches = {},
        spawn = { x = NX / 2 + 0.5, y = 20, z = NZ / 2 + 0.5, yaw = 60 },
        reserved = {},
        treePositions = {},
        coalPositions = {},
        stats = { trees = 0, coal = 0 },
        edits = 0,
    }, World)
    self:generate(seed)
    self:scanTorches()
    return self
end

function World:get(x, y, z)
    if y < 0 then return B.BEDROCK end
    if x < 0 or x >= NX or z < 0 or z >= NZ or y >= NY then return 0 end
    return self.blocks[1 + x + z * NX + y * LAYER] or 0
end

function World:set(x, y, z, id)
    if x < 0 or x >= NX or z < 0 or z >= NZ or y < 0 or y >= NY then return 0 end
    local i = 1 + x + z * NX + y * LAYER
    local old = self.blocks[i] or 0
    if id == 0 then
        self.blocks[i] = nil
    else
        self.blocks[i] = id
    end
    return old
end

-- 脚底坐标 -> 是否位于实心方块内
function World:isSolidAt(px, py, pz)
    return B.isSolid(self:get(math.floor(px), math.floor(py), math.floor(pz)))
end

-- 从 (x,z) 列顶部向下找第一个实心方块顶面高度
function World:topSolidY(x, z, fromY)
    local y0 = fromY or (NY - 1)
    for y = y0, 0, -1 do
        if B.isSolid(self:get(x, y, z)) then
            return y + 1.0
        end
    end
    return 0.0
end

function World:markReserved(x, z)
    if x >= 0 and x < NX and z >= 0 and z < NZ then
        self.reserved[z * NX + x] = true
    end
end

function World:isReserved(x, z)
    return self.reserved[z * NX + x] == true
end

-- ---------------------------------------------------------------------------
-- 地形生成
-- ---------------------------------------------------------------------------
function World:generate(seed)
    local heights = {}
    local rng = lcg(seed ~ 0x5EED1234)

    -- 1) 高度图：大陆 + 丘陵 + 山脊，边缘下沉为海洋（形成岛屿世界）
    for z = 0, NZ - 1 do
        local row = {}
        for x = 0, NX - 1 do
            local cont = fbm(x / 52.0 + 11.3, z / 52.0 - 4.7, seed + 17, 3)
            local hills = fbm(x / 20.0 + 3.1, z / 20.0 + 8.9, seed + 53, 4)
            local rn = fbm(x / 29.0 + 70.2, z / 29.0 - 22.4, seed + 91, 3)
            local ridged = 1.0 - math.abs(rn * 2.0 - 1.0)
            local mm = smoothstep(0.50, 0.72, fbm(x / 44.0 - 31.0, z / 44.0 + 18.0, seed + 131, 2))
            local h = SEA + 2.7 + (cont - 0.5) * 9.0 + (hills - 0.5) * 9.5 + mm * (ridged ^ 1.6) * 12.5
            -- 岛屿边缘衰减
            local dx = ((x + 0.5) / NX) * 2.0 - 1.0
            local dz = ((z + 0.5) / NZ) * 2.0 - 1.0
            local edge = math.max(math.abs(dx), math.abs(dz))
            local fall = smoothstep(0.68, 0.99, edge)
            h = h * (1.0 - fall) + (SEA - 4.5) * fall
            -- 少量湖泊洼地
            local lake = smoothstep(0.70, 0.84, fbm(x / 18.0 - 50.0, z / 18.0 + 40.0, seed + 211, 2))
            h = h - lake * 3.5
            row[x] = clamp(math.floor(h + 0.5), 3, NY - 12)
        end
        heights[z] = row
    end

    -- 2) 寻找出生点（中心附近、平缓的草地）
    local best, bestScore = nil, 1e9
    local cx, cz = math.floor(NX / 2), math.floor(NZ / 2)
    for dz = -12, 12 do
        for dx = -12, 12 do
            local x, z = cx + dx, cz + dz
            if x >= 8 and x < NX - 8 and z >= 8 and z < NZ - 8 then
                local h = heights[z][x]
                if h >= SEA + 2 and h <= SEA + 9 then
                    local slope = 0
                    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                        slope = slope + math.abs(h - heights[z + d[2]][x + d[1]])
                    end
                    local score = slope * 2.2 + math.abs(h - (SEA + 4)) * 0.9 + math.sqrt(dx * dx + dz * dz) * 0.12
                    if score < bestScore then
                        bestScore = score
                        best = { x = x, z = z, h = h }
                    end
                end
            end
        end
    end
    if not best then
        best = { x = cx, z = cz, h = math.max(SEA + 2, heights[cz][cx]) }
    end
    local sx, sz, sH = best.x, best.z, best.h

    -- 3) 整平出生点周围（平滑过渡到周围地形）
    for dz = -7, 7 do
        for dx = -7, 7 do
            local x, z = sx + dx, sz + dz
            if x >= 0 and x < NX and z >= 0 and z < NZ then
                local d = math.sqrt(dx * dx + dz * dz)
                if d < 6.5 then
                    local w = smoothstep(6.5, 2.6, d)
                    local h = heights[z][x]
                    heights[z][x] = clamp(math.floor(h + (sH - h) * w + 0.5), 3, NY - 12)
                end
            end
        end
    end
    heights[sz][sx] = sH

    -- 4) 填充方块：基岩、石头、泥土/沙子、草方块或裸露岩石、水、煤层
    local blocks = self.blocks
    local coalCount = 0
    for z = 0, NZ - 1 do
        for x = 0, NX - 1 do
            local h = heights[z][x]
            local base = 1 + x + z * NX
            blocks[base] = B.BEDROCK
            local surface, sub, depth
            local sandBeach = h <= SEA + 1
            local r77 = hash2(x, z, seed + 77)
            local rocky = (not sandBeach) and (h >= SEA + 11 and (r77 < 0.86 or h >= SEA + 13))
            if sandBeach then
                surface, sub, depth = B.SAND, B.SAND, 3
            elseif rocky then
                surface, sub, depth = B.STONE, B.STONE, 0
            else
                surface, sub = B.GRASS, B.DIRT
                depth = 3 + (hash2(x, z, seed + 78) > 0.55 and 1 or 0)
            end
            local topStone = h - depth
            for y = 1, h do
                local id = B.STONE
                if y == h then
                    id = surface
                elseif depth > 0 and y >= h - depth then
                    id = sub
                else
                    -- 石头层里分布煤矿石：靠近表层概率高（方便生存前期发现），深处零星分布
                    local p = 0.0
                    if y == topStone or y == topStone - 1 then
                        p = 0.16
                    elseif y <= h - 6 then
                        p = 0.022
                    end
                    if rocky and y >= h - 1 then p = 0.24 end
                    if p > 0 and hash3(x, y, z, seed + 404) < p then
                        id = B.COAL_ORE
                        coalCount = coalCount + 1
                    end
                end
                blocks[base + y * LAYER] = id
            end
            -- 注水（最高水格 y = SEA-1）
            if h < SEA then
                for y = h + 1, SEA - 1 do
                    blocks[base + y * LAYER] = B.WATER
                end
            end
        end
    end
    self.heights = heights
    self.stats.coal = coalCount
    self.spawn.x, self.spawn.z = sx + 0.5, sz + 0.5
    self.spawn.y = heights[sz][sx] + 1.0
    self.spawnCell = { x = sx, z = sz }

    -- 出生点周围保留空地（不生成植物/树）
    for dz = -2, 2 do
        for dx = -2, 2 do
            if dx * dx + dz * dz <= 5 then
                self:markReserved(sx + dx, sz + dz)
            end
        end
    end

    -- 5) 出生朝向：挑选视野最开阔的方向（前方地形不高于脚下 2 格），
    --    然后朝这个方向放一处煤矿露头，让玩家一睁眼就能看到远方与矿脉
    local function openness(ang)
        local ca, sa = math.cos(ang), math.sin(ang)
        local last = 1.0
        for t = 1.6, 18.0, 0.4 do
            local ix = math.floor(sx + 0.5 + ca * t)
            local iz = math.floor(sz + 0.5 + sa * t)
            if ix < 1 or ix >= NX - 1 or iz < 1 or iz >= NZ - 1 then break end
            if heights[iz][ix] >= sH + 3 then break end
            last = t
        end
        return last
    end
    local bestAng, bestOpen = 0.0, -1.0
    for k = 0, 23 do
        local ang = k / 24.0 * math.pi * 2.0
        local o = openness(ang)
        -- 略微偏好朝向地图中心的远景（岛的腹地）
        local toCenter = math.cos(ang - math.atan(cz - sz, cx - sx))
        o = o + toCenter * 0.6
        if o > bestOpen then
            bestOpen = o
            bestAng = ang
        end
    end
    local wantAngle = bestAng
    local coalSpot = self:placeCoalNear(sx, sz, wantAngle, 9.0, 15.0)
    if not coalSpot then
        coalSpot = self:placeCoalNear(sx, sz, wantAngle, 6.0, 22.0)
    end
    self.spawn.yaw = math.deg(wantAngle)
    self.coalSpot = coalSpot

    -- 6) 随机煤矿露头，让地表也有可发现的煤炭
    local placed = 0
    for _ = 1, 90 do
        if placed >= 14 then break end
        local x = rng:int(4, NX - 6)
        local z = rng:int(4, NZ - 6)
        if self:tryCoalOutcrop(x, z, true) then placed = placed + 1 end
    end

    -- 7) 出生点附近先种 2~3 棵橡树，再随机撒树
    local starterAngles = { 150, 205, 275, 320 }
    local starterCount = 0
    for _, ang in ipairs(starterAngles) do
        if starterCount >= 2 then break end
        for _, dist in ipairs({ 6.5, 8.0, 5.5 }) do
            local tx = sx + math.floor(math.cos(math.rad(ang)) * dist + 0.5)
            local tz = sz + math.floor(math.sin(math.rad(ang)) * dist + 0.5)
            if self:tryPlaceTree(tx, tz, rng, false) then
                starterCount = starterCount + 1
                break
            end
        end
    end
    local treeAttempts = 0
    for z = 4, NZ - 5 do
        for x = 4, NX - 5 do
            treeAttempts = treeAttempts + 1
            if hash2(x, z, seed + 201) < 0.052 then
                self:tryPlaceTree(x, z, rng, false)
            end
        end
    end

    -- 8) 草丛（矮草 / 两格高草丛）
    for z = 2, NZ - 3 do
        for x = 2, NX - 3 do
            if not self:isReserved(x, z) then
                local h = heights[z][x]
                local surf = self:get(x, h, z)
                if surf == B.GRASS and self:get(x, h + 1, z) == 0 then
                    local r = hash2(x, z, seed + 303)
                    if r < 0.060 and h + 2 < NY - 1 and self:get(x, h + 2, z) == 0 then
                        self:set(x, h + 1, z, B.TALL_GRASS_BOTTOM)
                        self:set(x, h + 2, z, B.TALL_GRASS_TOP)
                    elseif r < 0.235 then
                        self:set(x, h + 1, z, B.SHORT_GRASS)
                    end
                end
            end
        end
    end
end

-- 在草地方块上放置一处小煤矿露头：地面两块 + 上方一块
function World:tryCoalOutcrop(x, z, requireFlat)
    if x < 2 or x > NX - 4 or z < 2 or z > NZ - 4 then return false end
    local h = self.heights[z][x]
    if h <= SEA + 1 or h >= NY - 4 then return false end
    if self:get(x, h, z) ~= B.GRASS then return false end
    if self:get(x + 1, h, z) ~= B.GRASS or self:get(x, h, z + 1) ~= B.GRASS then return false end
    if self:isReserved(x, z) or self:isReserved(x + 1, z) or self:isReserved(x, z + 1) then return false end
    if requireFlat then
        if math.abs(self.heights[z][x + 1] - h) > 0 or math.abs(self.heights[z + 1][x] - h) > 0 then return false end
        if hash2(x, z, self.seed + 505) < 0.35 then return false end
    end
    -- 清掉这 3 列上的植物，再嵌入煤矿石
    for _, p in ipairs({ { x, z }, { x + 1, z }, { x, z + 1 } }) do
        local px, pz = p[1], p[2]
        local ph = self.heights[pz][px]
        for y = ph + 1, ph + 3 do
            local cur = self:get(px, y, pz)
            if cur == B.SHORT_GRASS or cur == B.TALL_GRASS_BOTTOM or cur == B.TALL_GRASS_TOP then
                self:set(px, y, pz, 0)
            end
        end
    end
    self:set(x, h, z, B.COAL_ORE)
    self:set(x + 1, h, z, B.COAL_ORE)
    if self:get(x, h + 1, z) == 0 then
        self:set(x, h + 1, z, B.COAL_ORE)
    end
    self:markReserved(x, z)
    self:markReserved(x + 1, z)
    self:markReserved(x, z + 1)
    self.coalPositions[#self.coalPositions + 1] = { x = x, z = z }
    return true
end

function World:placeCoalNear(sx, sz, angle, rMin, rMax)
    -- 先在期望方向附近找，找不到再全方向扫描
    for _, spread in ipairs({ 0.0, 0.25, -0.25, 0.5, -0.5, 0.9, -0.9, 1.4, -1.4, 2.2, -2.2, 3.14 }) do
        for r = rMin, rMax, 1.0 do
            local a = angle + spread + 0.15 * math.sin(r * 1.7 + spread * 3.0)
            for attempt = 0, 2 do
                local aa = a + attempt * 0.22 - 0.22
                local x = sx + math.floor(math.cos(aa) * r + 0.5)
                local z = sz + math.floor(math.sin(aa) * r + 0.5)
                if self:tryCoalOutcrop(x, z, false) then
                    return { x = x, z = z }
                end
            end
        end
    end
    return nil
end

function World:treeSpaceOk(x, z, minDist)
    local md2 = minDist * minDist
    for _, t in ipairs(self.treePositions) do
        local dx, dz = t.x - x, t.z - z
        if dx * dx + dz * dz < md2 then return false end
    end
    return true
end

function World:tryPlaceTree(x, z, rng, force)
    if x < 3 or x > NX - 4 or z < 3 or z > NZ - 4 then return false end
    local h = self.heights[z][x]
    if h <= SEA + 1 or h > SEA + 11 then return false end
    if self:isReserved(x, z) then return false end
    if self:get(x, h, z) ~= B.GRASS then return false end
    if self:get(x, h + 1, z) ~= 0 and self:get(x, h + 1, z) ~= B.SHORT_GRASS then return false end
    if not self:treeSpaceOk(x, z, 4.2) then return false end
    -- 坡度限制：周围 4 列高度差不超过 1
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local nx, nz = x + d[1], z + d[2]
        if nx < 0 or nx >= NX or nz < 0 or nz >= NZ then return false end
        if math.abs(self.heights[nz][nx] - h) > 1 then return false end
        if self:get(nx, self.heights[nz][nx], nz) ~= B.GRASS then return false end
    end
    local trunkH = rng:int(4, 6)
    if not force and rng:next() < 0.25 then trunkH = 4 end
    local baseY = h + 1
    local topY = h + trunkH
    if topY + 2 >= NY - 1 then return false end
    -- 检查树冠范围内无实心阻挡
    for yy = baseY, topY + 2 do
        for dz = -2, 2 do
            for dx = -2, 2 do
                local nx, nz = x + dx, z + dz
                if nx < 0 or nx >= NX or nz < 0 or nz >= NZ then return false end
                local cur = self:get(nx, yy, nz)
                if cur ~= 0 and cur ~= B.SHORT_GRASS and cur ~= B.TALL_GRASS_BOTTOM and cur ~= B.TALL_GRASS_TOP then
                    if not (dx == 0 and dz == 0 and yy <= topY and (cur == B.OAK_LOG)) then
                        return false
                    end
                end
            end
        end
    end
    -- 树干
    for y = baseY, topY do
        self:set(x, y, z, B.OAK_LOG)
    end
    -- 树冠
    local function leavesLayer(y, radius, keepPlusOnly, skipChance)
        for dz = -radius, radius do
            for dx = -radius, radius do
                if not (dx == 0 and dz == 0) then
                    local ok = true
                    if keepPlusOnly then
                        if math.abs(dx) + math.abs(dz) > 1 then ok = false end
                    elseif radius == 2 and math.abs(dx) == 2 and math.abs(dz) == 2 then
                        ok = false -- 去掉四角
                    elseif radius == 1 and math.abs(dx) == 1 and math.abs(dz) == 1 and rng:next() < 0.75 then
                        ok = false -- 3x3 层随机去角
                    end
                    if ok and rng:next() >= skipChance then
                        local nx, nz = x + dx, z + dz
                        if nx >= 0 and nx < NX and nz >= 0 and nz < NZ and y >= 0 and y < NY then
                            local cur = self.blocks[1 + nx + nz * NX + y * LAYER] or 0
                            if cur == 0 or cur == B.SHORT_GRASS or cur == B.TALL_GRASS_BOTTOM or cur == B.TALL_GRASS_TOP then
                                self.blocks[1 + nx + nz * NX + y * LAYER] = B.OAK_LEAVES
                            end
                        end
                    end
                end
            end
        end
    end
    leavesLayer(topY - 1, 2, false, 0.06)
    leavesLayer(topY, 2, false, 0.16)
    leavesLayer(topY + 1, 1, false, 0.03)
    leavesLayer(topY + 2, 1, true, 0.0)
    self.treePositions[#self.treePositions + 1] = { x = x, z = z, h = h }
    self.stats.trees = self.stats.trees + 1
    for dz = -1, 1 do
        for dx = -1, 1 do
            self:markReserved(x + dx, z + dz)
        end
    end
    return true
end

-- ---------------------------------------------------------------------------
-- 射线检测（DDA）：返回命中的可选取方块，以及用于放置的相邻格（prev*）
-- ---------------------------------------------------------------------------
function World:raycast(ox, oy, oz, dx, dy, dz, maxDist)
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 1e-9 then return nil end
    dx, dy, dz = dx / len, dy / len, dz / len
    maxDist = maxDist or 6.0
    local x, y, z = math.floor(ox), math.floor(oy), math.floor(oz)
    local stepX, stepY, stepZ
    if dx > 1e-9 then stepX = 1 elseif dx < -1e-9 then stepX = -1 else stepX = 0 end
    if dy > 1e-9 then stepY = 1 elseif dy < -1e-9 then stepY = -1 else stepY = 0 end
    if dz > 1e-9 then stepZ = 1 elseif dz < -1e-9 then stepZ = -1 else stepZ = 0 end
    local tDeltaX = stepX ~= 0 and math.abs(1.0 / dx) or math.huge
    local tDeltaY = stepY ~= 0 and math.abs(1.0 / dy) or math.huge
    local tDeltaZ = stepZ ~= 0 and math.abs(1.0 / dz) or math.huge
    local tMaxX = stepX > 0 and ((x + 1 - ox) / dx) or (stepX < 0 and ((x - ox) / dx) or math.huge)
    local tMaxY = stepY > 0 and ((y + 1 - oy) / dy) or (stepY < 0 and ((y - oy) / dy) or math.huge)
    local tMaxZ = stepZ > 0 and ((z + 1 - oz) / dz) or (stepZ < 0 and ((z - oz) / dz) or math.huge)
    local fx, fy, fz = 0, 0, 0
    local t = 0.0
    for _ = 1, 80 do
        local id = self:get(x, y, z)
        local d = B.def(id)
        if d and d.targetable then
            return {
                x = x, y = y, z = z, id = id, dist = t,
                nx = fx, ny = fy, nz = fz,
                prevX = x + fx, prevY = y + fy, prevZ = z + fz,
            }
        end
        if tMaxX <= tMaxY and tMaxX <= tMaxZ then
            t = tMaxX
            if t > maxDist then break end
            x = x + stepX
            tMaxX = tMaxX + tDeltaX
            fx, fy, fz = -stepX, 0, 0
        elseif tMaxY <= tMaxZ then
            t = tMaxY
            if t > maxDist then break end
            y = y + stepY
            tMaxY = tMaxY + tDeltaY
            fx, fy, fz = 0, -stepY, 0
        else
            t = tMaxZ
            if t > maxDist then break end
            z = z + stepZ
            tMaxZ = tMaxZ + tDeltaZ
            fx, fy, fz = 0, 0, -stepZ
        end
    end
    return nil
end

function World:scanTorches()
    local list = {}
    for i, id in pairs(self.blocks) do
        if id == B.TORCH then
            local rem = i - 1
            local y = math.floor(rem / LAYER)
            rem = rem - y * LAYER
            local z = math.floor(rem / NX)
            local x = rem - z * NX
            list[#list + 1] = { x = x, y = y, z = z }
        end
    end
    self.torches = list
    return list
end

function World:countBlocks(id)
    local n = 0
    for _, v in pairs(self.blocks) do
        if v == id then n = n + 1 end
    end
    return n
end

return World
