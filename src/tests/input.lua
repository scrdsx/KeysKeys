-- Input functions send real mouse/keyboard events to the game, so these only check they exist.
local def = import("core/def")

return def.category("Input", function(test)
	test("isrbxactive", { "isgameactive", "iswindowactive" }, function(t, isrbxactive)
		t:type(isrbxactive(), "boolean", "isrbxactive()")
	end)

	local REAL_INPUT = "sends real input"
	test("mouse1click", {}, nil, { existsOnly = REAL_INPUT })
	test("mouse1press", {}, nil, { existsOnly = REAL_INPUT })
	test("mouse1release", {}, nil, { existsOnly = REAL_INPUT })
	test("mouse2click", {}, nil, { existsOnly = REAL_INPUT })
	test("mouse2press", {}, nil, { existsOnly = REAL_INPUT })
	test("mouse2release", {}, nil, { existsOnly = REAL_INPUT })
	test("mousemoveabs", {}, nil, { existsOnly = REAL_INPUT })
	test("mousemoverel", {}, nil, { existsOnly = REAL_INPUT })
	test("mousescroll", {}, nil, { existsOnly = REAL_INPUT })
	test("keypress", {}, nil, { existsOnly = REAL_INPUT })
	test("keyrelease", {}, nil, { existsOnly = REAL_INPUT })
end)
