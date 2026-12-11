-- Builds the plain-text report that goes to the clipboard.
local Util = import("core/util")

local Report = {}

local ORDER = { "BUG", "TIMEOUT", "QUIRK", "MISSING", "SKIP", "PASS" }

function Report.summarize(results)
	local s = { total = #results, PASS = 0, QUIRK = 0, BUG = 0, MISSING = 0, SKIP = 0, TIMEOUT = 0 }
	for _, r in ipairs(results) do
		s[r.status] += 1
	end
	s.passed = s.PASS + s.QUIRK
	s.scored = s.total - s.SKIP
	s.percent = s.scored > 0 and (s.passed / s.scored * 100) or 0
	return s
end

local function categoryRows(results)
	local rows, byName = {}, {}
	for _, r in ipairs(results) do
		local row = byName[r.category]
		if not row then
			row = { name = r.category, total = 0, PASS = 0, QUIRK = 0, BUG = 0, MISSING = 0, SKIP = 0, TIMEOUT = 0 }
			byName[r.category] = row
			table.insert(rows, row)
		end
		row.total += 1
		row[r.status] += 1
	end
	return rows
end

local function issueLines(r, out)
	for _, issue in ipairs(r.issues) do
		table.insert(out, string.format("    %s %s", issue.sev == "bug" and "x" or "~", issue.msg))
	end
	for _, note in ipairs(r.notes) do
		table.insert(out, "    i " .. note)
	end
end

local function diagnosisSection(diags, add)
	if not diags or #diags == 0 then return end
	add()
	add("== DIAGNOSIS (for script makers) " .. string.rep("=", 27))
	add("+ works   - broken   > what to do   * compat shim")
	for _, d in ipairs(diags) do
		add()
		add(string.format("[%s] %s  %s", d.r.category, d.r.name, d.r.status))
		for _, l in ipairs(d.lines) do add("    " .. l) end
		for _, f in ipairs(d.fixes) do add("    > " .. f) end
		for _, s in ipairs(d.shims) do
			local state = s.unusable and ("not usable: " .. tostring(s.note))
				or s.verified and "verified, test passes with it"
				or s.verifiedBy and ("checked: " .. s.verifiedBy)
				or ("NOT verified" .. (s.note and (": " .. s.note) or ""))
			add(string.format("    * shim %s (%s)", s.path, state))
		end
	end
end

function Report.build(results, info, elapsed, cfg, diags, shimText)
	local s = Report.summarize(results)
	local out = {}
	local function add(line) table.insert(out, line or "") end

	add(string.format("KeysKeys v%s - executor function test", info.version))
	add(string.rep("=", 60))
	add(string.format("Executor : %s", info.executor))
	add(string.format("Identity : %s", info.identity))
	add(string.format("Game     : %s (PlaceId %s)", info.gameName, info.placeId))
	add(string.format("Roblox   : %s", info.robloxVersion))
	add(string.format("Date     : %s   took %.2fs", info.date, elapsed))
	add(string.format("Options  : Network %s, Hazards %s, RiskyHooks %s, Diagnose %s",
		cfg.Network and "on" or "off", cfg.Hazards and "on" or "off", cfg.RiskyHooks and "on" or "off", cfg.Diagnose and "on" or "off"))
	add()
	add(string.format("SCORE %d/%d (%.1f%%)", s.passed, s.scored, s.percent))
	add(string.format("pass %d | quirk %d | bug %d | timeout %d | missing %d | skipped %d",
		s.PASS, s.QUIRK, s.BUG, s.TIMEOUT, s.MISSING, s.SKIP))
	add()

	add(Util.pad("CATEGORY", 14) .. "  PASS   BUG  MISS  SKIP")
	for _, row in ipairs(categoryRows(results)) do
		local passed = row.PASS + row.QUIRK
		add(Util.pad(row.name, 14)
			.. Util.lpad(string.format("%d/%d", passed, row.total - row.SKIP), 6)
			.. Util.lpad(row.BUG + row.TIMEOUT, 6)
			.. Util.lpad(row.MISSING, 6)
			.. Util.lpad(row.SKIP, 6))
	end

	local function section(title, statuses)
		local lines = {}
		for _, r in ipairs(results) do
			if statuses[r.status] then
				table.insert(lines, string.format("[%s] %s%s", r.category, r.name,
					r.status == "TIMEOUT" and "  (TIMEOUT)" or (r.time > 1 and string.format("  (%.2fs)", r.time) or "")))
				issueLines(r, lines)
			end
		end
		if #lines > 0 then
			add()
			add("== " .. title .. " " .. string.rep("=", math.max(0, 56 - #title)))
			for _, l in ipairs(lines) do add(l) end
		end
	end

	section("BUGS (exists but broken)", { BUG = true, TIMEOUT = true })
	section("QUIRKS (works, but unusual)", { QUIRK = true })
	diagnosisSection(diags, add)

	local missing = {}
	for _, r in ipairs(results) do
		if r.status == "MISSING" then
			missing[r.category] = missing[r.category] or {}
			table.insert(missing[r.category], r.name)
		end
	end
	if next(missing) then
		add()
		add("== MISSING " .. string.rep("=", 49))
		for _, row in ipairs(categoryRows(results)) do
			if missing[row.name] then
				add(string.format("[%s] %s", row.name, table.concat(missing[row.name], ", ")))
			end
		end
	end

	local skipped = {}
	for _, r in ipairs(results) do
		if r.status == "SKIP" then
			table.insert(skipped, string.format("[%s] %s - %s", r.category, r.name, r.skipReason or "?"))
		end
	end
	if #skipped > 0 then
		add()
		add("== SKIPPED " .. string.rep("=", 49))
		for _, l in ipairs(skipped) do add(l) end
	end

	local aliasLines = {}
	for _, r in ipairs(results) do
		if r.aliasOnly then
			table.insert(aliasLines, string.format("%s -> only as %s", r.name, r.foundAs))
		end
	end
	if #aliasLines > 0 then
		add()
		add("== ALIAS ONLY " .. string.rep("=", 46))
		for _, l in ipairs(aliasLines) do add(l) end
	end

	local slow = {}
	for _, r in ipairs(results) do
		if r.time > 0.25 and r.status ~= "TIMEOUT" then table.insert(slow, r) end
	end
	table.sort(slow, function(a, b) return a.time > b.time end)
	if #slow > 0 then
		add()
		add("== SLOWEST " .. string.rep("=", 49))
		for i = 1, math.min(5, #slow) do
			add(string.format("%6.2fs  [%s] %s", slow[i].time, slow[i].category, slow[i].name))
		end
	end

	local passNotes = {}
	for _, r in ipairs(results) do
		if (r.status == "PASS") and r.notes then
			for _, n in ipairs(r.notes) do
				if not string.find(n, "^exists; not called") and not string.find(n, "^only found under the alias") then
					table.insert(passNotes, string.format("[%s] %s: %s", r.category, r.name, n))
				end
			end
		end
	end
	if #passNotes > 0 then
		add()
		add("== NOTES FROM PASSING TESTS " .. string.rep("=", 32))
		for _, l in ipairs(passNotes) do add(l) end
	end

	if info.extra and #info.extra > 0 then
		add()
		add("== INFO " .. string.rep("=", 52))
		for _, l in ipairs(info.extra) do add(l) end
	end

	if cfg.FullList then
		add()
		add("== ALL " .. string.rep("=", 53))
		for _, status in ipairs(ORDER) do
			for _, r in ipairs(results) do
				if r.status == status then
					add(string.format("%-7s [%s] %s", status, r.category, r.name))
				end
			end
		end
	end

	if shimText then
		add()
		add("== COMPAT SHIM (paste at the top of a script) " .. string.rep("=", 14))
		add(shimText)
	end

	add()
	return table.concat(out, "\n"), s
end

return Report
