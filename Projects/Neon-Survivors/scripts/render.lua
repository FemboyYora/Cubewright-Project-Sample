-- render.lua：霓虹幸存者世界层绘制（背景、角色、敌人、子弹、粒子、准星）
local Config = scriptImport("scripts/config.lua")

local R = {}

local BG_ARENA = "textures/bg_arena.png"
local SPR_PLAYER = "textures/player.png"
local SPR_BULLET = "textures/bullet_player.png"
local SPR_CROSS = "textures/crosshair.png"

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

function R.world(game, time)
    local C = Config.COLORS
    UI.background(BG_ARENA, 1.0)

    local shake = game.shake or 0
    local ox, oy = 0.0, 0.0
    if shake > 0.05 then
        ox = (math.sin(time * 93.0) * 0.56 + math.sin(time * 147.0 + 1.7) * 0.24) * shake
        oy = (math.cos(time * 117.0) * 0.56 + math.cos(time * 167.0 + 0.6) * 0.24) * shake
    end
    local p = game.player

    -- 冲击波 / 光环（在实体下层）
    for i = 1, #game.rings do
        local r = game.rings[i]
        local a = clamp(r.life / r.maxLife, 0, 1)
        local c = r.color
        UI.circleOutline(r.x + ox, r.y + oy, r.r, { c[1], c[2], c[3], a * 0.85 }, 2.0 + 3.5 * a)
    end

    -- 拾取物
    for i = 1, #game.pickups do
        local pk = game.pickups[i]
        local bob = math.sin(time * 4.0 + pk.seed) * 4.0
        local pulse = 0.5 + 0.5 * math.sin(time * 6.0 + pk.seed)
        local fade = pk.life < 2.2 and (0.35 + 0.65 * math.abs(math.sin(pk.life * 9.0))) or 1.0
        local c = pk.color
        UI.circle(pk.x + ox, pk.y + oy + bob, pk.size * (0.58 + 0.10 * pulse), { c[1], c[2], c[3], 0.16 * fade })
        UI.circleOutline(pk.x + ox, pk.y + oy + bob, pk.size * (0.55 + 0.08 * pulse), { c[1], c[2], c[3], 0.34 * fade }, 2.0)
        UI.imageRot(pk.sprite, pk.x + ox, pk.y + oy + bob, pk.size, pk.size, time * 0.8, fade)
    end

    -- 玩家
    if not p.dead then
        local px, py = p.x + ox, p.y + oy
        local alpha = 1.0
        if p.invuln > 0 and p.dashTime <= 0 then
            alpha = 0.55 + 0.35 * math.sin(time * 42.0)
        end
        UI.circle(px, py, 30, { 0.35, 0.85, 1.0, 0.12 })
        if p.shield > 0 then
            local sa = 0.55 + 0.25 * math.sin(time * 5.0) + (p.shieldFlash or 0) * 0.35
            UI.circleOutline(px, py, 36 + 2.0 * math.sin(time * 4.0), { 0.42, 0.78, 1.0, math.min(1, sa) }, 2.5)
            UI.circle(px, py, 34, { 0.30, 0.68, 1.0, 0.07 + 0.04 * math.sin(time * 5.0) })
        end
        -- 受击闪烁直接用精灵乘色（不再叠半透明白圆）
        local ptint = nil
        if (p.hurtFlash or 0) > 0 then
            local f = clamp(p.hurtFlash, 0, 1)
            ptint = { 1.0 + 0.55 * f, 1.0 - 0.28 * f, 1.0 - 0.28 * f, 1.0 }
        end
        UI.imageRot(SPR_PLAYER, px, py, Config.PLAYER.drawSize, Config.PLAYER.drawSize, p.aim, alpha, ptint)
    end

    -- 敌人（先画普通敌人，BOSS最后画以保证压迫感）
    local function drawEnemy(e)
        if e.dead then return end
        local ex, ey = e.x + ox, e.y + oy
        local def = e.def
        local size = def.size
        local ang = e.angle
        if e.kind == "shooter" then
            ang = ang + math.sin(e.age * 3.0 + e.wobble) * 0.25
        elseif e.isBoss then
            ang = ang + math.sin(time * 0.7) * 0.12
            local pulse = 0.5 + 0.5 * math.sin(time * 4.0)
            UI.circle(ex, ey, size * (0.42 + 0.03 * pulse), { 1.0, 0.25, 0.22, 0.12 })
            UI.circleOutline(ex, ey, size * (0.47 + 0.025 * pulse), { 1.0, 0.45, 0.3, 0.28 }, 2.5)
        elseif e.kind == "tank" then
            UI.circle(ex, ey, def.radius * 1.15, { 1.0, 0.55, 0.2, 0.08 })
        end
        -- 命中高亮：精灵乘色（>1提亮至白闪），替换原先覆盖的半透明白色圆
        local tint = nil
        if e.hitFlash > 0 then
            local f = clamp(e.hitFlash / 0.15, 0, 1)
            tint = { 1.0 + 0.95 * f, 1.0 + 0.60 * f, 1.0 + 0.60 * f, 1.0 }
        end
        UI.imageRot(def.sprite, ex, ey, size, size, ang, 1.0, tint)
        -- 中型敌人受伤血条
        if not e.isBoss and (e.kind == "tank" or e.kind == "shooter" or e.kind == "splitter") and e.hp < e.maxHp then
            local bw = def.radius * 2.2
            local bx, by = ex - bw * 0.5, ey - def.radius - 15
            local ratio = clamp(e.hp / e.maxHp, 0, 1)
            local c = def.color
            UI.rect(bx - 2, by - 2, bw + 4, 8, { 0.02, 0.03, 0.06, 0.82 }, 3)
            UI.rect(bx, by, bw * ratio, 4, { c[1], c[2], c[3], 0.95 }, 2)
        end
    end

    for i = 1, #game.enemies do
        local e = game.enemies[i]
        if not e.isBoss then drawEnemy(e) end
    end
    for i = 1, #game.enemies do
        local e = game.enemies[i]
        if e.isBoss then drawEnemy(e) end
    end

    -- 敌方子弹
    for i = 1, #game.ebullets do
        local b = game.ebullets[i]
        UI.circle(b.x + ox, b.y + oy, b.radius * 1.55, { 1.0, 0.45, 0.25, 0.16 })
        UI.imageRot(b.sprite, b.x + ox, b.y + oy, b.size, b.size, b.spin + time * 2.2, 1.0)
    end

    -- 玩家子弹
    for i = 1, #game.bullets do
        local b = game.bullets[i]
        UI.imageRot(SPR_BULLET, b.x + ox, b.y + oy, 52, 52, b.angle, 1.0)
    end

    -- 粒子
    for i = 1, #game.particles do
        local q = game.particles[i]
        local a = clamp(q.life / q.maxLife, 0, 1)
        UI.circle(q.x + ox, q.y + oy, q.size * (0.35 + 0.65 * a), { q.r, q.g, q.b, a * 0.95 })
    end

    -- 飘字
    for i = 1, #game.texts do
        local t = game.texts[i]
        local a = clamp(t.life / t.maxLife, 0, 1)
        local c = t.color
        local s = t.size * (0.9 + 0.1 * a)
        UI.text(t.text, t.x + ox, t.y + oy, s, { c[1], c[2], c[3], a }, "center")
    end

    -- 受伤红屏闪烁
    if game.flash > 0.01 then
        UI.rect(0, 0, 1920, 1080, { 1.0, 0.08, 0.08, game.flash * 0.20 }, 0)
    end
end

function R.crosshair(time)
    local mx, my = UI.mouseX(), UI.mouseY()
    UI.circle(mx, my, 5, { 0.5, 0.95, 1.0, 0.22 })
    UI.imageRot(SPR_CROSS, mx, my, 46, 46, time * 0.6, 0.95)
end

return R
