local def = import("core/def")
local Util = import("core/util")

return def.category("Instances", function(test)
	test("gethui", { "get_hidden_gui" }, function(t, gethui)
		local h = gethui()
		t:must(typeof(h) == "Instance", "returned " .. Util.fmt(h))
		local gui = Instance.new("ScreenGui")
		gui.Name = "KKHui"
		local ok, err = pcall(function() gui.Parent = h end)
		t:cleanup(function() gui:Destroy() end)
		t:ok(ok, "cannot parent a ScreenGui to gethui(): " .. Util.errstr(err))
		local lp = game:GetService("Players").LocalPlayer
		local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
		t:soft(not rawequal(h, pg), "gethui() is the PlayerGui (visible to game scripts)")
	end)

	test("getinstances", {}, function(t, getinstances)
		local list = getinstances()
		t:must(type(list) == "table", "returned " .. Util.fmt(list))
		t:ok(#list > 100, "only " .. #list .. " instances")
		t:ok(typeof(list[1]) == "Instance", "first entry is " .. Util.fmt(list[1]))
	end)

	test("getnilinstances", {}, function(t, getnilinstances)
		local orphan = Instance.new("Part")
		orphan.Name = "KKOrphan"
		local list = getnilinstances()
		t:must(type(list) == "table", "returned " .. Util.fmt(list))
		t:ok(Util.contains(list, orphan), "a fresh parentless Part is not in the list")
		local parented = 0
		for _, v in ipairs(list) do
			if typeof(v) == "Instance" and v.Parent ~= nil then parented += 1 end
		end
		t:ok(parented == 0, parented .. " entries do have a parent")
	end)

	test("gethiddenproperty", {}, function(t, gethiddenproperty)
		local fire = Instance.new("Fire")
		local value, hidden = gethiddenproperty(fire, "size_xml")
		t:eq(value, 5, "gethiddenproperty(Fire, \"size_xml\")")
		t:eq(hidden, true, "second return (is hidden)")
		local name, hidden2 = gethiddenproperty(fire, "Name")
		t:eq(name, "Fire", "normal property")
		t:eq(hidden2, false, "second return for a normal property", true)
	end)

	test("sethiddenproperty", {}, function(t, sethiddenproperty)
		local get = t:need("gethiddenproperty")
		local fire = Instance.new("Fire")
		local ret = sethiddenproperty(fire, "size_xml", 10)
		t:eq((get(fire, "size_xml")), 10, "value after sethiddenproperty")
		t:eq(ret, true, "return value (was hidden)", true)
	end)

	test("isscriptable", {}, function(t, isscriptable)
		local fire = Instance.new("Fire")
		t:eq(isscriptable(fire, "size_xml"), false, "Fire.size_xml")
		t:eq(isscriptable(fire, "Size"), true, "Fire.Size")
	end)

	test("setscriptable", {}, function(t, setscriptable)
		local fire = Instance.new("Fire")
		local was = setscriptable(fire, "size_xml", true)
		t:cleanup(function() setscriptable(fire, "size_xml", false) end)
		t:eq(was, false, "return value (was scriptable)", true)
		local ok, v = pcall(function() return fire.size_xml end)
		t:ok(ok and v == 5, "fire.size_xml after setscriptable: " .. (ok and Util.fmt(v) or Util.errstr(v)))
		setscriptable(fire, "size_xml", false)
		local other = Instance.new("Fire")
		t:soft(not pcall(function() return other.size_xml end), "setscriptable(false) did not hide it again")
	end)

	test("getcallbackvalue", {}, function(t, getcallbackvalue)
		local bf = Instance.new("BindableFunction")
		local function cb() return "kk" end
		bf.OnInvoke = cb
		t:ok(rawequal(getcallbackvalue(bf, "OnInvoke"), cb), "OnInvoke callback not returned")
		local empty = Instance.new("BindableFunction")
		t:eq(getcallbackvalue(empty, "OnInvoke"), nil, "unset callback")
	end)

	test("getcustomasset", { "getsynasset" }, function(t, getcustomasset)
		local writefile = t:need("writefile")
		local delfile = t:optional("delfile")
		writefile("kk_asset.txt", "KeysKeys")
		t:cleanup(function() if delfile then delfile("kk_asset.txt") end end)
		local id = getcustomasset("kk_asset.txt")
		t:type(id, "string", "getcustomasset(file)")
		if type(id) == "string" then
			t:ok(id:match("^rbxasset://") ~= nil, "not an rbxasset:// id: " .. Util.fmt(id))
		end
		t:softThrows("getcustomasset(missing file)", getcustomasset, "kk_does_not_exist.png")
	end)

	test("fireclickdetector", {}, nil, { existsOnly = "fires to the server" })
	test("fireproximityprompt", {}, nil, { existsOnly = "fires to the server" })
	test("firetouchinterest", {}, nil, { existsOnly = "fires to the server" })
	test("setrbxclipboard", {}, nil, { existsOnly = "would overwrite the clipboard" })
end)
