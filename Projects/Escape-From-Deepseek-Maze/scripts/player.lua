-- player.lua：玩家角色（Horiz）控制器 —— 移动/跳跃/奔跑、第三人称相机、生命值与受伤/坠落重生
local Config = scriptImport("scripts/config.lua")
local Audio = scriptImport("scripts/audio.lua")

local Player = {}
Player.__index = Player

local P = Config.PLAYER
local CAM = Config.CAMERA

local function clamp(v, a, b)
    if v < a then return a elseif v > b then return b end
    return v
end

local function atan2(y, x)
    return math.atan(y, x)
end

local function dist2D(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return math.sqrt(dx * dx + dz * dz)
end

Player.dist2D = dist2D

function Player.new(level, actor)
    local self = setmetatable({}, Player)
    self.level = level
    self.model = actor
    local sp = level.startPos
    Physics.character(sp.x, 0.03, sp.z, P.radius, P.height)
    Physics.setMovement(P.gravity, P.jumpSpeed)
    self.x, self.y, self.z = sp.x, 0.03, sp.z
    self.vy = 0.0
    self.onGround = false
    self.wishX, self.wishZ = 0, 0
    self.moving = false
    self.running = false
    self.anim = nil
    -- 跳跃动画状态：0=地面1=起跳(JumpStart) 2=滞空(JumpAir) 3=落地(JumpLand)
    -- 阶段切换由动画剪辑自身的结束状态驱动（isAnimationFinished），不再手写计时器
    self.jumpPhase = 0
    self.camDist = CAM.dist
    self.tinted = false

    self.hp = P.maxHp
    self.maxHp = P.maxHp
    self.invuln = 0.0
    self.hurtFlash = 0.0
    self.alive = true
    self.stats = { damage = 0, falls = 0, jumps = 0 }
    self.jumpBuffer = 0.0
    self.coyote = 0.0
    self.stepAcc = 0.0
    self.safeX, self.safeY, self.safeZ = sp.x, 0.0, sp.z
    self.safeKey = nil
    self.forced = nil

    -- 初始朝向：面向起点旁唯一开放的通道
    local yawDeg = self:pickStartYaw()
    self.modelYaw = atan2(math.cos(math.rad(yawDeg)), math.sin(math.rad(yawDeg)))

    actor:setScale(P.scale, P.scale, P.scale)
    actor:setPosition(self.x, self.y, self.z)
    actor:setRotation(0, self.modelYaw, 0)
    actor:resetMaterial()
    self.anim = nil
    return self
end

function Player:pickStartYaw()
    local maze = self.level.maze
    local sx, sz = maze.start.x, maze.start.z
    local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    for _, d in ipairs(dirs) do
        local nx, nz = sx + d[1], sz + d[2]
        if not maze:isWall(nx, nz) then
            return math.deg(atan2(d[2], d[1]))
        end
    end
    return 90.0
end

-- 把相机放到角色身后（开局/重生时立即对齐）
function Player:snapCamera()
    local yawDeg = self:pickStartYaw()
    local pitch = CAM.startPitch
    Camera.setFov(CAM.fov)
    Camera.setPose(self.x, self.y + CAM.targetHeight + 0.6, self.z, yawDeg, pitch)
    self:updateCamera(0.0)
end

function Player:isDead()
    return not self.alive or self.hp <= 0
end

-- 受击时给角色模型叠加红色乘色（无敌帧结束时resetMaterial还原）
function Player:tintHurt()
    if self.model then
        self.model:setColor(1.0, 0.52, 0.48)
        self.tinted = true
    end
end

function Player:clearTint()
    if self.tinted then
        self.tinted = false
        if self.model then self.model:resetMaterial() end
    end
end

-- 受伤：带无敌帧与受击闪屏；返回 (是否命中, 是否死亡)
function Player:hurt(amount, fromX, fromZ)
    if not self.alive or self.invuln > 0.0 then return false, false end
    self.hp = math.max(0, self.hp - amount)
    self.stats.damage = self.stats.damage + amount
    self.invuln = P.invulnTime
    self.hurtFlash = 1.0
    self:tintHurt()
    Audio.play("hurt", 0.85)
    if self.hp <= 0 then
        self.alive = false
        return true, true
    end
    return true, false
end

function Player:applyFall()
    -- 坠入深渊：强制扣血并回到最后的安全落脚点
    self.stats.falls = self.stats.falls + 1
    self.hp = math.max(0, self.hp - P.fallDamage)
    self.stats.damage = self.stats.damage + P.fallDamage
    self.hurtFlash = 1.0
    self.invuln = 1.6
    self:tintHurt()
    Audio.play("hurt", 0.8)
    if self.hp <= 0 then
        self.alive = false
        return
    end
    self.x, self.y, self.z = self.safeX, self.safeY + 0.04, self.safeZ
    self.vy = 0.0
    self.onGround = false
    self.jumpPhase = 0
    self.anim = nil
    Physics.teleport(self.x, self.y, self.z)
end

function Player:update(dt, allowInput)
    if not self.alive then return end
    -- 计时器
    if self.invuln > 0 then
        self.invuln = math.max(0, self.invuln - dt)
        if self.invuln <= 0 then self:clearTint() end
    end
    if self.hurtFlash > 0 then self.hurtFlash = math.max(0, self.hurtFlash - dt * 2.2) end
    if self.jumpBuffer > 0 then self.jumpBuffer = math.max(0, self.jumpBuffer - dt) end
    if self.coyote > 0 then self.coyote = math.max(0, self.coyote - dt) end

    local f, r, jumpPressed, jumpHeld = 0, 0, false, false
    if allowInput then
        local down = input.isKeyDown
        f = ((down("W") or down("UP")) and 1 or 0) - ((down("S") or down("DOWN")) and 1 or 0)
        r = ((down("D") or down("RIGHT")) and 1 or 0) - ((down("A") or down("LEFT")) and 1 or 0)
        jumpPressed = input.isKeyPressed("SPACE")
        jumpHeld = down("SPACE")
    end
    if self.forced then
        f = self.forced.f or 0
        r = self.forced.r or 0
        jumpPressed = self.forced.jump == true
        jumpHeld = jumpPressed
        self.forced.jump = false
    end

    -- 相对相机朝向的移动方向
    local camYaw = math.rad(Camera.getYaw())
    local fx, fz = math.cos(camYaw), math.sin(camYaw)
    local rx, rz = -fz, fx
    local wx, wz = fx * f + rx * r, fz * f + rz * r
    local wlen = math.sqrt(wx * wx + wz * wz)
    if wlen > 1.0 then wx, wz = wx / wlen, wz / wlen end
    local moving = wlen > 0.01
    self.moving = moving
    self.running = moving -- 本场景玩家只有奔跑/跳跃，没有走路
    self.wishX, self.wishZ = wx, wz
    local speed = P.runSpeed

    -- 跳跃缓冲+土狼时间
    if jumpPressed then
        self.jumpBuffer = 0.14
    end
    local wantJump = false
    if self.jumpBuffer > 0 and (self.onGround or self.coyote > 0) then
        wantJump = true
        self.jumpBuffer = 0
        self.coyote = 0
        self.stats.jumps = self.stats.jumps + 1
        Audio.play("jump", 0.55)
        self.jumpPhase = 1
        self.anim = nil
    end

    local prevY = self.y
    local prevVy = self.vy
    local st = Physics.step(dt, wx, wz, moving and speed or 0.0, wantJump)
    if st then
        self.x, self.y, self.z = st.x, st.y, st.z
        self.vy = st.vy
        local wasGround = self.onGround
        self.onGround = st.onGround
        -- 跳跃落地：从空中回到地面时进入落地动画阶段
        if self.onGround and not wasGround and (self.jumpPhase == 1 or self.jumpPhase == 2) then
            self.jumpPhase = 3
            self.anim = nil
        end
        -- 落地音效
        if self.onGround and not wasGround and prevVy < -3.2 then
            local vol = clamp(-prevVy / 10.0, 0.25, 0.9)
            Audio.play("land", vol)
        end
        if self.onGround then
            self.coyote = 0.10 -- 土狼时间：离开平台边缘后仍可短暂起跳
            -- 脚步音效
            if moving then
                self.stepAcc = self.stepAcc + speed * dt
                local interval = self.running and 2.7 or 2.0
                if self.stepAcc >= interval then
                    self.stepAcc = 0
                    Audio.play("step", self.running and 0.42 or 0.3)
                end
            else
                self.stepAcc = 0.9
            end
            -- 记录安全落脚点：以“安全瓦片中心”为准（避免重生在深坑边缘再次滑落）
            local maze = self.level.maze
            local tx, tz = maze:worldToTile(self.x, self.z)
            if self.y > -0.02 and not maze:isWall(tx, tz) and not maze:isPit(tx, tz) then
                local key = tz * 1000 + tx
                if self.safeKey ~= key then
                    self.safeKey = key
                    local cx, cz = maze:center(tx, tz)
                    self.safeX, self.safeY, self.safeZ = cx, 0.0, cz
                end
            end
        end
    end

    -- 坠入深渊
    if self.y < Config.FALL_KILL_Y then
        self:applyFall()
        if not self.alive then return end
    end

    -- 角色朝向与动画
    local actor = self.model
    if actor then
        local targetYaw = self.modelYaw
        if moving then targetYaw = atan2(wx, wz) end
        local diff = (targetYaw - self.modelYaw + math.pi) % (2 * math.pi) - math.pi
        self.modelYaw = self.modelYaw + clamp(diff, -11.0 * dt, 11.0 * dt)
        actor:setPosition(self.x, self.y, self.z)
        actor:setRotation(0, self.modelYaw, 0)

        -- 跳跃动画阶段推进：起跳JumpStart -> 滞空JumpAir(循环) -> 落地JumpLand
        -- 各阶段何时结束直接查询剪辑（isAnimationFinished），时长由动画资源决定
        if self.jumpPhase == 1 then
            if self.onGround then
                self.jumpPhase = 3
                self.anim = nil
            elseif self.vy <= 0.0 or (self.anim == "JumpStart" and actor:isAnimationFinished()) then
                self.jumpPhase = 2
                self.anim = nil
            end
        end
        if not self.onGround and self.jumpPhase == 0 then
            self.jumpPhase = 2 -- 从平台边缘走落
            self.anim = nil
        end

        local anim, loop, blend, animSpeed = "Idle", true, 0.15, 1.0
        if not self.onGround and self.jumpPhase == 1 then
            anim, loop, blend, animSpeed = "JumpStart", false, 0.08, 1.35
        elseif not self.onGround and self.jumpPhase == 2 then
            anim, loop, blend, animSpeed = "JumpAir", true, 0.15, 1.0
        elseif self.onGround and self.jumpPhase == 3 then
            if self.anim == "JumpLand" and actor:isAnimationFinished() then
                self.jumpPhase = 0
                self.anim = nil
                anim, loop, blend, animSpeed = moving and "Run" or "Idle", true, 0.15, 1.0
            else
                anim, loop, blend, animSpeed = "JumpLand", false, 0.08, 1.35
            end
        else
            anim, loop, blend, animSpeed = moving and "Run" or "Idle", true, 0.15, 1.0
        end
        if anim ~= self.anim then
            if actor:playAnimation(anim, loop, blend) then
                actor:setAnimationSpeed(animSpeed)
                self.anim = anim
            end
        end
    end
end

function Player:updateCamera(dt)
    -- 鼠标滚轮缩放第三人称相机距离（输入补全：input.mouseWheel）
    local wheel = input.mouseWheel()
    if wheel ~= 0 then
        self.camDist = clamp(self.camDist - wheel * 0.38, 2.0, 5.6)
    end
    local yaw = Camera.getYaw()
    local pitch = Camera.getPitch()
    if pitch < CAM.minPitch then pitch = CAM.minPitch elseif pitch > CAM.maxPitch then pitch = CAM.maxPitch end
    local yawRad, pitchRad = math.rad(yaw), math.rad(pitch)
    local fx = math.cos(yawRad) * math.cos(pitchRad)
    local fy = math.sin(pitchRad)
    local fz = math.sin(yawRad) * math.cos(pitchRad)
    local tx, ty, tz = self.x, self.y + CAM.targetHeight, self.z
    local dist = self.camDist
    local dirx, diry, dirz = -fx, -fy, -fz
    local hit = Physics.raycast(tx, ty, tz, dirx, diry, dirz, dist + 0.25)
    local d = dist
    if hit and hit >= 0 then d = math.max(0.65, hit - 0.32) end
    local cx = tx + dirx * d
    local cy = ty + diry * d
    local cz = tz + dirz * d
    if cy < self.y + 0.3 then cy = self.y + 0.3 end
    Camera.setPose(cx, cy, cz, yaw, pitch)
end

return Player
