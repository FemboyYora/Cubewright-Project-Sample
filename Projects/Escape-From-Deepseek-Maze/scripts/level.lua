-- level.lua：把生成的迷宫变成可见的苔藓石砖地牢与碰撞世界，布置火盆光源并规划出生点
local Config = scriptImport("scripts/config.lua")
local Maze = scriptImport("scripts/maze.lua")

local Level = {}
Level.__index = Level

local WALL = 1
local FLOOR = 0

function Level.build(seed)
    local rng = Random.new(seed)
    local maze = Maze.new(Config.CELLS, rng)
    local self = setmetatable({
        seed = seed,
        rng = rng,
        maze = maze,
        P = Config.CELL,
        models = {},
        braziers = {},
        goalCore = nil,
        goalPos = nil,
        startPos = nil,
    }, Level)
    Physics.reset()
    Game.clearLights()
    self:buildWorld()
    self:planBraziers()
    self:buildBraziers()
    self:planSpawns()
    return self
end

function Level:addModel(model)
    if model then self.models[#self.models + 1] = model end
    return model
end

function Level:buildWorld()
    local maze = self.maze
    local P = self.P
    local WALL_H = Config.WALL_H
    local cols, rows = maze.cols, maze.rows

    local wallB = Mesh.newBuilder()
    local floorB = Mesh.newBuilder()
    local voidB = Mesh.newBuilder()
    local platB = Mesh.newBuilder()

    local wallUv, floorUv = 0.42, 1.0 / P
    local pillarCount = 0

    for tz = 0, rows - 1 do
        for tx = 0, cols - 1 do
            local x0, z0 = tx * P, tz * P
            local x1, z1 = x0 + P, z0 + P
            if maze.T[tz][tx] == WALL then
                wallB:box(x0, 0, z0, x1, WALL_H, z1, wallUv)
                Physics.addBox(x0, -0.3, z0, x1, WALL_H, z1)
            elseif maze:isPit(tx, tz) then
                -- 坑底：炽热余烬漩涡（自发光），部分坑中央立一根苔藓石柱作为落脚点
                voidB:top(x0, z0, x1, z1, Config.VOID_Y, 1.0 / P)
                local rim = 0.16
                voidB:top(x0, z0, x1, z0 + rim, 0.018, 1.0 / P)
                voidB:top(x0, z1 - rim, x1, z1, 0.018, 1.0 / P)
                voidB:top(x0, z0 + rim, x0 + rim, z1 - rim, 0.018, 1.0 / P)
                voidB:top(x1 - rim, z0 + rim, x1, z1 - rim, 0.018, 1.0 / P)
                pillarCount = pillarCount + 1
                if pillarCount % 2 == 0 then
                    local cx, cz = maze:center(tx, tz)
                    platB:box(cx - 0.46, Config.VOID_Y, cz - 0.46, cx + 0.46, 0.16, cz + 0.46, 0.8)
                    Physics.addBox(cx - 0.46, Config.VOID_Y, cz - 0.46, cx + 0.46, 0.16, cz + 0.46)
                end
            else
                floorB:top(x0, z0, x1, z1, 0.0, floorUv)
                Physics.addBox(x0, -Config.FLOOR_THICK, z0, x1, 0.0, z1)
            end
        end
    end

    self:addModel(wallB:build({
        texture = "textures/maze_wall.png", normalTexture = "textures/maze_wall_n.png",
        heightTexture = "textures/maze_wall_h.png", specularTexture = "textures/maze_wall_ks.png",
        roughnessTexture = "textures/maze_wall_r.png", aoTexture = "textures/maze_wall_ao.png",
        roughness = 1.0, name = "苔藓石砖墙", id = "maze_walls",
    }))
    self:addModel(floorB:build({
        texture = "textures/maze_floor.png", normalTexture = "textures/maze_floor_n.png",
        heightTexture = "textures/maze_floor_h.png", specularTexture = "textures/maze_floor_ks.png",
        roughnessTexture = "textures/maze_floor_r.png", aoTexture = "textures/maze_floor_ao.png",
        roughness = 1.0, name = "苔藓石板地面", id = "maze_floor",
    }))
    self:addModel(voidB:build({
        texture = "textures/ember.png", color = { 1.0, 0.86, 0.68, 1 }, emission = { 2.4, 1.15, 0.42, 1 },
        emissiveMap = true, roughness = 0.6, name = "深渊余烬", id = "maze_void",
    }))
    if platB:vertexCount() > 0 then
        self:addModel(platB:build({
            texture = "textures/platform.png", normalTexture = "textures/platform_n.png",
            heightTexture = "textures/platform_h.png", specularTexture = "textures/platform_ks.png",
            roughnessTexture = "textures/platform_r.png", aoTexture = "textures/platform_ao.png",
            roughness = 1.0, name = "坑中石柱", id = "maze_platforms",
        }))
    end

    -- 起点符文垫+终点传送门（青绿色苔藓魔法）
    local props = Mesh.newBuilder()
    local sx, sz = maze.start.x, maze.start.z
    local scx, scz = maze:center(sx, sz)
    props:top(scx - 0.62, scz - 0.62, scx + 0.62, scz + 0.62, 0.025, 1.0 / 1.24)
    local gx, gz = maze.goal.x, maze.goal.z
    local gcx, gcz = maze:center(gx, gz)
    props:top(gcx - 1.15, gcz - 1.15, gcx + 1.15, gcz + 1.15, 0.03, 1.0 / 2.3)
    local gx0 = gx * P + 0.22
    local gz0 = gz * P + 0.22
    local gx1 = (gx + 1) * P - 0.22
    local gz1 = (gz + 1) * P - 0.22
    for _, p in ipairs({ { gx0, gz0 }, { gx1 - 0.26, gz0 }, { gx0, gz1 - 0.26 }, { gx1 - 0.26, gz1 - 0.26 } }) do
        props:box(p[1], 0.0, p[2], p[1] + 0.26, 1.35, p[2] + 0.26, 1.6)
    end
    self:addModel(props:build({
        texture = "textures/portal.png", color = { 0.55, 0.95, 0.85, 1 }, emission = { 0.32, 0.82, 0.70, 1 },
        emissiveMap = true, roughness = 0.45, name = "起点与终点符文", id = "maze_props",
    }))

    -- 终点核心：悬浮旋转的八面体水晶
    local core = Mesh.newBuilder()
    core:octa(0, 0, 0, 0.32, 0.56, 0.32, 1.5)
    self.goalCore = self:addModel(core:build({
        texture = "textures/portal.png", color = { 0.62, 0.98, 0.88, 1 }, emission = { 0.42, 1.0, 0.86, 1 },
        emissiveMap = true, roughness = 0.3, name = "终点水晶", id = "goal_core",
    }))
    self.goalPos = { x = gcx, y = 1.72, z = gcz }
    self.startPos = { x = scx, y = 0.0, z = scz }
    if self.goalCore then self.goalCore:setPosition(gcx, 1.72, gcz) end

    self.totalTiles = cols * rows
end

-- 在瓦片靠墙一侧放置火盆（返回世界坐标）
function Level:brazierSpot(tx, tz, rng)
    local maze = self.maze
    local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    local cands = {}
    for _, d in ipairs(dirs) do
        if maze:isWall(tx + d[1], tz + d[2]) then cands[#cands + 1] = d end
    end
    if #cands == 0 then return nil end
    local d = cands[rng:int(1, #cands)]
    local cx, cz = maze:center(tx, tz)
    return cx + d[1] * 1.12, cz + d[2] * 1.12
end

function Level:planBraziers()
    local maze = self.maze
    local rng = self.rng
    local list = {}
    local used = {}
    local function addAt(tx, tz, kind)
        local key = tz * 100 + tx
        if used[key] then return false end
        local bx, bz = self:brazierSpot(tx, tz, rng)
        if not bx then return false end
        used[key] = true
        list[#list + 1] = { x = bx, z = bz, kind = kind or "warm" }
        return true
    end
    -- 从一组候选角格中尽量放满want盏（角格可能因相邻通道而缺少贴墙一侧）
    local function addCorners(corners, want)
        local added = 0
        for _, c in ipairs(corners) do
            if added >= want then break end
            if addAt(c[1], c[2], "warm") then added = added + 1 end
        end
    end
    -- 起点石室两角
    addCorners({ { maze.startRoom.x0, maze.startRoom.z0 }, { maze.startRoom.x1, maze.startRoom.z1 },
        { maze.startRoom.x0, maze.startRoom.z1 }, { maze.startRoom.x1, maze.startRoom.z0 } }, 2)
    -- 每个房间对角两盏
    for _, r in ipairs(maze.rooms) do
        addCorners({ { r.x0, r.z0 }, { r.x1, r.z1 }, { r.x0, r.z1 }, { r.x1, r.z0 } }, 2)
    end
    -- 走廊火盆：选远离已有火盆的通道格
    local cands = {}
    for tz = 3, maze.rows - 4 do
        for tx = 3, maze.cols - 4 do
            if ((tx % 2) == 1) and ((tz % 2) == 1) and maze.T[tz][tx] == FLOOR
                and not maze:isPit(tx, tz) and not maze:inRoom(tx, tz) and not maze:inChamber(tx, tz) then
                local hasWall = maze:isWall(tx + 1, tz) or maze:isWall(tx - 1, tz)
                    or maze:isWall(tx, tz + 1) or maze:isWall(tx, tz - 1)
                if hasWall then cands[#cands + 1] = { x = tx, z = tz } end
            end
        end
    end
    for i = #cands, 2, -1 do
        local j = rng:int(1, i)
        cands[i], cands[j] = cands[j], cands[i]
    end
    local want = Config.LIGHTS.CORRIDOR_BRAZIERS
    local corridorAdded = 0
    for _, c in ipairs(cands) do
        if corridorAdded >= want then break end
        local ok = true
        local cxw, czw = maze:center(c.x, c.z)
        for _, b in ipairs(list) do
            if math.abs(b.x - cxw) + math.abs(b.z - czw) < 9.0 then ok = false break end
        end
        if ok and addAt(c.x, c.z, "warm") then corridorAdded = corridorAdded + 1 end
    end
    self.braziers = list
end

function Level:buildBraziers()
    if #self.braziers == 0 then return end
    local stoneB = Mesh.newBuilder()
    local fireB = Mesh.newBuilder()
    local cfg = Config.LIGHTS
    for _, b in ipairs(self.braziers) do
        local bx, bz = b.x, b.z
        -- 石质火盆基座
        stoneB:box(bx - 0.24, 0.0, bz - 0.24, bx + 0.24, 0.80, bz + 0.24, 0.8)
        stoneB:box(bx - 0.34, 0.80, bz - 0.34, bx + 0.34, 0.96, bz + 0.34, 1.1)
        stoneB:box(bx - 0.26, 0.96, bz - 0.26, bx + 0.26, 1.02, bz + 0.26, 1.1)
        -- 火焰（自发光八面体）
        fireB:octa(bx, 1.19, bz, 0.16, 0.29, 0.16, 1.6)
        fireB:octa(bx + 0.15, 1.11, bz + 0.05, 0.09, 0.16, 0.09, 2.2)
        fireB:octa(bx - 0.14, 1.13, bz - 0.06, 0.08, 0.15, 0.08, 2.2)
        Physics.addBox(bx - 0.26, 0.0, bz - 0.26, bx + 0.26, 1.05, bz + 0.26)
        Game.addPointLight(bx, 1.58, bz, cfg.TORCH_COLOR[1], cfg.TORCH_COLOR[2], cfg.TORCH_COLOR[3],
            cfg.TORCH_POWER, cfg.TORCH_LINEAR, cfg.TORCH_QUADRATIC)
    end
    self:addModel(stoneB:build({
        texture = "textures/platform.png", normalTexture = "textures/platform_n.png",
        heightTexture = "textures/platform_h.png", specularTexture = "textures/platform_ks.png",
        roughnessTexture = "textures/platform_r.png", aoTexture = "textures/platform_ao.png",
        roughness = 1.0, name = "火盆基座", id = "maze_braziers",
    }))
    self:addModel(fireB:build({
        color = { 1.0, 0.55, 0.20, 1 }, emission = { 2.3, 0.88, 0.24, 1 },
        roughness = 0.4, name = "火盆火焰", id = "maze_brazier_fire",
    }))
    -- 终点传送门的青绿色光源
    if self.goalPos then
        Game.addPointLight(self.goalPos.x, 1.75, self.goalPos.z,
            Config.LIGHTS.PORTAL_COLOR[1], Config.LIGHTS.PORTAL_COLOR[2], Config.LIGHTS.PORTAL_COLOR[3],
            Config.LIGHTS.PORTAL_POWER, 0.20, 0.14)
    end
end

-- 规划敌人出生点：房间中心放领域守卫，远离起点的随机地板格放追踪幽影
function Level:planSpawns()
    local maze = self.maze
    local rng = self.rng
    local P = self.P
    local sentinels = {}
    for _, room in ipairs(maze.rooms) do
        local cx, cz = maze:center(room.center.x, room.center.z)
        sentinels[#sentinels + 1] = { x = cx, z = cz, room = room }
    end
    -- 房间不足时在远处走廊补一个守卫
    if #sentinels < 2 then
        local cands = {}
        for tz = 3, maze.rows - 4 do
            for tx = 3, maze.cols - 4 do
                if maze.T[tz][tx] == FLOOR and not maze:isPit(tx, tz) and ((tx + tz) % 2 == 0) and not maze:inRoom(tx, tz) then
                    if math.abs(tx - maze.start.x) + math.abs(tz - maze.start.z) >= 14 then
                        cands[#cands + 1] = { x = tx, z = tz }
                    end
                end
            end
        end
        for i = #cands, 2, -1 do
            local j = rng:int(1, i)
            cands[i], cands[j] = cands[j], cands[i]
        end
        for i = 1, math.min(#cands, 2 - #sentinels) do
            local cx, cz = maze:center(cands[i].x, cands[i].z)
            sentinels[#sentinels + 1] = { x = cx, z = cz }
        end
    end

    local chosen = {}
    local function farEnough(x, z, list, minDist)
        for _, c in ipairs(list) do
            if math.abs(c.x - x) + math.abs(c.z - z) < minDist then return false end
        end
        return true
    end
    local cands = {}
    for tz = 1, maze.rows - 2 do
        for tx = 1, maze.cols - 2 do
            if maze.T[tz][tx] == FLOOR and not maze:isPit(tx, tz)
                and not maze:inRoom(tx, tz) and not maze:inChamber(tx, tz) then
                local ci = math.floor(tx / 2)
                local cj = math.floor(tz / 2)
                local fromStart = ci + cj
                local fromGoal = (maze.N - 1 - ci) + (maze.N - 1 - cj)
                if fromStart >= 6 and fromGoal >= 2 then
                    local wx, wz = maze:center(tx, tz)
                    local okS = true
                    for _, s in ipairs(sentinels) do
                        if math.abs(s.x - wx) + math.abs(s.z - wz) < P * 1.2 then okS = false break end
                    end
                    if okS then cands[#cands + 1] = { x = tx, z = tz } end
                end
            end
        end
    end
    for i = #cands, 2, -1 do
        local j = rng:int(1, i)
        cands[i], cands[j] = cands[j], cands[i]
    end
    local want = Config.ENEMY.wraith.spawnCount
    for _, c in ipairs(cands) do
        if #chosen >= want then break end
        if farEnough(c.x, c.z, chosen, 4) then chosen[#chosen + 1] = c end
    end
    for _, c in ipairs(cands) do
        if #chosen >= want then break end
        if farEnough(c.x, c.z, chosen, 2) then chosen[#chosen + 1] = c end
    end
    local wraiths = {}
    for _, c in ipairs(chosen) do
        local wx, wz = maze:center(c.x, c.z)
        wraiths[#wraiths + 1] = { x = wx, z = wz, tx = c.x, tz = c.z }
    end

    self.spawns = { sentinels = sentinels, wraiths = wraiths }
end

function Level:updateAmbient(dt, t)
    if self.goalCore and self.goalPos then
        local bob = math.sin(t * 2.1) * 0.16
        self.goalCore:setPosition(self.goalPos.x, self.goalPos.y + bob, self.goalPos.z)
        self.goalCore:setRotation(0, t * 1.7, 0)
    end
end

function Level:destroy()
    for _, m in ipairs(self.models) do
        if m then m:unload() end
    end
    self.models = {}
    self.braziers = {}
    self.goalCore = nil
    Game.clearLights()
    Physics.reset()
end

return Level
