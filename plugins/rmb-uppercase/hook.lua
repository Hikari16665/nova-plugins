-- rmb-uppercase -- 人民币大写与中文数字快捷转换插件（Plugin API v2）。

local UPPER_DIGITS = { [0] = "零", "壹", "贰", "叁", "肆", "伍", "陆", "柒", "捌", "玖" }
local LOWER_DIGITS = { [0] = "零", "一", "二", "三", "四", "五", "六", "七", "八", "九" }
local UPPER_UNITS = { "仟", "佰", "拾", "" }
local LOWER_UNITS = { "千", "百", "十", "" }
local SECTION_UNITS = { "", "万", "亿", "万" }
local FRAC_UNITS = { "角", "分", "厘", "毫" }

local function get_setting(k, def)
    if not nova or not nova.get_setting then return def end
    local v = nova.get_setting(k, def)
    if v == nil then return def end
    return v
end

local function convert_section(s4, digits, units, omit_leading_one_ten)
    local out = {}
    local started = false
    local zero_pending = false
    for p = 1, 4 do
        local d = tonumber(s4:sub(p, p))
        if d == 0 then
            if started then
                zero_pending = true
            end
        else
            if zero_pending then
                out[#out + 1] = digits[0]
                zero_pending = false
            end
            if p == 3 and d == 1 and not started and omit_leading_one_ten then
                out[#out + 1] = units[3]
            else
                out[#out + 1] = digits[d] .. units[p]
            end
            started = true
        end
    end
    return table.concat(out)
end

local function convert_int(int_str, upper)
    if int_str == "0" then return "零" end
    local digits = upper and UPPER_DIGITS or LOWER_DIGITS
    local units = upper and UPPER_UNITS or LOWER_UNITS

    local sections = {}
    local len = #int_str
    while len > 0 do
        local start_i = math.max(1, len - 3)
        local chunk = int_str:sub(start_i, len)
        if #chunk < 4 then
            chunk = string.rep("0", 4 - #chunk) .. chunk
        end
        sections[#sections + 1] = chunk
        len = start_i - 1
    end

    local out = {}
    local has_higher = false
    local need_zero = false
    for idx = #sections, 1, -1 do
        local s4 = sections[idx]
        local val = tonumber(s4)
        if val > 0 then
            if has_higher and (need_zero or val < 1000) then
                out[#out + 1] = "零"
            end
            local omit = (not upper) and (not has_higher) and val >= 10 and val <= 19
            out[#out + 1] = convert_section(s4, digits, units, omit) .. SECTION_UNITS[idx]
            has_higher = true
            need_zero = false
        else
            if idx == 3 and has_higher then
                out[#out + 1] = "亿"
            end
            if has_higher then
                need_zero = true
            end
        end
    end
    return table.concat(out)
end

local function format_rmb(int_str, frac_str, neg, yuan, jiao_zheng)
    local clean_frac = (frac_str or ""):gsub("0+$", "")
    if #clean_frac > 4 then return nil end

    local sign = neg and "负" or ""
    if #clean_frac == 0 then
        if int_str == "0" then
            return "零" .. yuan .. "整"
        end
        return sign .. convert_int(int_str, true) .. yuan .. "整"
    end

    local out = {}
    if int_str == "0" then
        local started = false
        local pending_zero = false
        for i = 1, #clean_frac do
            local d = tonumber(clean_frac:sub(i, i))
            if d == 0 then
                if started then pending_zero = true end
            else
                if pending_zero then
                    out[#out + 1] = "零"
                    pending_zero = false
                end
                out[#out + 1] = UPPER_DIGITS[d] .. FRAC_UNITS[i]
                started = true
            end
        end
        if #clean_frac == 1 and jiao_zheng then
            out[#out + 1] = "整"
        end
        return sign .. table.concat(out)
    end

    out[1] = sign
    out[2] = convert_int(int_str, true)
    out[3] = yuan
    local pending_zero = false
    for i = 1, #clean_frac do
        local d = tonumber(clean_frac:sub(i, i))
        if d == 0 then
            pending_zero = true
        else
            if pending_zero then
                out[#out + 1] = "零"
                pending_zero = false
            end
            out[#out + 1] = UPPER_DIGITS[d] .. FRAC_UNITS[i]
        end
    end
    if #clean_frac == 1 and jiao_zheng then
        out[#out + 1] = "整"
    end
    return table.concat(out)
end

local function format_plain(int_str, frac_str, neg, upper)
    local sign = neg and "负" or ""
    local int_part = convert_int(int_str, upper)
    if frac_str and frac_str ~= "" then
        local digits = upper and UPPER_DIGITS or LOWER_DIGITS
        local frac_out = {}
        for i = 1, #frac_str do
            frac_out[i] = digits[tonumber(frac_str:sub(i, i))]
        end
        return sign .. int_part .. "点" .. table.concat(frac_out)
    end
    return sign .. int_part
end

return {
    on_translate = function(input)
        if type(input) ~= "string" or #input < 2 or #input > 32 then
            return nil
        end
        local prefix = get_setting("prefix", "R")
        if type(prefix) ~= "string" or not prefix:match("^[A-Z]$") then
            prefix = "R"
        end
        if input:byte(1) ~= prefix:byte(1) then
            return nil
        end

        local rest = input:sub(2)
        local neg = false
        if rest:byte(1) == 45 then
            neg = true
            rest = rest:sub(2)
        end

        local int_str, frac_str = rest:match("^(%d+)%.(%d*)$")
        if not int_str then
            int_str = rest:match("^(%d+)$")
        end
        if not int_str then
            return nil
        end

        int_str = int_str:gsub("^0+", "")
        if int_str == "" then int_str = "0" end
        if #int_str > 16 then
            return nil
        end

        if int_str == "0" and (frac_str or ""):gsub("0", "") == "" then
            neg = false
        end

        local yuan = (get_setting("yuan_char", "yuan") == "yuan_trad") and "圆" or "元"
        local with_rmb = get_setting("with_rmb", false) == true
        local jiao_zheng = get_setting("jiao_zheng", true) == true
        local extra_formats = get_setting("extra_formats", true) == true

        local cands = {}
        local seen = {}
        local quality = 1000
        local function add_cand(text, comment)
            if not text or text == "" or seen[text] then return end
            seen[text] = true
            cands[#cands + 1] = {
                text = text,
                comment = comment or "",
                type = "nova_phrase",
                quality = quality,
            }
            quality = quality - 1
        end

        local rmb = format_rmb(int_str, frac_str, neg, yuan, jiao_zheng)
        if rmb then
            local rmb_prefixed = "人民币" .. rmb
            if with_rmb then
                add_cand(rmb_prefixed, "人民币大写")
                add_cand(rmb, "不含前缀")
            else
                add_cand(rmb, "人民币大写")
                add_cand(rmb_prefixed, "含人民币前缀")
            end
        end

        if extra_formats or not rmb then
            add_cand(format_plain(int_str, frac_str, neg, false), "中文小写")
            add_cand(format_plain(int_str, frac_str, neg, true), "纯大写数字")
        end

        if #cands == 0 then return nil end
        return cands
    end,
}
