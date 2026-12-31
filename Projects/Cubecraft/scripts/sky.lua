-- sky.lua：昼夜循环、曝光/天空/色调、时钟与动态火把光源
local Config = scriptImport("scripts/config.lua")
local B = scriptImport("scripts/blocks.lua")

local T = Config.TIME
local Sky = {}
Sky.__index = Sky

local function clamp(v, a, b)
    if v < a then return a elseif v > b then return b end
    return v
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function smoothstep(a, b, x)
    local t = clamp((x - a) / (b - a), 0, 1)
    return t * t * (3.0 - 2.0 * t)
end

function Sky.new()
    local self = setmetatable({}, Sky)
    self.phase = T.START_PHASE
    self.day = Config.GAME.DAY_START
    self.elev = 1.0
    self.daylight = 1.0
    self.twilight = 0.0
    self.exposure = T.DAY_EXPOSURE
    self.bg = { 0.36, 0.62, 0.92 }
    self.nightAlpha = 0.0
    self.twilightAlpha = 0.0
    self.hour = 8
    self.minute = 24
    self.timeText = "08:24"
    self.isNight = false
    self.lightKey = ""
    self.lightCount = 0
    self.dayChanged = false
    return self
end

function Sky:setMenuNoon()
    self.phase = 0.155
    self.day = 1
end

-- 推进时间并计算光照参数；dt 为 0 表示暂停推进
function Sky:compute(dt)
    self.dayChanged = false
    if dt and dt > 0 then
        self.phase = self.phase + dt / T.CYCLE
        if self.phase >= 1.0 then
            self.phase = self.phase - 1.0
            self.day = self.day + 1
            self.dayChanged = true
        end
    end
    local p = self.phase
    local elev = math.sin(p * math.pi * 2.0)
    self.elev = elev
    local daylight = smoothstep(-0.22, 0.16, elev)
    self.daylight = daylight
    self.nightAlpha = (1.0 - daylight) * 0.56
    local twilight = clamp(1.0 - math.abs(elev) / 0.38, 0.0, 1.0)
    twilight = twilight * twilight
    self.twilight = twilight
    self.twilightAlpha = twilight * (1.0 - daylight * 0.55) * 0.12
    self.isNight = elev < -0.10

    local exposure = lerp(T.NIGHT_EXPOSURE, T.DAY_EXPOSURE, daylight) - twilight * 0.035
    self.exposure = clamp(exposure, 0.09, 0.8)

    -- 天空颜色：夜空 -> 白昼 -> 晨昏暖色
    local night = { 0.020, 0.034, 0.090 }
    local day = { 0.36, 0.62, 0.92 }
    local dusk = { 0.80, 0.40, 0.25 }
    local r = lerp(night[1], day[1], daylight)
    local g = lerp(night[2], day[2], daylight)
    local b = lerp(night[3], day[3], daylight)
    local tw = twilight * 0.55
    r = lerp(r, dusk[1], tw)
    g = lerp(g, dusk[2], tw)
    b = lerp(b, dusk[3], tw)
    self.bg[1], self.bg[2], self.bg[3] = r, g, b

    local totalMin = math.floor(((6.0 + p * 24.0) % 24.0) * 60.0 + 0.5)
    if totalMin >= 1440 then totalMin = totalMin - 1440 end
    self.hour = totalMin // 60
    self.minute = totalMin % 60
    self.timeText = string.format("%02d:%02d", self.hour, self.minute)
end

function Sky:applyVisuals()
    -- 光栅清屏色与路径追踪天空环境辐射使用同一套昼夜天空颜色，保证原生路径追踪下的天空/环境光随昼夜变化
    Game.setBackground(self.bg[1], self.bg[2], self.bg[3])
    Game.setSkyColor(self.bg[1], self.bg[2], self.bg[3], 0.3)
    Game.setExposure(self.exposure)
end

-- 选择玩家附近的火把（最多 8 个）＋手持火把光，重建运行时点光源
function Sky:updateLights(player, world, heldItemId, enabled)
    if not enabled or not player or not world then
        if self.lightKey ~= "off" then
            Game.clearLights()
            self.lightKey = "off"
            self.lightCount = 0
        end
        return
    end
    local px, py, pz = player.x, player.y + 1.0, player.z
    local bx, bz = math.floor(px / 4.0), math.floor(pz / 4.0)
    local hand = (heldItemId == "torch") and 1 or 0
    local cands = {}
    for _, t in ipairs(world.torches) do
        local dx, dz = t.x + 0.5 - px, t.z + 0.5 - pz
        local d2 = dx * dx + dz * dz
        if d2 <= 22.0 * 22.0 and math.abs(t.y + 0.5 - py) < 14.0 then
            -- 光源放在火把贴图顶端上方并略偏移，避免点光被火把自身的十字面片遮挡（路径追踪有阴影射线）
            cands[#cands + 1] = { x = t.x + 0.68, y = t.y + 1.55, z = t.z + 0.36, d2 = d2, ix = t.x, iy = t.y, iz = t.z }
        end
    end
    table.sort(cands, function(a, b) return a.d2 < b.d2 end)
    local maxLights = 8
    local chosen = {}
    for i = 1, math.min(#cands, maxLights - hand) do
        chosen[#chosen + 1] = cands[i]
    end
    local parts = { tostring(bx), tostring(bz), tostring(hand), #world.torches }
    for _, c in ipairs(chosen) do parts[#parts + 1] = c.ix .. "," .. c.iy .. "," .. c.iz end
    local key = table.concat(parts, "|")
    if key == self.lightKey then return end
    self.lightKey = key

    Game.clearLights()
    local count = 0
    for _, c in ipairs(chosen) do
        Game.addPointLight(c.x, c.y, c.z, 1.0, 0.62, 0.30, 10.0, 0.24, 0.14)
        count = count + 1
    end
    if hand == 1 then
        local yawRad, pitchRad = math.rad(player.yaw), math.rad(player.pitch)
        local fx = math.cos(yawRad) * math.cos(pitchRad)
        local fy = math.sin(pitchRad)
        local fz = math.sin(yawRad) * math.cos(pitchRad)
        local ex, ey, ez = player:eyePosition()
        Game.addPointLight(ex + fx * 0.55 - 0.15, ey + fy * 0.55 - 0.25, ez + fz * 0.55, 1.0, 0.66, 0.34, 5.5, 0.30, 0.20)
        count = count + 1
    end
    self.lightCount = count
end

return Sky
