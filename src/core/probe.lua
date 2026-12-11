-- Quick health checks other tests reuse.
local Probe = {}

-- obj:WaitForChild(missing, timeout) yields, then must return nil. A broken __namecall chain often returns
-- self (the object) instead, which is exactly what game:HttpGet returning the DataModel looks like.
function Probe.yieldingNamecall()
	local ok, res = pcall(function()
		local folder = Instance.new("Folder")
		return folder:WaitForChild("kk_never_exists", 0.05), folder
	end)
	if not ok then return false, "threw: " .. tostring(res) end
	if res ~= nil then return false, "WaitForChild(missing, 0.05) returned " .. tostring(res) .. " instead of nil" end
	return true
end

return Probe
