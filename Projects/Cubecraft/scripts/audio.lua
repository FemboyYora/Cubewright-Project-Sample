-- audio.lua：音效与背景音乐管理
local A = { loaded = false, musicMode = "none" }

local SFX = {
    "click", "pop", "craft", "open", "close", "hurt", "land", "death", "eat", "splash", "torch",
    "break_stone", "break_wood", "break_dirt", "break_sand", "break_leaves", "break_grass",
    "place_stone", "place_wood", "place_dirt", "place_sand",
    "step_stone", "step_wood", "step_dirt", "step_sand",
}
local BGM = { "bgm_menu", "bgm_day", "bgm_night" }

function A.init()
    if A.loaded then return end
    A.loaded = true
    for _, n in ipairs(SFX) do
        Audio.load(n, "sounds/" .. n .. ".wav")
    end
    for _, n in ipairs(BGM) do
        Audio.load(n, "sounds/" .. n .. ".wav")
    end
end

function A.play(name, vol)
    Audio.play(name, vol or 0.7, false)
end

function A.music(mode)
    if A.musicMode == mode then return end
    A.musicMode = mode
    if mode == "menu" then
        Audio.music("bgm_menu", 0.52)
    elseif mode == "day" then
        Audio.music("bgm_day", 0.38)
    elseif mode == "night" then
        Audio.music("bgm_night", 0.42)
    else
        Audio.stopMusic()
    end
end

function A.stopMusic()
    A.musicMode = "none"
    Audio.stopMusic()
end

function A.stopAll()
    A.musicMode = "none"
    Audio.stopAll()
end

return A
