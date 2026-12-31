
local elapsed = 0

function on_start()
    local mia = Project.getObject("mia_vacuum")
    if mia then
        log("场景对象就绪:", mia.name, "动画:", table.concat(mia.model:getAnimationNames(), ", "))
    end
    log("玩家控制模型:", Player.getActor(), "模型总数:", #Project.getModels())
end

function on_update(dt)
    elapsed = elapsed + dt
    -- 场景级逻辑（关卡触发、规则等）写在这里
end

function on_shutdown()
    log("场景脚本结束，运行时间:", string.format("%.1fs", elapsed))
end
