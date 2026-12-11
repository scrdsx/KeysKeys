-- Everything happens inside workspace/KeysKeys_tmp, which is removed afterwards.
local def = import("core/def")
local Util = import("core/util")
local Env = import("core/env")

local DIR = "KeysKeys_tmp"

local function prepare(t)
	local makefolder = t:need("makefolder")
	local isfolder = Env.get("isfolder")
	if not (isfolder and isfolder(DIR)) then makefolder(DIR) end
	t:cleanup(function()
		local delfolder = Env.get("delfolder")
		if delfolder and isfolder and isfolder(DIR) then delfolder(DIR) end
	end)
end

local function endsWith(s, suffix)
	return type(s) == "string" and string.sub(string.gsub(s, "\\", "/"), -#suffix) == suffix
end

return def.category("Filesystem", function(test)
	test("writefile", {}, function(t, writefile)
		prepare(t)
		local readfile = t:need("readfile")
		writefile(DIR .. "/a.txt", "KK_DATA")
		t:eq(readfile(DIR .. "/a.txt"), "KK_DATA", "readfile after writefile")
		writefile(DIR .. "/a.txt", "KK_OVER")
		t:eq(readfile(DIR .. "/a.txt"), "KK_OVER", "overwrite")
		writefile(DIR .. "/bin.dat", "\0\1\2\255")
		t:eq(readfile(DIR .. "/bin.dat"), "\0\1\2\255", "binary content with a NUL byte")
		local okBad = pcall(writefile, DIR .. "/kk.exe", "x")
		t:soft(not okBad, "allowed writing a .exe file")
		if okBad then pcall(Env.get("delfile") or function() end, DIR .. "/kk.exe") end
	end)

	test("readfile", {}, function(t, readfile)
		prepare(t)
		t:need("writefile")(DIR .. "/r.txt", "")
		t:eq(readfile(DIR .. "/r.txt"), "", "empty file")
		t:throws("readfile(missing file)", readfile, DIR .. "/missing.txt")
	end)

	test("appendfile", {}, function(t, appendfile)
		prepare(t)
		local writefile, readfile = t:need("writefile"), t:need("readfile")
		writefile(DIR .. "/ap.txt", "KK")
		appendfile(DIR .. "/ap.txt", "_MORE")
		t:eq(readfile(DIR .. "/ap.txt"), "KK_MORE", "content after appendfile")
		local okNew = pcall(appendfile, DIR .. "/new.txt", "x")
		t:soft(okNew and readfile(DIR .. "/new.txt") == "x", "appendfile does not create a missing file")
	end)

	test("isfile", {}, function(t, isfile)
		prepare(t)
		t:need("writefile")(DIR .. "/f.txt", "x")
		t:eq(isfile(DIR .. "/f.txt"), true, "existing file")
		t:eq(isfile(DIR .. "/nope.txt"), false, "missing file")
		t:eq(isfile(DIR), false, "folder")
	end)

	test("isfolder", {}, function(t, isfolder)
		prepare(t)
		t:need("writefile")(DIR .. "/f.txt", "x")
		t:eq(isfolder(DIR), true, "existing folder")
		t:eq(isfolder(DIR .. "/f.txt"), false, "file")
		t:eq(isfolder(DIR .. "/nope"), false, "missing folder")
	end)

	test("makefolder", {}, function(t, makefolder)
		prepare(t)
		local isfolder = t:need("isfolder")
		makefolder(DIR .. "/sub")
		t:eq(isfolder(DIR .. "/sub"), true, "folder exists after makefolder")
		t:ok(pcall(makefolder, DIR .. "/sub"), "makefolder on an existing folder errors")
		local okNested = pcall(makefolder, DIR .. "/x/y/z")
		t:soft(okNested and isfolder(DIR .. "/x/y/z"), "nested makefolder (missing parents) fails")
	end)

	test("listfiles", {}, function(t, listfiles)
		prepare(t)
		local writefile, makefolder = t:need("writefile"), t:need("makefolder")
		writefile(DIR .. "/l1.txt", "1")
		writefile(DIR .. "/l2.txt", "2")
		makefolder(DIR .. "/ldir")
		local list = listfiles(DIR)
		t:must(type(list) == "table", "returned " .. Util.fmt(list))
		t:eq(#list, 3, "entries (2 files + 1 folder)")
		local hits = 0
		for _, p in ipairs(list) do
			if endsWith(p, "l1.txt") or endsWith(p, "l2.txt") or endsWith(p, "ldir") then hits += 1 end
		end
		t:eq(hits, 3, "entries matching the created names")
		local sample = list[1]
		if type(sample) == "string" then
			t:soft(string.find(sample, DIR, 1, true) == 1, "paths are not relative to workspace: " .. Util.fmt(sample))
		end
	end)

	test("delfile", {}, function(t, delfile)
		prepare(t)
		local writefile, isfile = t:need("writefile"), t:need("isfile")
		writefile(DIR .. "/d.txt", "x")
		delfile(DIR .. "/d.txt")
		t:eq(isfile(DIR .. "/d.txt"), false, "file still exists after delfile")
		t:softThrows("delfile(missing)", delfile, DIR .. "/d.txt")
	end)

	test("delfolder", {}, function(t, delfolder)
		prepare(t)
		local makefolder, isfolder, writefile = t:need("makefolder"), t:need("isfolder"), t:need("writefile")
		makefolder(DIR .. "/dd")
		writefile(DIR .. "/dd/inside.txt", "x")
		delfolder(DIR .. "/dd")
		t:eq(isfolder(DIR .. "/dd"), false, "non-empty folder still exists after delfolder")
	end)

	test("loadfile", {}, function(t, loadfile)
		prepare(t)
		local writefile = t:need("writefile")
		writefile(DIR .. "/lf.lua", "local a, b = ... return (a or 0) + (b or 0) + 1")
		local f, err = loadfile(DIR .. "/lf.lua")
		t:must(type(f) == "function", "returned " .. Util.fmt(f) .. " " .. Util.errstr(err))
		t:eq(f(1, 2), 4, "chunk result with arguments")
		writefile(DIR .. "/bad.lua", "return +")
		local okBad, badF, badErr = pcall(loadfile, DIR .. "/bad.lua")
		t:soft(okBad and badF == nil and type(badErr) == "string", "syntax error should return nil, message")
	end)

	test("dofile", {}, function(t, dofile)
		prepare(t)
		local g = Env.genv()
		t:need("writefile")(DIR .. "/df.lua", "getgenv().__KK_DOFILE = 'ran'")
		t:cleanup(function() g.__KK_DOFILE = nil end)
		dofile(DIR .. "/df.lua")
		t:eq(g.__KK_DOFILE, "ran", "side effect of the file")
	end)
end)
