-- Compat shims: tiny patches a script maker can paste at the top of a script. The same PRELUDE string is
-- (1) written into the shim file and (2) compiled here to install a shim while its test is re-run, so the
-- code that gets verified is the code that gets shipped.
local Env = import("core/env")
local Util = import("core/util")
local Runner = import("core/runner")

local Shim = {}

Shim.PRELUDE = [[
local G = (getgenv and getgenv()) or _G
local function get(path)
	local cur = G
	for part in string.gmatch(path, "[^%.]+") do
		if type(cur) ~= "table" then return nil end
		cur = cur[part]
		if cur == nil then return nil end
	end
	return cur
end
local function set(path, value)
	local parts = string.split(path, ".")
	local cur = G
	for i = 1, #parts - 1 do
		local nxt = cur[parts[i] ]
		if nxt == nil then
			nxt = {}
			cur[parts[i] ] = nxt
		end
		if type(nxt) ~= "table" then return false end
		cur = nxt
	end
	cur[parts[#parts] ] = value
	return true
end
]]

local helpers -- { get = fn, set = fn } compiled from PRELUDE, or false when loadstring is unusable

local function compileHelpers()
	if helpers ~= nil then return helpers end
	helpers = false
	local loadstring = Env.get("loadstring")
	if type(loadstring) ~= "function" then return helpers end
	local ok, chunk = pcall(loadstring, Shim.PRELUDE .. "\nreturn get, set")
	if ok and type(chunk) == "function" then
		local ok2, get, set = pcall(chunk)
		if ok2 and type(get) == "function" then helpers = { get = get, set = set } end
	end
	return helpers
end

function Shim.line(spec)
	if spec.mode == "override" then
		return string.format("set(%q, %s)", spec.path, spec.expr)
	end
	return string.format("if get(%q) == nil then set(%q, %s) end", spec.path, spec.path, spec.expr)
end

-- Evaluates the shim's expression with the real helpers. Returns ok, value-or-error.
local function evaluate(spec, h)
	local loadstring = Env.get("loadstring")
	local ok, chunk = pcall(loadstring, "local get, set = ...\nreturn " .. spec.expr)
	if not ok or type(chunk) ~= "function" then
		return false, "shim does not compile: " .. Util.errstr(chunk)
	end
	return pcall(chunk, h.get, h.set)
end

-- Remembers what `path` was in getgenv() so a temporary install can be undone exactly.
local function snapshot(path)
	local g = Env.genv()
	local parts = string.split(path, ".")
	local cur = g
	for i = 1, #parts - 1 do
		local okN, nxt = pcall(function() return cur[parts[i]] end)
		if not okN or nxt == nil then
			return { created = true, parent = cur, key = parts[i] }
		end
		if type(nxt) ~= "table" then return nil end
		cur = nxt
	end
	local leaf = parts[#parts]
	return { parent = cur, key = leaf, old = rawget(cur, leaf) }
end

local function restore(snap)
	if not snap then return end
	pcall(function()
		if snap.created then
			snap.parent[snap.key] = nil
		else
			rawset(snap.parent, snap.key, snap.old)
		end
	end)
end

-- Installs the shim in getgenv(), re-runs its test, undoes the install. Fills spec.verified / spec.after / spec.note.
function Shim.verify(spec, r, cfg)
	if not spec.verify then return end
	local item = r._item
	if not item then spec.note = "test definition not available" return end
	local h = compileHelpers()
	if not h then spec.note = "loadstring unusable, not verified" return end
	for _, need in ipairs(spec.requires or {}) do
		if Env.get(need) == nil then
			spec.note = "needs " .. need .. ", which is missing"
			spec.unusable = true
			return
		end
	end

	local ok, value = evaluate(spec, h)
	if not ok then spec.note = tostring(value) spec.unusable = true return end

	local snap = snapshot(spec.path)
	local installed = pcall(h.set, spec.path, value)
	if not installed then
		restore(snap)
		spec.note = "could not install into getgenv()"
		return
	end
	local after = Runner.runTest(item.cat, item.test, cfg)
	restore(snap)

	spec.after = after.status
	spec.verified = after.status == "PASS" or after.status == "QUIRK"
	if not spec.verified and after.issues[1] then
		spec.note = "test still fails with it: " .. after.issues[1].msg
	end
end

-- The file a script maker pastes at the top of a script. Only usable shims go in; unverified ones are marked.
function Shim.render(shims, info)
	local out = {
		"-- KeysKeys compat shim for " .. tostring(info.executor),
		"-- generated " .. tostring(info.date) .. " by KeysKeys v" .. tostring(info.version),
		"-- Paste at the top of a script. [verified] = the KeysKeys test for that function passes with this patch.",
		"",
		(string.gsub(Shim.PRELUDE, "%s+$", "")),
		"",
	}
	local count = 0
	for _, spec in ipairs(shims) do
		if not spec.unusable then
			count += 1
			local tag = spec.verified and "[verified]" or (spec.verifiedBy and ("[checked: " .. spec.verifiedBy .. "]")
				or "[NOT verified]")
			table.insert(out, string.format("-- %s %s: %s", tag, spec.path, spec.why or ""))
			table.insert(out, Shim.line(spec))
			table.insert(out, "")
		end
	end
	if count == 0 then return nil end
	return table.concat(out, "\n"), count
end

return Shim
