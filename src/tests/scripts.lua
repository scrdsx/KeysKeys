local def = import("core/def")
local Util = import("core/util")

local function needScript(t)
	local s = Util.findLocalScript()
	if not s then t:skip("no LocalScript found on the client") end
	return s
end

local function allOfClass(t, list, classes, what)
	if type(list) ~= "table" then return end
	local bad = 0
	for _, v in pairs(list) do
		local ok = typeof(v) == "Instance"
		if ok then
			ok = false
			for _, c in ipairs(classes) do
				if v:IsA(c) then ok = true break end
			end
		end
		if not ok then bad += 1 end
	end
	t:ok(bad == 0, string.format("%s: %d entries are not %s", what, bad, table.concat(classes, "/")))
end

return def.category("Scripts", function(test)
	test("getgenv", {}, function(t, getgenv)
		local g = getgenv()
		t:must(type(g) == "table", "returned " .. Util.fmt(g))
		t:ok(rawequal(getgenv(), g), "returns a different table each call")
		g.__KK_G = 1
		t:cleanup(function() g.__KK_G = nil end)
		t:eq(__KK_G, 1, "value set in getgenv() visible as a global")
	end)

	test("getrenv", {}, function(t, getrenv)
		local r = getrenv()
		t:must(type(r) == "table", "returned " .. Util.fmt(r))
		t:ok(r.game == game, "getrenv().game is not game")
		t:ok(not rawequal(r._G, _G), "getrenv()._G is the executor _G")
		t:ok(type(r.require) == "function", "getrenv().require missing")
	end)

	test("getgc", { "get_gc_objects" }, function(t, getgc)
		local marker = { kk = true }
		local function markerFn() return marker end
		local withTables = getgc(true)
		t:must(type(withTables) == "table", "getgc(true) returned " .. Util.fmt(withTables))
		t:ok(Util.contains(withTables, marker), "getgc(true) does not include a live table")
		t:ok(Util.contains(withTables, markerFn), "getgc(true) does not include a live function")
		local fnsOnly = getgc()
		t:ok(type(fnsOnly) == "table" and Util.contains(fnsOnly, markerFn), "getgc() does not include a live function")
		t:soft(not Util.contains(fnsOnly, marker), "getgc() without true also returns tables")
	end)

	test("getloadedmodules", { "get_loaded_modules" }, function(t, getloadedmodules)
		local list = getloadedmodules()
		t:must(type(list) == "table", "returned " .. Util.fmt(list))
		allOfClass(t, list, { "ModuleScript" }, "getloadedmodules()")
		t:soft(#list > 0, "returned an empty list")
	end)

	test("getrunningscripts", {}, function(t, getrunningscripts)
		local list = getrunningscripts()
		t:must(type(list) == "table", "returned " .. Util.fmt(list))
		allOfClass(t, list, { "LocalScript", "ModuleScript", "Script" }, "getrunningscripts()")
		t:soft(#list > 0, "returned an empty list")
	end)

	test("getscripts", {}, function(t, getscripts)
		local list = getscripts()
		t:must(type(list) == "table", "returned " .. Util.fmt(list))
		allOfClass(t, list, { "LocalScript", "ModuleScript", "Script" }, "getscripts()")
		t:soft(#list > 0, "returned an empty list")
	end)

	test("getscriptbytecode", { "dumpstring" }, function(t, getscriptbytecode)
		local s = needScript(t)
		local bc = getscriptbytecode(s)
		t:type(bc, "string", "bytecode of " .. s:GetFullName())
		if type(bc) == "string" then t:ok(#bc > 0, "empty bytecode") end
		local empty = Instance.new("LocalScript")
		local ok, v = pcall(getscriptbytecode, empty)
		t:soft(ok and (v == nil or v == ""), "script without bytecode: " .. (ok and Util.fmt(v) or ("threw " .. Util.errstr(v))))
	end)

	test("getscripthash", {}, function(t, getscripthash)
		local s = needScript(t)
		local h = getscripthash(s)
		t:must(type(h) == "string", "returned " .. Util.fmt(h))
		t:ok(Util.isHex(h), "not a hex string: " .. Util.fmt(h))
		t:soft(#h == 96, "length " .. #h .. " (UNC says SHA384, 96 hex chars)")
		t:eq(getscripthash(s), h, "same script, same hash")
	end)

	test("getscriptclosure", { "getscriptfunction" }, function(t, getscriptclosure)
		local s = needScript(t)
		local f = getscriptclosure(s)
		t:type(f, "function", "closure of " .. s:GetFullName())
	end)

	test("getsenv", {}, function(t, getsenv)
		local s = needScript(t)
		local ok, env = pcall(getsenv, s)
		t:ok(ok, "getsenv(running LocalScript) threw: " .. Util.errstr(env))
		if ok then
			t:type(env, "table", "env of " .. s:GetFullName())
			if type(env) == "table" then t:soft(rawequal(env.script, s), "env.script is not the script") end
		end
		local notRunning = Instance.new("LocalScript")
		t:softThrows("getsenv(script that is not running)", getsenv, notRunning)
	end)

	test("getthreadidentity", { "getidentity", "getthreadcontext" }, function(t, getthreadidentity)
		local id = getthreadidentity()
		t:type(id, "number", "getthreadidentity()")
	end)

	test("setthreadidentity", { "setidentity", "setthreadcontext" }, function(t, setthreadidentity)
		local get = t:need("getthreadidentity", { "getidentity", "getthreadcontext" })
		local old = get()
		t:cleanup(function() setthreadidentity(old) end)
		setthreadidentity(3)
		t:eq(get(), 3, "identity after setthreadidentity(3)")
		setthreadidentity(old)
		t:eq(get(), old, "identity after restoring")
	end)
end)
