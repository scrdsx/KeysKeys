local Util = import("core/util")
local P = import("diag/polyfills")
local probe = import("core/probe")

local D = {}

local URL = "https://httpbin.org/get?kk=diag"

local function bodyOk(body)
	return type(body) == "string" and string.find(body, "\"kk\": \"diag\"", 1, true) ~= nil
end

D["game:HttpGet"] = function(d)
	d:check("yielding method calls work right now (WaitForChild probe)", function()
		local ok, why = probe.yieldingNamecall()
		return ok, why
	end)
	d:check("game:HttpGet(url)", function()
		local b = game:HttpGet(URL)
		return bodyOk(b), Util.fmt(b)
	end)
	d:check("game.HttpGet(game, url) (no namecall)", function()
		local f = game.HttpGet
		local b = f(game, URL)
		return bodyOk(b), Util.fmt(b)
	end)
	d:check("game:HttpGetAsync(url)", function()
		local b = game:HttpGetAsync(URL)
		return bodyOk(b), Util.fmt(b)
	end)
	local request = d:get("request") or d:get("http_request")
	local viaRequest = request and d:check("request({ Url = url }).Body", function()
		local res = request({ Url = URL, Method = "GET" })
		return bodyOk(res.Body), Util.fmt(res.Body)
	end)
	if viaRequest then
		d:fix("load scripts with loadstring(request({ Url = url, Method = \"GET\" }).Body)() instead of game:HttpGet")
		d:shim({ path = "httpget", expr = P.httpgetViaRequest, verify = false, verifiedBy = "request route worked above",
			why = "helper: httpget(url) returns the body through request, use it instead of game:HttpGet" })
	end
	d:fix("if game:HttpGet returns the DataModel, something hooked game.__namecall and broke yields: rejoin")
end

D["request"] = function(d)
	for _, name in ipairs({ "request", "http_request", "http.request", "syn.request", "fluxus.request" }) do
		local f = d:get(name)
		if f then
			d:check(name .. " GET", function()
				local res = f({ Url = URL, Method = "GET" })
				return type(res) == "table" and res.StatusCode == 200 and bodyOk(res.Body),
					type(res) == "table" and ("status " .. tostring(res.StatusCode)) or Util.fmt(res)
			end)
		end
	end
	local request = d:get("request") or d:get("http_request")
	if request then
		d:check("http:// (not https)", function()
			local res = request({ Url = "http://httpbin.org/get", Method = "GET" })
			return res.StatusCode == 200, "status " .. tostring(res.StatusCode)
		end)
		d:check("binary body intact", function()
			local res = request({ Url = "https://httpbin.org/bytes/64?seed=1", Method = "GET" })
			return type(res.Body) == "string" and #res.Body == 64, "length " .. tostring(res.Body and #res.Body)
		end)
		d:check("redirect followed", function()
			local res = request({ Url = "https://httpbin.org/redirect/1", Method = "GET" })
			return res.StatusCode == 200, "status " .. tostring(res.StatusCode)
		end)
		d:check("response headers readable", function()
			local res = request({ Url = URL, Method = "GET" })
			local ct
			for k, v in pairs(res.Headers or {}) do
				if string.lower(k) == "content-type" then ct = v end
			end
			return ct ~= nil, "content-type " .. tostring(ct)
		end)
	end
end

D["WebSocket.connect"] = function(d)
	local connect = d:get("WebSocket.connect") or d:get("WebSocket.new")
	if type(connect) ~= "function" then return end
	for _, url in ipairs({ "wss://ws.postman-echo.com/raw", "wss://echo.websocket.org", "ws://echo.websocket.org" }) do
		d:check("connect + echo " .. url, function()
			local ws = connect(url)
			local got = false
			ws.OnMessage:Connect(function(m) if m == "KK" then got = true end end)
			ws:Send("KK")
			local t0 = Util.now()
			while not got and Util.now() - t0 < 4 do task.wait() end
			pcall(function() ws:Close() end)
			return got, got and "echo received" or "no echo in 4s"
		end)
	end
end

return D
