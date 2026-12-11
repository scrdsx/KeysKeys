-- Every drawing is created invisible and removed again.
local def = import("core/def")
local Util = import("core/util")

local function makeTypes() return {
	Line = { From = Vector2.new(1, 2), To = Vector2.new(3, 4), Thickness = 2 },
	Text = { Text = "KK", Size = 14, Center = true, Outline = true },
	Image = {},
	Circle = { Radius = 10, NumSides = 24, Filled = true, Position = Vector2.new(5, 5) },
	Square = { Size = Vector2.new(10, 10), Position = Vector2.new(5, 5), Filled = false },
	Quad = { PointA = Vector2.new(0, 0), PointB = Vector2.new(1, 0), PointC = Vector2.new(1, 1), PointD = Vector2.new(0, 1) },
	Triangle = { PointA = Vector2.new(0, 0), PointB = Vector2.new(1, 0), PointC = Vector2.new(1, 1) },
} end
local TYPE_ORDER = { "Line", "Text", "Image", "Circle", "Square", "Quad", "Triangle" }

local function remove(obj)
	pcall(function() obj:Remove() end)
	pcall(function() obj:Destroy() end)
end

return def.category("Drawing", function(test)
	test("Drawing.new", {}, function(t, new)
		local TYPES = makeTypes()
		for _, kind in ipairs(TYPE_ORDER) do
			local ok, obj = pcall(new, kind)
			if not ok or obj == nil then
				t:ok(false, "Drawing.new(\"" .. kind .. "\") failed: " .. Util.errstr(obj))
			else
				t:cleanup(function() remove(obj) end)
				local okV = pcall(function() obj.Visible = false end)
				t:ok(okV, kind .. ".Visible cannot be set")
				for prop, value in pairs(TYPES[kind]) do
					local okSet, err = pcall(function() obj[prop] = value end)
					if not okSet then
						t:ok(false, kind .. "." .. prop .. " cannot be set: " .. Util.errstr(err))
					else
						local okGet, back = pcall(function() return obj[prop] end)
						t:ok(okGet and back == value, kind .. "." .. prop .. " reads back " .. (okGet and Util.fmt(back) or Util.errstr(back)))
					end
				end
				local okC, color = pcall(function()
					obj.Color = Color3.new(1, 0, 0)
					return obj.Color
				end)
				t:ok(okC and color == Color3.new(1, 0, 0), kind .. ".Color does not read back")
				local okT = pcall(function() obj.Transparency = 0.5 end)
				t:ok(okT, kind .. ".Transparency cannot be set")
			end
		end
		local okRemove = pcall(function()
			local o = new("Square")
			o:Remove()
		end)
		local okDestroy = pcall(function()
			local o = new("Square")
			o:Destroy()
		end)
		t:ok(okRemove or okDestroy, "neither :Remove() nor :Destroy() works")
		t:soft(okRemove and okDestroy, "only one of :Remove() / :Destroy() exists")
		t:softThrows("Drawing.new(\"NotAType\")", new, "NotAType")
	end)

	test("Drawing.Fonts", {}, function(t, fonts)
		for _, name in ipairs({ "UI", "System", "Plex", "Monospace" }) do
			t:ok(fonts[name] ~= nil, "Drawing.Fonts." .. name .. " missing")
		end
	end, { kind = "table" })

	test("isrenderobj", {}, function(t, isrenderobj)
		local new = t:need("Drawing.new")
		local obj = new("Circle")
		t:cleanup(function() remove(obj) end)
		obj.Visible = false
		t:eq(isrenderobj(obj), true, "drawing object")
		t:eq(isrenderobj({}), false, "table")
		t:eq(isrenderobj(Instance.new("Part")), false, "Instance")
	end)

	test("getrenderproperty", {}, function(t, getrenderproperty)
		local new = t:need("Drawing.new")
		local obj = new("Circle")
		t:cleanup(function() remove(obj) end)
		obj.Visible = false
		obj.Radius = 33
		t:eq(getrenderproperty(obj, "Radius"), 33, "Radius")
		t:eq(getrenderproperty(obj, "Visible"), false, "Visible")
	end)

	test("setrenderproperty", {}, function(t, setrenderproperty)
		local new = t:need("Drawing.new")
		local obj = new("Square")
		t:cleanup(function() remove(obj) end)
		setrenderproperty(obj, "Visible", false)
		t:eq(obj.Visible, false, "Visible after setrenderproperty")
		setrenderproperty(obj, "Size", Vector2.new(7, 8))
		t:eq(obj.Size, Vector2.new(7, 8), "Size after setrenderproperty")
	end)

	test("cleardrawcache", {}, nil, { existsOnly = "would remove other scripts' drawings" })
end)
