local _, G = ...
local T = {}
G.WhisperTemplates = T

function T.TruncateUTF8(text, limit)
    limit = limit or 255
    if #text <= limit then return text end
    while limit > 0 and text:byte(limit + 1) >= 128 and text:byte(limit + 1) < 192 do
        limit = limit - 1
    end
    return text:sub(1, limit)
end

local tokens = { ["活动"] = 1, ["职责"] = 2, ["信息"] = 3, ["等级职业"] = 5, ["装等"] = 4 }

function T.Compile(text)
    local parts, offset = {}, 1
    for first, name, last in text:gmatch("(){([^{}]+)}()") do
        if tokens[name] then
            parts[#parts + 1] = text:sub(offset, first - 1)
            parts[#parts + 1] = tokens[name]
            offset = last
        end
    end
    parts[#parts + 1] = text:sub(offset)
    return parts
end

function T.Render(parts, ...)
    local text = ""
    for _, part in ipairs(parts) do
        if type(part) == "number" then part = select(part, ...) or "" end
        text = text .. part
    end
    text = text:gsub("^%s*%[荔枝组队%]%s*", ""):gsub("^%s*%[LycheeGroupForever%]%s*", "")
        :gsub("^%s*【荔枝组队】%s*", ""):gsub("^%s*%[荔枝組隊%]%s*", "")
    return T.TruncateUTF8(text)
end
