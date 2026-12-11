-- Header info for the report. Every field degrades to "?" instead of erroring.
local Env = import("core/env")

local Info = {}

local function try(f, ...)
	local ok, a, b = pcall(f, ...)
	if ok then return a, b end
	return nil
end

function Info.collect(version)
	local info = { version = version, extra = {} }

	local ident = Env.get("identifyexecutor") or Env.get("getexecutorname")
	local name, ver
	if type(ident) == "function" then name, ver = try(ident) end
	info.executor = name and (tostring(name) .. (ver and (" " .. tostring(ver)) or "")) or "unknown (no identifyexecutor)"

	local getId = Env.get("getthreadidentity") or Env.get("getidentity") or Env.get("getthreadcontext")
	info.identity = type(getId) == "function" and tostring(try(getId) or "?") or "?"

	info.placeId = tostring(try(function() return game.PlaceId end) or "?")
	info.gameName = tostring(try(function()
		return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name
	end) or try(function() return game.Name end) or "?")
	info.robloxVersion = tostring(try(function() return version() end) or "?")
	info.date = os.date("%Y-%m-%d %H:%M:%S")
	return info
end

return Info
