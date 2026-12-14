-- The grade and tunnel floor lines, and the 40456 tooltip port: build 40456
-- names a script in the action (getProposalStringsScript, "file.script@fn")
-- that the engine calls with only (proposal, proposalData), in a Lua state
-- of its own (pier spike e2e 2026-12-04: nothing the GUI set was seen
-- there), and reads its global data(), as for every .script.lua. base's
-- init.lua treats a global assignment as an error, so data() is the only
-- global, set without tripping that check (the end of this file); the table
-- is returned too. rtr_grade.script.lua (the GUI side) loads it for the
-- same lines on 40444 and for the name to put in the action.
local M = {}

local GRADE = "road_tunnel_ramp::/road_tunnel_ramp/grade.lua"

-- Logs only failures, once each: the lines run on every cursor move. No
-- output at all (neither debugPrint nor print in this state) must not break
-- the tooltip; msg may be a function, so a line already out costs nothing.
local reported = {}
local function report(key, msg)
	if reported[key] then return end
	reported[key] = true
	local out = debugPrint or print
	if type(out) ~= "function" then return end
	local ok, text = pcall(function() return type(msg) == "function" and msg() or msg end)
	if not ok then text = key .. " (message failed: " .. tostring(text) .. ")" end
	pcall(out, "[road_tunnel_ramp] " .. tostring(text))
end
M.report = report

-- grade.lua is loaded on first use, not at load: whether a mod's require
-- works in the engine's script state is untried, and the chain below must
-- still give the earlier lines when it does not.
local gradeModule
local function getGrade()
	if gradeModule == nil then
		local ok, g = false, "no require"
		if type(require) == "function" then ok, g = pcall(require, GRADE) end
		if not (ok and type(g) == "table") and type(ug_require) == "function" then ok, g = pcall(ug_require, GRADE) end
		gradeModule = ok and type(g) == "table" and g or false
		if not gradeModule then report("nograde", function() return "cannot load " .. GRADE .. ": " .. tostring(g) end) end
	end
	return gradeModule or nil
end

