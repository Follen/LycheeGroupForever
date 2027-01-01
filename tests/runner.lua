local function Fixture()
    local env = setmetatable({}, { __index = _G })
    env._G = env
    local private = {}
    local function Load(...)
        for index = 1, select("#", ...) do
            local name = select(index, ...)
            local chunk = assert(loadfile("addon/LycheeGroupForever/" .. name .. ".lua"))
            setfenv(chunk, env)("LycheeGroupForever", private)
        end
        return env.LycheeGroupForever
    end
    return env, Load, private
end

local total, failures = 0, 0
local suites = { "identity", "core_registry", "auto_whisper", "find_preferences", "group_domain", "apply_protocol", "whisper_inbox", "find_title", "contacts", "notes_domain", "native_lease", "perf_invariants", "floating_api", "filter_drawer", "ui_state_ux", "window_strata", "dev_suite" }
for _, name in ipairs(suites) do
    local count = 0
    local function Equal(actual, expected, message)
        count = count + 1
        if actual ~= expected then
            error((message or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
        end
    end
    local test = assert(loadfile("tests/test_" .. name .. ".lua"))()
    local ok, err = xpcall(function() test(Equal, Fixture) end, debug.traceback)
    total = total + count
    if ok then
        print(("%s: %d assertions passed"):format(name, count))
    else
        failures = failures + 1
        io.stderr:write(err .. "\n")
    end
end
print(("%s: %d assertions, %d failed suites"):format(_VERSION, total, failures))
if failures > 0 then os.exit(1) end
