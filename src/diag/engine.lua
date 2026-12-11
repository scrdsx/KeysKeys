-- Second pass after the tests: every BUG / TIMEOUT / QUIRK / MISSING / alias-only result gets a doctor, then every
-- shim a doctor proposed is installed for a moment and its test re-run to see whether it actually fixes it.
local Util = import("core/util")
local Doctor = import("diag/doctor")
local Shim = import("diag/shim")
local Generic = import("diag/doctors/generic")

local Engine = {}

local DOCTOR_MODULES = { "diag/doctors/closures", "diag/doctors/debug", "diag/doctors/network", "diag/doctors/other" }

local doctors, forMissing
local function allDoctors()
	if doctors then return doctors, forMissing end
	doctors, forMissing = {}, {}
	for _, name in ipairs(DOCTOR_MODULES) do
		for testName, fn in pairs(import(name)) do
			if testName == "__forMissing" then
				for k in pairs(fn) do forMissing[k] = true end
			else
				doctors[testName] = fn
			end
		end
	end
	return doctors, forMissing
end

local function needsDoctor(r)
	local s = r.status
	return s == "BUG" or s == "TIMEOUT" or s == "QUIRK" or s == "MISSING" or (r.aliasOnly and true or false)
end

-- Doctors probe broken functions, so they run in their own thread with a time limit like tests do.
local function isolated(limit, fn, ...)
	local args = table.pack(...)
	local finished, okRun, err = false, true, nil
	local thread = task.spawn(function()
		okRun, err = pcall(fn, table.unpack(args, 1, args.n))
		finished = true
	end)
	local start = Util.now()
	while not finished and Util.now() - start < limit do task.wait() end
	if not finished then
		pcall(task.cancel, thread)
		return false, string.format("gave up after %gs", limit)
	end
	return okRun, err
end

function Engine.run(results, cfg, onProgress)
	local list = {}
	for _, r in ipairs(results) do
		if needsDoctor(r) then table.insert(list, r) end
	end

	local diags, ranOnce = {}, {}
	for i, r in ipairs(list) do
		if onProgress then onProgress(i - 1, #list, r) end
		local d = Doctor.new(r)
		d.allResults = results

		if r.status == "MISSING" then Generic.missing(d, r) end
		if r.aliasOnly then Generic.aliasOnly(d, r) end
		if r.status == "BUG" or r.status == "TIMEOUT" then
			local ok, err = isolated(cfg.DiagnoseTimeout * 2, Generic.rerun, d, r, cfg)
			if not ok then d:line("re-run stopped: " .. Util.errstr(err)) end
		end

		local all, missingOk = allDoctors()
		local doc = all[r.name]
		if doc and r.status == "MISSING" and not missingOk[r.name] then doc = nil end
		if doc then
			if ranOnce[doc] then
				d:line("see the diagnosis of " .. ranOnce[doc] .. " above")
			else
				ranOnce[doc] = "[" .. r.category .. "] " .. r.name
				local ok, err = isolated(cfg.DiagnoseTimeout, doc, d, r)
				if not ok then d:line("diagnosis stopped: " .. Util.errstr(err)) end
			end
		end

		for _, spec in ipairs(d.shims) do
			local ok, err = isolated(cfg.DiagnoseTimeout, Shim.verify, spec, r, cfg)
			if not ok then spec.note = "verification stopped: " .. Util.errstr(err) end
		end

		if #d.lines + #d.fixes + #d.shims > 0 then table.insert(diags, d) end
	end
	if onProgress then onProgress(#list, #list, nil) end
	return diags
end

function Engine.allShims(diags)
	local shims = {}
	for _, d in ipairs(diags) do
		for _, spec in ipairs(d.shims) do table.insert(shims, spec) end
	end
	return shims
end

return Engine
