-- Deeper probes for closure functions. Every function lives in a table so the compiler cannot inline it.
local Util = import("core/util")
local P = import("diag/polyfills")

local D = {}

D["newcclosure"] = function(d)
	local nc = d:get("newcclosure")
	if type(nc) ~= "function" then return end
	local iscclosure = d:get("iscclosure")
	local yieldOk, errorOk = true, true

	d:check("returns values", function() return nc(function() return 1, 2 end)() == 1 end)
	d:check("varargs with nils", function()
		local n = nc(function(...) return select("#", ...) end)(nil, nil, 3)
		return n == 3, "count " .. tostring(n)
	end)
	errorOk = d:check("string error reaches pcall", function()
		local ok, e = pcall(nc(function() error("kk", 0) end))
		return not ok and e == "kk", Util.fmt(e)
	end)
	d:check("table error object kept", function()
		local obj = {}
		local _, e = pcall(nc(function() error(obj) end))
		return rawequal(e, obj), Util.fmt(e)
	end)
	yieldOk = d:check("yield: task.wait()", function()
		local ok, v = pcall(nc(function() task.wait() return "y" end))
		return ok and v == "y", ok and Util.fmt(v) or Util.errstr(v)
	end) and yieldOk
	yieldOk = d:check("yield: coroutine.yield inside coroutine.wrap", function()
		local co = coroutine.wrap(nc(function() coroutine.yield(1) return 2 end))
		return co() == 1 and co() == 2
	end) and yieldOk
	yieldOk = d:check("yield: a yielding method (WaitForChild with timeout)", function()
		local f = Instance.new("Folder")
		local ok, v = pcall(nc(function() return f:WaitForChild("kk_none", 0.05) end))
		return ok and v == nil, ok and Util.fmt(v) or Util.errstr(v)
	end) and yieldOk
	if iscclosure then
		d:check("iscclosure() says C", function() return iscclosure(nc(function() end)) == true end)
	end
	d:check("debug.info(f, \"s\") says [C]", function()
		local s = debug.info(nc(function() end), "s")
		return s == "[C]", "source " .. Util.fmt(s)
	end)
	d:check("debug.info(f, \"l\") hides the line", function()
		local l = debug.info(nc(function() end), "l")
		return l == -1 or l == nil, "line " .. tostring(l)
	end)
	if not yieldOk then
		d:fix("do not yield inside a newcclosure (hooks included): start the slow part with task.spawn and return at once")
	end
	if not errorOk then
		d:fix("errors inside a newcclosure get mangled: pcall inside the wrapped function and return the result instead")
	end
end

D["hookfunction"] = function(d)
	local hook = d:get("hookfunction") or d:get("replaceclosure")
	if type(hook) ~= "function" then return end
	local nc = d:get("newcclosure")
	local fns = {}

	local lToL = d:check("Lua target, Lua hook", function()
		fns.a = function() return "orig" end
		hook(fns.a, function() return "hook" end)
		return fns.a() == "hook"
	end)
	d:check("returned original still callable", function()
		fns.b = function() return "orig" end
		local old = hook(fns.b, function() return "hook" end)
		return old() == "orig"
	end)
	d:check("hook calls the original through old (detour)", function()
		fns.c = function(x) return x * 2 end
		local old
		old = hook(fns.c, function(x) return old(x) + 1 end)
		return fns.c(5) == 11, "got " .. tostring(fns.c(5))
	end)
	d:check("target has more upvalues than the hook", function()
		local u1, u2
		u1, u2 = 1, 2
		fns.d = function() return u1 + u2 end
		hook(fns.d, function() return 0 end)
		return fns.d() == 0
	end)
	d:check("hook has upvalues the target lacks", function()
		local up
		up = 7
		fns.e = function() return 1 end
		hook(fns.e, function() return up end)
		return fns.e() == 7
	end)
	local cWrapped
	if nc then
		d:check("newcclosure target, Lua hook", function()
			fns.f = nc(function() return "orig" end)
			hook(fns.f, function() return "hook" end)
			return fns.f() == "hook"
		end)
		cWrapped = d:check("newcclosure target, newcclosure hook", function()
			fns.g = nc(function() return "orig" end)
			hook(fns.g, nc(function() return "hook" end))
			return fns.g() == "hook"
		end)
		d:check("Lua target, newcclosure hook", function()
			fns.h = function() return "orig" end
			hook(fns.h, nc(function() return "hook" end))
			return fns.h() == "hook"
		end)
	end
	d:check("hook can yield (task.wait inside)", function()
		fns.i = function() return "orig" end
		hook(fns.i, function() task.wait() return "hook" end)
		local ok, v = pcall(fns.i)
		return ok and v == "hook", ok and Util.fmt(v) or Util.errstr(v)
	end)
	if not lToL then
		d:fix("plain Lua -> Lua hooks fail: hook a newcclosure-wrapped target or use hookmetamethod for game calls")
	elseif cWrapped then
		d:fix("when hooking C functions, pass newcclosure(yourHook) as the hook")
	end
