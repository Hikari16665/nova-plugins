-- Nova 沙盒 Lua 钩子示例：仅使用安全标准库，无 os/io/require/debug/_G
local seed = 0x5A17C3D1

local function next_u32()
    seed = (seed * 1664525 + 1013904223) % 4294967296
    return seed
end

local function make_pseudo_uuid()
    return string.format(
        "%08x-%04x-4%03x-8%03x-%012x",
        next_u32(),
        next_u32() % 65536,
        next_u32() % 4096,
        next_u32() % 4096,
        (next_u32() * 65536 + (next_u32() % 65536)) % 281474976710656
    )
end

return {
    on_translate = function(input, _seg, _ctx)
        if input == "oagent" then
            return {
                { text = "Nova Agent Harness Ready", comment = "demo-hook" },
                { text = "validate -> bench -> install", comment = "workflow" },
            }
        end
        if input == "ouuid" then
            return {
                { text = make_pseudo_uuid(), comment = "UUID-v4(demo)" },
            }
        end
        return nil
    end,
}
