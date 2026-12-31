-- game.lua：霓虹幸存者核心玩法
-- 玩家移动/瞄准/射击/冲刺、敌人波次与追击、射击敌人、BOSS、碰撞伤害、掉落、连击与粒子
local Config = scriptImport("scripts/config.lua")
local Audio = scriptImport("scripts/audio.lua")

local Game = {}
Game.__index = Game

local A = Config.ARENA
local P = Config.PLAYER

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function dist2(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy
end

function Game.new(seed)
    local self = setmetatable({}, Game)
    self.rng = Random.new(seed or 1)
    self.time = 0
    self.score = 0
    self.kills = 0
    self.wave = 0
    self.waveTime = 0
    self.waveDuration = Config.WAVE_TIME
    self.combo = 0
    self.comboTimer = 0
    self.maxCombo = 0
    self.autoFire = true

    self.enemies = {}
    self.bullets = {}
    self.ebullets = {}
    self.pickups = {}
    self.particles = {}
    self.texts = {}
    self.rings = {}

    self.shake = 0
    self.flash = 0
    self.boss = nil
    self.bossKilled = 0
    self.bannerText = ""
    self.bannerSub = ""
    self.bannerTime = 0
    self.bannerDur = 0
    self.bannerColor = { 0.45, 0.94, 1.0 }

    self.spawnTimer = 0.85
    self.lastHitSfx = -1
    self.lastExplodeSfx = -1

    local cx = (A.left + A.right) * 0.5
    local cy = (A.top + A.bottom) * 0.5 + 30
    self.player = {
        x = cx, y = cy,
        hp = P.maxHp, maxHp = P.maxHp,
        shield = 0, radius = P.radius,
        aim = -math.pi * 0.5,
        fireCd = 0.2, fireLevel = 1,
        invuln = 0, hurtFlash = 0, shieldFlash = 0,
        dashCd = 0, dashTime = 0, dashX = 0, dashY = -1, trailT = 0,
        dead = false,
    }
    self:beginWave(1)
    return self
end

function Game:rand(a, b)
    return self.rng:range(a, b)
end

function Game:setBanner(text, sub, dur, color)
    self.bannerText = text or ""
    self.bannerSub = sub or ""
    self.bannerTime = dur or 1.8
    self.bannerDur = self.bannerTime
    self.bannerColor = color or Config.COLORS.cyan
end

function Game:addParticle(x, y, vx, vy, life, size, r, g, b, drag)
    if #self.particles >= Config.MAX_PARTICLES then
        table.remove(self.particles, 1)
    end
    self.particles[#self.particles + 1] = {
        x = x, y = y, vx = vx, vy = vy,
        life = life, maxLife = life, size = size,
        r = r, g = g, b = b, drag = drag or 2.2,
    }
end

function Game:burst(x, y, count, color, speedMin, speedMax, life, size)
    for _ = 1, count do
        local a = self:rand(0, math.pi * 2)
        local sp = self:rand(speedMin, speedMax)
        self:addParticle(x, y, math.cos(a) * sp, math.sin(a) * sp,
            self:rand(life * 0.55, life), self:rand(size * 0.55, size),
            color[1], color[2], color[3], 2.3)
    end
end

function Game:addRing(x, y, r0, r1, life, color)
    self.rings[#self.rings + 1] = {
        x = x, y = y, r = r0, r0 = r0, r1 = r1,
        life = life, maxLife = life, color = color,
    }
end

function Game:addText(x, y, text, color, size)
    if #self.texts >= 28 then table.remove(self.texts, 1) end
    self.texts[#self.texts + 1] = {
        x = x, y = y, text = text,
        life = 0.95, maxLife = 0.95,
        color = color or Config.COLORS.white, size = size or 22,
    }
end

function Game:aliveEnemyCount()
    local n = 0
    for i = 1, #self.enemies do
        if not self.enemies[i].dead then n = n + 1 end
    end
    return n
end

function Game:makeEnemy(kind, x, y)
    local def = Config.ENEMIES[kind]
    local hpMul, spdMul, dmgMul
    if kind == "boss" then
        hpMul = 1 + (self.wave / Config.BOSS_EVERY - 1) * 0.45 + self.time / 360
        spdMul = 1 + math.min(0.35, (self.wave / Config.BOSS_EVERY - 1) * 0.08)
        dmgMul = 1 + (self.wave / Config.BOSS_EVERY - 1) * 0.12
    else
        hpMul = 1 + (self.wave - 1) * 0.12 + self.time * 0.0025 + self.score / 180000
        spdMul = 1 + math.min(0.75, (self.wave - 1) * 0.03 + self.time * 0.001 + self.score / 320000)
        dmgMul = 1 + math.min(1.0, (self.wave - 1) * 0.035 + self.score / 220000)
        if kind == "spawnling" then hpMul = hpMul * 0.82 end
    end
    local hp = math.max(1, math.floor(def.hp * hpMul + 0.5))
    local e = {
        kind = kind, def = def,
        x = x, y = y, radius = def.radius,
        hp = hp, maxHp = hp,
        speed = def.speed * spdMul,
        damage = def.damage * dmgMul,
        score = def.score, drop = def.drop,
        angle = 0, hitFlash = 0, age = 0, dead = false, isBoss = false,
        fireCd = self:rand(0.6, 1.7),
        strafe = (self.rng:next() < 0.5) and 1 or -1,
        wobble = self:rand(0, math.pi * 2),
    }
    return e
end

function Game:spawnEdgeEnemy(kind)
    local side = self.rng:int(0, 3)
    local x, y
    if side == 0 then
        x = A.left - 46; y = self:rand(A.top + 16, A.bottom - 16)
    elseif side == 1 then
        x = A.right + 46; y = self:rand(A.top + 16, A.bottom - 16)
    elseif side == 2 then
        x = self:rand(A.left + 16, A.right - 16); y = A.top - 46
    else
        x = self:rand(A.left + 16, A.right - 16); y = A.bottom + 46
    end
    local e = self:makeEnemy(kind, x, y)
    self.enemies[#self.enemies + 1] = e
    local c = e.def.color
    self:addRing(x, y, 6, e.radius * 1.8, 0.32, { c[1], c[2], c[3] })
    return e
end

function Game:spawnBoss()
    local x = (A.left + A.right) * 0.5
    local y = A.top + 78
    local e = self:makeEnemy("boss", x, y)
    e.isBoss = true
    e.fireCd = 1.6
    e.summonCd = 4.0
    e.ringOffset = 0
    self.boss = e
    self.enemies[#self.enemies + 1] = e
    self:addRing(x, y, 20, 220, 0.8, { 1.0, 0.45, 0.32 })
end

function Game:pickSpawnKind()
    local weights = {}
    local total = 0
    local function add(kind, w)
        if w > 0 then
            weights[#weights + 1] = { kind = kind, w = w }
            total = total + w
        end
    end
    add("chaser", 10)
    if self.wave >= 2 then add("tank", 1.1 + math.min(3.0, (self.wave - 2) * 0.42)) end
    if self.wave >= 3 then add("shooter", 1.3 + math.min(2.6, (self.wave - 3) * 0.38)) end
    if self.wave >= 4 then add("splitter", 1.1 + math.min(2.4, (self.wave - 4) * 0.35)) end
    local r = self.rng:next() * total
    local acc = 0
    for i = 1, #weights do
        acc = acc + weights[i].w
        if r <= acc then return weights[i].kind end
    end
    return "chaser"
end

function Game:beginWave(n)
    self.wave = n
    self.waveTime = 0
    local bossWave = (n % Config.BOSS_EVERY == 0)
    self.waveDuration = bossWave and Config.BOSS_WAVE_TIME or Config.WAVE_TIME
    if bossWave and not self.boss then
        self:spawnBoss()
        self:setBanner("BOSS来袭", "深渊母舰正在接近 · 击破它！", 2.8, { 1.0, 0.45, 0.34 })
        Audio.play("sfx_boss", 0.85)
    else
        self:setBanner(string.format("第%d波", n), bossWave and "尽快击破深渊母舰！" or "敌人正在逼近…", 1.8, { 0.45, 0.94, 1.0 })
        Audio.play("sfx_wave", 0.55)
    end
end

function Game:shoot()
    local p = self.player
    local w = Config.WEAPONS[p.fireLevel] or Config.WEAPONS[#Config.WEAPONS]
    local n = w.bullets
    local bx = p.x + math.cos(p.aim) * 24
    local by = p.y + math.sin(p.aim) * 24
    for i = 1, n do
        local off
        if n == 1 then
            off = self:rand(-w.spread, w.spread)
        else
            off = ((i - 1) / (n - 1) - 0.5) * w.spread + self:rand(-0.018, 0.018)
        end
        local ang = p.aim + off
        local sp = w.bulletSpeed
        self.bullets[#self.bullets + 1] = {
            x = bx, y = by,
            vx = math.cos(ang) * sp, vy = math.sin(ang) * sp,
            life = 1.15, damage = w.damage, radius = 6, angle = ang,
        }
    end
    -- 枪口粒子
    for _ = 1, 2 do
        local a = p.aim + self:rand(-0.5, 0.5)
        local sp = self:rand(120, 260)
        self:addParticle(bx, by, math.cos(a) * sp, math.sin(a) * sp, 0.10, 3.2, 0.65, 0.96, 1.0, 3)
    end
    p.fireCd = w.interval
    Audio.play("sfx_shoot", 0.26)
end

function Game:enemyShoot(e, ang, speed, dmg, sprite, size)
    local ox = e.radius * 0.65 + 8
    self.ebullets[#self.ebullets + 1] = {
        x = e.x + math.cos(ang) * ox,
        y = e.y + math.sin(ang) * ox,
        vx = math.cos(ang) * speed,
        vy = math.sin(ang) * speed,
        radius = 7, damage = dmg, life = 6.5,
        sprite = sprite, size = size, angle = ang,
        spin = self:rand(0, math.pi * 2),
    }
end

function Game:dropPickup(x, y, kind)
    local kd = Config.PICKUP.KINDS[kind]
    self.pickups[#self.pickups + 1] = {
        x = x, y = y, kind = kind, sprite = kd.sprite, color = kd.color,
        age = 0, life = Config.PICKUP.life, seed = self:rand(0, math.pi * 2),
        vx = self:rand(-40, 40), vy = self:rand(-40, 40),
        size = Config.PICKUP.size,
    }
end

function Game:damageEnemy(e, dmg, hx, hy, vx, vy)
    if e.dead then return end
    e.hp = e.hp - dmg
    e.hitFlash = 0.15
    local ang = math.atan(vy or 0, vx or 1)
    local col = e.def.color
    for _ = 1, 3 do
        local a = ang + self:rand(-1.1, 1.1)
        local sp = self:rand(80, 280)
        self:addParticle(hx, hy, math.cos(a) * sp, math.sin(a) * sp,
            self:rand(0.12, 0.26), self:rand(2.0, 4.0), col[1], col[2], col[3], 3.2)
    end
    if self.time - self.lastHitSfx >= 0.04 then
        self.lastHitSfx = self.time
        Audio.play("sfx_hit", 0.26)
    end
    if e.hp <= 0 then
        self:killEnemy(e)
    end
end

function Game:killEnemy(e)
    if e.dead then return end
    e.dead = true

    self.combo = self.combo + 1
    self.comboTimer = Config.COMBO_WINDOW
    if self.combo > self.maxCombo then self.maxCombo = self.combo end
    local mult = 1 + math.min(1.5, self.combo * 0.025)
    local gain = math.floor(e.score * mult + 0.5)
    self.score = self.score + gain
    self.kills = self.kills + 1

    local col = e.def.color or { 1, 0.6, 0.5 }
    local isBoss = e.isBoss
    self:burst(e.x, e.y, isBoss and 52 or 13, col, 60, isBoss and 430 or 270, isBoss and 0.9 or 0.55, isBoss and 7.5 or 4.6)
    self:addRing(e.x, e.y, e.radius * 0.4, e.radius * (isBoss and 5.0 or 2.5), isBoss and 0.75 or 0.36, { col[1], col[2], col[3] })
    self.shake = math.min(26, self.shake + (isBoss and 24 or 2.4))
    self:addText(e.x, e.y - e.radius * 0.5, "+" .. gain, { 1.0, 0.95, 0.62 }, isBoss and 40 or 22)

    if self.time - self.lastExplodeSfx >= 0.045 then
        self.lastExplodeSfx = self.time
        Audio.play("sfx_explode", isBoss and 0.95 or 0.42)
    end

    if isBoss then
        self.boss = nil
        self.bossKilled = self.bossKilled + 1
        self:dropPickup(e.x - 42, e.y, "heal")
        self:dropPickup(e.x, e.y - 16, "power")
        self:dropPickup(e.x + 42, e.y, "shield")
        self.score = self.score + 1500
        self:addText(e.x, e.y - 96, "BOSS击破! +1500", { 1.0, 0.9, 0.48 }, 38)
        self:setBanner("BOSS击破!", "干得漂亮，继续生存下去！", 2.2, { 1.0, 0.85, 0.38 })
        self.shake = 26
        Audio.play("sfx_wave", 0.8)
    else
        if e.def.splitCount and self:aliveEnemyCount() < Config.MAX_ENEMIES - e.def.splitCount then
            local splitKind = e.def.splitType or "spawnling"
            for i = 1, e.def.splitCount do
                local a = self:rand(0, math.pi * 2)
                local sx = e.x + math.cos(a) * 18
                local sy = e.y + math.sin(a) * 18
                self.enemies[#self.enemies + 1] = self:makeEnemy(splitKind, sx, sy)
                self:addRing(sx, sy, 4, 34, 0.25, col)
            end
        end
        if self.rng:next() < e.drop then
            local r = self.rng:next()
            local kind = r < 0.42 and "heal" or (r < 0.75 and "power" or "shield")
            self:dropPickup(e.x, e.y, kind)
        end
    end
end

function Game:damagePlayer(dmg)
    local p = self.player
    if p.dead or p.invuln > 0 then return end
    local remaining = dmg
    if p.shield > 0 then
        local absorbed = math.min(p.shield, remaining)
        p.shield = p.shield - absorbed
        remaining = remaining - absorbed
        p.shieldFlash = 1.0
        self:burst(p.x, p.y, 10, { 0.4, 0.82, 1.0 }, 70, 250, 0.35, 3.6)
        Audio.play("sfx_shield", 0.6)
        if remaining <= 0 then
            p.invuln = 0.35
            self:addText(p.x, p.y - 34, "护盾吸收", { 0.5, 0.86, 1.0 }, 20)
            return
        end
    end
    p.hp = p.hp - remaining
    p.hurtFlash = 1.0
    p.invuln = P.invulnTime
    self.shake = math.min(24, self.shake + 9)
    self.flash = math.min(1.0, self.flash + 0.65)
    self.combo = 0
    self.comboTimer = 0
    self:burst(p.x, p.y, 14, { 1.0, 0.3, 0.32 }, 90, 320, 0.45, 4.2)
    self:addRing(p.x, p.y, 10, 70, 0.3, { 1.0, 0.35, 0.35 })
    Audio.play("sfx_hurt", 0.75)
    if p.hp <= 0 then
        p.hp = 0
        p.dead = true
        self.shake = 26
        self:burst(p.x, p.y, 44, { 0.55, 0.92, 1.0 }, 120, 520, 0.95, 7.5)
        self:addRing(p.x, p.y, 20, 220, 0.8, { 0.55, 0.92, 1.0 })
    end
end

function Game:collectPickup(pk)
    local p = self.player
    local kind = pk.kind
    local col = pk.color
    if kind == "heal" then
        local before = p.hp
        p.hp = math.min(p.maxHp, p.hp + Config.PICKUP.heal)
        local gained = math.floor(p.hp - before + 0.5)
        if gained <= 0 then
            self.score = self.score + 60
            self:addText(pk.x, pk.y - 22, "+60", { 0.6, 1.0, 0.7 }, 22)
        else
            self:addText(pk.x, pk.y - 22, "+" .. gained .. " HP", { 0.55, 1.0, 0.66 }, 24)
        end
        Audio.play("sfx_pickup", 0.62)
    elseif kind == "power" then
        if p.fireLevel < #Config.WEAPONS then
            p.fireLevel = p.fireLevel + 1
            self:addText(pk.x, pk.y - 22, "火力升级Lv." .. p.fireLevel, { 1.0, 0.86, 0.4 }, 26)
            self:setBanner("火力升级Lv." .. p.fireLevel, "射速与弹幕提升！", 1.3, { 1.0, 0.84, 0.4 })
            Audio.play("sfx_powerup", 0.72)
        else
            self.score = self.score + 300
            self:addText(pk.x, pk.y - 22, "能量溢出+300", { 1.0, 0.86, 0.4 }, 24)
            Audio.play("sfx_pickup", 0.62)
        end
    else
        p.shield = math.min(Config.PICKUP.maxShield, p.shield + Config.PICKUP.shield)
        p.shieldFlash = 1.0
        self:addText(pk.x, pk.y - 22, "+" .. Config.PICKUP.shield .. " 护盾", { 0.5, 0.84, 1.0 }, 24)
        Audio.play("sfx_shield", 0.62)
    end
    self:burst(pk.x, pk.y, 10, col, 50, 190, 0.38, 3.5)
    self:addRing(pk.x, pk.y, 8, 56, 0.3, { col[1], col[2], col[3] })
end

function Game:updatePlayer(dt, input)
    local p = self.player
    if p.dead then return end
    local mx, my = input.mx, input.my
    p.aim = math.atan(my - p.y, mx - p.x)

    p.invuln = math.max(0, p.invuln - dt)
    p.hurtFlash = math.max(0, p.hurtFlash - dt * 3.0)
    p.shieldFlash = math.max(0, p.shieldFlash - dt * 3.5)
    p.dashCd = math.max(0, p.dashCd - dt)
    p.fireCd = p.fireCd - dt

    local mvx, mvy = input.mvx or 0, input.mvy or 0
    local mlen = math.sqrt(mvx * mvx + mvy * mvy)
    if mlen > 1e-4 then mvx, mvy = mvx / mlen, mvy / mlen end

    if input.dash and p.dashCd <= 0 and p.dashTime <= 0 then
        if mlen > 1e-4 then
            p.dashX, p.dashY = mvx, mvy
        else
            p.dashX, p.dashY = math.cos(p.aim), math.sin(p.aim)
        end
        p.dashTime = P.dashTime
        p.dashCd = P.dashCooldown
        p.invuln = math.max(p.invuln, P.dashInvuln)
        p.trailT = 0
        Audio.play("sfx_dash", 0.55)
        self:addRing(p.x, p.y, 8, 58, 0.25, { 0.45, 0.94, 1.0 })
    end

    if p.dashTime > 0 then
        p.dashTime = math.max(0, p.dashTime - dt)
        p.x = p.x + p.dashX * P.dashSpeed * dt
        p.y = p.y + p.dashY * P.dashSpeed * dt
        p.trailT = p.trailT - dt
        if p.trailT <= 0 then
            p.trailT = 0.022
            local c = Config.COLORS.cyan
            self:addParticle(p.x + self:rand(-6, 6), p.y + self:rand(-6, 6),
                -p.dashX * 60 + self:rand(-30, 30), -p.dashY * 60 + self:rand(-30, 30),
                0.26, self:rand(4, 7), c[1], c[2], c[3], 2.2)
        end
    else
        p.x = p.x + mvx * P.speed * dt
        p.y = p.y + mvy * P.speed * dt
    end
    local ar = p.radius + 8
    p.x = clamp(p.x, A.left + ar, A.right - ar)
    p.y = clamp(p.y, A.top + ar, A.bottom - ar)

    if (self.autoFire or input.shootHeld) and p.fireCd <= 0 then
        self:shoot()
    end
end

function Game:updateSpawner(dt)
    self.spawnTimer = self.spawnTimer - dt
    if self.spawnTimer > 0 then return end
    local interval = math.max(0.15, 0.82 - (self.wave - 1) * 0.06 - self.time * 0.0012 - self.score / 90000)
    self.spawnTimer = interval * self:rand(0.75, 1.25)

    local count = 1
    if self.wave >= 4 and self.rng:next() < math.min(0.7, 0.15 + (self.wave - 4) * 0.08) then
        count = count + 1
    end
    if self.wave >= 8 and self.rng:next() < 0.28 then
        count = count + 1
    end
    for _ = 1, count do
        if self:aliveEnemyCount() >= Config.MAX_ENEMIES then break end
        self:spawnEdgeEnemy(self:pickSpawnKind())
    end
end

function Game:updateEnemies(dt)
    local p = self.player
    for i = 1, #self.enemies do
        local e = self.enemies[i]
        if not e.dead then
            e.age = e.age + dt
            e.hitFlash = math.max(0, e.hitFlash - dt)
            local dx, dy = p.x - e.x, p.y - e.y
            local d = math.sqrt(dx * dx + dy * dy) + 1e-4
            local ux, uy = dx / d, dy / d
            e.angle = math.atan(dy, dx)

            if e.kind == "shooter" then
                local range = e.def.range
                if d > range + 36 then
                    e.x = e.x + ux * e.speed * dt
                    e.y = e.y + uy * e.speed * dt
                elseif d < range - 80 then
                    e.x = e.x - ux * e.speed * dt
                    e.y = e.y - uy * e.speed * dt
                else
                    local tx, ty = -uy * e.strafe, ux * e.strafe
                    e.x = e.x + tx * e.speed * 0.65 * dt
                    e.y = e.y + ty * e.speed * 0.65 * dt
                end
                e.fireCd = e.fireCd - dt
                if e.fireCd <= 0 and d < 680 and not p.dead then
                    e.fireCd = e.def.fireInterval * self:rand(0.85, 1.15)
                    self:enemyShoot(e, math.atan(dy, dx), e.def.bulletSpeed, e.def.bulletDamage,
                        "textures/bullet_enemy.png", 26)
                end
            elseif e.kind == "boss" then
                if d > 150 then
                    e.x = e.x + ux * e.speed * dt
                    e.y = e.y + uy * e.speed * dt
                end
                e.fireCd = e.fireCd - dt
                if e.fireCd <= 0 and not p.dead then
                    e.fireCd = e.def.fireInterval
                    e.ringOffset = (e.ringOffset or 0) + 0.23
                    local n = 12
                    for k = 0, n - 1 do
                        local ang = e.ringOffset + k * math.pi * 2 / n
                        self:enemyShoot(e, ang, e.def.bulletSpeed, e.def.bulletDamage,
                            "textures/bullet_boss.png", 28)
                    end
                    self:enemyShoot(e, math.atan(dy, dx), e.def.bulletSpeed * 1.2, e.def.bulletDamage,
                        "textures/bullet_boss.png", 28)
                    self:addRing(e.x, e.y, 24, e.radius * 1.7, 0.32, { 1.0, 0.55, 0.25 })
                    Audio.play("sfx_hit", 0.22)
                end
                e.summonCd = (e.summonCd or 4.0) - dt
                if e.summonCd <= 0 then
                    e.summonCd = 4.2
                    if self:aliveEnemyCount() < Config.MAX_ENEMIES - 2 then
                        for _ = 1, 2 do
                            local a = self:rand(0, math.pi * 2)
                            local sx = e.x + math.cos(a) * 72
                            local sy = e.y + math.sin(a) * 72
                            self.enemies[#self.enemies + 1] = self:makeEnemy("chaser", sx, sy)
                            self:addRing(sx, sy, 6, 38, 0.25, { 1.0, 0.42, 0.42 })
                        end
                    end
                end
            else
                local wob = 0
                if e.kind == "chaser" or e.kind == "spawnling" then
                    wob = math.sin(e.age * 4.2 + e.wobble) * 0.32
                end
                local c, s = math.cos(wob), math.sin(wob)
                local mx, my = ux * c - uy * s, ux * s + uy * c
                e.x = e.x + mx * e.speed * dt
                e.y = e.y + my * e.speed * dt
            end

            -- 接触伤害
            if not p.dead and p.invuln <= 0 then
                local reach = e.radius * 0.78 + p.radius
                if dist2(e.x, e.y, p.x, p.y) < reach * reach then
                    self:damagePlayer(e.damage)
                    e.x = e.x - ux * 16
                    e.y = e.y - uy * 16
                    e.hitFlash = math.max(e.hitFlash, 0.1)
                end
            end
        end
    end
end

function Game:updateBullets(dt)
    -- 玩家子弹
    for i = #self.bullets, 1, -1 do
        local b = self.bullets[i]
        b.x = b.x + b.vx * dt
        b.y = b.y + b.vy * dt
        b.life = b.life - dt
        local remove = b.life <= 0 or b.x < A.left - 70 or b.x > A.right + 70 or b.y < A.top - 70 or b.y > A.bottom + 70
        if not remove then
            local n = #self.enemies
            for ei = 1, n do
                local e = self.enemies[ei]
                if not e.dead then
                    local rr = e.radius + b.radius
                    if dist2(b.x, b.y, e.x, e.y) < rr * rr then
                        self:damageEnemy(e, b.damage, b.x, b.y, b.vx, b.vy)
                        remove = true
                        break
                    end
                end
            end
        end
        if remove then table.remove(self.bullets, i) end
    end

    -- 敌方子弹
    local p = self.player
    for i = #self.ebullets, 1, -1 do
        local b = self.ebullets[i]
        b.x = b.x + b.vx * dt
        b.y = b.y + b.vy * dt
        b.life = b.life - dt
        local remove = b.life <= 0 or b.x < A.left - 90 or b.x > A.right + 90 or b.y < A.top - 90 or b.y > A.bottom + 90
        if not remove and not p.dead and p.invuln <= 0 then
            local rr = b.radius + p.radius * 0.8
            if dist2(b.x, b.y, p.x, p.y) < rr * rr then
                self:damagePlayer(b.damage)
                self:burst(b.x, b.y, 4, { 1.0, 0.6, 0.3 }, 40, 150, 0.25, 3)
                remove = true
            end
        end
        if remove then table.remove(self.ebullets, i) end
    end
end

function Game:updatePickups(dt)
    local p = self.player
    local pc = Config.PICKUP
    for i = #self.pickups, 1, -1 do
        local pk = self.pickups[i]
        pk.age = pk.age + dt
        pk.life = pk.life - dt
        local dx, dy = p.x - pk.x, p.y - pk.y
        local d2 = dx * dx + dy * dy
        local remove = pk.life <= 0
        if not remove and not p.dead then
            if pk.age < 0.45 then
                pk.x = pk.x + pk.vx * dt
                pk.y = pk.y + pk.vy * dt
                pk.vx = pk.vx * math.max(0, 1 - 3.0 * dt)
                pk.vy = pk.vy * math.max(0, 1 - 3.0 * dt)
            end
            local magnet = pc.magnet * (1 + 0.15 * math.sin(pk.age * 5 + pk.seed))
            if d2 < magnet * magnet then
                local d = math.sqrt(d2) + 1e-4
                local pull = (1 - d / magnet) * 520 + 120
                pk.x = pk.x + dx / d * pull * dt
                pk.y = pk.y + dy / d * pull * dt
            end
            local rr = 30 + p.radius
            if d2 < rr * rr then
                self:collectPickup(pk)
                remove = true
            end
        end
        if remove then table.remove(self.pickups, i) end
    end
end

function Game:updateEffects(dt)
    for i = #self.particles, 1, -1 do
        local q = self.particles[i]
        q.life = q.life - dt
        if q.life <= 0 then
            table.remove(self.particles, i)
        else
            local damp = math.max(0, 1 - q.drag * dt)
            q.vx = q.vx * damp
            q.vy = q.vy * damp
            q.x = q.x + q.vx * dt
            q.y = q.y + q.vy * dt
        end
    end
    for i = #self.rings, 1, -1 do
        local r = self.rings[i]
        r.life = r.life - dt
        if r.life <= 0 then
            table.remove(self.rings, i)
        else
            local t = 1 - r.life / r.maxLife
            r.r = r.r0 + (r.r1 - r.r0) * (1 - (1 - t) * (1 - t))
        end
    end
    for i = #self.texts, 1, -1 do
        local t = self.texts[i]
        t.life = t.life - dt
        if t.life <= 0 then
            table.remove(self.texts, i)
        else
            t.y = t.y - 34 * dt
        end
    end
end

function Game:update(dt, input)
    if dt > 0.05 then dt = 0.05 end
    self.time = self.time + dt
    self.shake = math.max(0, self.shake - 34 * dt)
    self.flash = math.max(0, self.flash - 4.2 * dt)
    if self.bannerTime > 0 then self.bannerTime = math.max(0, self.bannerTime - dt) end
    if self.comboTimer > 0 then
        self.comboTimer = self.comboTimer - dt
        if self.comboTimer <= 0 then
            self.comboTimer = 0
            self.combo = 0
        end
    end

    self:updatePlayer(dt, input)
    if not self.player.dead then
        self:updateSpawner(dt)
        self:updateEnemies(dt)
        self:updateBullets(dt)
        self:updatePickups(dt)
    end
    self:updateEffects(dt)

    -- 清理死亡敌人
    for i = #self.enemies, 1, -1 do
        if self.enemies[i].dead then table.remove(self.enemies, i) end
    end

    -- 波次推进
    if not self.player.dead then
        self.waveTime = self.waveTime + dt
        if self.waveTime >= self.waveDuration then
            self:beginWave(self.wave + 1)
        end
    end
end

return Game
