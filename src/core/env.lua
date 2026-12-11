-- Finds executor functions by name ("crypt.hash", "debug.getupvalue") in getgenv, the script env and _G,
-- and reports which aliases of a name exist.
local Env = {}

local roots = {}
local function addRoot(r)
	if type(r) ~= "table" then return end
	for _, existing in ipairs(roots) do
		if rawequal(existing, r) then return end
	end
	table.insert(roots, r)
end

pcall(function() addRoot(getgenv()) end)
pcall(function() addRoot(getfenv(0)) end)
pcall(function() addRoot(getfenv(1)) end)
pcall(function() addRoot(_G) end)

local function walk(root, path)
	local cur = root
	for part in string.gmatch(path, "[^%.]+") do
		if type(cur) ~= "table" then return nil end
		cur = cur[part]
		if cur == nil then return nil end
	end
	return cur
end

function Env.get(path)
	for _, root in ipairs(roots) do
		local ok, v = pcall(walk, root, path)
		if ok and v ~= nil then return v end
	end
	return nil
end

-- Returns value, the name it was found under, and every alias that exists.
function Env.resolve(name, aliases)
	local found = {}
	for _, alias in ipairs(aliases or {}) do
		if Env.get(alias) ~= nil then
			table.insert(found, alias)
		end
	end
	local main = Env.get(name)
	if main ~= nil then
		return main, name, found
	end
	if found[1] then
		return Env.get(found[1]), found[1], found
	end
	return nil, nil, found
end

function Env.genv()
	local ok, g = pcall(function() return getgenv() end)
	if ok and type(g) == "table" then return g end
	return _G
end

return Env
