-- player.lua：第一人称体素角色控制器（自定义 AABB 碰撞、疾跑/潜行、游泳、坠落伤害、生命、相机）
local Config = scriptImport("scripts/config.lua")
local B = scriptImport("scripts/blocks.lua")
local Audio = scriptImport("scripts/audio.lua")

local P = Config.PLAYER
local WORLD = Config.WORLD
local Player = {}
Player.__index = Player

local function clamp(v, a, b)
    if v < a then return a elseif v > b then return b end
    return v
end

local function approach(cur, target, rate, dt)
    local d = target - cur
    if math.abs(d) <= rate * dt then return target end
    return cur + (d > 0 and 1 or -1) * rate * dt
end

local function collides(world, x, y, z)
    local hw, eps = P.HALF_W, 0.0005
    local x0, x1 = math.floor(x - hw + eps), math.floor(x + hw - eps)
    local y0, y1 = math.floor(y + eps), math.floor(y + P.HEIGHT - eps)
    local z0, z1 = math.floor(z - hw + eps), math.floor(z + hw - eps)
    for by = y0, y1 do
        for bz = z0, z1 do
            for bx = x0, x1 do
                if B.isSolid(world:get(bx, by, bz)) then return true end
            end
        end
    end
    return false
end

local function hasSupport(world, x, y, z)
    local hw = P.HALF_W - 0.02
    local by = math.floor(y - 0.08)
    local xs = { x - hw, x + hw }
    local zs = { z - hw, z + hw }
    for _, px in ipairs(xs) do
        for _, pz in ipairs(zs) do
            if B.isSolid(world:get(math.floor(px), by, math.floor(pz))) then return true end
        end
    end
    return false
end

function Player.new(world)
    local self = setmetatable({}, Player)
    self.world = world
    self.maxHealth = P.MAX_HEALTH
    self.health = P.MAX_HEALTH
    self.alive = true
    self.hurtFlash = 0.0
    self.invuln = 0.0
    self.lastDamageCause = nil
    self.stats = { blocksMined = 0, blocksPlaced = 0, damageTaken = 0, deaths = 0, distance = 0 }
    self:resetAtSpawn(world.spawn.yaw)
    return self
end

function Player:resetAtSpawn(yawDeg)
    local sp = self.world.spawn
    self.x, self.y, self.z = sp.x, sp.y, sp.z
    self.vx, self.vy, self.vz = 0.0, 0.0, 0.0
    self.yaw = yawDeg or sp.yaw or 60.0
    self.pitch = -4.0
    self.onGround = false
    self.inWater = false
    self.headInWater = false
    self.eyeHeight = P.EYE
    self.fov = P.FOV
    self.fallPeakY = self.y
    self.jumpBuffer = 0.0
    self.wasInWater = false
    self.sneaking = false
    self.sprinting = false
    self.moving = false
    self.bobPhase = 0.0
    self.bobAmp = 0.0
    self.stepDist = 0.0
    self.walkSpeedNow = 0.0
    self.hurtFlash = 0.0
    self.invuln = 0.0
    self.alive = true
    self.deathTime = 0.0
    self.health = self.maxHealth
    self.swing = 1.0          -- 1 表示挥动动画已结束
    self.swingSpeed = 4.6
    self.airTime = 0.0
    self:syncCamera(0.0, true)
end

function Player:respawn(yawDeg)
    self:resetAtSpawn(yawDeg)
    self:syncCamera(0.0, true)
end

function Player:syncCamera(dt, snap)
    local bob = math.sin(self.bobPhase) * 0.034 * self.bobAmp
    local eye = self.y + self.eyeHeight + bob
    Camera.setPose(self.x, eye, self.z, self.yaw, self.pitch)
    local targetFov = P.FOV
    if self.sprinting and self.moving then targetFov = P.SPRINT_FOV end
    if snap then
        self.fov = targetFov
    else
        self.fov = self.fov + (targetFov - self.fov) * math.min(1.0, dt * 7.0)
    end
    Camera.setFov(self.fov)
end

function Player:addLook(dx, dy)
    if not self.alive then return end
    self.yaw = (self.yaw + dx * P.MOUSE_SENS) % 360.0
    if self.yaw < 0 then self.yaw = self.yaw + 360.0 end
    self.pitch = clamp(self.pitch - dy * P.MOUSE_SENS, -P.PITCH_LIMIT, P.PITCH_LIMIT)
end

function Player:damage(amount, cause, silent)
    if not self.alive or amount <= 0 then return end
    self.health = math.max(0, self.health - amount)
    self.stats.damageTaken = self.stats.damageTaken + amount
    self.hurtFlash = 1.0
    self.lastDamageCause = cause or "fall"
    if not silent then Audio.play("hurt", 0.82) end
    if self.health <= 0 then
        self.alive = false
        self.deathTime = 0.0
        self.stats.deaths = self.stats.deaths + 1
        Audio.play("death", 0.9)
    end
