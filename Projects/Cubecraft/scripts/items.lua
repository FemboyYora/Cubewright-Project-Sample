-- items.lua：物品图鉴
local Blocks = scriptImport("scripts/blocks.lua")
local I = {}

local list = {
    coal = { name = "煤炭", icon = "textures/icon_coal.png", stack = 64, desc = "黑亮的燃料，可与木棍合成火把。" },
    crafting_table = { name = "工作台", icon = "textures/icon_crafting_table.png", stack = 64, block = Blocks.CRAFTING_TABLE, desc = "放置后右键打开 3×3 合成格。" },
    grass_block = { name = "草方块", icon = "textures/icon_grass_block.png", stack = 64, block = Blocks.GRASS, desc = "长满草的泥土方块，可用来铺地。" },
    cobblestone = { name = "圆石", icon = "textures/icon_cobblestone.png", stack = 64, block = Blocks.COBBLE, desc = "挖掘石头获得的坚硬方块，适合砌墙。" },
    oak_log = { name = "橡木", icon = "textures/icon_oak_log.png", stack = 64, block = Blocks.OAK_LOG, desc = "树木的原木，可合成橡木木板。" },
    oak_leaves = { name = "橡树树叶", icon = "textures/icon_oak_leaves.png", stack = 64, block = Blocks.OAK_LEAVES, desc = "茂密的树叶方块，用木锄清理最快。" },
    oak_planks = { name = "橡木木板", icon = "textures/icon_oak_planks.png", stack = 64, block = Blocks.OAK_PLANKS, desc = "基础建材，也是制作木制工具的材料。" },
    sand = { name = "沙子", icon = "textures/icon_sand.png", stack = 64, block = Blocks.SAND, desc = "水边常见的细腻方块，用木锹挖掘更快。" },
    dirt = { name = "泥土", icon = "textures/icon_dirt.png", stack = 64, block = Blocks.DIRT, desc = "随处可见的泥土方块。" },
    torch = { name = "火把", icon = "textures/icon_torch.png", stack = 64, block = Blocks.TORCH, desc = "右键放置在方块顶部，照亮黑夜。" },
    stick = { name = "木棍", icon = "textures/icon_stick.png", stack = 64, desc = "制作木制工具与火把的基础材料。" },
    wooden_pickaxe = { name = "木镐", icon = "textures/icon_wooden_pickaxe.png", stack = 1, tool = "pickaxe", desc = "挖掘石类方块更快（×2.8）。" },
    wooden_sword = { name = "木剑", icon = "textures/icon_wooden_sword.png", stack = 1, tool = "sword", desc = "挖掘木类方块更快（×1.6）。" },
    wooden_axe = { name = "木斧", icon = "textures/icon_wooden_axe.png", stack = 1, tool = "axe", desc = "挖掘木类方块更快（×2.2）。" },
    wooden_shovel = { name = "木锹", icon = "textures/icon_wooden_shovel.png", stack = 1, tool = "shovel", desc = "挖掘土类方块更快（×2.6）。" },
    wooden_hoe = { name = "木锄", icon = "textures/icon_wooden_hoe.png", stack = 1, tool = "hoe", desc = "清理植物与树叶更快（×3.0）。" },
    apple = { name = "苹果", icon = "textures/icon_apple.png", stack = 64, food = 4, desc = "右键食用，恢复 2 颗爱心。树叶偶尔掉落。" },
}

for id, d in pairs(list) do
    d.id = id
    d.stack = d.stack or 64
end
I.DEFS = list

-- 工具类别 -> { 方块类别 = 效率倍率 }
I.TOOL_BONUS = {
    pickaxe = { stone = 2.8 },
    axe = { wood = 2.2 },
    sword = { wood = 1.6 },
    shovel = { dirt = 2.6 },
    hoe = { plant = 3.0 },
}

function I.def(id)
    return list[id]
end

function I.name(id)
    local d = list[id]
    return d and d.name or id
end

function I.icon(id)
    local d = list[id]
    return d and d.icon or "textures/icon_stone.png"
end

function I.maxStack(id)
    local d = list[id]
    return d and d.stack or 64
end

function I.blockId(id)
    local d = list[id]
    return d and d.block or nil
end

-- 计算当前手持物品对方块的挖掘倍率，以及是否匹配（用于提示）
function I.miningMultiplier(itemId, category)
    if not itemId then return 1.0, false end
    local d = list[itemId]
    if not d or not d.tool then return 1.0, false end
    local bonus = I.TOOL_BONUS[d.tool]
    if bonus and bonus[category] then
        return bonus[category], true
    end
    return 1.0, false
end

return I
