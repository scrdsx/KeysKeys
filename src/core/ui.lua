-- Tiny progress bar while the tests run. Everything is pcall'd: a broken gethui/CoreGui must never stop the test run.
local Env = import("core/env")

local UI = {}
UI.__index = UI

local function parentGui()
	local gethui = Env.get("gethui")
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and typeof(h) == "Instance" then return h end
	end
	local ok, core = pcall(function() return game:GetService("CoreGui") end)
	if ok then return core end
	local ok2, pg = pcall(function() return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui", 3) end)
	return ok2 and pg or nil
end

function UI.new(total)
	local self = setmetatable({ total = total }, UI)
	pcall(function()
		local gui = Instance.new("ScreenGui")
		gui.Name = "KeysKeys"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 999
		gui.IgnoreGuiInset = true

		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0)
		frame.Position = UDim2.new(0.5, 0, 0, 14)
		frame.Size = UDim2.fromOffset(360, 54)
		frame.BackgroundColor3 = Color3.fromRGB(18, 18, 20)
		frame.BorderSizePixel = 0
		frame.Parent = gui
		Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 6)
		local stroke = Instance.new("UIStroke", frame)
		stroke.Color = Color3.fromRGB(55, 55, 60)

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(12, 7)
		label.Size = UDim2.new(1, -24, 0, 22)
		label.Font = Enum.Font.Code
		label.TextSize = 14
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = Color3.fromRGB(230, 230, 235)
		label.Text = "KeysKeys  starting"
		label.Parent = frame

		local track = Instance.new("Frame")
		track.Position = UDim2.fromOffset(12, 36)
		track.Size = UDim2.new(1, -24, 0, 6)
		track.BackgroundColor3 = Color3.fromRGB(40, 40, 45)
		track.BorderSizePixel = 0
		track.Parent = frame
		Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = Color3.fromRGB(235, 235, 240)
		fill.BorderSizePixel = 0
		fill.Parent = track
		Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

		gui.Parent = parentGui()
		self.gui, self.label, self.fill = gui, label, fill
	end)
	return self
end

function UI:update(done, current, bugs, total)
	if not self.label then return end
	total = total or self.total
	pcall(function()
		self.label.Text = string.format("KeysKeys  %d/%d  %s%s", done, total, current,
			bugs > 0 and string.format("  [%d bugs]", bugs) or "")
		self.fill.Size = UDim2.fromScale(total > 0 and done / total or 1, 1)
	end)
end

function UI:finish(headline, dest)
	if not self.gui then return end
	pcall(function()
		self.label.Text = "KeysKeys  " .. headline
		self.fill.Size = UDim2.fromScale(1, 1)
		task.delay(8, function() pcall(function() self.gui:Destroy() end) end)
		local sub = self.label:Clone()
		sub.Position = UDim2.fromOffset(12, 46)
		sub.TextSize = 12
		sub.TextColor3 = Color3.fromRGB(150, 150, 158)
		sub.Text = "-> " .. dest
		sub.Parent = self.label.Parent
		self.label.Parent.Size = UDim2.fromOffset(360, 72)
	end)
end

return UI
