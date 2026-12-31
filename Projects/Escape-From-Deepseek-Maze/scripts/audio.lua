-- audio.lua：音效与背景音乐管理（资源全部位于本场景sounds/ 目录）
local A = {}

local FILES = {
    click = "sfx_click.wav",
    jump = "sfx_jump.wav",
    land = "sfx_land.wav",
    step = "sfx_step.wav",
    hurt = "sfx_hurt.wav",
    windup = "sfx_windup.wav",
    strike = "sfx_strike.wav",
    win = "sfx_win.wav",
    lose = "sfx_lose.wav",
    bgm_menu = "bgm_menu.wav",
    bgm_dungeon = "bgm_dungeon.wav",
}

function A.init()
    for name, file in pairs(FILES) do
        Audio.load(name, "sounds/" .. file)
    end
end

function A.play(name, vol)
    Audio.play(name, vol or 1.0, false)
end

-- 距离衰减后的音效音量（让远处敌人的声音更轻）
function A.playAt(name, wx, wz, baseVol, maxDist)
    local l = A._listener
    local px, pz = l and l[1] or 0, l and l[2] or 0
    local d = math.sqrt((wx - px) * (wx - px) + (wz - pz) * (wz - pz))
    local vol = (baseVol or 1.0) * math.max(0, 1 - d / (maxDist or 18))
    if vol > 0.04 then A.play(name, math.min(1, vol)) end
end

function A.setListener(x, z)
    A._listener = { x, z }
end

function A.menuMusic()
    Audio.music("bgm_menu", 0.75)
end

function A.gameMusic()
    Audio.music("bgm_dungeon", 0.62)
end

function A.stopMusic()
    Audio.stopMusic()
end

function A.stopAll()
    Audio.stopAll()
end

return A
