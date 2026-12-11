local def = import("core/def")
local Util = import("core/util")

return def.category("Metatable", function(test)
	test("getrawmetatable", {}, function(t, getrawmetatable)
		local mt = getrawmetatable(game)
		t:must(type(mt) == "table", "getrawmetatable(game) returned " .. Util.fmt(mt))
		t:ok(mt.__index ~= nil and mt.__namecall ~= nil, "game metatable has no __index/__namecall")
		local real = { __metatable = "locked" }
		local obj = setmetatable({}, real)
		t:ok(rawequal(getrawmetatable(obj), real), "ignores __metatable lock: got " .. Util.fmt(getrawmetatable(obj)))
		t:eq(getrawmetatable({}), nil, "table without metatable")
	end)

	test("setrawmetatable", {}, function(t, setrawmetatable)
		local obj = setmetatable({}, { __metatable = "locked" })
		local newMt = { __index = function() return "kk" end }
		local ok, ret = t:call("setrawmetatable(locked table)", setrawmetatable, obj, newMt)
		if ok then
			t:eq(obj.anything, "kk", "new metatable active")
			t:soft(rawequal(ret, obj), "returns " .. Util.fmt(ret) .. " instead of the object")
		end
	end)

	test("isreadonly", {}, function(t, isreadonly)
		t:eq(isreadonly(table.freeze({})), true, "frozen table")
		t:eq(isreadonly({}), false, "normal table")
		local getrawmetatable = t:optional("getrawmetatable")
		if getrawmetatable then
			t:eq(isreadonly(getrawmetatable(game)), true, "game metatable", true)
		end
	end)

	test("setreadonly", { "make_readonly" }, function(t, setreadonly)
		local tbl = {}
		setreadonly(tbl, true)
		t:ok(not pcall(function() tbl.x = 1 end), "write still works after setreadonly(t, true)")
		setreadonly(tbl, false)
		t:ok(pcall(function() tbl.x = 1 end), "write fails after setreadonly(t, false)")
		local frozen = table.freeze({})
		t:call("setreadonly(frozen, false)", setreadonly, frozen, false)
		t:soft(pcall(function() frozen.x = 1 end), "cannot unfreeze a table.freeze'd table")

		local getrawmetatable = t:optional("getrawmetatable")
		local isreadonly = t:optional("isreadonly")
		if getrawmetatable then
			local mt = getrawmetatable(game)
			local was = isreadonly and isreadonly(mt)
			t:cleanup(function() setreadonly(mt, was ~= false) end)
			setreadonly(mt, false)
			local ok, err = pcall(function() rawset(mt, "__kk", true); rawset(mt, "__kk", nil) end)
			t:ok(ok, "cannot write to game metatable after setreadonly(mt, false): " .. Util.errstr(err))
		end
	end)

	test("hookmetamethod", {}, function(t, hookmetamethod)
		local folder = Instance.new("Folder")
		folder.Name = "KKFolder"
		local getnamecallmethod = t:optional("getnamecallmethod")
		local checkcaller = t:optional("checkcaller")

		local seen = {}
		local oldNamecall
		oldNamecall = hookmetamethod(game, "__namecall", t:cwrap(function(self, ...)
			if rawequal(self, folder) then
				seen.method = getnamecallmethod and getnamecallmethod()
				seen.caller = checkcaller and checkcaller()
				seen.args = select("#", ...)
				if seen.method == "GetFullName" then return "KK_NAMECALL" end
			end
			return oldNamecall(self, ...)
		end))
		t:cleanup(function() hookmetamethod(game, "__namecall", oldNamecall) end)
		t:must(type(oldNamecall) == "function", "__namecall: returned " .. Util.fmt(oldNamecall))

		t:eq(folder:GetFullName(), "KK_NAMECALL", "__namecall hook result")
		if getnamecallmethod then t:eq(seen.method, "GetFullName", "getnamecallmethod() inside the hook") end
		if checkcaller then t:eq(seen.caller, true, "checkcaller() inside the hook, executor call") end
		t:eq(folder:IsA("Folder"), true, "unhooked methods still pass through")
		folder:FindFirstChild("a", false)
		t:eq(seen.args, 2, "argument count inside the hook")

		local oldIndex
		oldIndex = hookmetamethod(game, "__index", t:cwrap(function(self, key)
			if rawequal(self, folder) and key == "Name" then return "KK_INDEX" end
			return oldIndex(self, key)
		end))
		t:cleanup(function() hookmetamethod(game, "__index", oldIndex) end)
		t:must(type(oldIndex) == "function", "__index: returned " .. Util.fmt(oldIndex))
		t:eq(folder.Name, "KK_INDEX", "__index hook result")
		t:eq(folder.ClassName, "Folder", "unhooked properties still pass through")

		hookmetamethod(game, "__namecall", oldNamecall)
		hookmetamethod(game, "__index", oldIndex)
		t:eq(folder:GetFullName(), "KKFolder", "__namecall after restoring the original")
		t:eq(folder.Name, "KKFolder", "__index after restoring the original")
		local probe = import("core/probe")
		local okY, why = probe.yieldingNamecall()
		t:ok(okY, "after hook + restore, yielding methods are broken: " .. tostring(why))
	end)

	test("getnamecallmethod", {}, function(t, getnamecallmethod)
		local hookmetamethod = t:need("hookmetamethod")
		local folder = Instance.new("Folder")
		local got
		local old
		old = hookmetamethod(game, "__namecall", t:cwrap(function(self, ...)
			if rawequal(self, folder) then got = getnamecallmethod() end
			return old(self, ...)
		end))
		t:cleanup(function() hookmetamethod(game, "__namecall", old) end)
		folder:ClearAllChildren()
		t:eq(got, "ClearAllChildren", "method name")
		folder:GetChildren()
		t:eq(got, "GetChildren", "method name, second call")
	end)
end)
