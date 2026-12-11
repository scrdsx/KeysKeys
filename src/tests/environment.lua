-- Is the script environment itself sane? Broken envs (missing Luau libs, leaking getgenv) break every script.
local def = import("core/def")
local Env = import("core/env")

return def.category("Environment", function(test)
	test("luau stdlib", nil, function(t)
		local paths = {
			"string.pack", "string.unpack", "string.split", "table.clone", "table.freeze", "table.isfrozen",
			"table.find", "table.create", "table.move", "table.pack", "table.unpack", "coroutine.close",
			"coroutine.isyieldable", "math.clamp", "math.noise", "math.round", "bit32.band", "bit32.bxor",
			"utf8.char", "utf8.codepoint", "buffer.create", "buffer.readu32", "buffer.tostring", "debug.traceback",
			"debug.info", "task.spawn", "task.defer", "task.delay", "task.wait", "task.cancel", "os.clock", "os.date",
			"typeof", "getfenv", "setfenv", "newproxy", "rawlen", "select", "xpcall",
		}
		for _, p in ipairs(paths) do
			t:ok(Env.get(p) ~= nil, p .. " is missing from the script environment")
		end
		t:eq(string.format("%d", 7), "7", "string.format")
		t:eq(select("#", table.unpack(table.pack(1, nil, 3), 1, 3)), 3, "table.pack/unpack with nil hole")
	end, { builtin = true })

	test("roblox globals", nil, function(t)
		for _, name in ipairs({ "game", "workspace", "Instance", "Vector3", "CFrame", "Color3", "UDim2", "Enum", "task", "Random", "tick", "time", "wait", "spawn", "delay" }) do
			t:ok(Env.get(name) ~= nil, name .. " is missing from the script environment")
		end
		t:eq(typeof(game), "Instance", "typeof(game)")
		local ok, ws = t:call("game:GetService(\"Workspace\")", function() return game:GetService("Workspace") end)
		if ok then t:ok(rawequal(ws, workspace), "workspace global is the Workspace service") end
	end, { builtin = true })

	test("yielding namecall", nil, function(t)
		local probe = import("core/probe")
		local ok, why = probe.yieldingNamecall()
		t:ok(ok, "a yielding method call returns the wrong value before any test ran: " .. tostring(why))
	end, { builtin = true })

	test("getgenv isolation", nil, function(t)
		local getgenv = t:need("getgenv")
		local g = getgenv()
		t:must(type(g) == "table", "getgenv() returned " .. typeof(g))
		g.__KK_SHARED = "kk"
		t:cleanup(function() g.__KK_SHARED = nil end)
		local fromChunk = loadstring and loadstring("return __KK_SHARED")
		if fromChunk then
			local ok, v = pcall(fromChunk)
			t:ok(ok and v == "kk", "a value set in getgenv() is not visible to a new loadstring chunk")
		end
		local getrenv = t:optional("getrenv")
		if getrenv then
			local ok, renv = pcall(getrenv)
			if ok and type(renv) == "table" then
				t:ok(rawget(renv, "__KK_SHARED") == nil, "getgenv() writes leak into getrenv() (game scripts can see executor globals)")
				t:ok(not rawequal(renv, g), "getgenv() and getrenv() are the same table")
			end
		end
	end, { builtin = true })

	test("thread is executor", nil, function(t)
		local checkcaller = t:optional("checkcaller")
		if checkcaller then
			local results = {}
			local done = false
			task.spawn(function() results.spawn = checkcaller(); done = true end)
			t:waitFor(function() return done end)
			t:eq(results.spawn, true, "checkcaller() inside task.spawn from the executor")
			done = false
			task.defer(function() results.defer = checkcaller(); done = true end)
			t:waitFor(function() return done end)
			t:eq(results.defer, true, "checkcaller() inside task.defer from the executor")
			done = false
			local co = coroutine.wrap(function() results.co = checkcaller(); done = true end)
			co()
			t:eq(results.co, true, "checkcaller() inside coroutine.wrap")
		end
		local getid = t:optional("getthreadidentity", { "getidentity", "getthreadcontext" })
		if getid then
			local ok, id = pcall(getid)
			if ok then
				t:soft(type(id) == "number" and id >= 3, "thread identity is " .. tostring(id) .. " (most executors run at 3 or higher)")
				local inner
				task.spawn(function() inner = getid() end)
				t:waitFor(function() return inner ~= nil end)
				t:eq(inner, id, "identity inside task.spawn (spawned threads lose the executor identity)")
			end
		end
	end, { builtin = true })
end)