end

function Player:heal(amount)
    if not self.alive then return end
    self.health = math.min(self.maxHealth, self.health + amount)
end

function Player:triggerSwing(speed)
    self.swing = 0.0
    self.swingSpeed = speed or 4.6
end

function Player:eyePosition()
    return self.x, self.y + self.eyeHeight, self.z
end

function Player:eyeBlock()
    return math.floor(self.x), math.floor(self.y + self.eyeHeight), math.floor(self.z)
end

function Player:updateTimers(dt)
    if self.hurtFlash > 0 then self.hurtFlash = math.max(0, self.hurtFlash - dt * 1.8) end
    if self.swing < 1.0 then
        self.swing = math.min(1.0, self.swing + dt * self.swingSpeed)
    end
    if self.deathTime then self.deathTime = self.deathTime + dt end
end

-- inp: forward, strafe, jumpPressed, jumpHeld, sneakHeld, wantSprint, lookDX, lookDY
function Player:update(dt, inp, world)
    self.world = world
    self:updateTimers(dt)
    if inp.lookDX and inp.lookDX ~= 0 or inp.lookDY and inp.lookDY ~= 0 then
        if not inp.lockLook then self:addLook(inp.lookDX or 0, inp.lookDY or 0) end
    end
    if not self.alive then
        self.moving = false
        self.bobAmp = self.bobAmp + (0 - self.bobAmp) * math.min(1, dt * 6)
        self:syncCamera(dt, false)
        return
    end

    self.sneaking = inp.sneakHeld == true
    local eyeTarget = self.sneaking and P.EYE_SNEAK or P.EYE
    self.eyeHeight = self.eyeHeight + (eyeTarget - self.eyeHeight) * math.min(1.0, dt * 15.0)

    if inp.jumpPressed then self.jumpBuffer = 0.13 end
    self.jumpBuffer = math.max(0.0, self.jumpBuffer - dt)

    local f, s = inp.forward or 0, inp.strafe or 0
    local yawRad = math.rad(self.yaw)
    local fx, fz = math.cos(yawRad), math.sin(yawRad)
    local rx, rz = -fz, fx
    local wx, wz = fx * f + rx * s, fz * f + rz * s
    local wl = math.sqrt(wx * wx + wz * wz)
    if wl > 1.0 then wx, wz = wx / wl, wz / wl; wl = 1.0 end
    local moving = wl > 0.01
    local sprinting = (inp.wantSprint == true) and f > 0 and moving and not self.sneaking
    self.sprinting = sprinting
    self.moving = moving

    local speed
    if self.sneaking then
        speed = P.SNEAK_SPEED
    elseif sprinting then
        speed = P.SPRINT_SPEED
    else
        speed = P.WALK_SPEED
    end
    if self.inWater then speed = speed * P.SWIM_FACTOR end

    local steps = math.max(1, math.ceil(dt / 0.0167))
    local h = dt / steps
    local prevX, prevZ = self.x, self.z
    for _ = 1, steps do
        self:step(h, wx, wz, wl, speed, world, inp)
        if not self.alive then break end
    end
    local mdx, mdz = self.x - prevX, self.z - prevZ
    local moved = math.sqrt(mdx * mdx + mdz * mdz)
    self.stats.distance = self.stats.distance + moved
    self.walkSpeedNow = moved / math.max(dt, 1e-5)

    -- 视角摇晃 & 脚步声
    if self.onGround and moving and self.alive and not self.inWater then
        self.bobPhase = self.bobPhase + moved * 2.1
        self.stepDist = self.stepDist + moved
        if self.stepDist >= 2.05 then
            self.stepDist = 0.0
            local below = world:get(math.floor(self.x), math.floor(self.y - 0.12), math.floor(self.z))
            local d = B.def(below)
            local snd = (d and d.stepSound) or "dirt"
            Audio.play("step_" .. snd, sprinting and 0.42 or 0.30)
        end
        self.bobAmp = approach(self.bobAmp, 1.0, 5.0, dt)
    else
        self.bobAmp = approach(self.bobAmp, 0.0, 7.0, dt)
        if not moving then self.stepDist = math.min(self.stepDist, 1.2) end
    end

    -- 水中状态（供渲染与 HUD）
    local feetBlock = world:get(math.floor(self.x), math.floor(self.y + 0.25), math.floor(self.z))
    self.inWater = (feetBlock == B.WATER) and self.alive
    local ex, ey, ez = self:eyeBlock()
    self.headInWater = (world:get(ex, ey, ez) == B.WATER) and self.alive

    self:syncCamera(dt, false)
