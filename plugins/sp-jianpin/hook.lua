-- sp-jianpin -- 双拼声母简拼整词解码插件（Plugin API v2）。

local function expand_jianpin_codes(raw, layout_id)
    local n = #raw
    if n < 2 or n > 6 then return {} end

    local codes, seen_code = {}, {}
    local function push(c)
        if c and not seen_code[c] and #codes < 8 then
            seen_code[c] = true
            codes[#codes + 1] = c
        end
    end

    -- 1. 优先尝试纯声母简拼（如 nh -> 你好，vgr -> 中国人，rgvn -> 人工智能）
    local all_ini = {}
    local ok_all = true
    for i = 1, n do
        local z1 = nova.sp_initial(raw:sub(i, i), layout_id)
        if not z1 then ok_all = false; break end
        all_ini[i] = z1
    end
    if ok_all then
        push(table.concat(all_ini))
    end

    -- 2. 尝试完整双拼两键音节与单声母简拼混排（如 nih -> nihV -> 你好）
    local function dfs(pos, acc, used_ini)
        if #codes >= 8 then return end
        if pos > n then
            if used_ini then
                push(table.concat(acc))
            end
            return
        end
        if pos + 1 <= n then
            local z2 = nova.sp_to_zrm(raw:sub(pos, pos + 1), layout_id)
            if z2 then
                acc[#acc + 1] = z2
                dfs(pos + 2, acc, used_ini)
                acc[#acc] = nil
            end
        end
        local z1 = nova.sp_initial(raw:sub(pos, pos), layout_id)
        if z1 then
            acc[#acc + 1] = z1
            dfs(pos + 1, acc, true)
            acc[#acc] = nil
        end
    end

    dfs(1, {}, false)
    return codes
end

return {
    on_filter = function(cands, ctx)
        local info = nova.layout(ctx)
        if not info.is_shuangpin then return cands end
        local raw = info.raw
        -- 辅助码输入或含大写字母时立即静默让路，绝不干扰辅助码筛字与主候选
        if #raw < 2 or #raw > 8 or not raw:match("^[a-z;]+$") then return cands end
        if info.input:gsub("V", ""):find("%u") then return cands end
        -- 未聚焦词块时，若当前整串已是合法完整双拼（如 gvdh），不主动弹出跨音节简拼打扰正常打字
        if not info.focused and #raw % 2 == 0 and nova.sp_to_zrm(raw, info.id) ~= nil then
            return cands
        end
        if not nova.alt_gate_allow(ctx) then return cands end

        local blocks = nova.tree.blocks(ctx)
        if #blocks == 0 then return cands end
        for _, b in ipairs(blocks) do
            local fl = b.flags or ""
            local head = fl:match("^([^a]*)") or fl
            if head:find("[xt]") then return cands end
        end

        local target = blocks[#blocks]
        for _, b in ipairs(blocks) do
            if b.focused then target = b; break end
        end
        if not target or target.pinned then return cands end

        local seen = { [target.text] = true }
        for _, a in ipairs(target.alts or {}) do
            if a.text and a.text ~= "" then seen[a.text] = true end
        end

        local alts = {}
        if info.focused then
            if #raw == #info.input and target.to > target.from then
                local span = raw:sub(target.from + 1, target.to)
                for _, code in ipairs(expand_jianpin_codes(span, info.id)) do
                    for _, w in ipairs(nova.lookup(code, 3)) do
                        if not seen[w.text] then
                            seen[w.text] = true
                            alts[#alts + 1] = { text = w.text, from = target.from, to = target.to }
                        end
                    end
                end
            end
        elseif #raw >= 2 and #raw <= 6 then
            for _, code in ipairs(expand_jianpin_codes(raw, info.id)) do
                for _, w in ipairs(nova.lookup(code, 3)) do
                    if not seen[w.text] then
                        seen[w.text] = true
                        alts[#alts + 1] = { text = w.text, from = 0, to = #info.input }
                    end
                end
            end
        end

        if #alts > 0 then
            nova.tree.add_alts(ctx, target.index, alts, { max_alts = 9, open_overview = true })
        end
        return cands
    end,

    on_idle = function() end,
}
