-- mesher.lua：把体素世界按材质合并成少量 MeshBuilder 模型（面剔除 + 十字植物 + 半透明水面）
local B = scriptImport("scripts/blocks.lua")

local Mesher = {}

local ORDER = {
    "grass_top", "grass_side", "dirt", "stone", "cobble", "coal_ore",
    "log_side", "log_top", "leaves", "planks", "sand",
    "craft_top", "craft_side", "craft_front", "bedrock",
    "water", "short_grass", "tall_grass_bottom", "tall_grass_top", "torch",
}

-- 六个面：1=+Y 2=-Y 3=+X 4=-X 5=+Z 6=-Z
local FACE_OFF = {
    { { 0, 1, 0 }, { 0, 1, 1 }, { 1, 1, 1 }, { 1, 1, 0 } }, -- +Y
    { { 0, 0, 0 }, { 1, 0, 0 }, { 1, 0, 1 }, { 0, 0, 1 } }, -- -Y
    { { 1, 0, 1 }, { 1, 0, 0 }, { 1, 1, 0 }, { 1, 1, 1 } }, -- +X
    { { 0, 0, 0 }, { 0, 0, 1 }, { 0, 1, 1 }, { 0, 1, 0 } }, -- -X
    { { 0, 0, 1 }, { 1, 0, 1 }, { 1, 1, 1 }, { 0, 1, 1 } }, -- +Z
    { { 1, 0, 0 }, { 0, 0, 0 }, { 0, 1, 0 }, { 1, 1, 0 } }, -- -Z
}
local FACE_DELTA = {
    { 0, 1, 0 }, { 0, -1, 0 }, { 1, 0, 0 }, { -1, 0, 0 }, { 0, 0, 1 }, { 0, 0, -1 },
}

local NX, NZ, NY, LAYER = 80, 80, 48, 80 * 80

local function initDims()
    local C = scriptImport("scripts/config.lua")
    NX, NZ, NY = C.WORLD.NX, C.WORLD.NZ, C.WORLD.NY
    LAYER = NX * NZ
end
initDims()

-- 每个完整方块 6 个面的材质键（[1]=顶 [2]=底 [3]=+X [4]=-X [5]=+Z [6]=-Z）
local FACE_MAT = {}
for id, fm in pairs(B.FACE_MATERIAL) do
    FACE_MAT[id] = { fm.top, fm.bottom, fm.side, fm.side, fm.side, fm.side }
end
FACE_MAT[B.CRAFTING_TABLE] = { "craft_top", "planks", "craft_side", "craft_side", "craft_front", "craft_front" }

local function addCross(b, x, y, z)
    local a = 0.08
    local c = 0.92
    local x0, x1, z0, z1 = x + a, x + c, z + a, z + c
    -- 平面 A（双向）
    b:quad(x0, y, z0, x1, y, z1, x1, y + 1, z1, x0, y + 1, z0, 1.0)
    b:quad(x1, y, z1, x0, y, z0, x0, y + 1, z0, x1, y + 1, z1, 1.0)
    -- 平面 B（双向）
    b:quad(x0, y, z1, x1, y, z0, x1, y + 1, z0, x0, y + 1, z1, 1.0)
    b:quad(x1, y, z0, x0, y, z1, x0, y + 1, z1, x1, y + 1, z0, 1.0)
end

function Mesher.destroy(models)
    if not models then return end
    for _, m in ipairs(models) do
        if m then
            pcall(function() m:unload() end)
        end
    end
end

