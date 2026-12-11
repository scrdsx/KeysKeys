-- Doctors that apply to any test by status: missing (look for similarly named globals), alias-only (shim it),
-- broken (re-run to tell consistent failures from flaky ones).
local Env = import("core/env")
local Util = import("core/util")
local Runner = import("core/runner")
local P = import("diag/polyfills")

local Generic = {}

local STD = { string = true, table = true, math = true, os = true, coroutine = true, bit32 = true, utf8 = true,
	buffer = true, task = true, _G = true, shared = true, Enum = true, game = true, workspace = true }

local function norm(s)
	return (string.gsub(string.lower(s), "[^%w]", ""))
end

local names
local function allFunctionNames()
	if names then return names end
	names = {}
	local seen = {}
	local function scan(tbl, prefix, depth)
		pcall(function()
			for k, v in pairs(tbl) do
				if type(k) == "string" and not seen[prefix .. k] then
					seen[prefix .. k] = true
					if type(v) == "function" then
						table.insert(names, prefix .. k)
					elseif type(v) == "table" and depth == 0 and not STD[k] then
						scan(v, k .. ".", 1)
					end
				end
			end
		end)
	end
	scan(Env.genv(), "", 0)
	pcall(function() scan(getfenv(0), "", 0) end)
	return names
end

function Generic.missing(d, r)
	local target = norm(string.match(r.name, "([^%.]+)$") or r.name)
	local hits = {}
	for _, full in ipairs(allFunctionNames()) do
		local cand = norm(string.match(full, "([^%.]+)$") or full)
		-- containment only (hookfunc <-> hookfunction); edit distance paired unrelated names (getrenv <-> getgenv)
		local similar = #cand >= 5 and #target >= 5 and (string.find(cand, target, 1, true) or string.find(target, cand, 1, true))
		if similar and full ~= r.name then
			table.insert(hits, full)
			if #hits >= 6 then break end
		end
	end
	if #hits > 0 then
		d:line("similar globals exist (not tested, check the signature before using): " .. table.concat(hits, ", "))
	end
end

function Generic.aliasOnly(d, r)
	if r.status ~= "PASS" and r.status ~= "QUIRK" then return end
	local lookup = r._item and r._item.test.lookup or r.name
	if r.foundAs == lookup then return end
	d:fix("scripts calling " .. lookup .. "() error here; it only exists as " .. r.foundAs)
	d:shim({
		path = lookup,
		expr = P.alias(r.foundAs),
		why = "only exists as " .. r.foundAs,
		verify = false,
		verifiedBy = "test passed through the alias",
	})
end

-- Runs a broken test again; failures that come and go are flaky (timing, deferred signals, GC), not hard bugs.
function Generic.rerun(d, r, cfg)
	local item = r._item
	if not item or cfg.DiagnoseReruns <= 0 then return end
	local runs = r.status == "TIMEOUT" and 1 or cfg.DiagnoseReruns
	local counts, total = {}, runs + 1
	for _, issue in ipairs(r.issues) do counts[issue.msg] = 1 end
	local statuses = { r.status }
	for _ = 1, runs do
		local again = Runner.runTest(item.cat, item.test, cfg)
		table.insert(statuses, again.status)
		for _, issue in ipairs(again.issues) do
			if counts[issue.msg] then counts[issue.msg] += 1 end
		end
	end
	local flaky = {}
	for msg, n in pairs(counts) do
		if n < total then table.insert(flaky, string.format("%d/%d: %s", n, total, msg)) end
	end
	if #flaky == 0 then
		d:line(string.format("re-ran %d more times: same failures every run (%s), not flaky", runs, table.concat(statuses, ",")))
	else
		table.sort(flaky)
		d:line(string.format("re-ran %d more times (%s); these fail only sometimes:", runs, table.concat(statuses, ",")))
		for _, f in ipairs(flaky) do d:line("  " .. Util.errstr(f)) end
	end
end

return Generic
