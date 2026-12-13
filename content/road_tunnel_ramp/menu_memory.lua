-- The build menu remembers, per save, what the ramp and the median approach
-- were last set to (user: 「設定を保存、かな」「セーブごとに覚える」): every
-- param of both windows (the side window and the bottom bar: the grade
-- target, depth and every rtr_ one, the length among them), Auto included, for each of the two constructions on its own.
--
-- Where it runs: the GUI hook (gui/rtr_grade.script.lua) calls onAction
-- each time the engine makes the build action for one of the two, which is
-- in the construction menu's render. The values go to the GUI save data
-- (api.gui.game.setGuiSaveData), which the game keeps per mod and writes
-- into the save. They cannot go through a Lua table read by a guiUpdate
-- script instead: guiUpdate and the react recipes run in different Lua
-- states, and a table handed between them did not arrive, while the save
-- data did (tf3_kb gui.md, remote_probe 2026-11-15). So this side reads and
-- writes the save data itself, inside pcall, and only when what it holds
-- changes.
--
-- The menu's own stored values are numbers, not slider indexes
-- (construction.tl changeParam / getApiParams), so a value goes back as it
-- was, snapped to the nearest number the slider has (as the slider maps a
-- value: the first wins a tie), so a value from an older version (another
-- step, a removed option) lands on a valid one.
--
-- Which save the menu is on: the save data carries a token this Lua state
-- wrote last. Another token (or none) means a save was loaded or a game
-- started since, so the saved values are put back once per construction,
-- the first time its action is made, and only then is the menu recorded:
-- recording first would write the previous game's menu over the save's.
--
-- Which construction the windows show: the two cons share most keys
-- (rtr_runout, rtr_street, length and depth), so right after switching
-- between them the windows may still hold the other one's values. Each
-- kind is read and written only while a window has a key only its con
-- declares (M.MARKERS) and no window has the other con's; until then
-- nothing is put back or recorded.
--
-- The guiUpdate script (rtr_menu_memory.script.lua) copies the save data
-- into M.mirror here, in its own state, so a read-only tf3ctl eval can read
-- it (docs/e2e.md).
local M = {}

M.SAVE_KEY = "road_tunnel_ramp.menu"
M.KINDS = { "ramp", "median" }
-- Tries to put values back while the windows show the construction but
-- have none of its saved keys yet (a window still being built, say). Past
-- this the menu is recorded as it is.
M.RESTORE_TRIES = 30
-- A key only that kind's con declares (ramp.con: rtr_count; median.con:
-- rtr_median_entry; tests check both cons).
M.MARKERS = { ramp = "rtr_count", median = "rtr_median_entry" }

local function isKind(kind)
	return kind == "ramp" or kind == "median"
end

local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- The number of `numbers` nearest to value; the first wins a tie. nil when
-- either is unusable.
function M.snap(numbers, value)
	value = tonumber(value)
	if not finite(value) or type(numbers) ~= "table" then return nil end
	local best, bestD
	for i = 1, #numbers do
		local n = tonumber(numbers[i])
		if finite(n) then
			local d = math.abs(n - value)
			if bestD == nil or d < bestD then best, bestD = n, d end
		end
	end
	return best
end

-- The keys the two cons declare: rtr_ ones, and the grade target and
-- depth, which sit on the bottom bar's constructOpt56 / 78 so the game's keys step them
-- (ramp_geometry.lua). Other keys (terrain mode and the like) are the
-- engine's, not ours to put back.
local BOTTOM_KEYS = { constructOpt56 = true, constructOpt78 = true }
function M.isOwnKey(key)
	return type(key) == "string" and (key:sub(1, 4) == "rtr_" or BOTTOM_KEYS[key] == true)
end
local isOwnKey = M.isOwnKey

-- The ground slope sliders' Auto (ground_auto.lua AUTO, BAND, KEYS;
-- written out so this file loads on its own, a test ties them). While Auto
-- is chosen the GUI writes each measured slope into the param (1003.7 for
-- +3.7%); remembered as it is, every cursor move would rewrite the save
-- data, and the slope would be put back for another place. Kept as plain
-- Auto instead.
local GROUND_AUTO, GROUND_BAND = 1000, 500
local GROUND_KEYS = { rtr_ground_along = true, rtr_ground_across = true }
M.GROUND_AUTO, M.GROUND_BAND, M.GROUND_KEYS = GROUND_AUTO, GROUND_BAND, GROUND_KEYS

