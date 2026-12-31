-- drops.lua：掉落物实体（小浮动图标 + 磁吸拾取 + 背包已满提示）
local Items = scriptImport("scripts/items.lua")
local B = scriptImport("scripts/blocks.lua")
local Audio = scriptImport("scripts/audio.lua")

local Drops = {}

function Drops.spawn(list, x, y, z, id, count, opts)
    if not id or (count or 0) <= 0 then return nil end
    opts = opts or {}
    local d = {
        x = x, y = y, z = z, id = id, count = count, age = 0,
        vx = opts.vx or ((math.random() - 0.5) * 1.4),
        vy = opts.vy or 2.4,
        vz = opts.vz or ((math.random() - 0.5) * 1.4),
        phase = math.random() * 6.28,
        grounded = false,
    }
    list[#list + 1] = d
    return d
end

function Drops.spawnBlockDrops(list, def, cx, cy, cz)
    if not def or not def.drops then return end
    local d = def.drops
    local x, y, z = cx + 0.5, cy + 0.30, cz + 0.5
    if d.item then
        Drops.spawn(list, x, y, z, d.item, d.count or 1)
    end
    if d.extra and math.random() < (d.extra.chance or 0) then
        Drops.spawn(list, x, y + 0.1, z, d.extra.item, d.extra.count or 1, { vx = 0.8, vy = 2.8, vz = -0.5 })
    end
end

-- 掉落物更新：简单重力 + 落地 + 磁吸拾取
function Drops.update(list, dt, world, inv, player, onPickup, onFull)
    local px, py, pz = player.x, player.y + 0.95, player.z
    for i = #list, 1, -1 do
        local d = list[i]
        d.age = d.age + dt
        if d.age > 300.0 then
            table.remove(list, i)
        else
            local dx, dy, dz = px - d.x, py - d.y, pz - d.z
            local dist2 = dx * dx + dy * dy + dz * dz
            local attracted = false
            if player.alive and d.age > 0.22 and dist2 < 3.1 * 3.1 then
                local dist = math.sqrt(dist2)
                if dist < 0.72 then
                    local left = inv:addItem(d.id, d.count)
                    local picked = d.count - left
                    if picked > 0 then
                        Audio.play("pop", 0.6)
                        if onPickup then onPickup(d.id, picked) end
                        d.count = left
                    elseif onFull then
                        onFull(d.id)
                    end
                    if d.count <= 0 then
                        table.remove(list, i)
                    end
                    attracted = true
                else
                    local pull = math.min(dist, (10.5 - math.min(dist, 3.1) * 2.0) * dt)
                    d.x = d.x + dx / dist * pull
                    d.y = d.y + dy / dist * pull
                    d.z = d.z + dz / dist * pull
                    d.vx, d.vy, d.vz = 0, 0, 0
                    d.grounded = true
                    attracted = true
                end
            end
            if not attracted then
                -- 物理：重力/落地
                if not d.grounded then
                    d.vy = d.vy - 19.0 * dt
                    d.x = d.x + d.vx * dt
                    d.z = d.z + d.vz * dt
                    d.y = d.y + d.vy * dt
                    local fx, fz = math.floor(d.x), math.floor(d.z)
                    if d.vy <= 0 then
                        local floorTop = world:topSolidY(fx, fz, math.floor(d.y + 0.2))
                        if d.y <= floorTop + 0.22 then
                            d.y = floorTop + 0.22
                            d.vy = 0
                            d.vx, d.vz = 0, 0
                            d.grounded = true
                        end
                    end
                    -- 防止掉出世界
                    if d.y < 1.0 then
                        local top = world:topSolidY(fx, fz)
                        d.y = top + 0.25
                        d.vy, d.vx, d.vz = 0, 0, 0
                        d.grounded = true
                    end
                end
            end
        end
    end
end

-- 在世界渲染之上、HUD 之下绘制掉落的物品图标（2D 公告板）
function Drops.draw(list, player, time)
    if #list == 0 then return end
    local px, py, pz = player.x, player.y, player.z
    local draws = {}
    for _, d in ipairs(list) do
        if d.age > 0.05 then
            local dx, dz = d.x - px, d.z - pz
            local dist2 = dx * dx + dz * dz
            if dist2 < 26 * 26 then
                local bob = math.sin(time * 2.6 + d.phase) * 0.07
                local s = Camera.worldToScreen(d.x, d.y + 0.12 + bob, d.z)
                if s and s.visible and s.depth > 0.3 and s.x > -60 and s.x < 1980 and s.y > -60 and s.y < 1140 then
                    draws[#draws + 1] = { x = s.x, y = s.y, dist = s.depth, d = d }
                end
            end
        end
    end
    if #draws == 0 then return end
    table.sort(draws, function(a, b) return a.dist > b.dist end)
    for _, e in ipairs(draws) do
        local sz = 56
        local hover = math.sin(time * 2.6 + e.d.phase) * 2.4
        UI.circle(e.x, e.y + 6, 24, { 0.0, 0.0, 0.0, 0.28 })
        UI.circle(e.x, e.y + 2, 30, { 1.0, 0.92, 0.62, 0.10 })
        UI.image(Items.icon(e.d.id), e.x - sz / 2, e.y - sz / 2 + hover, sz, sz, 1.0)
        if e.d.count > 1 then
            local txt = tostring(e.d.count)
            local tw = UI.measureText(txt, 20)
            UI.text(txt, e.x + sz / 2 - tw + 1, e.y + sz / 2 - 14, 20, { 0, 0, 0, 0.85 }, "left")
            UI.text(txt, e.x + sz / 2 - tw - 1, e.y + sz / 2 - 16, 20, { 1.0, 0.97, 0.9, 1.0 }, "left")
        end
    end
end

return Drops
