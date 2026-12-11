-- Small helpers shared by the harness and the tests.
local Util = {}

Util.now = (type(tick) == "function" and tick) or os.clock

local function typeOf(v)
	if type(typeof) == "function" then
		return typeof(v)
	end
	return type(v)
end
Util.typeOf = typeOf

local function isPrintable(s)
	return not string.find(s, "[%z\1-\8\11\12\14-\31\127-\255]")
end

local function escape(s)
	return (string.gsub(s, "[%c\"\\]", function(c)
		if c == "\n" then return "\\n" end
		if c == "\t" then return "\\t" end
		if c == "\"" then return "\\\"" end
		if c == "\\" then return "\\\\" end
		return string.format("\\%d", string.byte(c))
	end))
end

-- One-line, length-limited description of any value, for issue messages.
function Util.fmt(v)
	local ty = typeOf(v)
	if ty == "string" then
		if not isPrintable(v) then
			return string.format("<binary %d bytes>", #v)
		end
		local s = v
		if #s > 70 then
			s = string.sub(s, 1, 67) .. "..."
		end
		return "\"" .. escape(s) .. "\""
	elseif ty == "Instance" then
		local okC, cls = pcall(function() return v.ClassName end)
		local okN, name = pcall(function() return v.Name end)
		return string.format("Instance(%s \"%s\")", okC and cls or "?", okN and tostring(name) or "?")
	elseif ty == "table" then
		local n = 0
		for _ in pairs(v) do
			n += 1
			if n >= 1000 then break end
		end
		return string.format("table(%s%d keys)", n >= 1000 and ">=" or "", n)
	elseif ty == "function" then
		return "function"
	end
	return tostring(v)
end

-- Error values can be anything; make them a single line string.
function Util.errstr(e)
	local s = type(e) == "string" and e or Util.fmt(e)
	s = string.gsub(s, "[\r\n]+", " | ")
	if #s > 160 then
		s = string.sub(s, 1, 157) .. "..."
	end
	return s
end

function Util.pad(s, n)
	s = tostring(s)
	if #s >= n then return s end
	return s .. string.rep(" ", n - #s)
end

function Util.lpad(s, n)
	s = tostring(s)
	if #s >= n then return s end
	return string.rep(" ", n - #s) .. s
end

function Util.contains(list, value)
	if type(list) ~= "table" then return false end
	for _, x in pairs(list) do
		if rawequal(x, value) then return true end
	end
	return false
end

function Util.count(t)
	local n = 0
	for _ in pairs(t) do n += 1 end
	return n
end

function Util.isHex(s, len)
	return type(s) == "string" and (len == nil or #s == len) and string.find(s, "^%x+$") ~= nil
end

-- A LocalScript that has bytecode, for the script tests. nil when the game has none on the client.
function Util.findLocalScript()
	local ok, found = pcall(function()
		local lp = game:GetService("Players").LocalPlayer
		local char = lp and lp.Character
		local animate = char and char:FindFirstChild("Animate")
		if animate and animate:IsA("LocalScript") then return animate end
		local ps = lp and lp:FindFirstChildOfClass("PlayerScripts")
		if ps then
			for _, d in ipairs(ps:GetDescendants()) do
				if d:IsA("LocalScript") then return d end
			end
		end
		for _, d in ipairs(game:GetDescendants()) do
			if d:IsA("LocalScript") then return d end
		end
		return nil
	end)
	return ok and found or nil
end

function Util.service(name)
	local ok, s = pcall(function() return game:GetService(name) end)
	return ok and s or nil
end

return Util
