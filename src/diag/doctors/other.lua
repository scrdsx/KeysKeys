-- Doctors for crypt, filesystem, scripts, instances, signals, drawing, metatable and environment.
local Util = import("core/util")
local Env = import("core/env")
local P = import("diag/polyfills")

local D = {}
-- Doctors listed here also run when the function is MISSING (they offer a shim); all others only probe what exists.
D.__forMissing = { ["crypt.base64encode"] = true, ["crypt.base64decode"] = true, getscripthash = true,
	gethiddenproperty = true, cloneref = true, isreadonly = true, firesignal = true }

local function base64Doctor(which)
	return function(d)
		local path = "crypt." .. which
		local why = d:isMissing() and "missing: pure Lua version" or "broken: replaced with a pure Lua version"
		d:shim({ path = path, expr = P[which], mode = d:isMissing() and "missing" or "override", why = why })
		for _, alt in ipairs({ "crypt.base64." .. (which == "base64encode" and "encode" or "decode"),
			"crypt.base64_" .. (which == "base64encode" and "encode" or "decode"),
			"base64_" .. (which == "base64encode" and "encode" or "decode") }) do
			if d:get(alt) then d:line("also exists as " .. alt) end
		end
	end
end
D["crypt.base64encode"] = base64Doctor("base64encode")
D["crypt.base64decode"] = base64Doctor("base64decode")

D["crypt.hash"] = function(d)
	local hash = d:get("crypt.hash")
	if type(hash) ~= "function" then return end
	for _, algo in ipairs({ "md5", "sha1", "sha256", "sha384", "sha512", "sha3-256", "sha3_256", "SHA256" }) do
		d:check("crypt.hash(\"test\", \"" .. algo .. "\")", function()
			local out = hash("test", algo)
			return type(out) == "string" and #out > 0, Util.fmt(out)
		end)
	end
end

D["crypt.encrypt"] = function(d)
	local enc, dec, key = d:get("crypt.encrypt"), d:get("crypt.decrypt"), d:get("crypt.generatekey")
	if not (enc and dec and key) then return end
	local k = key()
	for _, mode in ipairs({ "CBC", "ECB", "CTR", "CFB", "OFB", "GCM", "cbc" }) do
		d:check("mode " .. mode, function()
			local e, iv = enc("KK data", k, nil, mode)
			return dec(e, k, iv, mode) == "KK data"
		end)
	end
	d:check("own IV (16 bytes base64)", function()
		local gb = d:get("crypt.generatebytes")
		local iv = gb(16)
		local e = enc("KK", k, iv, "CBC")
		return dec(e, k, iv, "CBC") == "KK"
	end)
end

D["getscripthash"] = function(d)
	if not d:isMissing() then return end
	d:shim({ path = "getscripthash", expr = P.getscripthashViaBytecode, requires = { "getscriptbytecode", "crypt.hash" },
		why = "missing: SHA384 of getscriptbytecode (the UNC definition)" })
end

D["getsenv"] = function(d)
	local getsenv = d:get("getsenv")
	if type(getsenv) ~= "function" then return end
	d:check("not-running LocalScript", function()
		local ok, v = pcall(getsenv, Instance.new("LocalScript"))
		return true, ok and ("returns " .. Util.fmt(v)) or ("errors: " .. Util.errstr(v))
	end)
	d:check("ModuleScript", function()
		local ok, v = pcall(getsenv, Instance.new("ModuleScript"))
		return true, ok and ("returns " .. Util.fmt(v)) or ("errors: " .. Util.errstr(v))
	end)
	d:fix("do not rely on getsenv erroring: check that the result is a table with the keys you need")
end

-- One shared probe for every filesystem quirk: the path rules script makers trip over.
local function fsDoctor(d)
	local writefile, readfile, isfile = d:get("writefile"), d:get("readfile"), d:get("isfile")
	local makefolder, isfolder, delfolder = d:get("makefolder"), d:get("isfolder"), d:get("delfolder")
	if not (writefile and readfile and isfile and makefolder and isfolder) then return end
	local dir = "KeysKeys_diag"
	if not isfolder(dir) then makefolder(dir) end
	local function cleanup() if delfolder then pcall(delfolder, dir) end end

	d:check("backslash paths (dir\\file)", function()
		writefile(dir .. "\\bs.txt", "x")
		return isfile(dir .. "/bs.txt"), "readable with / afterwards: " .. tostring(isfile(dir .. "/bs.txt"))
	end)
	d:check("leading ./", function()
		writefile("./" .. dir .. "/dot.txt", "x")
		return isfile(dir .. "/dot.txt")
	end)
	d:check("unicode file name", function()
		writefile(dir .. "/kk_\u{00E9}\u{00FC}.txt", "x")
		return isfile(dir .. "/kk_\u{00E9}\u{00FC}.txt")
	end)
	d:check("makefolder with missing parents", function()
		makefolder(dir .. "/a/b/c")
		return isfolder(dir .. "/a/b/c")
	end)
	d:check("readfile on a missing file errors", function()
		return not pcall(readfile, dir .. "/none.txt")
	end)
	d:check("delfile on a missing file errors", function()
		local delfile = d:get("delfile")
		return delfile and not pcall(delfile, dir .. "/none.txt")
	end)
	d:check("isfile on a folder is false", function() return isfile(dir) == false end)
	local listfiles = d:get("listfiles")
	if listfiles then
		d:check("listfiles path style", function()
			local l = listfiles(dir)
			return type(l) == "table" and #l > 0, "example " .. Util.fmt(l[1])
		end)
	end
	d:check("path escape (../) blocked", function()
		local ok = pcall(isfile, "../kk_probe.txt")
		local escaped = ok and isfile("../kk_probe.txt")
		return not escaped, ok and "isfile accepted ../" or "rejected"
	end)
	cleanup()
	d:fix("always guard with isfile/isfolder instead of relying on errors; build paths with / and create parent folders one by one")
