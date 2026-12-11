-- Gets the report out: clipboard first, then a file in the workspace folder, then the console as a last resort.
local Env = import("core/env")

local Output = {}

local CLIPBOARD = { "setclipboard", "toclipboard", "set_clipboard", "Clipboard.set", "syn.write_clipboard" }

function Output.copy(text)
	for _, name in ipairs(CLIPBOARD) do
		local f = Env.get(name)
		if type(f) == "function" and pcall(f, text) then
			return name
		end
	end
	return nil
end

function Output.save(text)
	local writefile = Env.get("writefile")
	if type(writefile) ~= "function" then return nil end
	local makefolder, isfolder = Env.get("makefolder"), Env.get("isfolder")
	pcall(function()
		if makefolder and not (isfolder and isfolder("KeysKeys")) then makefolder("KeysKeys") end
	end)
	local path = "KeysKeys/report_" .. os.date("%Y%m%d_%H%M%S") .. ".txt"
	if pcall(writefile, path, text) then return path end
	if pcall(writefile, "KeysKeys_report.txt", text) then return "KeysKeys_report.txt" end
	return nil
end

function Output.notify(title, text)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = title, Text = text, Duration = 8 })
	end)
end

local function saveShim(shimText, info)
	local writefile = Env.get("writefile")
	if not shimText or type(writefile) ~= "function" then return nil end
	local name = string.gsub(string.lower(tostring(info.executor)), "[^%w]+", "_")
	local path = "KeysKeys/compat_" .. name .. ".lua"
	if pcall(writefile, path, shimText) then return path end
	return nil
end

function Output.deliver(text, summary, cfg, shimText, info)
	local where = {}
	local copiedWith = cfg.Copy and Output.copy(text) or nil
	if copiedWith then table.insert(where, "clipboard") end
	local path = cfg.SaveFile and Output.save(text) or nil
	if path then table.insert(where, "workspace/" .. path) end
	local shimPath = cfg.SaveFile and saveShim(shimText, info) or nil
	if shimPath then table.insert(where, "workspace/" .. shimPath) end

	if cfg.PrintReport or not copiedWith then
		for line in string.gmatch(text, "[^\n]*") do
			print(line)
		end
	end

	local headline = string.format("%d/%d (%.1f%%), %d bugs, %d missing", summary.passed, summary.scored, summary.percent,
		summary.BUG + summary.TIMEOUT, summary.MISSING)
	local dest = #where > 0 and table.concat(where, " + ") or "console only (no clipboard/writefile)"
	print("[KeysKeys] " .. headline .. " -> " .. dest)
	Output.notify("KeysKeys", headline .. (copiedWith and "\nreport copied" or ""))
	return dest, headline
end

return Output