end

function Player:step(h, wx, wz, wl, speed, world, inp)
    local wasGround = self.onGround
    local inWater = world:get(math.floor(self.x), math.floor(self.y + 0.25), math.floor(self.z)) == B.WATER
    local headBlock = world:get(math.floor(self.x), math.floor(self.y + self.eyeHeight), math.floor(self.z))
    if inWater and not self.wasInWater then
        Audio.play("splash", 0.55)
    end
    self.inWater = inWater
    self.wasInWater = inWater

    local jumpHeld = inp.jumpHeld == true
    local sneakHeld = inp.sneakHeld == true

    if inWater then
        self.fallPeakY = self.y
        self.vy = self.vy - P.WATER_GRAVITY * h
        if jumpHeld then self.vy = self.vy + P.SWIM_UP * h end
        self.vy = clamp(self.vy, P.SWIM_MAX_DOWN, P.SWIM_MAX_UP)
        if jumpHeld and wasGround then self.vy = 2.2 end
    else
        if self.jumpBuffer > 0 and wasGround and not sneakHeld then
            self.vy = P.JUMP_SPEED
            self.jumpBuffer = 0.0
            wasGround = false
            self.onGround = false
            self:triggerSwing(10.0)
        end
        self.vy = self.vy - P.GRAVITY * h
        if self.vy < -58.0 then self.vy = -58.0 end
    end

    self.onGround = false
    local hw = P.HALF_W
    local oldX, oldZ = self.x, self.z

    -- X 轴
    local dx = wx * speed * h
    if dx ~= 0 then
        self.x = self.x + dx
        if collides(world, self.x, self.y, self.z) then
            if dx > 0 then
                self.x = math.floor(self.x + hw) - hw - 0.0002
            else
                self.x = math.floor(self.x - hw) + 1.0 + hw + 0.0002
            end
            if collides(world, self.x, self.y, self.z) then self.x = oldX end
        end
        if sneakHeld and wasGround and not inWater then
            if not hasSupport(world, self.x, self.y, self.z) then self.x = oldX end
        end
        -- 地图边界空气墙
        local lim = hw + 0.03
        if self.x < lim then self.x = lim elseif self.x > (WORLD.NX - lim) then self.x = WORLD.NX - lim end
        if collides(world, self.x, self.y, self.z) then self.x = oldX end
    end

    -- Z 轴
    local dz = wz * speed * h
    if dz ~= 0 then
        self.z = self.z + dz
        if collides(world, self.x, self.y, self.z) then
            if dz > 0 then
                self.z = math.floor(self.z + hw) - hw - 0.0002
            else
                self.z = math.floor(self.z - hw) + 1.0 + hw + 0.0002
            end
            if collides(world, self.x, self.y, self.z) then self.z = oldZ end
        end
        if sneakHeld and wasGround and not inWater then
            if not hasSupport(world, self.x, self.y, self.z) then self.z = oldZ end
        end
        local lim = hw + 0.03
        local nz = WORLD.NZ
        if self.z < lim then self.z = lim elseif self.z > nz - lim then self.z = nz - lim end
        if collides(world, self.x, self.y, self.z) then self.z = oldZ end
    end

    -- Y 轴
    local oldY = self.y
    local dy = self.vy * h
    local impactVy = self.vy
    self.y = self.y + dy
    if collides(world, self.x, self.y, self.z) then
        if self.vy > 0 then
            self.y = math.floor(self.y + P.HEIGHT) - P.HEIGHT - 0.0002
            self.vy = 0.0
            if collides(world, self.x, self.y, self.z) then self.y = oldY end
        else
            self.y = math.floor(self.y) + 1.0
            if collides(world, self.x, self.y, self.z) then self.y = oldY end
            self.onGround = true
            self.vy = 0.0
        end
    end

    -- 落地：坠落伤害
    if self.onGround then
        if not wasGround then
            local fallDist = self.fallPeakY - self.y
            if inWater then
                fallDist = 0.0
            end
            if fallDist > P.FALL_SAFE then
                local dmg = math.ceil(fallDist - 3.0)
                if dmg > 0 then
                    self:damage(dmg, "fall")
                end
            end
            if impactVy < -4.0 then
                local vol = clamp(-impactVy / 16.0, 0.25, 0.85)
                Audio.play("land", vol)
            end
            self.fallPeakY = self.y
        else
            self.fallPeakY = self.y
        end
    else
        if inWater then
            self.fallPeakY = self.y
        elseif self.y > self.fallPeakY then
            self.fallPeakY = self.y
        end
    end
end

return Player
