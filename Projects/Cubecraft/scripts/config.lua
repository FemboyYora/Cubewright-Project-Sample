-- config.lua：全局数值配置
local Config = {}

Config.TITLE = "CubeCraft"
Config.VERSION = "1.0.0"

Config.WORLD = {
    NX = 80,
    NY = 48,
    NZ = 80,
    SEA = 12,          -- 水面所在高度（水格最高 y = SEA-1，视觉水面 ≈ SEA-0.12）
    BASE_HEIGHT = 16,
    SPAWN_SEED = 20261231,
}

Config.PLAYER = {
    HALF_W = 0.30,
    HEIGHT = 1.80,
    EYE = 1.62,
    EYE_SNEAK = 1.38,
    WALK_SPEED = 4.3,
    SPRINT_SPEED = 5.65,
    SNEAK_SPEED = 1.45,
    SWIM_FACTOR = 0.55,
    JUMP_SPEED = 8.7,
    GRAVITY = 28.0,
    WATER_GRAVITY = 7.0,
    SWIM_UP = 22.0,
    SWIM_MAX_UP = 3.3,
    SWIM_MAX_DOWN = -3.6,
    MAX_HEALTH = 20,   -- 20 点生命 = 10 颗爱心
    FALL_SAFE = 3.2,   -- 超过该坠落高度开始受伤
    REACH = 5.0,
    DOUBLE_TAP_TIME = 0.30,
    FOV = 75.0,
    SPRINT_FOV = 82.0,
    MOUSE_SENS = 0.088, -- 度 / 设计像素
    PITCH_LIMIT = 89.0,
}

Config.TIME = {
    CYCLE = 360.0,       -- 一整天 6 分钟
    START_PHASE = 0.10,  -- 约 08:24
    DAY_EXPOSURE = 0.60,
    NIGHT_EXPOSURE = 0.22,
    DUSK_EXPOSURE = 0.50,
}

Config.GAME = {
    DAY_START = 1,
    HINT_TIME = 9.0,
    TOAST_TIME = 3.2,
    AUTOSAVE_TIME = 20.0,
}

Config.COLORS = {
    ink = { 0.07, 0.055, 0.045, 1.0 },
    panel = { 0.155, 0.125, 0.098, 0.975 },
    panelDark = { 0.115, 0.095, 0.075, 0.94 },
    panelLight = { 0.215, 0.175, 0.135, 1.0 },
    border = { 0.60, 0.47, 0.29, 0.95 },
    borderSoft = { 0.38, 0.30, 0.20, 0.9 },
    text = { 0.98, 0.94, 0.85, 1.0 },
    textDim = { 0.80, 0.74, 0.63, 0.85 },
    gold = { 1.0, 0.84, 0.42, 1.0 },
    green = { 0.56, 0.86, 0.36, 1.0 },
    greenDark = { 0.24, 0.46, 0.18, 1.0 },
    red = { 0.96, 0.34, 0.32, 1.0 },
    cyan = { 0.52, 0.88, 0.95, 1.0 },
    slot = { 0.10, 0.082, 0.066, 0.96 },
    slotHover = { 0.20, 0.16, 0.12, 0.98 },
}

return Config
