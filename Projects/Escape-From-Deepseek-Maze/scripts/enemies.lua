-- enemies.lua：两种敌人 —— 领域守卫（定点+前摇平A）与追踪幽影（无视重力+缓慢跟随+A*寻路）
-- 模型与骨骼动画：使用场景目录models/enemies/ 下的专属glTF（参见 .tools/gen_enemy_models.py）
--   守卫：Idle / Walk / Windup / Strike / Recover    幽影：Float / Flare
local Config = scriptImport("scripts/config.lua")
local Audio = scriptImport("scripts/audio.lua")

local Enemies = {}
Enemies.__index = Enemies

local E = Config.ENEMY
local SENT = E.sentinel
local WR = E.wraith

local function clamp(v, a, b)
    if v < a then return a elseif v > b then return b end
    return v
end

local function atan2(y, x) return math.atan(y, x) end

local function dist2D(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return math.sqrt(dx * dx + dz * dz)
end

local function lerp(a, b, t) return a + (b - a) * t end

-- 圆形占位是否可通行（不撞墙、不踏入深渊）
local function canStand(level, x, z, r)
    local maze = level.maze
    local pts = { { x - r, z - r }, { x + r, z - r }, { x - r, z + r }, { x + r, z + r } }
    for _, p in ipairs(pts) do
        local tx, tz = maze:worldToTile(p[1], p[2])
        if maze:isWall(tx, tz) or maze:isPit(tx, tz) then return false end
    end
    return true
end

-- ============================================================================
-- 领域守卫（Domain Sentinel）：苔石魔像
-- ============================================================================
local Sentinel = {}
Sentinel.__index = Sentinel

function Sentinel.new(level, spawn, idx, model)
    local self = setmetatable({}, Sentinel)
    self.kind = "sentinel"
    self.level = level
    self.idx = idx
    self.x, self.z = spawn.x, spawn.z
    self.anchorX, self.anchorZ = spawn.x, spawn.z
    self.y = 0.0
    self.yaw = 0.0
    self.state = "idle"
    self.t = 0.0
    self.animT = 0.0
    self.hitDone = false
    self.strikeDirX, self.strikeDirZ = 0, 1
    self.models = {}
    self.anim = nil
    self.ringScale = 1.0

    -- 专属骨骼模型（glTF）
    self.model = model
    if self.model then
        self.model:setVisible(true)
        self.model:setPosition(self.x, 0.0, self.z)
        self.model:setRotation(0, 0, 0)
        self.anim = nil
        self:playAnim("Idle", true, 0.0)
    end

    -- 领域法阵（地面符文环，运行时程序化网格）
    local R = SENT.domainRadius
    local ring = Mesh.newBuilder()
    ring:top(-R, -R, R, R, 0.035, 1.0 / (2 * R))
    self.ringModel = ring:build({
        texture = "textures/ring_domain.png", color = { 1.0, 0.55, 0.42, 1 }, emission = { 1.3, 0.38, 0.20, 1 },
        emissiveMap = true, roughness = 0.6, name = "领域法阵", id = "sentinel_ring_" .. idx,
    })
    self.ringModel:setPosition(self.anchorX, 0, self.anchorZ)
    self.models[#self.models + 1] = self.ringModel
    self:applyVisual(0.0)
    return self
end

function Sentinel:playAnim(name, loop, blend)
    if self.anim == name or not self.model then return end
    if self.model:playAnimation(name, loop or false, blend or 0.2) then
        self.anim = name
        self.model:setAnimationSpeed(1.0)
    end
end

function Sentinel:faceTo(tx, tz, dt, rate)
    local dx, dz = tx - self.x, tz - self.z
    if dx * dx + dz * dz < 1e-6 then return end
    local target = atan2(dx, dz)
    local diff = (target - self.yaw + math.pi) % (2 * math.pi) - math.pi
    local step = (rate or 8.0) * dt
    self.yaw = self.yaw + clamp(diff, -step, step)
end

function Sentinel:moveTowards(tx, tz, speed, dt)
    local dx, dz = tx - self.x, tz - self.z
    local d = math.sqrt(dx * dx + dz * dz)
    if d < 1e-4 then return end
    local mv = math.min(d, speed * dt)
    local sx, sz = dx / d * mv, dz / d * mv
    local nx, nz = self.x + sx, self.z + sz
    if canStand(self.level, nx, self.z, 0.42) then self.x = nx end
    if canStand(self.level, self.x, nz, 0.42) then self.z = nz end
end

function Sentinel:applyVisual(dt)
    if self.model then
        self.model:setPosition(self.x, 0.0, self.z)
        self.model:setRotation(0, self.yaw, 0)
    end
    if self.ringModel then
        local s = 1.0
        if self.state == "windup" or self.state == "strike" then
            s = 1.0 + 0.035 * math.sin(self.animT * 16.0)
        end
        self.ringModel:setScale(s, 1.0, s)
    end
end

function Sentinel:update(dt, player, time)
    self.animT = self.animT + dt
    local alive = player.alive
    local px, pz = player.x, player.z
    local dAnchor = dist2D(px, pz, self.anchorX, self.anchorZ)
    local dMe = dist2D(px, pz, self.x, self.z)
    local inDomain = alive and dAnchor <= SENT.domainRadius + 0.15

    if self.state == "idle" then
        local da = dist2D(self.x, self.z, self.anchorX, self.anchorZ)
        if da > 0.08 then
            self:playAnim("Walk", true, 0.25)
            self:moveTowards(self.anchorX, self.anchorZ, SENT.returnSpeed, dt)
            self:faceTo(self.anchorX, self.anchorZ, dt, 8.0)
        else
            self.x, self.z = self.anchorX, self.anchorZ
            if inDomain then
                self:faceTo(px, pz, dt, 4.0)
                self:playAnim("Idle", true, 0.25)
            else
                self:playAnim("Idle", true, 0.35)
            end
        end
        if inDomain then
            self.state = "chase"
            Audio.playAt("windup", self.x, self.z, 0.35, 12)
        end
    elseif self.state == "chase" then
        if not inDomain or dAnchor > SENT.domainRadius + 0.7 then
            self.state = "idle"
        elseif dMe <= SENT.attackRange then
            self.state = "windup"
            self.t = SENT.windup
            self.hitDone = false
            self:faceTo(px, pz, dt, 30.0)
            self:playAnim("Windup", false, 0.10)
            Audio.playAt("windup", self.x, self.z, 0.85, 20)
        else
            self:faceTo(px, pz, dt, 7.0)
            self:playAnim("Walk", true, 0.25)
            -- 不越过领域边界追击
            local dx, dz = px - self.x, pz - self.z
            local d = math.sqrt(dx * dx + dz * dz)
            if d > 1e-4 then
                local mv = math.min(d, SENT.chaseSpeed * dt)
                local nx, nz = self.x + dx / d * mv, self.z + dz / d * mv
                if dist2D(nx, nz, self.anchorX, self.anchorZ) <= SENT.domainRadius - 0.3 then
                    if canStand(self.level, nx, self.z, 0.42) then self.x = nx end
                    if canStand(self.level, self.x, nz, 0.42) then self.z = nz end
                end
            end
        end
    elseif self.state == "windup" then
        self.t = self.t - dt
        self:faceTo(px, pz, dt, 2.5)
        if self.t <= 0 then
            self.state = "strike"
            self.t = SENT.strikeTime
            self.hitDone = false
            self.strikeDirX, self.strikeDirZ = math.sin(self.yaw), math.cos(self.yaw)
            self:playAnim("Strike", false, 0.06)
            Audio.playAt("strike", self.x, self.z, 0.9, 22)
        end
    elseif self.state == "strike" then
        self.t = self.t - dt
        local mv = (SENT.lungeDist / SENT.strikeTime) * dt
        local nx, nz = self.x + self.strikeDirX * mv, self.z + self.strikeDirZ * mv
        if dist2D(nx, nz, self.anchorX, self.anchorZ) <= SENT.domainRadius + 0.2 and canStand(self.level, nx, nz, 0.42) then
            self.x, self.z = nx, nz
        end
        if not self.hitDone and alive then
            if dist2D(px, pz, self.x, self.z) <= SENT.hitRadius and player.y < 1.6 then
                self.hitDone = true
                player:hurt(SENT.damage, self.x, self.z)
            end
        end
        if self.t <= 0 then
            self.state = "recover"
            self.t = SENT.recover
            self:playAnim("Recover", false, 0.12)
        end
    elseif self.state == "recover" then
        self.t = self.t - dt
        if self.t <= 0 then
            self.state = inDomain and "chase" or "idle"
        end
    end

    self:applyVisual(dt)
end

function Sentinel:destroy()
    for _, m in ipairs(self.models) do
        if m then m:unload() end
    end
    self.models = {}
    self.ringModel = nil
    if self.model then self.model:setVisible(false) end
end

-- ============================================================================
-- 追踪幽影（Chaser Wraith）：苔影幽魂，无视重力，沿A* 路径缓慢跟随
-- ============================================================================
local Wraith = {}
Wraith.__index = Wraith

function Wraith.new(level, spawn, idx, rng, model)
    local self = setmetatable({}, Wraith)
    self.kind = "wraith"
    self.level = level
    self.idx = idx
    self.x, self.z = spawn.x, spawn.z
    self.y = WR.hoverHeight
    self.yaw = rng:range(0, math.pi * 2)
    self.bobT = rng:range(0, 6.28)
    self.repathT = rng:range(0.0, WR.repathInterval)
    self.hitCd = 0.0
    self.waypoints = nil
    self.wpIdx = 1
    self.lastTargetTile = -1
    self.models = {}
    self.flareCd = rng:range(0.5, 1.5)
    self.anim = nil

    self.model = model
    if self.model then
        self.model:setVisible(true)
        self.model:setPosition(self.x, self.y, self.z)
        self.model:setRotation(0, self.yaw, 0)
        self:playAnim("Float", true, 0.0)
    end
    return self
end

function Wraith:playAnim(name, loop, blend)
    if self.anim == name or not self.model then return end
    if self.model:playAnimation(name, loop or false, blend or 0.2) then
        self.anim = name
    end
end

function Wraith:repath(player)
    local maze = self.level.maze
    local myTx, myTz = maze:worldToTile(self.x, self.z)
    local tx, tz = maze:worldToTile(player.x, player.z)
    local path = maze:findPath(myTx, myTz, tx, tz)
    self.waypoints = {}
    self.wpIdx = 1
    if path and #path >= 2 then
        for i = 2, #path do
            local wx, wz = maze:center(path[i].x, path[i].z)
            self.waypoints[#self.waypoints + 1] = { x = wx, z = wz }
        end
    end
    self.lastTargetTile = tz * maze.cols + tx
    self.repathT = WR.repathInterval
end

function Wraith:update(dt, player, time)
    self.bobT = self.bobT + dt
    if self.hitCd > 0 then self.hitCd = math.max(0, self.hitCd - dt) end
    if self.flareCd > 0 then self.flareCd = math.max(0, self.flareCd - dt) end
    self.repathT = self.repathT - dt

    local maze = self.level.maze
    local tx, tz = maze:worldToTile(player.x, player.z)
    local targetTile = tz * maze.cols + tx
    if self.repathT <= 0 or self.waypoints == nil or targetTile ~= self.lastTargetTile then
        self:repath(player)
    end

    -- 沿路径点缓慢移动；最后一个路径点直接使用玩家当前位置
    local speed = WR.speed
    local movedX, movedZ = 0, 0
    if self.waypoints and #self.waypoints > 0 then
        local guard = 0
        while self.wpIdx <= #self.waypoints and guard < 4 do
            guard = guard + 1
            local isLast = (self.wpIdx == #self.waypoints)
            local w = self.waypoints[self.wpIdx]
            local goalX, goalZ = w.x, w.z
            if isLast then goalX, goalZ = player.x, player.z end
            local dx, dz = goalX - self.x, goalZ - self.z
            local d = math.sqrt(dx * dx + dz * dz)
            if (not isLast) and d < 0.55 then
                self.wpIdx = self.wpIdx + 1
            else
                if d > 1e-4 then
                    local mv = math.min(d, speed * dt)
                    movedX, movedZ = dx / d, dz / d
                    self.x = self.x + movedX * mv
                    self.z = self.z + movedZ * mv
                end
                break
            end
        end
    else
        local dx, dz = player.x - self.x, player.z - self.z
        local d = math.sqrt(dx * dx + dz * dz)
        if d > 1e-4 then
            local mv = math.min(d, speed * dt)
            movedX, movedZ = dx / d, dz / d
            self.x = self.x + movedX * mv
            self.z = self.z + movedZ * mv
        end
    end

    -- 接触伤害+近身威吓（Flare动画）
    local dPlayer = dist2D(self.x, self.z, player.x, player.z)
    if player.alive and self.hitCd <= 0 then
        if dPlayer <= WR.touchRadius and math.abs((player.y + 0.8) - self.y) <= WR.touchHeight then
            local hit = player:hurt(WR.damage, self.x, self.z)
            self.hitCd = hit and WR.hitCooldown or 0.35
        end
    end
    -- 威吓动画Flare播完后自动回到Float（用剪辑结束查询代替0.60s硬编码计时）
    if self.anim == "Flare" then
        if self.model and self.model:isAnimationFinished() then
            self:playAnim("Float", true, 0.3)
        end
    elseif player.alive and dPlayer < 2.8 and self.flareCd <= 0 then
        self:playAnim("Flare", false, 0.1)
        self.flareCd = 2.6
    end

    -- 朝向
    local lookX, lookZ = player.x - self.x, player.z - self.z
    if movedX * movedX + movedZ * movedZ > 1e-6 then lookX, lookZ = movedX, movedZ end
    if lookX * lookX + lookZ * lookZ > 1e-6 then
        local targetYaw = atan2(lookX, lookZ)
        local diff = (targetYaw - self.yaw + math.pi) % (2 * math.pi) - math.pi
        self.yaw = self.yaw + clamp(diff, -5.0 * dt, 5.0 * dt)
    end

    if self.model then
        self.model:setPosition(self.x, self.y, self.z)
        self.model:setRotation(0, self.yaw, 0)
    end
end

function Wraith:destroy()
    if self.model then self.model:setVisible(false) end
    self.model = nil
end

-- ============================================================================
-- 敌人生成与统一管理
-- ============================================================================
function Enemies.populate(level)
    local list = {}
    local rng = level.rng
    for i, sp in ipairs(level.spawns.sentinels) do
        local model = Project.findModel("enemy_sentinel_" .. i)
        if not model then log("[迷宫] 警告：缺少领域守卫模型enemy_sentinel_" .. i) end
        list[#list + 1] = Sentinel.new(level, sp, i, model)
    end
    for i, sp in ipairs(level.spawns.wraiths) do
        local model = Project.findModel("enemy_wraith_" .. i)
        if not model then log("[迷宫] 警告：缺少追踪幽影模型enemy_wraith_" .. i) end
        list[#list + 1] = Wraith.new(level, sp, i, rng, model)
    end
    return list
end

function Enemies.update(list, dt, player, time)
    for _, e in ipairs(list) do
        e:update(dt, player, time)
    end
end

function Enemies.destroy(list)
    for _, e in ipairs(list) do
        if e.destroy then e:destroy() end
    end
end

Enemies.Sentinel = Sentinel
Enemies.Wraith = Wraith

return Enemies