-- A plain {key = number} of our entries of t (anything else dropped: the
-- save data may come back with strings for numbers, or other fields).
function M.plainValues(t)
	local out = {}
	if type(t) ~= "table" then return out end
	for k, v in pairs(t) do
		local n = tonumber(v)
		if isOwnKey(k) and finite(n) then
			if GROUND_KEYS[k] and n >= GROUND_AUTO - GROUND_BAND then n = GROUND_AUTO end
			out[k] = n
		end
	end
	return out
end

local function count(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

local function sameValues(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	for k, v in pairs(a) do if b[k] ~= v then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

-- The layout of the values this version writes. 2 (1.5): constructOpt56
-- is the grade target (1 .. 5) and the length is rtr_ramp_length; before,
-- constructOpt56 held the length (40 .. 100, Auto 0, Auto gentle -1).
M.VERSION = 2
M.LENGTH_KEY, M.RAMP_LENGTH_KEY = "constructOpt56", "rtr_ramp_length"

-- A menu remembered before 1.5: its length goes to the length's new key
-- (Auto gentle's -1 snaps to Auto there), and its constructOpt56 is
-- dropped, so the target starts on its initial step instead of snapping a
-- length of 60m to Very steep.
local function migrate(values, v)
	if v ~= nil and v >= M.VERSION then return values end
	local len = values[M.LENGTH_KEY]
	if len ~= nil and values[M.RAMP_LENGTH_KEY] == nil then values[M.RAMP_LENGTH_KEY] = len end
	values[M.LENGTH_KEY] = nil
	return values
end

-- The save data as a plain table: only the fields this module writes,
-- in this version's layout.
function M.plainData(d)
	local out = {}
	if type(d) ~= "table" then return out end
	if type(d.token) == "string" then out.token = d.token end
	out.v = tonumber(d.v)
	for _, kind in ipairs(M.KINDS) do
		if type(d[kind]) == "table" then out[kind] = migrate(M.plainValues(d[kind]), out.v) end
	end
	if type(d.diag) == "table" then
		out.diag = {}
		for _, kind in ipairs(M.KINDS) do
			if type(d.diag[kind]) == "string" then out.diag[kind] = d.diag[kind] end
		end
	end
	return out
end

-- Our values the windows hold now, both windows merged.
function M.readCurrent(apis)
	local out = {}
	for _, a in ipairs(apis or {}) do
		local ok, cur = pcall(function() return a.getCurrentParams() end)
		if ok then
			local plain = M.plainValues(cur)
			for k, v in pairs(plain) do out[k] = v end
		end
	end
	return out
end

-- Puts saved values back into the windows that have the key. Returns how
-- many saved keys a window had and how many it changed. Keys in sorted
-- order, so a run is the same each time.
function M.restore(apis, saved)
	local keys = {}
	for k in pairs(M.plainValues(saved)) do keys[#keys + 1] = k end
	table.sort(keys)
	local values = M.plainValues(saved)
	local found, changed = 0, 0
	for _, key in ipairs(keys) do
		local hit = false
		for _, a in ipairs(apis or {}) do
			local ok, info = pcall(function() return a.getParamByKey(key) end)
			if ok and type(info) == "table" and info.index ~= nil then
				hit = true
				local okN, numbers = pcall(function() return info.param.numbers end)
				local v = okN and M.snap(numbers, values[key]) or nil
				if v ~= nil and v ~= tonumber(info.value) then
					local okC = pcall(function() a.changeParam(info.index, v) end)
					if okC then changed = changed + 1 end
				end
			end
		end
		if hit then found = found + 1 end
	end
	return found, changed
end

local function hasKey(apis, key)
	for _, a in ipairs(apis or {}) do
		local ok, info = pcall(function() return a.getParamByKey(key) end)
		if ok and type(info) == "table" and info.index ~= nil then return true end
	end
	return false
end

-- Whether the windows show the construction of kind: one has its marker
-- key and none has another kind's. The ramp's marker sits in the bottom
-- bar and the median's in the settings window, so while only one window
-- has been rebuilt after a switch both markers can be there; reading then
-- would record the other construction's values under this kind.
function M.showsKind(apis, kind)
	local marker = M.MARKERS[kind]
	if marker == nil or not hasKey(apis, marker) then return false end
	for other, key in pairs(M.MARKERS) do
		if other ~= kind and hasKey(apis, key) then return false end
	end
	return true
end

-- State of this Lua state: which save the menu is on and what is done.
-- foreign: the token (or "" for none) found in the save data when this
-- state last took it for another save; while restoring waits, the data
-- still holds it, and that must not start the restore over.
local state = { token = nil, foreign = nil, done = {}, tries = {}, misses = {}, serial = 0, busy = false }
M.state = state

local function newToken()
	state.serial = state.serial + 1
	local okT, t = pcall(function() return os.time() end)
	return string.format("%s-%s-%d", okT and tostring(t) or "?", tostring(state):match("0x%x+") or tostring(state), state.serial)
end

-- For the tests: forget this state's token and flags.
function M.reset()
	state.token, state.foreign, state.done, state.tries, state.misses, state.serial, state.busy = nil, nil, {}, {}, {}, 0, false
end

-- kind: "ramp" or "median". apis: the menu windows' APIs (getParamByKey,
-- changeParam, getCurrentParams). store: { get = fn() -> table,
-- set = fn(table) } around the GUI save data. report(key, msg): one line on
-- a failure. Returns what it did, for the tests ("restored", "recorded",
-- "waiting", "same", or "fail:...").
function M.onAction(kind, apis, store, report)
	report = report or function() end
	if not isKind(kind) or type(apis) ~= "table" or #apis == 0 or type(store) ~= "table" then return "skip" end
	-- changeParam re-renders the menu and may make the action again
	-- inside the restore below.
	if state.busy then return "busy" end
	state.busy = true
	local ok, res = pcall(function()
		local okG, raw = pcall(store.get)
		if not okG then
			report("memget", "menu memory: reading the save data failed: " .. tostring(raw))
			return "fail:get"
		end
		local d = M.plainData(raw)
		local seen = d.token or ""
		if state.token == nil or (d.token ~= state.token and seen ~= state.foreign) then
			-- the first action in this state, or another save (or none
			-- yet): put each construction's values back again
			state.foreign = seen
			state.token = newToken()
			state.done, state.tries = {}, {}
		end
		-- the windows still show the other construction (or none): wait,
		-- without reading or writing. Said once if it lasts, since then the
		-- memory never works (a marker missing from the con, say).
		if not M.showsKind(apis, kind) then
			state.misses[kind] = (state.misses[kind] or 0) + 1
			if state.misses[kind] == M.RESTORE_TRIES then
				report("memnomark:" .. kind, "menu memory: " .. kind .. ": the menu windows lack " .. M.MARKERS[kind] .. ", nothing remembered")
			end
			return "waiting"
		end
		state.misses[kind] = 0
		local result = "same"
		if not state.done[kind] then
			local saved = d[kind]
			if saved ~= nil and count(saved) > 0 then
				local found, changed = M.restore(apis, saved)
				if found == 0 then
					state.tries[kind] = (state.tries[kind] or 0) + 1
					if state.tries[kind] < M.RESTORE_TRIES then return "waiting" end
					d.diag = d.diag or {}
					d.diag[kind] = "gave up: no saved key in the windows"
					report("memgaveup:" .. kind, "menu memory: " .. kind .. ": no saved key in the menu windows, values not put back")
					result = "gaveup"
				else
					d.diag = d.diag or {}
					d.diag[kind] = string.format("restored %d of %d, changed %d", found, count(saved), changed)
					result = "restored"
				end
			end
			state.done[kind] = true
		end
		local cur = M.readCurrent(apis)
		local tokenChanged = d.token ~= state.token
		local diagNew = result ~= "same"
		if count(cur) > 0 and not sameValues(cur, d[kind]) then
			d[kind] = cur
		elseif not tokenChanged and not diagNew then
			return result
		end
		d.token, d.v = state.token, M.VERSION
		local okS, err = pcall(store.set, d)
		if not okS then
			report("memset", "menu memory: writing the save data failed: " .. tostring(err))
			return "fail:set"
		end
		if result == "same" then result = "recorded" end
		return result
	end)
	state.busy = false
	if not ok then
		report("memerr", "menu memory: " .. tostring(res))
		return "fail:error"
	end
	return res
end

-- The guiUpdate side: a plain copy of the save data, for a read-only eval.
M.mirror = nil
M.mirrorReads = 0
function M.refreshMirror(store)
	local ok, raw = pcall(store.get)
	if not ok then
		M.mirror = { error = tostring(raw) }
		return false
	end
	M.mirror = M.plainData(raw)
	M.mirrorReads = M.mirrorReads + 1
	return true
end

-- The store around the game's GUI save data (the GUI states only).
function M.gameStore()
	return {
		get = function() return api.gui.game.getGuiSaveData(M.SAVE_KEY) end,
		set = function(t) api.gui.game.setGuiSaveData(M.SAVE_KEY, t) end,
	}
end

return M
