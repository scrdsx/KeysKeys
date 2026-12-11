-- How test files declare their tests:
--
--   return def.category("Closures", function(test)
--       test("hookfunction", { "replaceclosure" }, function(t, hookfunction) ... end)
--       test("mouse1click", {}, nil, { existsOnly = "sends real input" })
--   end)
--
-- options: existsOnly = reason (only checks the function is there), builtin = true (no lookup, fn arg is nil),
--          kind = expected type of the global (default "function"), network = true (uses NetworkTimeout),
--          timeout = seconds, lookup = global to resolve when it differs from the test name,
--          risky = true (only runs with RiskyHooks = true: can leave the session broken),
--          hazard = reason (only runs with Hazards = true: can freeze/crash the game on a buggy executor),
--          optional = true (not UNC: missing shows as N/A instead of MISSING)
local Def = {}

function Def.category(name, body)
	local cat = { name = name, tests = {} }
	body(function(testName, aliases, run, options)
		local entry = options or {}
		entry.name = testName
		entry.aliases = aliases or {}
		entry.run = run
		table.insert(cat.tests, entry)
	end)
	return cat
end

return Def
