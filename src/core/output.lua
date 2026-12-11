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

function Output.deliver(text, summary, cfg)
	local where = {}
	local copiedWith = cfg.Copy and Output.copy(text) or nil
	if copiedWith then table.insert(where, "clipboard") end
	local path = cfg.SaveFile and Output.save(text) or nil
	if path then table.insert(where, "workspace/" .. path) end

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