end

D["hookmetamethod"] = function(d)
	local hmm = d:get("hookmetamethod")
	if type(hmm) ~= "function" then return end
	local nc = d:get("newcclosure")
	local function target()
		local p = newproxy(true)
		local mt = getmetatable(p)
		mt.__index = function(_, k) return "orig_" .. tostring(k) end
		mt.__namecall = function() return "orig_call" end
		mt.__metatable = "locked"
		return p
	end
	local luaWorks = d:check("__index hook as a plain Lua function", function()
		local p = target()
		local old
		old = hmm(p, "__index", function(self, k) if k == "X" then return "hook" end return old(self, k) end)
		return p.X == "hook" and p.Y == "orig_Y"
	end)
	local ncWorks
	if nc then
		ncWorks = d:check("__index hook wrapped in newcclosure", function()
			local p = target()
			local old
			old = hmm(p, "__index", nc(function(self, k) if k == "X" then return "hook" end return old(self, k) end))
			return p.X == "hook" and p.Y == "orig_Y"
		end)
		d:check("__namecall hook wrapped in newcclosure", function()
			local p = target()
			hmm(p, "__namecall", nc(function() return "hook" end))
			return p:Anything() == "hook"
		end)
	end
	d:check("restoring by hooking the original back", function()
		local p = target()
		local old = hmm(p, "__index", function() return "hook" end)
		hmm(p, "__index", old)
		return p.X == "orig_X", "got " .. Util.fmt(p.X)
	end)
	if not luaWorks and ncWorks then
		d:fix("hooks only work wrapped in newcclosure: hookmetamethod(obj, mm, newcclosure(fn))")
	end
	d:fix("restoring a hook on game (hookmetamethod(game, \"__namecall\", old)) can break yielding calls like game:HttpGet on some executors; leave the hook in place and turn it into a pass-through instead")
end

D["loadstring"] = function(d)
	local ls = d:get("loadstring")
	if type(ls) ~= "function" then return end
	local snippets = {
		{ "if-expression", "local x = if true then 1 else 2 return x", 1 },
		{ "string interpolation", "local n = 2 return `kk{n}`", "kk2" },
		{ "compound assignment", "local x = 1 x += 2 return x", 3 },
		{ "type annotations", "local x: number = 4 return x", 4 },
		{ "generic function type", "local function id<T>(v: T): T return v end return id(5)", 5 },
		{ "continue", "local s = 0 for i = 1, 3 do if i == 2 then continue end s += i end return s", 4 },
		{ "floor division //", "return 7 // 2", 3 },
		{ "--!strict header", "--!strict\nreturn 6", 6 },
		{ "long chunk (20k lines)", string.rep("do local _ = 1 end\n", 20000) .. "return 7", 7 },
	}
	local failed = {}
	for _, s in ipairs(snippets) do
		local good = d:check("syntax: " .. s[1], function()
			local f, err = ls(s[2])
			if not f then return false, Util.errstr(err) end
			local v = f()
			return v == s[3], "got " .. Util.fmt(v)
		end)
		if not good then table.insert(failed, s[1]) end
	end
	local throws = false
	d:check("syntax error returns nil, message (not an error)", function()
		local ok, f = pcall(ls, "return +")
		throws = not ok
		return ok and f == nil
	end)
	d:check("chunk env is getgenv()", function()
		local f = ls("return getfenv(1)")
		local g = d:get("getgenv")
		return g and rawequal(f(), g()), "different table"
	end)
	if #failed > 0 then
		d:fix("this loadstring rejects: " .. table.concat(failed, ", ") .. " - write plain Lua 5.1 style for those")
	end
	if throws then
		d:fix("wrap loadstring in pcall: syntax errors throw instead of returning nil, err")
		d:shim({ path = "loadstring", expr = P.loadstringSafe, mode = "override",
			why = "syntax errors throw instead of returning nil, err" })
	end
end

D["checkcaller"] = function(d)
	local cc = d:get("checkcaller")
	if type(cc) ~= "function" then return end
	d:check("main executor thread", function() return cc() == true end)
	for _, how in ipairs({ "spawn", "defer" }) do
		d:check("inside task." .. how, function()
			local v
			task[how](function() v = cc() end)
			local t0 = Util.now()
			while v == nil and Util.now() - t0 < 1 do task.wait() end
			return v == true, tostring(v)
		end)
	end
	d:fix("if checkcaller is false in spawned threads, capture checkcaller() before task.spawn and pass it in")
end

return D
