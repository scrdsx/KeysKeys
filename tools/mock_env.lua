-- Fake executor for `python build.py --test`. Runs the bundle in the plain Luau CLI to check the HARNESS
-- (runner, timeouts, skip/missing/bug paths, report, clipboard output). It says nothing about a real executor.
-- There is no `game` here, so every test that touches Roblox APIs crashes and shows up as a BUG; that is expected.

local clock = 0
local queue = {}

task = {}
function task.spawn(f, ...)
	local co = type(f) == "thread" and f or coroutine.create(f)
	local ok, err = coroutine.resume(co, ...)
	if not ok then print("[mock] thread error: " .. tostring(err)) end
	return co
end
function task.defer(f, ...)
	local co = type(f) == "thread" and f or coroutine.create(f)
	table.insert(queue, { co = co, at = clock, args = table.pack(...) })
	return co
end
function task.delay(d, f, ...)
	local co = coroutine.create(f)
	table.insert(queue, { co = co, at = clock + (d or 0), args = table.pack(...) })
	return co
end
function task.wait(d)
	table.insert(queue, { co = coroutine.running(), at = clock + (d or 1 / 60), args = { n = 0 } })
	coroutine.yield()
	return d or 1 / 60
end
function task.cancel(co)
	for i = #queue, 1, -1 do
		if queue[i].co == co then table.remove(queue, i) end
	end
	pcall(coroutine.close, co)
end
tick = function() return clock end
warn = function(...) print("[warn]", ...) end

-- A few fake executor functions: some right, some deliberately wrong, one that hangs.
local genv = setmetatable({}, { __index = _G })
getgenv = function() return genv end
identifyexecutor = function() return "MockExec", "0.0" end
checkcaller = function() return true end
getthreadidentity = function() return 8 end
iscclosure = function(f) return debug.info(f, "s") == "[C]" end
islclosure = function(f) return debug.info(f, "s") ~= "[C]" end
newcclosure = function(f) return function(...) return f(...) end end -- wrong on purpose: stays a Lua closure
isreadonly = table.isfrozen
getcallingscript = function() while true do task.wait() end end -- hangs on purpose: TIMEOUT path
getreg = function() return {} end -- found through the alias
crypt = { base64encode = function() return "wrong" end } -- broken on purpose: override shim path
-- crypt.base64decode left out on purpose: missing-shim path
consoleprint = function() end -- alias-only path (rconsoleprint)
local clipboard
setclipboard = function(text) clipboard = text end

--[[KEYSKEYS_BUNDLE]]

local finished, result = false, nil
task.spawn(function()
	local ok, ret = pcall(__bundle)
	if not ok then print("MOCK FAILED: bundle threw: " .. tostring(ret)) end
	result = ret
	finished = true
end)

local steps = 0
while not finished do
	steps += 1
	if steps > 100000 then
		print("MOCK FAILED: scheduler did not finish")
		break
	end
	clock += 1 / 60
	local due = {}
	for i = #queue, 1, -1 do
		if queue[i].at <= clock then
			table.insert(due, 1, table.remove(queue, i))
		end
	end
	for _, item in ipairs(due) do
		if coroutine.status(item.co) == "suspended" then
			local ok, err = coroutine.resume(item.co, table.unpack(item.args, 1, item.args.n))
			if not ok then print("[mock] thread error: " .. tostring(err)) end
		end
	end
end

print("---- clipboard ----")
print(clipboard or "MOCK FAILED: nothing was copied")
if type(result) ~= "string" then print("MOCK FAILED: bundle did not return the report") end
