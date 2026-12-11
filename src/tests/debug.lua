-- Constant/stack order depends on the compiler, so these look for values anywhere in the returned table
-- instead of at a fixed index, and report the real layout when it is not there.
local def = import("core/def")
local Util = import("core/util")

local function listValues(tbl)
	if type(tbl) ~= "table" then return Util.fmt(tbl) end
	local parts = {}
	for i = 1, math.min(#tbl, 12) do
		table.insert(parts, Util.fmt(tbl[i]))
	end
	return "{" .. table.concat(parts, ", ") .. (#tbl > 12 and ", ..." or "") .. "}"
end

-- A local that is never reassigned is a compile-time constant in Luau and is NOT captured as an upvalue,
-- so every upvalue in these tests is assigned after it is declared.
-- type(), not typeof(): executors give proto userdata their own typeof name (Madium: "ProtoProxy").
local function isProto(v)
	local ty = type(v)
	return ty == "function" or ty == "userdata"
end

local function indexOf(tbl, value)
	if type(tbl) ~= "table" then return nil end
	for i, v in pairs(tbl) do
		if v == value then return i end
	end
	return nil
end

return def.category("Debug", function(test)
	test("debug.getconstants", { "getconstants" }, function(t, getconstants)
		local fns = {}
		fns.f = function() return "KK_CONST", 4242.5 end
		local consts = getconstants(fns.f)
		t:must(type(consts) == "table", "returned " .. Util.fmt(consts))
		t:ok(indexOf(consts, "KK_CONST") ~= nil, "string constant missing, got " .. listValues(consts))
		t:ok(indexOf(consts, 4242.5) ~= nil, "number constant missing, got " .. listValues(consts))
		t:softThrows("getconstants(print)", getconstants, print)
	end)

	test("debug.getconstant", { "getconstant" }, function(t, getconstant)
		local getconstants = t:need("debug.getconstants", { "getconstants" })
		local fns = {}
		fns.f = function() return "KK_ONE" end
		local idx = indexOf(getconstants(fns.f), "KK_ONE")
		t:must(idx ~= nil, "could not find the test constant through getconstants")
		t:eq(getconstant(fns.f, idx), "KK_ONE", "getconstant at the index getconstants reported")
	end)

	test("debug.setconstant", { "setconstant" }, function(t, setconstant)
		local getconstants = t:need("debug.getconstants", { "getconstants" })
		local fns = {}
		fns.f = function() return "KK_BEFORE" end
		local idx = indexOf(getconstants(fns.f), "KK_BEFORE")
		t:must(idx ~= nil, "could not find the test constant through getconstants")
		setconstant(fns.f, idx, "KK_AFTER")
		t:eq(fns.f(), "KK_AFTER", "function result after setconstant")
	end)

	test("debug.getupvalues", { "getupvalues" }, function(t, getupvalues)
		local up1, up2
		up1, up2 = "KK_UP", 77
		local fns = {}
		fns.f = function() return up1, up2 end
		local ups = getupvalues(fns.f)
		t:must(type(ups) == "table", "returned " .. Util.fmt(ups))
		t:ok(indexOf(ups, "KK_UP") ~= nil and indexOf(ups, 77) ~= nil, "upvalues missing, got " .. listValues(ups))
		local empty = getupvalues(function() return 1 end)
		t:ok(type(empty) == "table" and next(empty) == nil, "function with no upvalues gave " .. Util.fmt(empty))
	end)

	test("debug.getupvalue", { "getupvalue" }, function(t, getupvalue)
		local up
		up = "KK_UP1"
		local fns = {}
		fns.f = function() return up end
		t:eq(getupvalue(fns.f, 1), "KK_UP1", "getupvalue(f, 1)")
		t:softThrows("getupvalue(f, 99) out of range", getupvalue, fns.f, 99)
	end)

	test("debug.setupvalue", { "setupvalue" }, function(t, setupvalue)
		local up
		up = "KK_OLD"
		local fns = {}
		fns.f = function() return up end
		setupvalue(fns.f, 1, "KK_NEW")
		t:eq(fns.f(), "KK_NEW", "function result after setupvalue")
		t:eq(up, "KK_NEW", "shared upvalue changed in the outer scope")
	end)

	test("debug.getinfo", { "getinfo" }, function(t, getinfo)
		local fns = {}
		fns.f = function(a, b, ...) return a, b end
		local info = getinfo(fns.f)
		t:must(type(info) == "table", "returned " .. Util.fmt(info))
		for _, key in ipairs({ "source", "short_src", "func", "what", "currentline", "name", "nups", "numparams", "is_vararg" }) do
			t:ok(info[key] ~= nil or key == "name", "field " .. key .. " missing")
		end
		t:ok(rawequal(info.func, fns.f), "info.func is not the function")
		t:eq(info.numparams, 2, "numparams")
		t:eq(info.is_vararg, 1, "is_vararg")
		t:eq(info.what, "Lua", "what")
		local cinfo = getinfo(print)
		t:eq(type(cinfo) == "table" and cinfo.what, "C", "getinfo(print).what")
		local stackInfo = getinfo(1)
		t:ok(type(stackInfo) == "table" and type(stackInfo.func) == "function", "getinfo(1) (stack level)")
	end)

	test("debug.getprotos", { "getprotos" }, function(t, getprotos)
		local fns = {}
		fns.f = function()
			local function a() return "KK_A" end
			local function b() return "KK_B" end
			return a, b
		end
		local protos = getprotos(fns.f)
		t:must(type(protos) == "table", "returned " .. Util.fmt(protos))
		t:eq(#protos, 2, "proto count")
		for i, p in ipairs(protos) do
			t:ok(isProto(p), "proto " .. i .. " is " .. Util.fmt(p))
		end
		if protos[1] ~= nil and typeof(protos[1]) ~= "function" then
			t:soft(false, "returns " .. typeof(protos[1]) .. " (" .. tostring(protos[1]) .. ") instead of functions for inactive protos")
		end
	end)

	test("debug.getproto", { "getproto" }, function(t, getproto)
		local fns = {}
		fns.f = function()
			local function inner() return "KK_INNER" end
			return inner
		end
		local p = getproto(fns.f, 1)
		t:ok(isProto(p), "getproto(f, 1) is " .. Util.fmt(p))
		if p ~= nil and typeof(p) ~= "function" then
			t:soft(false, "getproto(f, 1) returns " .. typeof(p) .. " (" .. tostring(p) .. ") instead of a function")
		end
		local active = getproto(fns.f, 1, true)
		t:type(active, "table", "getproto(f, 1, true) list of active closures")
		local live = fns.f()
		active = getproto(fns.f, 1, true)
		t:ok(type(active) == "table" and Util.contains(active, live), "live closure not in getproto(f, 1, true)")
		if type(p) == "function" then
			local ok, v = pcall(p)
			t:soft(ok and v == "KK_INNER", "calling the proto from getproto(f, 1) gave " .. Util.fmt(v))
		end
	end)

	test("debug.getstack", { "getstack" }, function(t, getstack)
		local fns = {}
		fns.f = function()
			local a = "KK_" .. tostring(math.random(1, 1))
			local stack = getstack(1)
			return stack, a
		end
		local stack = fns.f()
		t:must(type(stack) == "table", "getstack(1) returned " .. Util.fmt(stack))
		t:ok(indexOf(stack, "KK_1") ~= nil, "local KK_1 not on the stack, got " .. listValues(stack))
		local idx = indexOf(stack, "KK_1")
		if idx then
			fns.g = function()
				local a = "KK_" .. tostring(math.random(1, 1))
				return getstack(1, idx), a
			end
			t:eq((fns.g()), "KK_1", "getstack(1, index)")
		end
	end)

	test("debug.setstack", { "setstack" }, function(t, setstack)
		local fns = {}
		fns.f = function()
			return "fail", setstack(1, 1, "KK_SET")
		end
		t:eq((fns.f()), "KK_SET", "setstack(1, 1, value) on the return register (sUNC layout)", true)
	end)

	-- Lua 5.1 style option strings: some executors return the option letter instead of a table.
	test("debug.getinfo options", { "getinfo" }, function(t, getinfo)
		local fns = {}
		fns.f = function(a, b) return a, b end
		local function get(opt)
			local ok, info = pcall(getinfo, fns.f, opt)
			if not ok then t:ok(false, string.format("getinfo(f, %q) threw: %s", opt, Util.errstr(info))) return nil end
			if type(info) ~= "table" then t:ok(false, string.format("getinfo(f, %q) returned %s", opt, Util.fmt(info))) return nil end
			return info
		end
		local s = get("S")
		if s then
			t:type(s.source, "string", "getinfo(f, \"S\").source")
			t:type(s.short_src, "string", "getinfo(f, \"S\").short_src")
			t:eq(s.what, "Lua", "getinfo(f, \"S\").what")
		end
		local l = get("l")
		if l then t:type(l.currentline, "number", "getinfo(f, \"l\").currentline") end
		local u = get("u")
		if u then
			-- Lua 5.1 "u" only fills nups (numparams came in 5.2), so only nups is required
			t:type(u.nups, "number", "getinfo(f, \"u\").nups")
		end
		local f = get("f")
		if f then t:ok(rawequal(f.func, fns.f), "getinfo(f, \"f\").func is not the function") end
		get("n")
		local all = get("slnuf")
		if all then t:ok(all.source ~= nil and rawequal(all.func, fns.f), "getinfo(f, \"slnuf\") missing source/func") end
		local lvl = select(2, pcall(getinfo, 1, "S"))
		t:ok(type(lvl) == "table", "getinfo(1, \"S\") (stack level) returned " .. Util.fmt(lvl))
	end, { lookup = "debug.getinfo" })

	test("debug.getregistry", { "getreg" }, function(t, getregistry)
		local reg = getregistry()
		t:type(reg, "table", "getregistry()")
	end)
end)
