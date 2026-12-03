-- abbrev-memory -- 英文缩写展开与选词频次记忆插件（Plugin API v2）。

local abbrevs = nil
local rev_keys = nil
local last_whole_raw = ""
local last_block_raw = ""

local function ensure_abbrevs()
    if abbrevs then return end
    abbrevs = {}
    rev_keys = {}
    local content = nova.read_file("abbrevs.tsv") or ""
    for line in content:gsub("\r", ""):gmatch("[^\n]+") do
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local k, vals = line:match("^([a-z]+)\t(.+)$")
            if k and vals then
                local list = {}
                for item in vals:gmatch("[^,]+") do
                    if item ~= "" then
                        list[#list + 1] = item
                        local rk = rev_keys[item]
                        if not rk then
                            rk = {}
                            rev_keys[item] = rk
                        end
                        rk[#rk + 1] = k
                    end
                end
                if #list > 0 then abbrevs[k] = list end
            end
        end
    end
end

local function collect_sorted_for_key(raw_key, from_off, to_off, out, seen)
    if #raw_key < 2 or #raw_key > 8 or not raw_key:match("^[a-z]+$") then return end
    ensure_abbrevs()

    local items = {}
    local local_seen = {}
    local learned = nova.storage.get("u:" .. raw_key)
    if learned and learned ~= "" then
        local_seen[learned] = true
        items[#items + 1] = {
            text = learned,
            cnt = tonumber(nova.storage.get("f:" .. raw_key .. ":" .. learned) or "1") or 1,
            ord = 0,
        }
    end

    local preset = abbrevs[raw_key]
    if preset then
        for i, w in ipairs(preset) do
            if not local_seen[w] then
                local_seen[w] = true
                items[#items + 1] = {
                    text = w,
                    cnt = tonumber(nova.storage.get("f:" .. raw_key .. ":" .. w) or "0") or 0,
                    ord = i,
                }
            end
        end
    end

    if #items == 0 then return end
    if #items > 1 then
        table.sort(items, function(a, b)
            if a.cnt ~= b.cnt then return a.cnt > b.cnt end
            return a.ord < b.ord
        end)
    end

    for _, it in ipairs(items) do
        if not seen[it.text] then
            seen[it.text] = true
            out[#out + 1] = { text = it.text, from = from_off, to = to_off }
        end
    end
end

local function bump_freq(k, text)
    if #k < 2 or #k > 8 or not k:match("^[a-z]+$") then return end
    local fkey = "f:" .. k .. ":" .. text
    local cur = tonumber(nova.storage.get(fkey) or "0") or 0
    nova.storage.set(fkey, tostring(cur + 1))
end

return {
    on_filter = function(cands, ctx)
        local info = nova.layout(ctx)
        if info.is_table then return cands end
        local raw = info.raw
        -- 含大写辅助码或非法字符时静默让路，不干扰辅助码筛字
        if #raw == 0 or not raw:match("^[a-z;']+$") then return cands end
        if info.input:gsub("V", ""):find("%u") then return cands end

        local clean_raw = raw:gsub("'", "")
        last_whole_raw = clean_raw
        last_block_raw = ""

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
        if target and #raw == #info.input and target.to > target.from then
            last_block_raw = raw:sub(target.from + 1, target.to):lower()
        end

        if not nova.alt_gate_allow(ctx) then return cands end
        if not target or target.pinned then return cands end

        local seen = { [target.text] = true }
        for _, a in ipairs(target.alts or {}) do
            if a.text and a.text ~= "" then seen[a.text] = true end
        end

        local alts = {}
        -- 1. 目标词块缩写（焦点块或多词块句尾块）
        if last_block_raw ~= "" and (info.focused or #blocks > 1) then
            collect_sorted_for_key(last_block_raw, target.from, target.to, alts, seen)
        end
        -- 2. 整串输入缩写（无焦点时覆盖整串 0..#input）
        if not info.focused and #clean_raw >= 2 and #clean_raw <= 8 then
            collect_sorted_for_key(clean_raw, 0, #info.input, alts, seen)
        end

        if #alts > 0 then
            nova.tree.add_alts(ctx, target.index, alts, { max_alts = 9, open_overview = true })
        end
        return cands
    end,

    on_commit = function(text)
        if type(text) ~= "string" or #text < 1 or #text > 32 then
            last_whole_raw = ""
            last_block_raw = ""
            return
        end
        ensure_abbrevs()
        local w_raw = last_whole_raw
        local b_raw = last_block_raw
        last_whole_raw = ""
        last_block_raw = ""

        local matched = false
        for _, k in ipairs({ w_raw, b_raw }) do
            if k ~= "" and abbrevs[k] then
                for _, preset_w in ipairs(abbrevs[k]) do
                    if preset_w == text then
                        bump_freq(k, text)
                        matched = true
                        break
                    end
                end
            end
        end

        if not matched and rev_keys[text] then
            for _, k in ipairs(rev_keys[text]) do
                if w_raw:find(k, 1, true) then
                    bump_freq(k, text)
                    matched = true
                end
            end
        end

        if not matched and #w_raw >= 2 and #w_raw <= 8 and w_raw:match("^[a-z]+$")
            and text:find("[A-Za-z]") and text ~= w_raw then
            nova.storage.set("u:" .. w_raw, text)
            bump_freq(w_raw, text)
        end
    end,

    on_idle = function() end,
}
