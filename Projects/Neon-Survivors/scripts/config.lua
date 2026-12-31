-- config.lua：霓虹幸存者 —— 数值配置、敌人图鉴、武器等级与配色
local C = {}

C.GAME_TITLE = "霓虹幸存者"
C.GAME_SUBTITLE = "NEON SURVIVORS"

-- 可活动区域（与bg_arena.png中绘制的竞技场边框一致）
C.ARENA = { left = 48, right = 1872, top = 104, bottom = 1032 }

C.WAVE_TIME = 18.0        -- 普通波次时长（秒）
C.BOSS_EVERY = 5          -- 每5波出现BOSS
C.BOSS_WAVE_TIME = 24.0   -- BOSS波次时长
C.MAX_ENEMIES = 120
C.MAX_PARTICLES = 380
C.COMBO_WINDOW = 2.6

C.PLAYER = {
    maxHp = 100,
    radius = 16,
    speed = 340,
    dashSpeed = 1050,
    dashTime = 0.15,
    dashCooldown = 1.8,
    dashInvuln = 0.32,
    invulnTime = 0.75,
    drawSize = 82,
}

-- 武器等级（击杀拾取能量核心升级，最高5级）
C.WEAPONS = {
    { interval = 0.180, damage = 24, bullets = 1, spread = 0.020, bulletSpeed = 980 },
    { interval = 0.155, damage = 28, bullets = 1, spread = 0.018, bulletSpeed = 1000 },
    { interval = 0.150, damage = 29, bullets = 2, spread = 0.14, bulletSpeed = 1000 },
    { interval = 0.125, damage = 34, bullets = 2, spread = 0.12, bulletSpeed = 1040 },
    { interval = 0.105, damage = 38, bullets = 3, spread = 0.24, bulletSpeed = 1060 },
}

C.DASH_TEXT = "空格 冲刺 · F自动射击"

-- 敌人图鉴
-- color: 粒子/受击/血条颜色；size: 绘制尺寸；radius: 碰撞半径
C.ENEMIES = {
    chaser = {
        name = "追猎者", sprite = "textures/enemy_chaser.png",
        size = 62, radius = 16, hp = 44, speed = 126, damage = 12, score = 100, drop = 0.085,
        color = { 1.0, 0.32, 0.42 },
    },
    spawnling = {
        name = "孢群幼体", sprite = "textures/enemy_spawnling.png",
        size = 42, radius = 11, hp = 20, speed = 178, damage = 7, score = 45, drop = 0.025,
        color = { 0.5, 1.0, 0.55 },
    },
    tank = {
        name = "重装者", sprite = "textures/enemy_tank.png",
        size = 96, radius = 27, hp = 190, speed = 76, damage = 20, score = 260, drop = 0.17,
        color = { 1.0, 0.62, 0.25 },
    },
    shooter = {
        name = "游隼炮手", sprite = "textures/enemy_shooter.png",
        size = 64, radius = 17, hp = 72, speed = 112, damage = 10, score = 220, drop = 0.14,
        color = { 0.78, 0.45, 1.0 },
        fireInterval = 2.1, bulletSpeed = 255, bulletDamage = 10, range = 340,
    },
    splitter = {
        name = "分裂孢母", sprite = "textures/enemy_splitter.png",
        size = 70, radius = 19, hp = 82, speed = 104, damage = 12, score = 170, drop = 0.12,
        color = { 0.45, 1.0, 0.62 },
        splitCount = 2, splitType = "spawnling",
    },
    boss = {
        name = "深渊母舰", sprite = "textures/enemy_boss.png",
        size = 220, radius = 56, hp = 1450, speed = 58, damage = 28, score = 2500, drop = 0.0,
        color = { 1.0, 0.42, 0.3 },
        fireInterval = 1.85, bulletSpeed = 225, bulletDamage = 12,
    },
}

C.PICKUP = {
    size = 52,
    magnet = 150,
    life = 11.0,
    heal = 28,
    shield = 30,
    maxShield = 60,
    KINDS = {
        heal = { sprite = "textures/pickup_heal.png", color = { 0.45, 1.0, 0.62 }, label = "维修包" },
        power = { sprite = "textures/pickup_power.png", color = { 1.0, 0.84, 0.36 }, label = "能量核心" },
        shield = { sprite = "textures/pickup_shield.png", color = { 0.42, 0.78, 1.0 }, label = "偏导护盾" },
    },
}

-- UI / 特效配色
C.COLORS = {
    cyan = { 0.42, 0.94, 1.0 },
    pink = { 1.0, 0.42, 0.86 },
    gold = { 1.0, 0.84, 0.42 },
    red = { 1.0, 0.32, 0.32 },
    green = { 0.45, 1.0, 0.62 },
    white = { 0.96, 0.98, 1.0 },
    dim = { 0.62, 0.72, 0.86 },
    panel = { 0.035, 0.045, 0.10, 0.86 },
}

return C
