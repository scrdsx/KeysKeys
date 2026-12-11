-- Functions live in tables (fns.x) so the compiler can never inline them away from a hook.
local def = import("core/def")
local Util = import("core/util")

return def.category("Closures", function(test)
	test("checkcaller", {}, function(t, checkcaller)
		t:eq(checkcaller(), true, "checkcaller() on the executor thread")
	end)

	test("iscclosure", {}, function(t, iscclosure)
		t:eq(iscclosure(print), true, "iscclosure(print)")
		t:eq(iscclosure(function() end), false, "iscclosure(lua function)")
		t:eq(iscclosure(game.GetService), true, "iscclosure(game.GetService)")
	end)

	test("islclosure", {}, function(t, islclosure)
		t:eq(islclosure(print), false, "islclosure(print)")
		t:eq(islclosure(function() end), true, "islclosure(lua function)")
	end)

	test("isexecutorclosure", { "checkclosure", "isourclosure" }, function(t, isexecutorclosure)
		t:eq(isexecutorclosure(function() end), true, "own Lua function")
		t:eq(isexecutorclosure(print), false, "print")
		t:eq(isexecutorclosure(isexecutorclosure), true, "isexecutorclosure itself")
		local nc = t:optional("newcclosure")
		if nc then t:eq(isexecutorclosure(nc(function() end)), true, "own newcclosure") end
		local getrenv = t:optional("getrenv")
		if getrenv then
			local ok, renv = pcall(getrenv)
			if ok and type(renv) == "table" and type(renv.require) == "function" then
				t:eq(isexecutorclosure(renv.require), false, "getrenv().require")
			end
		end
	end)

	test("newcclosure", {}, function(t, newcclosure)
		local fns = {}
		fns.lua = function(...) return select("#", ...), ... end
		local c = newcclosure(fns.lua)
		t:must(type(c) == "function", "did not return a function")
		t:ok(c ~= fns.lua, "returned the same function")
		local iscclosure = t:optional("iscclosure")
		if iscclosure then t:eq(iscclosure(c), true, "iscclosure(newcclosure(f))") end

		local n, a, b, z = c(1, nil, 3)
		t:eq(n, 3, "vararg count with a nil in the middle")
		t:ok(a == 1 and b == nil and z == 3, "vararg values passed through")
		local many = { c(table.unpack({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20 })) }
		t:eq(many[1], 20, "20 arguments")
		t:eq(many[21], 20, "20th return value")

		local ok, err = pcall(newcclosure(function() error("kk_err_marker", 0) end))
		t:eq(ok, false, "error inside propagates to pcall")
		t:ok(tostring(err):find("kk_err_marker", 1, true) ~= nil, "error message lost: " .. Util.fmt(err))

		local errTable = {}
		local _, err2 = pcall(newcclosure(function() error(errTable) end))
		t:soft(rawequal(err2, errTable), "error objects (tables) are not passed through: got " .. Util.fmt(err2))

		local yielder = newcclosure(function()
			task.wait()
			return "yielded"
		end)
		local yok, yres = pcall(yielder)
		t:ok(yok and yres == "yielded", "cannot yield (task.wait inside newcclosure): " .. Util.fmt(yres))

		local nested = newcclosure(newcclosure(function() return "nested" end))
		t:eq(nested(), "nested", "newcclosure(newcclosure(f))")

		local wrappedC = newcclosure(string.upper)
		t:eq(wrappedC("kk"), "KK", "wrapping a C function")
	end)

	test("loadstring", {}, function(t, loadstring)
		local f = loadstring("return 1 + 1")
		t:must(type(f) == "function", "loadstring(valid) returned " .. Util.fmt(f))
		t:eq(f(), 2, "loadstring(\"return 1 + 1\")()")

		local ok, bad, msg = pcall(loadstring, "return +")
		t:ok(ok, "loadstring(syntax error) threw instead of returning nil, err")
		if ok then
			t:eq(bad, nil, "loadstring(syntax error) first return")
			t:type(msg, "string", "loadstring(syntax error) error message")
		end

		local named = loadstring("error('kk', 1)", "=KKChunk")
		if type(named) == "function" then
			local _, e = pcall(named)
			t:soft(tostring(e):find("KKChunk", 1, true) ~= nil, "chunkname argument ignored, error was " .. Util.fmt(e))
		end

		local multi = loadstring("local a, b = ... return a + b")
		t:eq(multi and multi(2, 3), 5, "arguments via ...")

		local okBc, bcFn = pcall(loadstring, "\27LuaQ\0\1\4")
		t:soft(not (okBc and type(bcFn) == "function"), "accepts a raw bytecode string as code")
		local lambda = loadstring("return function() return 'inner' end")
		t:eq(lambda and lambda()(), "inner", "chunk returning a closure")
	end)

	test("hookfunction", { "replaceclosure", "hookfunc", "detour_function" }, function(t, hookfunction)
		local fns = {}
		fns.target = function(x) return "orig" .. tostring(x) end
		local old = hookfunction(fns.target, function(x) return "hook" .. tostring(x) end)
		t:eq(fns.target(1), "hook1", "hooked Lua function result")
		t:type(old, "function", "returned original")
		if type(old) == "function" then
			t:eq(old(2), "orig2", "calling the returned original")
		end

		local u1, u2, u3
		u1, u2, u3 = 1, 2, 3 -- assigned after declaring so they are real upvalues, not folded constants
		fns.manyUps = function() return u1 + u2 + u3 end
		hookfunction(fns.manyUps, function() return 0 end)
		t:eq(fns.manyUps(), 0, "target with 3 upvalues, hook with 0")

		local x
		x = 10
		fns.noUps = function() return 1 end
		hookfunction(fns.noUps, function() return x end)
		t:eq(fns.noUps(), 10, "target with 0 upvalues, hook with 1")

		local nc = t:optional("newcclosure")
		if nc then
			fns.c = nc(function() return "corig" end)
			local cold = hookfunction(fns.c, function() return "chook" end)
			t:eq(fns.c(), "chook", "C closure target, Lua hook")
			t:eq(type(cold) == "function" and cold() or nil, "corig", "C closure target, calling original")

			fns.l2 = function() return 1 end
			hookfunction(fns.l2, nc(function() return 2 end))
			t:eq(fns.l2(), 2, "Lua target, C closure hook")
		end

		fns.twice = function() return "a" end
		hookfunction(fns.twice, function() return "b" end)
		local second = hookfunction(fns.twice, function() return "c" end)
		t:eq(fns.twice(), "c", "hooking the same function twice")
		t:eq(type(second) == "function" and second() or nil, "b", "second hook returns the first hook as original")
	end)

	test("restorefunction", { "restoreclosure" }, function(t, restorefunction)
		local hookfunction = t:need("hookfunction", { "replaceclosure" })
		local fns = {}
		fns.f = function() return "orig" end
		hookfunction(fns.f, function() return "hook" end)
		t:call("restorefunction(hooked)", restorefunction, fns.f)
		t:eq(fns.f(), "orig", "after restorefunction")
		t:soft(not pcall(restorefunction, function() end), "restorefunction on a never-hooked function did not error")
	end)

	test("clonefunction", { "clonefunc" }, function(t, clonefunction)
		local fns = {}
		fns.f = function() return "kk" end
		local c = clonefunction(fns.f)
		t:must(type(c) == "function", "did not return a function")
		t:ok(c ~= fns.f, "clone is the same function")
		t:eq(c(), "kk", "clone result")
		local hookfunction = t:optional("hookfunction", { "replaceclosure" })
		if hookfunction then
			hookfunction(fns.f, function() return "hooked" end)
			t:eq(c(), "kk", "clone changed after hooking the original")
		end
		local cprint = clonefunction(print)
		t:ok(type(cprint) == "function" and cprint ~= print, "clone of a C function")
	end)

	test("getfunctionhash", {}, function(t, getfunctionhash)
		local fns = {}
		fns.a = function() return 1 end
		fns.b = function() return 2 end
		local ha = getfunctionhash(fns.a)
		t:must(type(ha) == "string", "returned " .. Util.fmt(ha))
		t:ok(Util.isHex(ha), "not a hex string: " .. Util.fmt(ha))
		t:soft(#ha == 96, "length " .. #ha .. " (UNC says SHA384, 96 hex chars)")
		t:eq(getfunctionhash(fns.a), ha, "same function, same hash")
		t:ok(getfunctionhash(fns.b) ~= ha, "different functions give the same hash")
		t:soft(not pcall(getfunctionhash, print), "getfunctionhash(print) did not error (UNC: C closures have no bytecode to hash)")
	end)

	test("getcallingscript", {}, function(t, getcallingscript)
		local ok, s = pcall(getcallingscript)
		t:ok(ok, "threw on the executor thread: " .. Util.errstr(s))
		t:ok(s == nil or typeof(s) == "Instance", "returned " .. Util.fmt(s))
	end)
end)