-- Builder and proposal fields are engine types; read them defensively.
-- Script params arrive as numbers[index] values (script_param_util), same
-- as updateFn.
local function readList(list)
	local out = {}
	if type(list) == "table" then
		for i = 1, #list do out[i] = list[i] end
		return out
	end
	local ok = pcall(function()
		for i = 1, #list do out[i] = list[i] end
	end)
	if not ok then
		pcall(function()
			for i = 0, list:size() - 1 do out[#out + 1] = list:at(i) end
		end)
	end
	return out
end
M.readList = readList

local function readParam(params, key)
	local ok, v = pcall(function() return params[key] end)
	if ok and v ~= nil then return v end
	ok, v = pcall(function() return params:at(key) end)
	if ok then return v end
	return nil
end

-- A ramp placed before 1.4 holds its length and depth under the old keys
-- (grade.OLD_KEYS); its settings window rebuilds from those params.
local function readRampParam(params, key, grade)
	-- the old key wins, as in ramp_geometry.value
	local v = grade.OLD_KEYS[key] and readParam(params, grade.OLD_KEYS[key])
	if v == nil then v = readParam(params, key) end
	return v
end

local function text(key, fallback)
	local ok, v = pcall(_, key)
	if ok and type(v) == "string" and v ~= "" and v ~= key then return v end
	return fallback
end

local function label()
	return text("rtr_grade_label", "Max grade")
end

-- source: the tool's constructionBuilder (40444), or what the proposal
-- holds of it (40456, sourceOf): its constructions and params.
function M.isRamp(source)
	local grade = getGrade()
	return grade ~= nil and grade.isRamp(readList(source.constructions))
end

-- "median" or "ramp" for one of them, else nil: the menu memory keeps the
-- two apart (road_tunnel_ramp/menu_memory.lua).
function M.kind(source)
	local grade = getGrade()
	if grade == nil then return nil end
	local list = readList(source.constructions)
	if grade.isMedian(list) then return "median" end
	if grade.isRamp(list) then return "ramp" end
	return nil
end

-- The params the lines read: the length (Auto looks up the street,
-- curvature and depth; in 1.5's menu constructOpt56 is the grade target and
-- the length rtr_ramp_length, grade.isNewForm), the approach, the runout
-- (the floor line's end of the tunnel). On the median, rtr_street goes
-- through the same mapping as median_geometry.centreOf (one of its CENTRES
-- 1, 2, 3, 8, else the cars-only 8), so Auto looks up the street it
-- builds; on the ramp, missing: grade.lua's 3.
local function rampParams(source, grade)
	local params = source.params
	local p = {}
	for _, key in ipairs({ grade.LENGTH_KEY, grade.DEPTH_KEY, "rtr_curvature", "rtr_street" }) do
		p[key] = readRampParam(params, key, grade)
	end
	-- grade.lua older than this file has no RAMP_LENGTH_KEY (not expected:
	-- one mod folder)
	local rampLengthKey = grade.RAMP_LENGTH_KEY or "rtr_ramp_length"
	p[rampLengthKey] = readParam(params, rampLengthKey)
	p.rtr_runout = readParam(params, "rtr_runout")
	p.rtr_approach = readParam(params, "rtr_approach")
	if grade.isMedian(readList(source.constructions)) then
		local n = tonumber(p.rtr_street)
		if n and n == n then n = math.floor(n + 0.5) end
		if not (n == 1 or n == 2 or n == 3 or n == 8) then n = 8 end
		p.rtr_street = n
	end
	return p
end

M.rampParams = rampParams

-- Whether the engine's params were read at all: the length's key, or 1.5's
-- (its menu has both; one of them is enough to tell which form, grade.lua).
local function paramsRead(p, grade)
	return p[grade.LENGTH_KEY] ~= nil or p[grade.RAMP_LENGTH_KEY or "rtr_ramp_length"] ~= nil
end

local function gradeLine(source)
	if not M.isRamp(source) then return nil end
	local grade = getGrade()
	local p = rampParams(source, grade)
	-- A grade computed from defaults would look right but be wrong, so
	-- show nothing when the engine's params can't be read.
	if not paramsRead(p, grade) then
		report("noparams", "grade line: params not readable, line skipped")
		return nil
	end
	-- Under Auto the line also says the length it builds (the slider
	-- shows only "Auto"), and which Auto: the gentle one has its own words
	-- so the line tells the two apart. grade.isGentle is missing in a
	-- grade.lua older than this file (not expected: one mod folder).
	local tail
	if grade.isAuto(p) then
		local gentle = grade.isGentle and grade.isGentle(p)
		local template = gentle and grade.formatGentle(text("rtr_grade_auto_gentle", " (Auto, max {grade}%: {length}m)"))
			or text("rtr_grade_auto", " (Auto: {length}m)")
		tail = grade.formatAutoTail(template, grade.lengthOf(p))
	end
	return grade.formatLine(label(), grade.maxGrade(p), tail)
end

-- The tunnel floor: the elevation of the road where the ramp's tunnel ends
-- (grade.tunnelFloor: the proposal's origin height, D below it, tilted by
-- the transf), and the depth. Asked for by the user through 統括
-- (2026-12-11: 「設置時のツールチップに、トンネル側の高さの行を 1 行追加して
-- ください。ramp と median の両方です。」), to line the tunnel up with what
-- it is to meet. It reads no terrain. Nothing to place or no transf: no
-- line, not reported.
local function floorLine(source, proposal)
	if proposal == nil then return nil end
	local grade = getGrade()
	if grade == nil or type(grade.tunnelFloor) ~= "function" then return nil end
	local p = rampParams(source, grade)
	if not paramsRead(p, grade) then return nil end
	local okSize, size = pcall(function() return proposal.toAdd_native:size() end)
	if okSize and type(size) == "number" and size < 1 then return nil end
	local ok, transf = pcall(function() return proposal.toAdd_native:at(1).transf end)
	if not ok or transf == nil then return nil end
	-- Mat4f (column-major, 1-based): 3 / 11 the z of local x / z, 15 the
	-- origin's z
	local m = {}
	for _, i in ipairs({ 3, 11, 15 }) do
		local okI, v = pcall(function() return transf[i] end)
		if okI and type(v) == "number" then m[i] = v end
	end
	-- as ramp_geometry reads rtr_runout: 10 .. 100, 30 when missing
	local runout = tonumber(p.rtr_runout)
	if runout == nil or runout ~= runout then runout = 30 end
	runout = math.max(10, math.min(100, runout))
	local elevation, depth = grade.tunnelFloor(p, m, nil, runout)
	if elevation == nil then return nil end
	return grade.formatFloorLine(text("rtr_floor_line", "Tunnel floor: elevation {elevation} m (depth {depth} m)"), elevation, depth)
end

-- Our lines for source (nil when there are none), each failing alone: a
-- terrain read failing must not take the max grade line with it.
function M.lines(source, proposal)
	local ok, line = pcall(gradeLine, source)
	if not ok then
		report("err", "grade line failed: " .. tostring(line))
		return nil
	end
	if not line then return nil end
	local out = { line }
	local okFloor, floor = pcall(floorLine, source, proposal)
	if not okFloor then
		report("floorerr", "floor line failed: " .. tostring(floor))
	elseif floor then
		out[#out + 1] = floor
	end
	return out
end

-- A new list: base may be the previous script's own table. l is one line,
-- a list of lines, or nil.
local function appendLine(base, l)
	local out = {}
	for i = 1, #(base or {}) do out[i] = base[i] end
	if type(l) == "table" then
		for i = 1, #l do out[#out + 1] = l[i] end
	elseif l then
		out[#out + 1] = l
	end
	return out
end
M.appendLine = appendLine

-- 40456: the proposal is all the script has, no builder in its state.
local function proposalEntity(proposal)
	local ok, e = pcall(function() return proposal.toAdd_native:at(1) end)
	if ok and e ~= nil then return e end
	ok, e = pcall(function() return proposal.toAdd[1] end)
	if ok then return e end
	return nil
end

-- What the proposal holds of the builder: the construction's file and its
-- params; nil when either cannot be read.
local function sourceOf(proposal)
	local e = proposalEntity(proposal)
	if e == nil then return nil end
	local okF, f = pcall(function() return e.fileName end)
	local okP, params = pcall(function() return e.construction.params end)
	-- Proposal.ConstructionEntity has no params of its own in the type file;
	-- the other ConstructionEntity (built by scripts) has, so it is tried too
	if not okP or params == nil then okP, params = pcall(function() return e.params end) end
	if not okF or type(f) ~= "string" or not okP or params == nil then return nil end
	return { constructions = { f }, params = params }
end
M.sourceOf = sourceOf

local function proposalLines(proposal)
	local source = sourceOf(proposal)
	if not source then return nil end
	return M.lines(source, proposal)
end

-- 40456 chain ------------------------------------------------------------------
-- (The same block in every mod of FAMILY; only SELF and the line differ.)
-- A ResName carries no closure, and the engine calls the script where
-- nothing the GUI kept is seen, so the script our name replaces cannot be
-- handed over. The function's name carries it instead:
-- getProposalStringsAfterChtHps is our lines after the pier spike's, which
-- came after the altitude tooltip's, which came after base's. Each mod of
-- FAMILY can so name any chain of the others, in the order they wrapped
-- getActionParams. A name from a mod outside FAMILY is left in place (its
-- lines stay, ours are not shown): we cannot call what we cannot name.
local FN = "getProposalStrings"
local BASE = "::/gui/construction/proposal_strings.script"
local FAMILY = {
	Hps = "hummer_pier_spike::/gui/hps_proposal.script",
	Cht = "hummer_construction_altitude_tooltip::/gui/cht_proposal.script",
	Rtr = "road_tunnel_ramp::/gui/rtr_proposal.script",
	Nova = "nova_simple_elevated_rail_road_tools::/gui/construction/tools/pier_batch_proposal.script",
}
local SELF = "Rtr"

local function fnName(tags)
	return #tags == 0 and FN or FN .. "After" .. table.concat(tags)
end

-- "ChtHps" -> { "Cht", "Hps" }; nil when a tag is not in FAMILY or comes twice
local function splitTags(s)
	local tags, seen = {}, {}
	local rest = s:gsub("%u%l*", function(t) tags[#tags + 1] = t return "" end)
	if rest ~= "" then return nil end
	for _, t in ipairs(tags) do
		if not FAMILY[t] or seen[t] then return nil end
		seen[t] = true
	end
	return tags
end

-- The chain a ResName stands for, base's first ({} is base's alone); nil
-- for a name this block does not know.
local function chainOf(res)
	if type(res) ~= "string" then return nil end
	local file, fn = res:match("^(.-)@([%w_]+)$")
	if not file then return nil end
	if file == BASE then return fn == FN and {} or nil end
	for tag, f in pairs(FAMILY) do
		if file == f then
			local after = fn == FN and "" or fn:match("^" .. FN .. "After(%w+)$")
			local tags = after and splitTags(after)
			if not tags then return nil end
			for _, t in ipairs(tags) do
				if t == tag then return nil end
			end
			tags[#tags + 1] = tag
			return tags
		end
	end
	return nil
end

-- GUI side: the name to put in the action in place of prev; nil leaves prev.
-- A chain that already holds us (the same action seen again) is given back
-- as it is, so our line never comes twice and nothing calls itself.
function M.scriptFor(prev)
	local tags = chainOf(prev)
	if not tags then return nil end
	for _, t in ipairs(tags) do
		if t == SELF then return prev end
	end
	return FAMILY[SELF] .. "@" .. fnName(tags)
end

-- Cached, failures too: the script runs on every cursor move.
local loaded = {}
local function loadModule(path)
	if loaded[path] == nil then
		local ok, m = false, "no ug_require"
		-- A file of FAMILY sets the global data(), as this one does (see
		-- the end): the one there before is put back, as the engine may
		-- read it again. The key exists after that load, so putting it
		-- back creates no global.
		local saved = data
		if type(ug_require) == "function" then ok, m = pcall(ug_require, path) end
		if data ~= saved then pcall(function() data = saved end) end
		loaded[path] = ok and type(m) == "table" and m or false
		if not loaded[path] then
			report("load:" .. path, function() return "cannot load " .. path .. ": " .. tostring(m) end)
		end
	end
	return loaded[path] or nil
end

-- The function before ours: base's (Teal, loaded as base loads it) or the
-- last mod's, under its name for the chain before it.
local function previous(tags)
	local n = #tags
	if n == 0 then
		local m = loadModule(BASE .. ".tl")
		return m and m[FN]
	end
	local before = {}
	for i = 1, n - 1 do before[i] = tags[i] end
	local m = loadModule(FAMILY[tags[n]] .. ".lua")
	return m and m[fnName(before)]
end

-- The engine calls these on every cursor move: nothing in here may throw
-- into it. Failures only are logged (the pier spike also logs each first
-- call, for its e2e).
local function chained(tags, line)
	local name = fnName(tags)
	return function(proposal, proposalData)
		local base, got = {}, false
		local okP, prev = pcall(previous, tags)
		if okP and type(prev) == "function" then
			local ok, r = pcall(prev, proposal, proposalData)
			if ok and type(r) == "table" then
				base, got = r, true
			else
				report("preverr:" .. name, function() return "script: the previous lines failed in " .. name .. ": " .. tostring(r) end)
			end
		else
			report("prevres:" .. name, function() return "script: no previous script for " .. name .. ": " .. tostring(prev) end)
		end
		-- A mod before us that does not load or fails would take base's lines
		-- (Reputation) with it: base's alone are still better than none.
		if not got and #tags > 0 then
			local okB, b = pcall(previous, {})
			if okB and type(b) == "function" then
				local ok, r = pcall(b, proposal, proposalData)
				if ok and type(r) == "table" then base = r end
			end
		end
		local ok, l = pcall(line, proposal)
		if not ok then
			report("lineerr", function() return "script: grade lines failed: " .. tostring(l) end)
			l = nil
		end
		return appendLine(base, l)
	end
end

-- One function for every chain of the others that can come before us.
local function addChains(tags, line)
	M[fnName(tags)] = chained(tags, line)
	for tag in pairs(FAMILY) do
		local used = tag == SELF
		for _, t in ipairs(tags) do
			if t == tag then used = true end
		end
		if not used then
			local more = {}
			for i, t in ipairs(tags) do more[i] = t end
			more[#more + 1] = tag
			addChains(more, line)
		end
	end
end
addChains({}, proposalLines)

M.chain = { chainOf = chainOf, fnName = fnName, FAMILY = FAMILY, BASE = BASE, FN = FN, SELF = SELF }

-- The engine reads a .script.lua through its global data() and nothing
-- else (40456 e2e 2026-12-04: a file that only returned M gave "function
-- data() not defined"); ug_require, as the GUI side and the next mod of
-- FAMILY load this file, reads the return value. base's init.lua logs (in
-- the GUI state: raises) an assignment that creates a global, and data may
-- be unset there, so the key is made with rawset first: data() then only
-- replaces a value, which init.lua does not see.
if data == nil and type(rawset) == "function" then pcall(rawset, _ENV or _G, "data", false) end
function data()
	return M
end

return M
