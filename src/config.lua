-- Settings. Override any of these before the loadstring:
--   getgenv().KeysKeys = { Network = false, Categories = { "Closures", "Debug" } }
local Env = import("core/env")

local Config = {}

Config.VERSION = "0.3.0"

Config.DEFAULTS = {
	Network = true,        -- request / WebSocket tests (httpbin.org, postman/websocket.org echo)
	Timeout = 5,           -- seconds per test
	NetworkTimeout = 15,   -- seconds per network test
	Categories = nil,      -- e.g. { "Closures", "Crypt" } to run only those
	Only = nil,            -- e.g. { "hookfunction", "newcclosure" } to run only those tests
	Copy = true,           -- copy the report to the clipboard
	SaveFile = true,       -- also write workspace/KeysKeys/report_<time>.txt
	PrintReport = false,   -- also print the whole report to the console
	FullList = false,      -- add every test with its status to the end of the report
	Gui = true,            -- progress bar while running
	Diagnose = true,       -- second pass: deeper probes on everything broken/missing + compat shim
	DiagnoseReruns = 2,    -- re-run each broken test this many times to spot flaky failures
	DiagnoseTimeout = 10,  -- seconds per doctor
	Hazards = false,       -- tests that can freeze/crash the game on a buggy executor (unknown getfflag, trampoline stress)
	RiskyHooks = false,    -- also hook game.__namecall/__index. On Madium 4.0 this broke game:HttpGet until rejoin
}

local function asSet(list)
	if type(list) ~= "table" then return nil end
	local set = {}
	for _, v in ipairs(list) do set[string.lower(tostring(v))] = true end
	return set
end

function Config.load()
	local user = Env.genv().KeysKeys
	local cfg = {}
	for k, v in pairs(Config.DEFAULTS) do cfg[k] = v end
	if type(user) == "table" then
		for k, v in pairs(user) do
			if Config.DEFAULTS[k] ~= nil or k == "Categories" or k == "Only" then cfg[k] = v end
		end
	end
	cfg.Timeout = math.clamp(tonumber(cfg.Timeout) or 5, 0.5, 120)
	cfg.NetworkTimeout = math.clamp(tonumber(cfg.NetworkTimeout) or 15, 1, 300)
	cfg.DiagnoseReruns = math.clamp(math.floor(tonumber(cfg.DiagnoseReruns) or 2), 0, 10)
	cfg.DiagnoseTimeout = math.clamp(tonumber(cfg.DiagnoseTimeout) or 10, 1, 120)
	cfg.categorySet = asSet(cfg.Categories)
	cfg.onlySet = asSet(cfg.Only)
	return cfg
end

return Config
