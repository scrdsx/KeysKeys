local def = import("core/def")

return def.category("Misc", function(test)
	test("identifyexecutor", { "getexecutorname" }, function(t, identifyexecutor)
		local name, version = identifyexecutor()
		t:type(name, "string", "name")
		t:soft(version ~= nil, "no version (second return value)")
	end)

	test("setfpscap", { "set_fps_cap" }, function(t, setfpscap)
		local getfpscap = t:optional("getfpscap", { "get_fps_cap" })
		if not getfpscap then
			t:note("no getfpscap to restore the old cap, so setfpscap was not called")
			return
		end
		local old = getfpscap()
		t:cleanup(function() setfpscap(old) end)
		setfpscap(144)
		t:eq(getfpscap(), 144, "getfpscap() after setfpscap(144)")
	end)

	test("getfpscap", { "get_fps_cap" }, function(t, getfpscap)
		t:type(getfpscap(), "number", "getfpscap()")
	end)

	test("setclipboard", { "toclipboard", "set_clipboard", "Clipboard.set" }, nil, { existsOnly = "the report is copied with it at the end" })
	test("queue_on_teleport", { "queueonteleport", "syn.queue_on_teleport" }, nil, { existsOnly = "would run code on your next teleport" })
	test("messagebox", {}, nil, { existsOnly = "blocks until you click it" })

	test("rconsoleprint", { "consoleprint" }, nil, { existsOnly = "opens a console window" })
	test("rconsoleclear", { "consoleclear" }, nil, { existsOnly = "opens a console window" })
	test("rconsoleinput", { "consoleinput" }, nil, { existsOnly = "waits for typed input" })

	test("getobjects", {}, nil, { existsOnly = "needs a known asset id" })
end)
