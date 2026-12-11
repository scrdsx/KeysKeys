-- Things executor bug trackers actually get reports about that UNC/sUNC never test: capabilities in other thread
-- contexts, process id, fflags, trampolines. Tests marked optional are not UNC: missing = N/A, not a fail.
-- Tests marked hazard can freeze or crash the game on a buggy executor and only run with Hazards = true.
local def = import("core/def")
local Util = import("core/util")

-- Privileged reads/writes an identity-8 executor thread should be allowed to do.
local function privilegedProbes()
	return {
		{ "CoreGui:GetChildren()", function() return type(game:GetService("CoreGui"):GetChildren()) == "table" end },
		{ "CorePackages:GetChildren()", function() return type(game:GetService("CorePackages"):GetChildren()) == "table" end },
		{ "parent a ScreenGui to CoreGui", function()
			local g = Instance.new("ScreenGui")
			g.Name = "KKCapProbe"
			g.Parent = game:GetService("CoreGui")
			g:Destroy()
			return true
		end },
		{ "Stats:GetTotalMemoryUsageMb()", function() return type(game:GetService("Stats"):GetTotalMemoryUsageMb()) == "number" end },
		{ "GetService(\"VirtualInputManager\")", function() return game:GetService("VirtualInputManager") ~= nil end },
	}
end

-- Runs fn in each kind of thread a script ends up in. callback = a game signal handler (RunService.Heartbeat).
local CONTEXTS = { "main", "task.spawn", "task.defer", "coroutine.wrap", "signal callback" }

local function inContext(t, ctx, fn)
	if ctx == "main" then return pcall(fn) end
	local res
	local function run() res = table.pack(pcall(fn)) end
	if ctx == "task.spawn" then
		task.spawn(run)
	elseif ctx == "task.defer" then
		task.defer(run)
	elseif ctx == "coroutine.wrap" then
		coroutine.wrap(run)()
	else
		game:GetService("RunService").Heartbeat:Once(run)
	end
	t:waitFor(function() return res ~= nil end, 2)
	if not res then return false, "never ran" end
	return table.unpack(res, 1, res.n)
end

return def.category("Extended", function(test)
	test("capabilities", nil, function(t)
		local getid = t:optional("getthreadidentity", { "getidentity", "getthreadcontext" })
		local mainId = getid and getid()
		local failures = 0
		for _, ctx in ipairs(CONTEXTS) do
			if getid and ctx ~= "main" then
				local ok, id = inContext(t, ctx, getid)
				if ok then t:eq(id, mainId, "identity in " .. ctx) end
			end
			for _, probe in ipairs(privilegedProbes()) do
				local ok, res = inContext(t, ctx, probe[2])
				if not (ok and res) then
					failures += 1
					local why = ok and "returned " .. Util.fmt(res) or Util.errstr(res)
					local tag = string.find(string.lower(why), "capabilit", 1, true) and " [lacking capability]" or ""
					t:ok(false, string.format("%s in %s%s: %s", probe[1], ctx, tag, why))
				end
			end
		end
		if failures == 0 then t:note("all privileged probes pass in " .. table.concat(CONTEXTS, ", ")) end
	end, { builtin = true, timeout = 20 })

	test("getprocessid", { "getprocessidentifier", "getpid" }, function(t, getpid)
		local id = getpid()
		t:ok(type(id) == "number" and id > 0, "returned " .. Util.fmt(id))
	end, { optional = true })

	test("getfflag", {}, function(t, getfflag)
		-- An unknown flag is exactly what freezes some executors, so this one only runs with Hazards = true.
		local ok, v = pcall(getfflag, "KeysKeysNotARealFlag" .. tostring(math.random(1e6, 9e6)))
		t:note("unknown flag: " .. (ok and ("returned " .. Util.fmt(v)) or ("errored: " .. Util.errstr(v))) .. " (did not hang)")
	end, { optional = true, hazard = "an unknown flag freezes some executors", timeout = 8 })

	test("setfflag", {}, nil, { optional = true, existsOnly = "changes client flags" })

	test("hookfunction trampoline", { "replaceclosure" }, function(t, hookfunction)
		local fns = {}
		fns.f = function(x) return x end
		local old
		old = hookfunction(fns.f, function(x) return old(x) + 1 end)
		t:eq(fns.f(1), 2, "hook calling the trampoline")
		local okLoop = pcall(function() for i = 1, 10000 do fns.f(i) end end)
		t:ok(okLoop, "10000 calls through the trampoline")
		local fromThread
		task.spawn(function() fromThread = old(5) end)
		t:waitFor(function() return fromThread ~= nil end, 1)
		t:eq(fromThread, 5, "trampoline called from another thread")
		local okDeep, depth = pcall(function()
			fns.r = function(n) if n == 0 then return 0 end return fns.r(n - 1) + 1 end
			local oldR
			oldR = hookfunction(fns.r, function(n) return oldR(n) end)
			return fns.r(150)
		end)
		t:ok(okDeep and depth == 150, "recursion 150 deep through a hooked function: " .. (okDeep and tostring(depth) or Util.errstr(depth)))
		local nc = t:optional("newcclosure")
		if nc then
			fns.c = nc(function(x) return x end)
			local oldC
			oldC = hookfunction(fns.c, nc(function(x) return oldC(x) * 2 end))
			t:eq(fns.c(4), 8, "C closure trampoline")
		end
		local restore = t:optional("restorefunction", { "restoreclosure" })
		if restore then
			restore(fns.f)
			local okAfter, v = pcall(old, 7)
			t:ok(okAfter and v == 7, "calling the trampoline after restorefunction: " .. (okAfter and Util.fmt(v) or Util.errstr(v)))
		end
	end, { lookup = "hookfunction", hazard = "crashes the game on executors with broken trampolines" })
end)
