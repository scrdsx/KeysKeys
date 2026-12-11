-- The `d` object a doctor gets. A doctor probes one broken/quirky/missing function deeper than the test did and
-- writes down what a script maker needs: which variants work (+), which do not (-), what to do instead (>), and
-- shims that patch it (see diag/shim.lua).
local Util = import("core/util")
local Env = import("core/env")

local Doctor = {}
Doctor.__index = Doctor

function Doctor.new(r)
	return setmetatable({ r = r, lines = {}, fixes = {}, shims = {} }, Doctor)
end

-- fn returns good[, detail]. Errors count as not good and the message becomes the detail.
function Doctor:check(label, fn, ...)
	local res = table.pack(pcall(fn, ...))
	local good = res[1] and res[2] and true or false
	local line = (good and "+ " or "- ") .. label
	if not res[1] then
		line ..= "  (threw: " .. Util.errstr(res[2]) .. ")"
	elseif res[3] ~= nil then
		line ..= "  (" .. tostring(res[3]) .. ")"
	end
	table.insert(self.lines, line)
	return good
end

function Doctor:line(text)
	table.insert(self.lines, "  " .. text)
end

function Doctor:fix(text)
	table.insert(self.fixes, text)
end

-- spec = { path = "crypt.base64encode", expr = "<Lua expression>", mode = "missing" | "override",
--          why = "...", verify = true (re-run the test with the shim installed), requires = { "paths" } }
function Doctor:shim(spec)
	spec.mode = spec.mode or "missing"
	if spec.verify == nil then spec.verify = true end
	table.insert(self.shims, spec)
end

function Doctor:get(path)
	return Env.get(path)
end

function Doctor:optional(name, aliases)
	return (Env.resolve(name, aliases))
end

-- true when any issue of the original test result contains `text`.
function Doctor:hasIssue(text)
	for _, issue in ipairs(self.r.issues) do
		if string.find(issue.msg, text, 1, true) then return true end
	end
	return false
end

function Doctor:isBroken()
	local s = self.r.status
	return s == "BUG" or s == "TIMEOUT" or s == "QUIRK"
end

function Doctor:isMissing()
	return self.r.status == "MISSING"
end

-- Result status of another test from this run ("PASS", "MISSING", ...), nil if it did not run.
function Doctor:statusOf(name)
	local all = self.allResults or {}
	for _, r in ipairs(all) do
		if r.name == name then return r.status end
	end
	return nil
end

function Doctor:works(name)
	local s = self:statusOf(name)
	return s == "PASS" or s == "QUIRK"
end

return Doctor