end
for _, name in ipairs({ "writefile", "readfile", "appendfile", "isfile", "isfolder", "makefolder", "listfiles",
	"delfile", "delfolder", "loadfile", "dofile" }) do
	D[name] = fsDoctor
end

D["gethiddenproperty"] = function(d)
	if not d:isMissing() then
		d:check("setscriptable route (Fire.size_xml)", function()
			local ss = d:get("setscriptable")
			local fire = Instance.new("Fire")
			ss(fire, "size_xml", true)
			local v = fire.size_xml
			ss(fire, "size_xml", false)
			return v == 5, Util.fmt(v)
		end)
		return
	end
	d:shim({ path = "gethiddenproperty", expr = P.gethiddenpropertyViaScriptable, requires = { "setscriptable" },
		why = "missing: reads hidden properties by making them scriptable for one read" })
end

D["cloneref"] = function(d)
	if not d:isMissing() then return end
	d:fix("scripts that call cloneref error here; the fallback shim returns the same reference (no detection protection)")
	d:shim({ path = "cloneref", expr = P.cloneref, verify = false,
		why = "missing: fallback returns the instance itself so scripts do not error (NO protection)" })
end

D["isreadonly"] = function(d)
	if not d:isMissing() then return end
	d:shim({ path = "isreadonly", expr = P.isreadonlyFrozen, why = "missing: table.isfrozen does the same in Luau" })
end

D["firesignal"] = function(d)
	if not d:isMissing() then return end
	if not d:works("getconnections") then
		d:line("no working getconnections to build firesignal from")
		return
	end
	d:shim({ path = "firesignal", expr = P.firesignalViaConnections, requires = { "getconnections" },
		why = "missing: fires every connection through getconnections" })
end

D["getconnections"] = function(d)
	local gc = d:get("getconnections")
	if type(gc) ~= "function" then return end
	local be = Instance.new("BindableEvent")
	local conn = be.Event:Connect(function() end)
	local c = gc(be.Event)[1]
	for _, key in ipairs({ "Function", "Enabled", "ForeignState", "LuaConnection", "Thread", "Fire", "Defer", "Disable", "Enable", "Disconnect" }) do
		d:check("connection." .. key, function()
			local v = c[key]
			return v ~= nil, typeof(v)
		end)
	end
	conn:Disconnect()
	d:check("C-side signal (UserInputService.InputBegan)", function()
		local l = gc(game:GetService("UserInputService").InputBegan)
		return type(l) == "table", #l .. " connections"
	end)
end

D["Drawing.new"] = function(d)
	local new = d:get("Drawing.new")
	if type(new) ~= "function" then return end
	for _, kind in ipairs({ "Line", "Text", "Image", "Circle", "Square", "Quad", "Triangle" }) do
		d:check("Drawing.new(\"" .. kind .. "\")", function()
			local o = new(kind)
			o.Visible = false
			pcall(function() o:Remove() end)
			return true
		end)
	end
	d:check("ZIndex property", function()
		local o = new("Square")
		o.Visible = false
		o.ZIndex = 5
		local z = o.ZIndex
		pcall(function() o:Remove() end)
		return z == 5, tostring(z)
	end)
	d:check("Text.TextBounds", function()
		local o = new("Text")
		o.Visible = false
		o.Text = "KK"
		local b = o.TextBounds
		pcall(function() o:Remove() end)
		return typeof(b) == "Vector2", Util.fmt(b)
	end)
end

D["getgenv isolation"] = function(d)
	local getrenv = d:get("getrenv")
	d:check("game scripts can see getgenv() globals", function()
		local g = Env.genv()
		g.__KK_LEAK = 1
		local leaked = getrenv and rawget(getrenv(), "__KK_LEAK") ~= nil
		g.__KK_LEAK = nil
		return not leaked, leaked and "LEAKS: any game script can detect your globals" or "isolated"
	end)
	d:fix("keep script state in locals or a private table instead of getgenv() if the env leaks")
end

D["thread is executor"] = function(d)
	local getid = d:get("getthreadidentity") or d:get("getidentity")
	if not getid then return end
	for _, how in ipairs({ "spawn", "defer", "delay" }) do
		d:check("identity inside task." .. how, function()
			local v
			if how == "delay" then task.delay(0, function() v = getid() end) else task[how](function() v = getid() end) end
			local t0 = Util.now()
			while v == nil and Util.now() - t0 < 1 do task.wait() end
			return v == getid(), tostring(v)
		end)
	end
	d:fix("if identity drops in spawned threads, call setthreadidentity at the start of the thread")
end

return D
