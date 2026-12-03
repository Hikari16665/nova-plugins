-- idle-reveal -- 扩展备选停顿门控插件（Plugin API v2）。

if nova and nova.set_alt_gate then
    nova.set_alt_gate({
        auto_show = nova.get_setting("auto_show", true),
        idle_ms = math.floor((tonumber(nova.get_setting("idle_sec", 2)) or 2) * 1000 + 0.5),
    })
end

return {
    on_idle = function() end,
}
