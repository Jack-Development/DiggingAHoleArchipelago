-- The same rules as apworld/agadah/__init__.py. tests/test_tracker.py compares the two.
local MONEY_DEPTH = { 0, 0, 20, 40, 60, 80 } -- how deep you must be able to dig to afford each level

local function has(code, count) return Tracker:ProviderCountForCode(code) >= count end

function owns(code, level)
    level = tonumber(level)
    if not has(code, level) then return false end
    return MONEY_DEPTH[level] == 0 or can_dig(MONEY_DEPTH[level])
end

function can_dig(metres)
    metres = tonumber(metres)
    if metres <= 10 then return true end
    if metres <= 20 then return owns("drill", 1) and owns("battery", 1) end
    if metres <= 45 then return owns("drill", 3) and owns("battery", 2) and owns("inventory", 1) end
    if metres <= 70 then
        return owns("drill", 4) and owns("battery", 3) and owns("jetpack", 1) and owns("inventory", 2)
    end
    return owns("drill", 5) and owns("battery", 4) and owns("jetpack", 3) and owns("inventory", 3)
end
