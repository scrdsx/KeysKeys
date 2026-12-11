-- Deeper probes for the debug library: show the real layouts so script makers stop hardcoding indexes.
local Util = import("core/util")

local D = {}

local function list(t, max)
	if type(t) ~= "table" then return Util.fmt(t) end
	local parts = {}
	for i = 1, math.min(#t, max or 10) do parts[#parts + 1] = Util.fmt(t[i]) end
	return "{" .. table.concat(parts, ", ") .. (#t > (max or 10) and ", ..." or "") .. "}"
end

local function protoDoctor(d)
	local getproto = d:get("debug.getproto") or d:get("getproto")
	local getprotos = d:get("debug.getprotos") or d:get("getprotos")
	local getconstants = d:get("debug.getconstants") or d:get("getconstants")
	local fns = {}
	fns.outer = function()
		local function inner() return "KK_PROTO" end
		return inner
	end
	if getprotos then
		d:check("getprotos(f) entry types", function()
			local ps = getprotos(fns.outer)
			local kinds = {}
			for i, p in ipairs(ps) do kinds[i] = typeof(p) end
			return #ps == 1, table.concat(kinds, ", ")
		end)
	end
	if getproto then
		local p = getproto(fns.outer, 1)
		local silentNil = false
		d:check("calling getproto(f, 1) directly", function()
			local ok, v = pcall(p)
			silentNil = ok and v == nil
			return ok and v == "KK_PROTO", ok and ("returned " .. Util.fmt(v) .. ", no error") or Util.errstr(v)
		end)
		local live = fns.outer()
		d:check("getproto(f, 1, true) returns the live closures", function()
			local actives = getproto(fns.outer, 1, true)
			return type(actives) == "table" and Util.contains(actives, live), list(actives)
		end)
		if getconstants then
			d:check("getconstants works on the proto object", function()
				local consts = getconstants(p)
				return type(consts) == "table" and Util.contains(consts, "KK_PROTO"), list(consts)
			end)
		end
		if silentNil then
			d:fix("calling a proto from getproto(f, i) returns nil WITHOUT erroring, so a script that does getproto(f, 1)() fails silently")
		end
		if type(p) ~= "function" then
			d:fix("getproto(f, i) gives a " .. typeof(p) .. ", not a function: for something callable use getproto(f, i, true)[1] (only exists once the outer function has run); for constants pass the proto to getconstants")
		end
	end
end
D["debug.getproto"] = protoDoctor
D["debug.getprotos"] = protoDoctor

local function upvalueDoctor(d)
	local getupvalues = d:get("debug.getupvalues") or d:get("getupvalues")
	local getupvalue = d:get("debug.getupvalue") or d:get("getupvalue")
	local getinfo = d:get("debug.getinfo") or d:get("getinfo")
	local fns = {}
	local folded = "KK_CONST_LOCAL"
	local real
	real = "KK_REAL_UPVALUE"
	fns.f = function() return folded, real end
	d:check("debug.info nups", function()
		local n = getinfo and getinfo(fns.f).nups
		return n ~= nil, "nups = " .. tostring(n) .. " (a never-reassigned local is folded into a constant and is NOT an upvalue)"
	end)
	if getupvalues then
		d:check("getupvalues shows the reassigned local", function()
			local ups = getupvalues(fns.f)
			return Util.contains(ups, "KK_REAL_UPVALUE"), list(ups)
		end)
	end
	if getupvalue then
		d:check("getupvalue(f, 1)", function()
			local v = getupvalue(fns.f, 1)
			return v == "KK_REAL_UPVALUE", Util.fmt(v)
		end)
	end
	d:fix("locals that are never reassigned are compiled as constants, not upvalues: find upvalues by value from getupvalues(f), never assume an index from reading the source")
end
D["debug.getupvalues"] = upvalueDoctor
D["debug.getupvalue"] = upvalueDoctor
D["debug.setupvalue"] = upvalueDoctor

local function constantDoctor(d)
	local getconstants = d:get("debug.getconstants") or d:get("getconstants")
	if type(getconstants) ~= "function" then return end
	local fns = {}
	fns.f = function() print("Hello, world!") end
	d:check("layout of function() print(\"Hello, world!\") end", function()
		local c = getconstants(fns.f)
		return type(c) == "table", list(c) .. " (sUNC expects {\"print\", nil, \"Hello, world!\"})"
	end)
	d:fix("constant order depends on the compiler: search getconstants(f) for the value and use that index")
end
D["debug.getconstants"] = constantDoctor
D["debug.getconstant"] = constantDoctor
D["debug.setconstant"] = constantDoctor

local function stackDoctor(d)
	local getstack = d:get("debug.getstack") or d:get("getstack")
	if type(getstack) ~= "function" then return end
	local fns = {}
	fns.f = function()
		local a = "KK_" .. tostring(math.random(1, 1))
		local b = 40 + math.random(2, 2)
		return getstack(1), a, b
	end
	d:check("getstack(1) layout with locals KK_1, 42", function()
		local s = fns.f()
		return type(s) == "table", list(s, 12)
	end)
	d:fix("register layout differs per compiler: find the slot by value from getstack(1) before calling setstack")
end
D["debug.getstack"] = stackDoctor
D["debug.setstack"] = stackDoctor

D["debug.getinfo"] = function(d)
	local getinfo = d:get("debug.getinfo") or d:get("getinfo")
	if type(getinfo) ~= "function" then return end
	local fns = {}
	fns.f = function(a, ...) return a end
	local info = getinfo(fns.f)
	if type(info) ~= "table" then return end
	local have = {}
	for k, v in pairs(info) do have[#have + 1] = tostring(k) .. "=" .. Util.fmt(v) end
	table.sort(have)
	d:line("fields: " .. table.concat(have, " "))
	d:fix("debug.info(f, \"slnaf\") is the built-in Luau way and works everywhere")
end

return D
