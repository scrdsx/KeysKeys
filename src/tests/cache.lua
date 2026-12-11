local def = import("core/def")
local Util = import("core/util")

return def.category("Cache", function(test)
	test("cloneref", {}, function(t, cloneref)
		local part = Instance.new("Part")
		local clone = cloneref(part)
		t:must(typeof(clone) == "Instance", "returned " .. Util.fmt(clone))
		t:ok(not rawequal(part, clone), "returned the same reference")
		clone.Name = "KKClone"
		t:eq(part.Name, "KKClone", "write through the clone reaches the original")
		local compare = t:optional("compareinstances")
		if compare then t:eq(compare(part, clone), true, "compareinstances(original, clone)") end
		local svc = cloneref(game:GetService("Players"))
		t:eq(svc.ClassName, "Players", "cloneref(service).ClassName")
	end)

	test("compareinstances", {}, function(t, compareinstances)
		local a, b = Instance.new("Part"), Instance.new("Part")
		t:eq(compareinstances(a, a), true, "same instance")
		t:eq(compareinstances(a, b), false, "different instances")
	end)

	test("cache.iscached", {}, function(t, iscached)
		local part = Instance.new("Part")
		t:eq(iscached(part), true, "new instance is cached")
	end)

	test("cache.invalidate", {}, function(t, invalidate)
		local folder = Instance.new("Folder")
		local part = Instance.new("Part")
		part.Parent = folder
		local iscached = t:optional("cache.iscached")
		invalidate(folder:FindFirstChild("Part"))
		-- check before any lookup: FindFirstChild below puts the instance back in the cache
		if iscached then t:eq(iscached(part), false, "iscached right after invalidate") end
		t:ok(not rawequal(part, folder:FindFirstChild("Part")), "lookup after invalidate returns the old reference")
	end)

	test("cache.replace", {}, function(t, replace)
		local part = Instance.new("Part")
		local fire = Instance.new("Fire")
		t:call("cache.replace(part, fire)", replace, part, fire)
		t:ok(not rawequal(part, fire), "references merged")
	end)
end)
