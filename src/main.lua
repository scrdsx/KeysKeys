local Config = import("config")
local Env = import("core/env")
local Util = import("core/util")
local Runner = import("core/runner")
local Report = import("core/report")
local Output = import("core/output")
local Info = import("core/info")
local UI = import("core/ui")
local Engine = import("diag/engine")
local Shim = import("diag/shim")

local CATEGORY_MODULES = {
	"tests/environment",
	"tests/closures",
	"tests/metatable",
	"tests/debug",
	"tests/scripts",
	"tests/cache",
	"tests/instances",
	"tests/signals",
	"tests/crypt",
	"tests/filesystem",
	"tests/drawing",
	"tests/network",
	"tests/input",
	"tests/misc",
	"tests/extended",
}

local genv = Env.genv()
if genv.__KeysKeysRunning then
	warn("[KeysKeys] already running, wait for it to finish")
	return nil
end
genv.__KeysKeysRunning = true

local cfg = Config.load()

local plan = {}
for _, modName in ipairs(CATEGORY_MODULES) do
	local cat = import(modName)
	if not cfg.categorySet or cfg.categorySet[string.lower(cat.name)] then
		for _, test in ipairs(cat.tests) do
			local skipReason = (test.network and not cfg.Network and "Network = false")
				or (test.risky and not cfg.RiskyHooks and "RiskyHooks = false (hooks game itself)")
				or (test.hazard and not cfg.Hazards and ("Hazards = false (" .. test.hazard .. ")"))
			if (not cfg.onlySet or cfg.onlySet[string.lower(test.name)]) then
				table.insert(plan, { cat = cat, test = test, skipReason = skipReason })
			end
		end
	end
end

-- Header first: a test that breaks __namecall must not garble the executor/game lines.
local info = Info.collect(Config.VERSION)

print(string.format("[KeysKeys] v%s running %d tests", Config.VERSION, #plan))
local ui = cfg.Gui and UI.new(#plan) or nil

local results, bugs = {}, 0
local started = Util.now()
local ok, err = pcall(function()
	for i, item in ipairs(plan) do
		if ui then ui:update(i - 1, item.cat.name .. "/" .. item.test.name, bugs) end
		local r
		if item.skipReason then
			r = { category = item.cat.name, name = item.test.name, status = "SKIP", skipReason = item.skipReason,
				issues = {}, notes = {}, aliasesFound = {}, time = 0 }
		else
			r = Runner.runTest(item.cat, item.test, cfg)
		end
		r._item = item
		table.insert(results, r)
		if r.status == "BUG" or r.status == "TIMEOUT" then
			bugs += 1
			print(string.format("[KeysKeys] %s %s/%s: %s", r.status, r.category, r.name,
				r.issues[1] and r.issues[1].msg or "?"))
		end
	end
end)
if not ok then
	warn("[KeysKeys] harness error (report is partial): " .. tostring(err))
end
local elapsed = Util.now() - started

local diags, shimText = {}, nil
if ok and cfg.Diagnose then
	local okD, errD = pcall(function()
		diags = Engine.run(results, cfg, function(done, total, r)
			if ui then ui:update(done, "diagnosing " .. (r and r.name or "done"), bugs, total) end
		end)
		shimText = Shim.render(Engine.allShims(diags), info)
	end)
	if not okD then
		warn("[KeysKeys] diagnose pass failed: " .. tostring(errD))
		table.insert(info.extra, "diagnose pass failed: " .. Util.errstr(errD))
	end
end

if not ok then table.insert(info.extra, "harness error, report is partial: " .. Util.errstr(err)) end
for _, r in ipairs(results) do
	if r.extraInfo then
		for _, line in ipairs(r.extraInfo) do table.insert(info.extra, line) end
	end
end

local text, summary = Report.build(results, info, elapsed, cfg, diags, shimText)
local dest, headline = Output.deliver(text, summary, cfg, shimText, info)
if ui then ui:finish(headline, dest) end

genv.__KeysKeysRunning = nil
genv.KeysKeysLast = { results = results, report = text, summary = summary, diagnosis = diags, shim = shimText }
return text
