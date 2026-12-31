-- audio.lua：音效与背景音乐管理（资源全部位于本场景sounds/ 目录）
local A = {}

local FILES = {
    shoot = "sfx_shoot.wav",
    hit = "sfx_hit.wav",
    explode = "sfx_explode.wav",
    hurt = "sfx_hurt.wav",
    shield = "sfx_shield.wav",
    dash = "sfx_dash.wav",
    pickup = "sfx_pickup.wav",
    powerup = "sfx_powerup.wav",
    wave = "sfx_wave.wav",
    boss = "sfx_boss.wav",
    click = "sfx_click.wav",
    gameover = "sfx_gameover.wav",
    bgm_menu = "bgm_menu.wav",
    bgm_game = "bgm_game.wav",
}

function A.init()
    for name, file in pairs(FILES) do
        Audio.load(name, "sounds/" .. file)
    end
end

function A.play(name, vol)
    Audio.play(name, vol or 1.0, false)
end

function A.menuMusic()
    Audio.music("bgm_menu", 0.70)
end

function A.gameMusic()
    Audio.music("bgm_game", 0.68)
end

function A.stopMusic()
    Audio.stopMusic()
end

function A.stopAll()
    Audio.stopAll()
end

return A
