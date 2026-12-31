-- config.lua：逃离DeepSeek迷宫 —— 关卡与数值配置（全部逻辑均为本场景定制）
local C = {}

C.TITLE = "逃离DeepSeek迷宫"
C.TIME_LIMIT = 15 * 60          -- 限时15分钟
C.CELLS = 10                    -- 逻辑房间格数（迷宫瓦片2N+1 = 21x21）
C.CELL = 3.2                    -- 单个瓦片边长（米）
C.WALL_H = 5.0                  -- 墙体高度（米）
C.FLOOR_THICK = 0.8             -- 地面碰撞体厚度
C.VOID_Y = -2.25                -- 坑底能量漩涡高度
C.FALL_KILL_Y = -1.35           -- 跌落到该高度以下视为坠入深渊
C.PIT_COUNT = 5                 -- 路径上的跑酷坑洞数量
C.ROOM_COUNT = 3                -- 房间（2x2逻辑格）数量

-- 音频/渲染默认：小游戏默认使用路径追踪(2)并关闭景深
C.PIPELINE = 2
C.DOF = false
C.EXPOSURE = 0.68          -- 场景曝光系数（路径追踪/统一后处理；原设置值会在退出场景时恢复）

-- 火盆与传送门点光源（暖色火盆+青绿传送门）
C.LIGHTS = {
    TORCH_COLOR = { 1.0, 0.58, 0.28 },
    TORCH_POWER = 4.6,
    TORCH_LINEAR = 0.20,
    TORCH_QUADRATIC = 0.14,
    PORTAL_COLOR = { 0.45, 1.0, 0.86 },
    PORTAL_POWER = 3.0,
    CORRIDOR_BRAZIERS = 4,
}

C.PLAYER = {
    scale = 1.5,
    radius = 0.30,
    height = 1.55,
    runSpeed = 6.0,             -- 本场景玩家只有奔跑与跳跃（没有走路）
    jumpSpeed = 5.4,
    gravity = 15.0,
    maxHp = 100,
    invulnTime = 1.0,
    fallDamage = 15,
    stepInterval = 2.1,
}

C.CAMERA = {
    dist = 3.2,
    targetHeight = 1.35,
    minPitch = -52,
    maxPitch = 14,
    startPitch = -16,
    fov = 72,
    mouseRotationSpeed = 1.0,
}

C.ENEMY = {
    sentinel = {
        domainRadius = 4.6,     -- 领域半径（房间为9.6m见方，法阵刚好铺满）
        chaseSpeed = 2.35,
        attackRange = 2.15,     -- 进入该距离开始前摇
        windup = 0.62,          -- 前摇时长（秒）
        strikeTime = 0.20,      -- 突进时长（秒）
        lungeDist = 1.55,       -- 突进距离（米）
        hitRadius = 1.65,       -- 突进命中半径
        damage = 18,
        recover = 0.80,         -- 后摇时长
        returnSpeed = 1.8,
    },
    wraith = {
        speed = 1.35,           -- 缓慢但永不放弃的追踪者
        damage = 12,
        touchRadius = 0.85,     -- 接触伤害半径（水平）
        touchHeight = 2.2,
        hitCooldown = 1.0,
        repathInterval = 0.45,
        hoverHeight = 1.30,
        spawnCount = 5,
    },
}

C.COLORS = {
    cyan = {0.42, 0.86, 1.0, 1.0},
    dim = {0.72, 0.82, 0.92, 1.0},
    white = {1.0, 1.0, 1.0, 1.0},
    red = {1.0, 0.32, 0.28, 1.0},
    gold = {1.0, 0.82, 0.42, 1.0},
    green = {0.36, 0.92, 0.48, 1.0},
    panel = {0.028, 0.042, 0.075, 0.86},
}

return C
