-- Runs one test in its own thread with a timeout, then turns what happened into a result record.
local Util = import("core/util")
local Env = import("core/env")
local Checks = import("core/checks")

local Runner = {}

local function finalStatus(r)
	local bug, quirk = false, false
	for _, issue in ipairs(r.issues) do
		if issue.sev == "bug" then bug = true else quirk = true end
	end
	if bug then return "BUG" end
	if quirk then return "QUIRK" end
	return "PASS"
end

function Runner.runTest(cat, test, cfg)
	local r = {
		category = cat.name,
		name = test.name,
		status = "PASS",
		issues = {},
		notes = {},
		aliasesFound = {},
		time = 0,
	}

	local fn
	if not test.builtin then
		local foundAs, aliases
		local lookup = test.lookup or test.name
		fn, foundAs, aliases = Env.resolve(lookup, test.aliases)
		r.foundAs = foundAs
		r.aliasesFound = aliases
		if fn == nil then
			if test.optional then
				r.status = "SKIP"
				r.skipReason = "not available (optional, not part of UNC)"
			else
				r.status = "MISSING"
			end
			return r
		end
		local want = test.kind or "function"
		if Util.typeOf(fn) ~= want then
			table.insert(r.issues, { sev = "bug", msg = string.format("exists but is a %s, not a %s", Util.typeOf(fn), want) })
			r.status = "BUG"
			return r
		end
		if foundAs ~= lookup then
			r.aliasOnly = true
			table.insert(r.notes, "only found under the alias " .. foundAs)
		end
	end

	if test.existsOnly or not test.run then
		table.insert(r.notes, "exists; not called (" .. tostring(test.existsOnly or "presence check") .. ")")
		return r
	end

	local t = Checks.new(r)
	local finished, outcome = false, nil
	local start = Util.now()

	local thread = task.spawn(function()
		local ok, err = xpcall(test.run, function(e)
			if type(e) == "table" and e.kk then return e end
			return { kk = "crash", msg = Util.errstr(e) }
		end, t, fn)
		outcome = ok and { kk = "ok" } or err
		finished = true
	end)

	local limit = test.timeout or (test.network and cfg.NetworkTimeout) or cfg.Timeout
	while not finished and Util.now() - start < limit do
		task.wait()
	end
	r.time = Util.now() - start

	if not finished then
		pcall(task.cancel, thread)
		r.status = "TIMEOUT"
		table.insert(r.issues, { sev = "bug", msg = string.format("did not finish within %gs (a call never returned)", limit) })
	end

	for i = #t.cleanups, 1, -1 do
		local ok, err = pcall(t.cleanups[i])
		if not ok then
			table.insert(r.issues, { sev = "quirk", msg = "cleanup failed: " .. Util.errstr(err) })
		end
	end

	if not finished then return r end

	if outcome.kk == "skip" then
		r.status = "SKIP"
		r.skipReason = outcome.reason
		return r
	elseif outcome.kk == "crash" then
		table.insert(r.issues, { sev = "bug", msg = "threw: " .. outcome.msg })
	end
	r.status = finalStatus(r)
	return r
end

return Runner
