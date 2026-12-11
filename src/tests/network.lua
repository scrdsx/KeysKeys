-- Talks to httpbin.org (HTTP echo) and ws.postman-echo.com / echo.websocket.org (WebSocket echo). Turn off with Network = false.
local def = import("core/def")
local Util = import("core/util")

local ECHO_SERVERS = { "wss://ws.postman-echo.com/raw", "wss://echo.websocket.org" }
local REQUEST_ALIASES = { "http_request", "http.request", "syn.request", "fluxus.request" }
local INTERESTING_HEADERS = { "user-agent", "fingerprint", "exploit", "identifier", "hwid", "executor", "roblox" }

local function decode(body)
	local ok, data = pcall(function() return game:GetService("HttpService"):JSONDecode(body) end)
	return ok and data or nil
end

return def.category("Network", function(test)
	test("request", REQUEST_ALIASES, function(t, request)
		local res = request({ Url = "https://httpbin.org/get?kk=1", Method = "GET" })
		t:must(type(res) == "table", "GET returned " .. Util.fmt(res))
		t:eq(res.StatusCode, 200, "GET StatusCode")
		t:eq(res.Success, true, "GET Success")
		t:type(res.Headers, "table", "response Headers")
		t:type(res.StatusMessage, "string", "StatusMessage")
		local data = decode(res.Body)
		t:ok(data ~= nil, "GET body is not the expected JSON: " .. Util.fmt(res.Body))
		if data and type(data.args) == "table" then
			t:eq(data.args.kk, "1", "query string reached the server")
		end
		if data and type(data.headers) == "table" then
			for name, value in pairs(data.headers) do
				local lower = string.lower(name)
				for _, key in ipairs(INTERESTING_HEADERS) do
					if string.find(lower, key, 1, true) then
						t:info(string.format("request header sent: %s: %s", name, tostring(value)))
						break
					end
				end
			end
		end

		local post = request({
			Url = "https://httpbin.org/post",
			Method = "POST",
			Body = "KK_BODY",
			Headers = { ["Content-Type"] = "text/plain", ["X-KK"] = "yes" },
		})
		local pdata = type(post) == "table" and decode(post.Body)
		t:ok(pdata and pdata.data == "KK_BODY", "POST body did not arrive")
		t:ok(pdata and type(pdata.headers) == "table" and pdata.headers["X-Kk"] == "yes", "custom header did not arrive")

		local notFound = request({ Url = "https://httpbin.org/status/404", Method = "GET" })
		t:eq(type(notFound) == "table" and notFound.StatusCode, 404, "404 StatusCode")
		t:eq(type(notFound) == "table" and notFound.Success, false, "404 Success")
	end, { network = true })

	test("game:HttpGet", {}, function(t)
		local ok, body = pcall(function() return game:HttpGet("https://httpbin.org/get?kk=2") end)
		t:must(ok, "game:HttpGet threw: " .. Util.errstr(body))
		if typeof(body) == "Instance" then
			local probe = import("core/probe")
			local okY, why = probe.yieldingNamecall()
			t:note(okY and "other yielding methods still work, only HttpGet returns the DataModel"
				or ("all yielding methods are broken right now: " .. tostring(why)))
			local okNative, nativeBody = pcall(function()
				local HttpGet = game.HttpGet
				return HttpGet(game, "https://httpbin.org/get?kk=2")
			end)
			t:note("game.HttpGet(game, url) without namecall gives " .. (okNative and Util.fmt(nativeBody) or Util.errstr(nativeBody)))
		end
		local data = decode(body)
		t:ok(data and type(data.args) == "table" and data.args.kk == "2", "unexpected body: " .. Util.fmt(body))
	end, { builtin = true, network = true })

	test("WebSocket.connect", { "WebSocket.new", "syn.websocket.connect" }, function(t, connect)
		local ws, errors = nil, {}
		for _, url in ipairs(ECHO_SERVERS) do
			local ok, res = pcall(connect, url)
			if ok and res ~= nil then
				ws = res
				t:note("echo server: " .. url)
				break
			end
			table.insert(errors, url .. ": " .. Util.errstr(res))
		end
		if not ws then
			local allDns = true
			for _, e in ipairs(errors) do
				if not string.find(string.lower(e), "resolve", 1, true) then allDns = false end
			end
			if allDns then t:skip("no echo server reachable (DNS)") end
			t:must(false, "connect failed: " .. table.concat(errors, " ; "))
		end
		t:cleanup(function() pcall(function() ws:Close() end) end)
		local onMessage = ws.OnMessage
		t:must(onMessage ~= nil, "no OnMessage event")
		t:ok(ws.OnClose ~= nil, "no OnClose event")
		local got = {}
		onMessage:Connect(function(msg) table.insert(got, msg) end)
		ws:Send("KK_PING")
		t:waitFor(function()
			for _, m in ipairs(got) do
				if m == "KK_PING" then return true end
			end
			return false
		end, 8)
		t:ok(Util.contains(got, "KK_PING"), "echo never came back (" .. #got .. " messages received)")
		local closed = false
		pcall(function() ws.OnClose:Connect(function() closed = true end) end)
		t:call("ws:Close()", function() ws:Close() end)
		t:waitFor(function() return closed end, 3)
		t:soft(closed, "OnClose did not fire after Close()")
	end, { network = true })
end)
