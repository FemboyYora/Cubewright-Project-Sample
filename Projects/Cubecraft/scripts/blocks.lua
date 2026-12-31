-- blocks.lua：方块图鉴与材质映射（数字 ID，便于体素世界高速存取）
local B = {}

B.AIR = 0
B.GRASS = 1
B.DIRT = 2
B.STONE = 3
B.COBBLE = 4
B.COAL_ORE = 5
B.OAK_LOG = 6
B.OAK_LEAVES = 7
B.OAK_PLANKS = 8
B.SAND = 9
B.WATER = 10
B.SHORT_GRASS = 11
B.TALL_GRASS_BOTTOM = 12
B.TALL_GRASS_TOP = 13
B.TORCH = 14
B.CRAFTING_TABLE = 15
B.BEDROCK = 16

-- extra = 额外掉落（概率触发）
-- category: stone / wood / dirt / plant / misc / none
-- toolBonus: 对应工具的效率倍率（在 items.lua 中按工具类别应用）
local defs = {
    [B.GRASS] = {
        key = "grass_block", name = "草方块", hardness = 0.85, category = "dirt", sound = "dirt", stepSound = "dirt",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "grass_block" },
    },
    [B.DIRT] = {
        key = "dirt", name = "泥土", hardness = 0.75, category = "dirt", sound = "dirt", stepSound = "dirt",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "dirt" },
    },
    [B.STONE] = {
        key = "stone", name = "石头", hardness = 2.6, category = "stone", sound = "stone", stepSound = "stone",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "cobblestone" },
    },
    [B.COBBLE] = {
        key = "cobblestone", name = "圆石", hardness = 2.9, category = "stone", sound = "stone", stepSound = "stone",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "cobblestone" },
    },
    [B.COAL_ORE] = {
        key = "coal_ore", name = "煤矿石", hardness = 3.4, category = "stone", sound = "stone", stepSound = "stone",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "coal" },
    },
    [B.OAK_LOG] = {
        key = "oak_log", name = "橡木", hardness = 1.9, category = "wood", sound = "wood", stepSound = "wood",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "oak_log" },
    },
    [B.OAK_LEAVES] = {
        key = "oak_leaves", name = "橡树树叶", hardness = 0.35, category = "plant", sound = "leaves", stepSound = "dirt",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "oak_leaves", extra = { item = "apple", chance = 0.10 } },
    },
    [B.OAK_PLANKS] = {
        key = "oak_planks", name = "橡木木板", hardness = 1.7, category = "wood", sound = "wood", stepSound = "wood",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "oak_planks" },
    },
    [B.SAND] = {
        key = "sand", name = "沙子", hardness = 0.7, category = "dirt", sound = "sand", stepSound = "sand",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "sand" },
    },
    [B.WATER] = {
        key = "water", name = "水", hardness = nil, category = "none", sound = "sand", stepSound = "sand",
        solid = false, opaque = false, targetable = false, breakable = false, replaceable = true,
        drops = nil,
    },
    [B.SHORT_GRASS] = {
        key = "short_grass", name = "矮草", hardness = 0.12, category = "plant", sound = "grass", stepSound = "dirt",
        solid = false, opaque = false, targetable = true, breakable = true, replaceable = true,
        drops = nil, replaceableByPlace = true,
    },
    [B.TALL_GRASS_BOTTOM] = {
        key = "tall_grass", name = "高草丛", hardness = 0.12, category = "plant", sound = "grass", stepSound = "dirt",
        solid = false, opaque = false, targetable = true, breakable = true, replaceable = true,
        drops = nil, replaceableByPlace = true,
    },
    [B.TALL_GRASS_TOP] = {
        key = "tall_grass_top", name = "高草丛", hardness = 0.12, category = "plant", sound = "grass", stepSound = "dirt",
        solid = false, opaque = false, targetable = true, breakable = true, replaceable = true,
        drops = nil, replaceableByPlace = true,
    },
    [B.TORCH] = {
        key = "torch", name = "火把", hardness = 0.05, category = "misc", sound = "wood", stepSound = "wood",
        solid = false, opaque = false, targetable = true, breakable = true, replaceable = false,
        drops = { item = "torch" }, light = true,
    },
    [B.CRAFTING_TABLE] = {
        key = "crafting_table", name = "工作台", hardness = 2.0, category = "wood", sound = "wood", stepSound = "wood",
        solid = true, opaque = true, targetable = true, breakable = true, replaceable = false,
        drops = { item = "crafting_table" }, interact = "crafting_table",
    },
    [B.BEDROCK] = {
        key = "bedrock", name = "基岩", hardness = nil, category = "none", sound = "stone", stepSound = "stone",
        solid = true, opaque = true, targetable = true, breakable = false, replaceable = false,
        drops = nil,
    },
}

