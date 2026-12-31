-- objects.lua：本场景对象定义（绑定Horiz的角色动画资源与基础属性；本场景玩家只有Idle / Run / 跳跃）
return {
    ["horiz"] = {
        type = "character",
        animations = "kinemiq/locomotion.json", -- 公共CC0人形动画集（Idle / Run / JumpStart / JumpAir / JumpLand）
        defaultAnimation = "Idle",
        properties = {
            displayName = "Horiz",
            runSpeed = 6.0,
            jumpSpeed = 5.4,
            maxHp = 100,
        },
        on_start = function(self, model)
            log("[迷宫] 对象初始化:", self.name, "动画:", table.concat(model:getAnimationNames(), ", "))
        end,
    },
}
