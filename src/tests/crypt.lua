local def = import("core/def")
local Util = import("core/util")

local ALL_BYTES = (function()
	local t = {}
	for i = 0, 255 do t[#t + 1] = string.char(i) end
	return table.concat(t)
end)()

-- Known digests of "test".
local DIGESTS = {
	md5 = "098f6bcd4621d373cade4e832627b4f6",
	sha1 = "a94a8fe5ccb19ba61c4c0873d391e987982fbbd3",
	sha224 = "90a3ed9e32b2aaf4c61c410eb925426119e1a9dc53d4286ade99a809",
	sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
	sha384 = "768412320f7b0aa5812fce428dc4706b3cae50e02a64caa16a782249bfe8efc4b7ef1ccb126255d196047dfedf17a0a9",
	sha512 = "ee26b0dd4af7e749aa1a8ee3c10ae9923f618980772e473f8819a5d4940e0db27ac185f8a0e1d5f84f88bc887fd67b143732c304cc5fa9ad8e6f57f50028a8ff",
	["sha3-256"] = "36f028580bb02cc8272a9a020f4200e346e276ae664e45ee80745574e2f5ab80",
}
local DIGEST_ORDER = { "md5", "sha1", "sha224", "sha256", "sha384", "sha512", "sha3-256" }

local B64_ENCODE = { "crypt.base64.encode", "crypt.base64_encode", "base64_encode", "base64.encode" }
local B64_DECODE = { "crypt.base64.decode", "crypt.base64_decode", "base64_decode", "base64.decode" }

return def.category("Crypt", function(test)
	test("crypt.base64encode", B64_ENCODE, function(t, encode)
		t:eq(encode("KeysKeys!"), "S2V5c0tleXMh", "encode(\"KeysKeys!\")")
		t:eq(encode("test"), "dGVzdA==", "encode with padding")
		t:eq(encode(""), "", "encode(\"\")")
		local decode = t:optional("crypt.base64decode", B64_DECODE)
		if decode then
			t:eq(decode(encode(ALL_BYTES)) == ALL_BYTES, true, "all 256 byte values round trip")
		end
	end)

	test("crypt.base64decode", B64_DECODE, function(t, decode)
		t:eq(decode("S2V5c0tleXMh"), "KeysKeys!", "decode")
		t:eq(decode("dGVzdA=="), "test", "decode with padding")
		t:eq(decode(""), "", "decode(\"\")")
		local okNoPad, noPad = pcall(decode, "dGVzdA")
		t:soft(okNoPad and noPad == "test", "unpadded input: " .. (okNoPad and Util.fmt(noPad) or Util.errstr(noPad)))
	end)

	test("crypt.hash", {}, function(t, hash)
		local supported = {}
		for _, algo in ipairs(DIGEST_ORDER) do
			local ok, out = pcall(hash, "test", algo)
			if ok and type(out) == "string" then
				if string.lower(out) == DIGESTS[algo] then
					table.insert(supported, algo)
				else
					t:ok(false, algo .. " gave a wrong digest: " .. Util.fmt(out))
				end
			elseif algo == "sha256" or algo == "md5" or algo == "sha1" then
				t:ok(false, algo .. " not supported: " .. (ok and Util.fmt(out) or Util.errstr(out)))
			end
		end
		t:note("algorithms that work: " .. (#supported > 0 and table.concat(supported, ", ") or "none"))
		local okCase, upper = pcall(hash, "test", "SHA256")
		t:soft(okCase and type(upper) == "string" and string.lower(upper) == DIGESTS.sha256, "algorithm name is case-sensitive (\"SHA256\" failed)")
	end)

	test("crypt.generatebytes", {}, function(t, generatebytes)
		local decode = t:need("crypt.base64decode", B64_DECODE)
		local out = generatebytes(16)
		t:must(type(out) == "string", "returned " .. Util.fmt(out))
		local ok, raw = pcall(decode, out)
		t:ok(ok and #raw == 16, "base64 of 16 bytes expected, decoded length " .. (ok and #raw or "error"))
		t:ok(generatebytes(16) ~= out, "two calls returned the same bytes")
	end)

	test("crypt.generatekey", {}, function(t, generatekey)
		local decode = t:need("crypt.base64decode", B64_DECODE)
		local key = generatekey()
		t:must(type(key) == "string", "returned " .. Util.fmt(key))
		local ok, raw = pcall(decode, key)
		t:ok(ok and #raw == 32, "key should be 32 bytes, decoded length " .. (ok and #raw or "error"))
		t:ok(generatekey() ~= key, "two calls returned the same key")
	end)

	test("crypt.encrypt", {}, function(t, encrypt)
		local decrypt = t:need("crypt.decrypt")
		local generatekey = t:need("crypt.generatekey")
		local key = generatekey()
		local data = "KeysKeys secret " .. ALL_BYTES
		local enc, iv = encrypt(data, key, nil, "CBC")
		t:must(type(enc) == "string", "CBC encrypt returned " .. Util.fmt(enc))
		t:type(iv, "string", "generated IV (second return)")
		t:ok(enc ~= data, "ciphertext equals plaintext")
		local dec = decrypt(enc, key, iv, "CBC")
		t:ok(dec == data, "CBC round trip mismatch: " .. Util.fmt(dec))

		local modes = {}
		for _, mode in ipairs({ "ECB", "CTR", "CFB", "OFB", "GCM" }) do
			local ok = pcall(function()
				local e, i = encrypt("kk mode test", key, nil, mode)
				assert(decrypt(e, key, i, mode) == "kk mode test")
			end)
			if ok then table.insert(modes, mode) end
		end
		t:note("modes that round trip besides CBC: " .. (#modes > 0 and table.concat(modes, ", ") or "none"))
	end)

	test("crypt.decrypt", {}, function(t, decrypt)
		local encrypt = t:need("crypt.encrypt")
		local key, otherKey = t:need("crypt.generatekey")(), t:need("crypt.generatekey")()
		local enc, iv = encrypt("kk", key, nil, "CBC")
		local ok, wrong = pcall(decrypt, enc, otherKey, iv, "CBC")
		t:ok(not ok or wrong ~= "kk", "wrong key still decrypted")
	end)

	test("lz4compress", {}, function(t, lz4compress)
		local lz4decompress = t:need("lz4decompress")
		local data = string.rep("KeysKeys lz4 ", 64) .. ALL_BYTES
		local packed = lz4compress(data)
		t:must(type(packed) == "string", "returned " .. Util.fmt(packed))
		t:ok(#packed < #data, string.format("compressed %d -> %d bytes (not smaller)", #data, #packed))
		local unpacked = lz4decompress(packed, #data)
		t:ok(unpacked == data, "round trip mismatch: " .. Util.fmt(unpacked))
	end)

	test("lz4decompress", {}, function(t, lz4decompress)
		local lz4compress = t:need("lz4compress")
		local packed = lz4compress("")
		local ok, v = pcall(lz4decompress, packed, 0)
		t:soft(ok and v == "", "empty string round trip: " .. (ok and Util.fmt(v) or Util.errstr(v)))
	end)
end)