for id, d in pairs(defs) do
    d.id = id
    d.solid = d.solid == true
    d.opaque = d.opaque == true
    d.targetable = d.targetable == true
    d.breakable = d.breakable == true
    d.replaceable = d.replaceable == true
    d.replaceableByPlace = d.replaceableByPlace == true or d.replaceable == true
end
B.DEFS = defs

function B.def(id)
    return defs[id]
end

function B.isSolid(id)
    local d = defs[id]
    return d ~= nil and d.solid
end

function B.isOpaque(id)
    local d = defs[id]
    return d ~= nil and d.opaque
end

-- 各面的材质键（mesher 用纹理池）
B.MATERIALS = {
    grass_top = { tex = "textures/tex_grass_top.png", label = "草方块顶面" },
    grass_side = { tex = "textures/tex_grass_side.png", label = "草方块侧面" },
    dirt = { tex = "textures/tex_dirt.png", label = "泥土" },
    stone = { tex = "textures/tex_stone.png", label = "石头" },
    cobble = { tex = "textures/tex_cobblestone.png", label = "圆石" },
    coal_ore = { tex = "textures/tex_coal_ore.png", label = "煤矿石" },
    log_side = { tex = "textures/tex_oak_log.png", label = "橡木" },
    log_top = { tex = "textures/tex_oak_log_top.png", label = "橡木截面" },
    leaves = { tex = "textures/tex_oak_leaves.png", label = "橡树树叶" },
    planks = { tex = "textures/tex_oak_planks.png", label = "橡木木板" },
    sand = { tex = "textures/tex_sand.png", label = "沙子" },
    craft_top = { tex = "textures/tex_crafting_table_top.png", label = "工作台台面" },
    craft_side = { tex = "textures/tex_crafting_table_side.png", label = "工作台侧面" },
    craft_front = { tex = "textures/tex_crafting_table_front.png", label = "工作台正面" },
    bedrock = { tex = "textures/tex_bedrock.png", label = "基岩" },
    water = { tex = "textures/tex_water.png", label = "水", opacity = 0.66, roughness = 0.22, color = { 0.82, 0.94, 1.0, 1 }, name = "水面" },
    short_grass = { tex = "textures/tex_short_grass.png", label = "矮草", roughness = 0.95, name = "矮草" },
    tall_grass_bottom = { tex = "textures/tex_tall_grass_bottom.png", label = "高草丛", roughness = 0.95, name = "高草丛" },
    tall_grass_top = { tex = "textures/tex_tall_grass_top.png", label = "高草丛", roughness = 0.95, name = "高草丛" },
    torch = { tex = "textures/tex_torch.png", label = "火把", emission = { 1.9, 1.25, 0.55 }, emissiveMap = true, roughness = 0.7, name = "火把" },
}

-- 完整方块的六面材质：top / bottom / side；crafting_table 的侧面由 mesher 单独处理
B.FACE_MATERIAL = {
    [B.GRASS] = { top = "grass_top", bottom = "dirt", side = "grass_side" },
    [B.DIRT] = { top = "dirt", bottom = "dirt", side = "dirt" },
    [B.STONE] = { top = "stone", bottom = "stone", side = "stone" },
    [B.COBBLE] = { top = "cobble", bottom = "cobble", side = "cobble" },
    [B.COAL_ORE] = { top = "coal_ore", bottom = "coal_ore", side = "coal_ore" },
    [B.OAK_LOG] = { top = "log_top", bottom = "log_top", side = "log_side" },
    [B.OAK_LEAVES] = { top = "leaves", bottom = "leaves", side = "leaves" },
    [B.OAK_PLANKS] = { top = "planks", bottom = "planks", side = "planks" },
    [B.SAND] = { top = "sand", bottom = "sand", side = "sand" },
    [B.BEDROCK] = { top = "bedrock", bottom = "bedrock", side = "bedrock" },
}

return B
