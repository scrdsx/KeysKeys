-- The `t` object every test gets. Checks are non-fatal: a failed check records an issue and the test keeps going,
-- so one run lists every problem with a function instead of stopping at the first.
--   bug   = the function exists but does the wrong thing
--   quirk = works, but differs from what most executors / the UNC docs do (does not fail the test)
local Util = import("core/util")
local Env = import("core/env")

local Checks = {}
Checks.__index = Checks

function Checks.new(record)
	return setmetatable({ r = record, cleanups = {} }, Checks)
end

function Checks:issue(severity, msg)
	table.insert(self.r.issues, { sev = severity, msg = msg })
end

function Checks:ok(cond, msg)
	if not cond then self:issue("bug", msg) end
	return cond and true or false
end

function Checks:soft(cond, msg)
	if not cond then self:issue("quirk", msg) end
	return cond and true or false
end

function Checks:eq(got, want, what, quirk)
	if rawequal(got, want) or got == want then return true end
	self:issue(quirk and "quirk" or "bug", string.format("%s: expected %s, got %s", what, Util.fmt(want), Util.fmt(got)))
	return false
end

function Checks:type(v, ty, what)
	local actual = Util.typeOf(v)
	if actual == ty then return true end
	self:issue("bug", string.format("%s: expected a %s, got %s", what, ty, Util.fmt(v)))
	return false
end

-- Records a bug and ends the test (use when later checks would only cascade).
function Checks:must(cond, msg)
	if not cond then
		self:issue("bug", msg)
		error({ kk = "abort" }, 0)
	end
	return cond
end

-- pcall that records a bug when fn throws. Returns ok, results...
function Checks:call(what, fn, ...)
	local res = table.pack(pcall(fn, ...))
	if not res[1] then
		self:issue("bug", string.format("%s threw: %s", what, Util.errstr(res[2])))
	end
	return table.unpack(res, 1, res.n)
end

function Checks:throws(what, fn, ...)
	local ok = pcall(fn, ...)
	if ok then self:issue("bug", what .. ": expected an error, none was thrown") end
	return not ok
end

-- Same, but a missing error is only a quirk (executors disagree on erroring vs returning nil).
function Checks:softThrows(what, fn, ...)
	local ok = pcall(fn, ...)
	if ok then self:issue("quirk", what .. ": did not error") end
	return not ok
end

-- Another function this test depends on; skips the test when it is missing.
function Checks:need(name, aliases)
	local f = Env.resolve(name, aliases)
	if f == nil then
		error({ kk = "skip", reason = "needs " .. name }, 0)
	end
	return f
end

function Checks:optional(name, aliases)
	return (Env.resolve(name, aliases))
end

function Checks:skip(reason)
	error({ kk = "skip", reason = reason }, 0)
end

function Checks:note(msg)
	table.insert(self.r.notes, msg)
end

-- A line for the INFO section at the end of the report (executor facts worth knowing, not pass/fail).
function Checks:info(line)
	self.r.extraInfo = self.r.extraInfo or {}
	table.insert(self.r.extraInfo, line)
end

-- Runs after the test even when it errors or times out.
function Checks:cleanup(fn)
	table.insert(self.cleanups, fn)
end

function Checks:waitFor(cond, timeout)
	local start = Util.now()
	while true do
		local ok, v = pcall(cond)
		if ok and v then return true end
		if Util.now() - start > (timeout or 2) then return false end
		task.wait()
	end
end

-- Wraps a hook in newcclosure when the executor has it (some executors crash on Lua metamethod hooks).
function Checks:cwrap(f)
	local nc = Env.resolve("newcclosure")
	if nc then
		local ok, wrapped = pcall(nc, f)
		if ok and type(wrapped) == "function" then return wrapped end
	end
	return f
end

return Checks
