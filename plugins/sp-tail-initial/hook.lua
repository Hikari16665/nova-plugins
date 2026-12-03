-- sp-tail-initial -- 双拼句末单声母简拼补全插件（Plugin API v2）。

-- 按内部自然码声母键索引的高频句末助词与单字（自动适配所有双拼方案的声母键位）
local TOP_SINGLES = {
    l = { "了", "啦" },
    d = { "的", "地", "得" },
    m = { "吗", "嘛", "么" },
    n = { "呢", "呐" },
    b = { "吧", "呗", "不" },
    y = { "呀", "也", "又" },
    z = { "着", "在", "再" },
    g = { "个", "过", "给" },
    v = { "着", "这", "中" },
    u = { "是", "上", "说" },
    i = { "出", "成" },
    h = { "好", "会", "和" },
    w = { "我", "完" },
    t = { "他", "她", "它" },
    r = { "人", "让" },
    j = { "就", "家" },
    k = { "看", "可" },
    q = { "去", "起" },
    x = { "下", "想" },
}

local function collect_tail_chars(z_code, limit)
    local ini_key = z_code:sub(1, 1)
    local out, seen = {}, {}
    local presets = TOP_SINGLES[ini_key]
    if presets then
        for _, ch in ipairs(presets) do
            if not seen[ch] then
                seen[ch] = true
                out[#out + 1] = ch
                if #out >= limit then return out end
            end
        end
    end
    for _, w in ipairs(nova.lookup(z_code, limit + 4)) do
        if w.text and utf8.len(w.text) == 1 and not seen[w.text] then
            seen[w.text] = true
            out[#out + 1] = w.text
            if #out >= limit then break end
        end
    end
    return out
end

return {
    on_filter = function(cands, ctx)
        local info = nova.layout(ctx)
        if not info.is_shuangpin then return cands end
        local raw = info.raw
        local n = #raw
        if n == 0 or n % 2 == 0 or not raw:match("^[a-z;]+$") then return cands end
        if info.input:gsub("V", ""):find("%u") then return cands end
        if not nova.alt_gate_allow(ctx) then return cands end

        local z = nova.sp_initial(raw:sub(n, n), info.id)
        if not z then return cands end

        local blocks = nova.tree.blocks(ctx)
        for _, b in ipairs(blocks) do
            local fl = b.flags or ""
            local head = fl:match("^([^a]*)") or fl
            if head:find("[xt]") then return cands end
        end

        -- 1. 单字母声母（#raw == 1，尚未形成词块树）
        if n == 1 and #blocks == 0 then
            local chars = collect_tail_chars(z, 5)
            if #chars == 0 then return cands end
            local merged, seen = {}, {}
            for _, ch in ipairs(chars) do
                seen[ch] = true
                merged[#merged + 1] = { text = ch, start = 0, _end = #info.input }
            end
            for _, c in ipairs(cands) do
                if c.text and c.text ~= raw and not seen[c.text] then
                    merged[#merged + 1] = c
                end
            end
            if ctx.set_property then ctx:set_property("nova_tree", "") end
            return merged
        end

        -- 2. 句末奇数字母 >= 3（如 nihcm -> 你好 + m -> 你好吗）
        if n < 3 or #blocks == 0 or info.focused or #raw ~= #info.input then
            return cands
        end

        local last = blocks[#blocks]
        if not last or last.pinned then return cands end

        local seen = { [last.text] = true }
        for _, a in ipairs(last.alts or {}) do
            if a.text and a.text ~= "" then seen[a.text] = true end
        end

        local alts = {}
        local inp_len = #info.input

        if last.to == inp_len - 1 and last.to > last.from then
            -- 先查末块编码拼上末尾声母的整词（如 ni + hV -> 你好）
            local block_zrm = (last.key and last.key ~= "") and last.key or info.input:sub(last.from + 1, last.to)
            if #block_zrm <= 6 then
                for _, w in ipairs(nova.lookup(block_zrm .. z, 2)) do
                    if not seen[w.text] then
                        seen[w.text] = true
                        alts[#alts + 1] = { text = w.text, from = last.from, to = inp_len }
                    end
                end
            end
            -- 再接末块文字 + 高频句末单字补全（如「你好」+「吗」、「我们」+「了」）
            for _, ch in ipairs(collect_tail_chars(z, 4)) do
                local combined = last.text .. ch
                if not seen[combined] then
                    seen[combined] = true
                    alts[#alts + 1] = { text = combined, from = last.from, to = inp_len }
                end
            end
        elseif last.to == inp_len and last.from == inp_len - 1 then
            for _, ch in ipairs(collect_tail_chars(z, 5)) do
                if not seen[ch] then
                    seen[ch] = true
                    alts[#alts + 1] = { text = ch, from = last.from, to = inp_len }
                end
            end
        end

        if #alts > 0 then
            nova.tree.add_alts(ctx, last.index, alts, { max_alts = 9, open_overview = true })
        end
        return cands
    end,

    on_idle = function() end,
}
