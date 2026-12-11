-- Lua expressions used as shim values. Each is self-contained except for get(...) from the shim prelude.
-- They are strings because they are both compiled for verification and written into the shim file.
local P = {}

P.base64encode = [[(function()
	local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	return function(data)
		data = tostring(data)
		local out = {}
		for i = 1, #data, 3 do
			local a, b, c = string.byte(data, i, i + 2)
			local n = a * 65536 + (b or 0) * 256 + (c or 0)
			local s1, s2, s3, s4 = bit32.rshift(n, 18), bit32.band(bit32.rshift(n, 12), 63), bit32.band(bit32.rshift(n, 6), 63), bit32.band(n, 63)
			out[#out + 1] = string.sub(chars, s1 + 1, s1 + 1) .. string.sub(chars, s2 + 1, s2 + 1)
				.. (b and string.sub(chars, s3 + 1, s3 + 1) or "=") .. (c and string.sub(chars, s4 + 1, s4 + 1) or "=")
		end
		return table.concat(out)
	end
end)()]]

P.base64decode = [[(function()
	local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local map = {}
	for i = 1, 64 do map[string.byte(chars, i)] = i - 1 end
	return function(data)
		data = string.gsub(tostring(data), "[^%w%+/]", "")
		local out = {}
		local n, bits = 0, 0
		for i = 1, #data do
			n = bit32.bor(bit32.lshift(n, 6), map[string.byte(data, i)])
			bits += 6
			if bits >= 8 then
				bits -= 8
				out[#out + 1] = string.char(bit32.band(bit32.rshift(n, bits), 255))
				n = bit32.band(n, bit32.lshift(1, bits) - 1)
			end
		end
		return table.concat(out)
	end
end)()]]

-- loadstring that returns nil, err on a syntax error instead of throwing.
P.loadstringSafe = [[(function(orig)
	return function(source, chunkname)
		local ok, fn, err = pcall(orig, source, chunkname)
		if ok then return fn, err end
		return nil, tostring(fn)
	end
end)(get("loadstring"))]]

P.firesignalViaConnections = [[function(signal, ...)
	for _, connection in ipairs(get("getconnections")(signal)) do
		connection:Fire(...)
	end
end]]

P.isreadonlyFrozen = [[function(t)
	return table.isfrozen(t)
end]]

-- UNC: getscripthash = SHA384 of the script's bytecode.
P.getscripthashViaBytecode = [[function(script)
	local bytecode = get("getscriptbytecode")(script)
	if bytecode == nil or bytecode == "" then return nil end
	return get("crypt.hash")(bytecode, "sha384")
end]]

-- Reads a hidden property by making it scriptable for one read.
P.gethiddenpropertyViaScriptable = [[function(instance, property)
	local ok, value = pcall(function() return instance[property] end)
	if ok then return value, false end
	local setscriptable = get("setscriptable")
	local was = setscriptable(instance, property, true)
	local ok2, hidden = pcall(function() return instance[property] end)
	setscriptable(instance, property, was == true)
	if not ok2 then error(hidden, 2) end
	return hidden, true
end]]

P.cloneref = [[function(instance)
	return instance
end]]

P.httpgetViaRequest = [[function(url)
	local response = get("request")({ Url = url, Method = "GET" })
	return response.Body
end]]

P.alias = function(name)
	return string.format("get(%q)", name)
end

return P
