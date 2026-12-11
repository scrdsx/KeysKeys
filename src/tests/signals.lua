local def = import("core/def")
local Util = import("core/util")

return def.category("Signals", function(test)
	test("getconnections", { "get_signal_cons" }, function(t, getconnections)
		local be = Instance.new("BindableEvent")
		local calls = 0
		local function handler() calls += 1 end
		local rbxConn = be.Event:Connect(handler)
		t:cleanup(function() rbxConn:Disconnect() end)

		local conns = getconnections(be.Event)
		t:must(type(conns) == "table", "returned " .. Util.fmt(conns))
		t:must(#conns == 1, "expected 1 connection, got " .. #conns)
		local c = conns[1]
		for _, key in ipairs({ "Function", "Enabled", "ForeignState", "LuaConnection", "Fire", "Disable", "Enable", "Disconnect" }) do
			local ok, v = pcall(function() return c[key] end)
			t:ok(ok and v ~= nil, "connection." .. key .. " missing")
		end
		local okF, fn = pcall(function() return c.Function end)
		t:ok(okF and rawequal(fn, handler), "connection.Function is not the handler")

		t:call("connection:Fire()", function() c:Fire() end)
		t:eq(calls, 1, "handler calls after connection:Fire()")

		t:call("connection:Disable()", function() c:Disable() end)
		be:Fire()
		task.wait()
		t:eq(calls, 1, "handler ran while the connection was disabled")
		t:call("connection:Enable()", function() c:Enable() end)
		be:Fire()
		t:waitFor(function() return calls == 2 end, 1)
		t:eq(calls, 2, "handler calls after Enable + Fire")

		t:call("connection:Disconnect()", function() c:Disconnect() end)
		t:eq(#getconnections(be.Event), 0, "connections left after Disconnect")

		local okC, cConns = pcall(getconnections, game:GetService("RunService").Heartbeat)
		t:ok(okC and type(cConns) == "table", "getconnections(RunService.Heartbeat) failed")
	end)

	test("firesignal", {}, function(t, firesignal)
		local be = Instance.new("BindableEvent")
		local got
		be.Event:Connect(function(...) got = table.pack(...) end)
		firesignal(be.Event, "kk", 2)
		t:waitFor(function() return got ~= nil end, 1)
		t:ok(got ~= nil, "handler never ran")
		if got then
			t:eq(got[1], "kk", "first argument")
			t:eq(got[2], 2, "second argument")
		end
	end)

	test("replicatesignal", {}, nil, { existsOnly = "fires to the server" })
	test("cansignalreplicate", {}, nil, { existsOnly = "presence check" })
end)