-- 重建整个世界网格；返回 { models=..., quads=..., buildMs=... }
function Mesher.rebuild(world, state)
    initDims()
    state = state or {}
    local t0 = os.clock()
    Mesher.destroy(state.models)
    local blocks = world.blocks
    local builders = {}
    for _, key in ipairs(ORDER) do
        builders[key] = Mesh.newBuilder()
    end

    local function nget(x, y, z)
        if y < 0 then return B.BEDROCK end
        if y >= NY or x < 0 or x >= NX or z < 0 or z >= NZ then return 0 end
        return blocks[1 + x + z * NX + y * LAYER] or 0
    end

    local quadCount = 0

    for i, id in pairs(blocks) do
        if id ~= B.AIR then
            local rem = i - 1
            local y = rem // LAYER
            rem = rem - y * LAYER
            local z = rem // NX
            local x = rem - z * NX
            if id == B.WATER then
                local wb = builders.water
                local yh = y + 0.88
                local above = nget(x, y + 1, z)
                if above ~= B.WATER and not B.isOpaque(above) then
                    wb:quad(x, yh, z, x, yh, z + 1, x + 1, yh, z + 1, x + 1, yh, z, 1.0)
                    quadCount = quadCount + 1
                end
                local below = nget(x, y - 1, z)
                if below ~= B.WATER and not B.isOpaque(below) then
                    wb:quad(x, y, z, x + 1, y, z, x + 1, y, z + 1, x, y, z + 1, 1.0)
                    quadCount = quadCount + 1
                end
                local np = nget(x + 1, y, z)
                if np ~= B.WATER and not B.isOpaque(np) then
                    wb:quad(x + 1, y, z + 1, x + 1, y, z, x + 1, yh, z, x + 1, yh, z + 1, 1.0)
                    quadCount = quadCount + 1
                end
                local nn = nget(x - 1, y, z)
                if nn ~= B.WATER and not B.isOpaque(nn) then
                    wb:quad(x, y, z, x, y, z + 1, x, yh, z + 1, x, yh, z, 1.0)
                    quadCount = quadCount + 1
                end
                local zp = nget(x, y, z + 1)
                if zp ~= B.WATER and not B.isOpaque(zp) then
                    wb:quad(x, y, z + 1, x + 1, y, z + 1, x + 1, yh, z + 1, x, yh, z + 1, 1.0)
                    quadCount = quadCount + 1
                end
                local zn = nget(x, y, z - 1)
                if zn ~= B.WATER and not B.isOpaque(zn) then
                    wb:quad(x + 1, y, z, x, y, z, x, yh, z, x + 1, yh, z, 1.0)
                    quadCount = quadCount + 1
                end
            elseif id == B.SHORT_GRASS then
                addCross(builders.short_grass, x, y, z)
                quadCount = quadCount + 4
            elseif id == B.TALL_GRASS_BOTTOM then
                addCross(builders.tall_grass_bottom, x, y, z)
                quadCount = quadCount + 4
            elseif id == B.TALL_GRASS_TOP then
                addCross(builders.tall_grass_top, x, y, z)
                quadCount = quadCount + 4
            elseif id == B.TORCH then
                addCross(builders.torch, x, y, z)
                quadCount = quadCount + 4
            else
                local mats = FACE_MAT[id]
                if mats then
                    local bx, by, bz = x, y, z
                    for f = 1, 6 do
                        local d = FACE_DELTA[f]
                        local nb = nget(bx + d[1], by + d[2], bz + d[3])
                        if not B.isOpaque(nb) then
                            local mat = mats[f]
                            local b = builders[mat]
                            if b then
                                local v = FACE_OFF[f]
                                local a1, a2, a3, a4 = v[1], v[2], v[3], v[4]
                                b:quad(bx + a1[1], by + a1[2], bz + a1[3],
                                       bx + a2[1], by + a2[2], bz + a2[3],
                                       bx + a3[1], by + a3[2], bz + a3[3],
                                       bx + a4[1], by + a4[2], bz + a4[3], 1.0)
                                quadCount = quadCount + 1
                            end
                        end
                    end
                end
            end
        end
    end

    local models = {}
    local rev = (state.rev or 0) + 1
    local anim = B.MATERIALS
    for _, key in ipairs(ORDER) do
        local b = builders[key]
        if b:vertexCount() > 0 then
            local mat = anim[key]
            local mdl = b:build({
                name = mat.name or mat.label or key,
                id = string.format("cc_%s_%d", key, rev),
                texture = mat.tex,
                color = mat.color,
                roughness = mat.roughness or 0.92,
                emission = mat.emission,
                emissiveMap = mat.emissiveMap or false,
                opacity = mat.opacity or 1.0,
            })
            if mdl then models[#models + 1] = mdl end
        end
    end
    state.rev = rev
    state.models = models
    state.quads = quadCount
    state.buildMs = (os.clock() - t0) * 1000.0
    return state
end

return Mesher
