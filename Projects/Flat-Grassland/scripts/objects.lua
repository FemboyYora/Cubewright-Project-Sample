
return {
    ["mia_vacuum"] = {
        type = "character",
        -- 公共动画（resources/animations/kinemiq/locomotion.json）
        animations = "kinemiq/locomotion.json",
        defaultAnimation = "Idle",
        properties = {
            displayName = "米娅",
            walkSpeed = 1.0,
            runSpeed = 2.0,
        },
        -- components = { "components/example.lua" },
        on_start = function(self, model)
            log("对象初始化:", self.name, "动画:", table.concat(model:getAnimationNames(), ", "))
        end,
        on_update = function(self, model, dt)
            -- 角色个性化逻辑写在这里（随机待机动作、交互反馈等）
        end,
        on_shutdown = function(self, model)
            log("对象结束:", self.name)
        end,
    },

    ["kokomi"] = {
        type = "character",
        properties = {
            displayName = "心海",
        },
        -- 心海当前为无骨骼静态模型；以后替换成带骨骼模型后可添加：
        -- animations = "kokomi/locomotion.json",
        -- defaultAnimation = "Idle",
    },
}
