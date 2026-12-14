-- ground_auto.lua as it stood at 90c8a94, removed with the ground slopes; kept for
-- the frozen ramp_geometry beside it (tests/run.lua)
-- The ground slope sliders' Auto (the user: 「地面の勾配を自動で入れる」).
--
-- The two sliders (rtr_ground_along, rtr_ground_across) get a last option,
-- Auto, whose number is AUTO. While Auto is chosen, the GUI measures the
-- ground where the proposal places the ramp and writes the measured slope
-- into the param as AUTO + slope, e.g. 1003.7 for +3.7%, with the menu's
-- changeParam. That value is not one the slider offers: the slider shows
-- the option of the nearest number, Auto, as it does for the length's Auto
-- [source: 40456 gui script_param_util.tl findNumberIndex], and the param
-- keeps the number itself, which updateFn reads as it is (a build command's
-- off-table 97 / 63.5 / 3.7 reached updateFn and stayed [measured rta150];
-- the GUI menu's changeParam passing one through is not measured:
-- docs/e2e.md "地面の勾配の自動"). updateFn (ramp_geometry.spec through
-- M.slopeOf) decodes it, so the placed ramp keeps the slope it was built
-- with in its own params, as the length's Auto keeps its number.
--
-- Where it measures: the proposal's transf (its origin and heading), the
-- same samples and fit as the ground line under the cursor
-- (gui/rtr_proposal.script.lua measureGround). Not the mouse: a ramp that
-- snaps to a street end is placed, and turned, where the street is, not
-- under the cursor (the user: 「マウスカーソルを根拠に計算するのは
-- どうみてもアンチパターン」), and the step that read the mouse ran in a
-- react step timer, a worker where getTerrainPosition and setGuiSaveData
-- throw "API is currently restricted" [measured 40460, 2026-12-11]. The
-- action's getProposalStringsFn (the GUI thread, once per proposal) calls
-- M.observe with what it measured; a step timer only queues the step
-- (react.enqueueJoin), which then runs on the main thread, where the menu
-- and the save data may be written (M.step, M.record).
-- It does not feed back: the samples depend on the length and approach
-- only, and the base height leaves out the proposal's own cut, so writing
-- the measured slope makes a proposal with the same transf and the same
-- reading, which the step does not send again.
--
-- Auto is the sliders' initial setting (the user, 2026-12-11: 「はい」): with
-- the proposal's own spot measured, a snapped ramp gets the slope of where
-- it is built. When nothing is measured (no proposal yet, height not
-- readable, or the menu not keeping the value) the param stays AUTO, which
-- builds level ground (0%): never a slope that was not measured.
--
-- No engine access here (the GUI side passes the menu and the measurement
-- in), so the tests run it offline. The read port: M.step's record goes to
-- the GUI save data (SAVE_KEY) and the guiUpdate script mirrors it into
-- M.mirror for a read-only eval (docs/e2e.md).
local M = {}

M.KEYS = { "rtr_ground_along", "rtr_ground_across" }
-- Far from every slope the slider offers (-20..20), so the slider's
-- nearest option for AUTO + any slope is Auto.
M.AUTO = 1000
-- Values from AUTO - BAND up are Auto (measured or not); below, a slope
-- as entered (clamped by the caller to +-LIMIT, so 300 stays a +20%).
M.BAND = 500
M.LIMIT = 20
-- Slopes are sent in 0.1% steps, the tooltip's precision: a cursor moving
-- over the same ground does not send again for a change nobody can see.
M.STEP = 0.1
-- The same value sent this many times without the menu keeping it: the
-- menu snaps it (to Auto's AUTO, say); stop sending, the re-render each
-- send costs is for nothing (record reason "not kept").
M.MAX_RESENDS = 3
M.SAVE_KEY = "road_tunnel_ramp.ground"

local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function clamp(v)
	return math.max(-M.LIMIT, math.min(M.LIMIT, v))
end

function M.isAuto(v)
	local n = tonumber(v)
	return finite(n) and n >= M.AUTO - M.BAND
end

-- The slope (%) an Auto value carries; nil when v is not Auto. Rounded
-- to STEP, the precision encode sends: 1003.7 - 1000 is 3.7000000000000455,
-- and the placed ramp must be the one a hand-entered 3.7 builds.
local PER_STEP = 1 / M.STEP
function M.decode(v)
	if not M.isAuto(v) then return nil end
	return clamp(math.floor((tonumber(v) - M.AUTO) * PER_STEP + 0.5) / PER_STEP)
end

-- The param value for a measured slope (%): rounded to STEP, clamped.
-- nil or not a number: AUTO (level).
function M.encode(slope)
	local n = tonumber(slope)
	if not finite(n) then return M.AUTO end
	local r = math.floor(clamp(n) / M.STEP + 0.5) * M.STEP
	-- one decimal, no 1003.7000000001
	return tonumber(string.format("%.1f", M.AUTO + r))
end

-- The slope (%) the ramp is built with for key in params p: Auto decoded,
-- else the value as entered (clamped to +-LIMIT; not a number: 0).
function M.slopeOf(p, key)
	local v = type(p) == "table" and p[key] or nil
	local d = M.decode(v)
	if d ~= nil then return d end
	local n = tonumber(v)
	if not finite(n) then return 0 end
	return clamp(n)
end

-- Whether either ground key of p is on Auto.
function M.anyAuto(p)
	if type(p) ~= "table" then return false end
	for _, key in ipairs(M.KEYS) do
		if M.isAuto(p[key]) then return true end
	end
	return false
end

------------------------------------------------------------------------
-- The GUI side's step (gui/rtr_grade.script.lua calls it on a timer while
-- a ramp or median action is active).
------------------------------------------------------------------------

-- Per key (this Lua state): the value sent last, and how many sends in a
-- row the menu did not keep. The misses count whatever the target was, so
-- a cursor that keeps moving (a new target each step) still ends in
-- "not kept" instead of sending forever.
local resends = {}
local lastSent = {}
M.state = { resends = resends, lastSent = lastSent }

-- The diagnostic lines' state (M.diag, below); the step reads stopped
-- only, to skip describe once the lines have stopped.
local diagState = { lines = 0, key = nil, stopped = false }

function M.reset()
	for k in pairs(resends) do resends[k] = nil end
	for k in pairs(lastSent) do lastSent[k] = nil end
end

-- The first window that has key: its api and getParamByKey's info. For the
-- diagnostic lines (M.diag) also which window it was and the last error a
-- window threw; which window is returned does not depend on them.
local function findParam(apis, key)
	local lastErr
	for i, a in ipairs(apis or {}) do
		local ok, info = pcall(function() return a.getParamByKey(key) end)
		if ok and type(info) == "table" and info.index ~= nil then return a, info, i, lastErr end
		if not ok then lastErr = tostring(info) end
	end
	return nil, nil, nil, lastErr
end

-- Read-only facts about key in the menu, for the diagnostic lines only:
-- what getParamByKey gave (index, value, the option list's size and last
-- number, the ui type) and what getCurrentParams (the values the action
-- gets) holds for key. In pcall: a field the engine type lacks may throw.
local function describe(a, info, win, err, windows)
	local d = { win = win, err = err, windows = windows }
	if not a then return d end
	d.index, d.value = info.index, info.value
	d.isAuto = M.isAuto(info.value)
	pcall(function()
		local prm = info.param
		if prm == nil then return end
		if type(prm.numbers) == "table" then
			d.n = #prm.numbers
			d.last = prm.numbers[#prm.numbers]
		end
		d.ui = tostring(prm.uiType)
	end)
	local okC, cp = pcall(function()
		if a.getCurrentParams == nil then return nil end
		return a.getCurrentParams()
	end)
	if okC and type(cp) == "table" then
		local okK, v = pcall(function() return cp[info.param.key] end)
		d.cp = okK and v or nil
	elseif not okC then
		d.cpErr = tostring(cp)
	end
	return d
end

-- The last measurement (M.observe), from the action's
-- getProposalStringsFn: one per proposal, so it is the ground where the
-- ramp would be placed now. The step (another call, on the main thread)
-- reads it; counts.measures counts the observations for the read port.
local observed = nil
local counts = { steps = 0, sends = 0, measures = 0 }

-- along, across: the measured slopes (%), or nil and reason (why there is
-- none: "no proposal", "notransf", "height failed: …"). where: the
-- proposal's origin and heading { x, y, angle }, for the read port.
function M.observe(along, across, reason, where)
	counts.measures = counts.measures + 1
	local w = type(where) == "table" and where or {}
	observed = {
		along = along, across = across,
		reason = (along == nil or across == nil) and tostring(reason or "no slope") or nil,
		x = tonumber(w.x), y = tonumber(w.y), angle = tonumber(w.angle),
	}
end

-- Another tool: a measurement of the ramp's proposal must not be sent to
-- the next ramp action before that one's own proposal is measured.
function M.clearObservation()
	observed = nil
end

function M.observed()
	return observed
end

-- One step. ctx:
--   apis      the menu windows' APIs (getParamByKey, changeParam)
--   ground    the measurement (M.observed(): along, across, reason, x, y,
--             angle), or nil when none was made yet
-- Returns the record for the read port: the keys on Auto, the measured
-- slopes, where they were measured, the values sent, and why nothing was
-- sent (reason).
function M.step(ctx)
	-- rec.diag: per key, what the diagnostic lines show (M.diag); nothing
	-- in the step reads it back
	local rec = { reason = nil, diag = {} }
	local auto = {}
	local windows = type(ctx.apis) == "table" and #ctx.apis or 0
	for _, key in ipairs(M.KEYS) do
		local a, info, win, err = findParam(ctx.apis, key)
		if diagState.stopped then
			rec.diag[key] = {}
		else
			local okD, d = pcall(describe, a, info, win, err, windows)
			rec.diag[key] = okD and d or { describeErr = tostring(d) }
		end
		if a and M.isAuto(info.value) then
			auto[#auto + 1] = { key = key, api = a, info = info, current = tonumber(info.value) }
		elseif a then
			-- a hand-picked slope: whatever was sent before no longer counts
			resends[key], lastSent[key] = nil, nil
		end
	end
	rec.auto = #auto
	if #auto == 0 then
		rec.reason = "not auto"
		return rec
	end
	local g = ctx.ground
	if type(g) ~= "table" then
		rec.reason = "no measurement: none yet"
		return rec
	end
	rec.src = "proposal"
	rec.x, rec.y, rec.angle = g.x, g.y, g.angle
	if g.reason ~= nil then
		rec.reason = "no measurement: " .. tostring(g.reason)
		return rec
	end
	local along, across = g.along, g.across
	if not (finite(along) and finite(across)) then
		rec.reason = "height unreadable"
		return rec
	end
	rec.along, rec.across = along, across
	local measured = { rtr_ground_along = along, rtr_ground_across = across }
	local sent = 0
	for _, e in ipairs(auto) do
		local target = M.encode(measured[e.key])
		local d = rec.diag[e.key]
		d.cur, d.target = e.current, target
		-- did the menu keep what was sent last? (not counted on once given up)
		local prev = lastSent[e.key]
		if prev ~= nil and (resends[e.key] or 0) < M.MAX_RESENDS then
			if math.abs(prev - e.current) < 1e-6 then
				resends[e.key] = 0
			else
				resends[e.key] = (resends[e.key] or 0) + 1
			end
		end
		if math.abs(target - e.current) < 1e-6 then
			if (resends[e.key] or 0) < M.MAX_RESENDS then resends[e.key], lastSent[e.key] = nil, nil end
		else
			if (resends[e.key] or 0) >= M.MAX_RESENDS then
				rec.reason = string.format("not kept: %s read back %s after %d sends of %s",
					e.key, tostring(e.current), resends[e.key], tostring(prev))
			else
				local okC, err = pcall(function() return e.api.changeParam(e.info.index, target) end)
				-- diagnostic only: the send, its result, and what the menu
				-- holds right after it (getParamByKey again, read-only).
				-- changeParam writes currentParams[index].value in place and
				-- getParamByKey reads that same field (construction.tl,
				-- 40460), so back = target unless changeParam returned early
				-- (no params, index past the end). Whether the menu KEPT the
				-- value shows on the next step's cur, not here.
				d.sentNow = true
				if okC then d.ret = tostring(err) else d.callErr = tostring(err) end
				if not diagState.stopped then
					local okB, back = pcall(function()
						local i2 = e.api.getParamByKey(e.key)
						return type(i2) == "table" and i2.value or nil
					end)
					if okB then d.back = back else d.backErr = tostring(back) end
				end
				if okC then
					sent = sent + 1
					resends[e.key] = resends[e.key] or 0
					lastSent[e.key] = target
					if e.key == M.KEYS[1] then rec.sentAlong = target else rec.sentAcross = target end
				else
					rec.reason = "changeParam failed: " .. tostring(err)
				end
			end
		end
		d.resends = resends[e.key]
	end
	rec.sent = sent
	return rec
end

------------------------------------------------------------------------
-- Diagnostic lines (stdout.txt): whether Auto reaches the placed ramp is
-- not measured yet in game (changeParam throwing, the menu not keeping the
-- value, the step not seeing Auto, no measurement from the proposal, the
-- engine refusing a call as restricted: the step in the timer itself was
-- refused, 40460, so it now runs through enqueueJoin). One line
-- when a step's state differs from the last line's, at most DIAG_MAX lines
-- (the step runs four times a second: printing each would flood the log).
-- The proposal's point and the measured slopes change with every move, so
-- they are shown but do not make a line by themselves.
------------------------------------------------------------------------

M.DIAG_MAX = 40
M.DIAG_PREFIX = "[road_tunnel_ramp] ground auto diag: "
M.diagState = diagState

function M.resetDiag()
	diagState.lines, diagState.key, diagState.timerKey, diagState.stopped = 0, nil, nil, false
end

local function fmt(v)
	if v == nil then return "-" end
	if type(v) == "number" then
		if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
		return string.format("%.6g", v)
	end
	if type(v) == "boolean" then return v and "y" or "n" end
	return (tostring(v):gsub("[\r\n]+", " "))
end

-- Which calls the engine refused as restricted ("API is currently
-- restricted"), by name, from the errors the step and the write carry.
local function restrictedCalls(rec, writeErr)
	local out = {}
	local function check(name, err)
		if type(err) == "string" and err:find("restricted", 1, true) then out[#out + 1] = name end
	end
	local reason = type(rec.reason) == "string" and rec.reason or ""
	-- the proposal's measurement (gui/rtr_proposal.script.lua measureGround)
	if reason:find("^no measurement: height failed: ") then check("terrain height", reason) end
	for _, key in ipairs(M.KEYS) do
		local d = type(rec.diag) == "table" and rec.diag[key] or {}
		check(key .. ".getParamByKey", d.err)
		check(key .. ".getCurrentParams", d.cpErr)
		check(key .. ".changeParam", d.callErr)
		check(key .. ".getParamByKey(after send)", d.backErr)
	end
	check("setGuiSaveData", writeErr)
	return table.concat(out, ",")
end

local function near(a, b)
	a, b = tonumber(a), tonumber(b)
	if a == nil or b == nil then return nil end
	return math.abs(a - b) < 1e-6
end

-- The per-key fields of a line (field in rec.diag[key], label). The state
-- (what makes a new line) has only what a moving cursor does not change:
-- which window, Auto or not, the option list, the errors and the key's
-- kind (see kindOf). Whether this step sent, cur / back against the
-- target and the numbers (value, cp, cur, back, target) are shown but not
-- compared: over real ground the rounded target matches the menu on one
-- step and not on the next, per key, and comparing those would spend the
-- line cap in seconds.
local STATE_FIELDS = {
	{ "kind", "kind" }, { "win", "win" }, { "windows", "of" }, { "err", "findErr" }, { "describeErr", "descErr" },
	{ "index", "idx" }, { "isAuto", "isAuto" }, { "n", "n" }, { "last", "last" },
	{ "ui", "ui" }, { "cpAuto", "cpAuto" }, { "cpErr", "cpErr" },
	{ "callErr", "callErr" }, { "backErr", "backErr" },
}
local SHOWN_FIELDS = {
	{ "sentNow", "send" }, { "ret", "ret" }, { "curIsTarget", "curIsTarget" }, { "backIsTarget", "backIsTarget" },
	{ "resends", "resends" }, { "value", "value" }, { "cp", "cp" }, { "cur", "cur" }, { "back", "back" }, { "target", "target" },
}

-- What a key is doing, in words that hold while the cursor moves:
-- none (no window has it), hand (not on Auto), gaveUp (MAX_RESENDS sends
-- not kept), missed (the last send was not kept), callFailed (changeParam
-- threw on this step), backOff (right after a
-- send the menu read something else: changeParam returned early), tracking.
local function kindOf(d)
	if d.win == nil then return "none" end
	if d.isAuto == false then return "hand" end
	local r = tonumber(d.resends) or 0
	if r >= M.MAX_RESENDS then return "gaveUp" end
	if r >= 1 then return "missed" end
	if d.callErr ~= nil then return "callFailed" end
	if d.sentNow and d.back ~= nil and not near(d.back, d.target) then return "backOff" end
	return "tracking"
end

local function fieldsPart(d, fields)
	local parts = {}
	for _, f in ipairs(fields) do parts[#parts + 1] = f[2] .. "=" .. fmt(d[f[1]]) end
	return table.concat(parts, " ")
end

-- d with the derived kinds (a copy: rec.diag stays as the step left it)
local function withKinds(d)
	local k = {}
	for name, v in pairs(d) do k[name] = v end
	if d.cp ~= nil then k.cpAuto = M.isAuto(d.cp) end
	k.curIsTarget = near(d.cur, d.target)
	k.backIsTarget = near(d.back, d.target)
	k.kind = kindOf(d)
	return k
end

-- One numbered line, then the stop line at the cap.
local function emit(text, out)
	diagState.lines = diagState.lines + 1
	local line = M.DIAG_PREFIX .. "#" .. diagState.lines .. " " .. text
	pcall(out, line)
	if diagState.lines >= M.DIAG_MAX then
		diagState.stopped = true
		pcall(out, M.DIAG_PREFIX .. "stopped after " .. M.DIAG_MAX .. " lines")
	end
	return line
end

-- rec: a step's result; writeErr: the save data write's error (nil when
-- it worked or was not tried); out: fn(line). Prints one line when the
-- state differs from the last line's; returns the line, or nil.
function M.diag(rec, writeErr, out)
	if type(rec) ~= "table" or type(out) ~= "function" or diagState.stopped then return nil end
	local diag = type(rec.diag) == "table" and rec.diag or {}
	-- reason "not kept: … read back <n> …" carries numbers too, but only
	-- once the sends have stopped (MAX_RESENDS), so it does not follow the cursor
	local head = string.format("auto=%s reason=%s write=%s restricted=%s",
		fmt(rec.auto), fmt(rec.reason),
		writeErr and ("failed: " .. fmt(writeErr)) or "ok", fmt(restrictedCalls(rec, writeErr)))
	local body, values = {}, {}
	for _, key in ipairs(M.KEYS) do
		local short = key:gsub("^rtr_ground_", "")
		local d = withKinds(diag[key] or {})
		body[#body + 1] = short .. ": " .. fieldsPart(d, STATE_FIELDS)
		values[#values + 1] = short .. ": " .. fieldsPart(d, SHOWN_FIELDS)
	end
	local stateKey = head .. " | " .. table.concat(body, " | ")
	if stateKey == diagState.key then return nil end
	diagState.key = stateKey
	-- shown only: this step's sends and numbers (the callout suppress runs
	-- on a sending step only, so its error is here too)
	local shown = string.format("values sent=%s calloutErr=%s | %s | ground along=%s across=%s at x=%s y=%s angle=%s sentAlong=%s sentAcross=%s",
		fmt(rec.sent), fmt(rec.calloutErr), table.concat(values, " | "),
		fmt(rec.along), fmt(rec.across), fmt(rec.x), fmt(rec.y), fmt(rec.angle),
		fmt(rec.sentAlong), fmt(rec.sentAcross))
	return emit(stateKey .. " | " .. shown, out)
end

-- A line from the GUI side, with the same cap and on a change only.
-- slot nil: about the step (not running: no ramp action, no grade module),
-- compared with the step's lines. slot "timer": the timer being set, which
-- getActionParams repeats while the step runs, so it has its own last
-- line (sharing the step's would print both again on every repeat).
function M.diagNote(text, out, slot)
	if type(out) ~= "function" or diagState.stopped then return nil end
	local field = slot == "timer" and "timerKey" or "key"
	local stateKey = "note " .. fmt(text)
	if stateKey == diagState[field] then return nil end
	diagState[field] = stateKey
	return emit(stateKey, out)
end

------------------------------------------------------------------------
-- Read port (the same shape as menu_memory.lua's): the record goes to the
-- GUI save data only when what was sent (or why not) changes, the
-- guiUpdate script mirrors it.
------------------------------------------------------------------------

local RECORD_NUMBERS = { "auto", "x", "y", "angle", "along", "across", "sentAlong", "sentAcross", "sent", "steps", "sends", "measures" }

-- The record as a plain table: only these fields.
function M.plainRecord(r)
	local out = {}
	if type(r) ~= "table" then return out end
	for _, k in ipairs(RECORD_NUMBERS) do
		local n = tonumber(r[k])
		if finite(n) then out[k] = n end
	end
	if type(r.reason) == "string" then out.reason = r.reason end
	if type(r.src) == "string" then out.src = r.src end
	return out
end

-- What makes a write: the values that went to the menu and why nothing
-- went. On sloped ground the sent values change as the cursor moves, so
-- that writes up to four times a second (one per step); on level ground or
-- while the sent values stay, nothing is written. The point, the heading,
-- the slopes and the counters change on every move and only go along with
-- the next write.
local WRITE_ON = { "auto", "sentAlong", "sentAcross" }

local function sameRecord(a, b)
	for _, k in ipairs(WRITE_ON) do
		if a[k] ~= b[k] then return false end
	end
	return a.reason == b.reason
end

-- The last values sent stay in the record (sentAlong / sentAcross) until
-- a step sends again, and sends counts every send, so a read after the
-- cursor stops still shows what went to the menu.
local last = {}
local written = {}
M.last = last

-- Keeps rec (a step's result) in M.last, and writes it to store when
-- auto, sentAlong, sentAcross or reason differ from what was written last.
-- The write carries the latest x, y, angle, along, across, steps, sends and measures
-- too, so the mirror shows them as they were at the last write (the step
-- runs in the menu's Lua state, the mirror in guiUpdate's: only the save
-- data goes between them). Returns true when written; false and the
-- error when the write threw.
function M.record(rec, store, report)
	counts.steps = counts.steps + 1
	counts.sends = counts.sends + (tonumber(rec.sent) or 0)
	local r = M.plainRecord(rec)
	if r.sentAlong == nil then r.sentAlong = last.sentAlong end
	if r.sentAcross == nil then r.sentAcross = last.sentAcross end
	r.steps, r.sends, r.measures = counts.steps, counts.sends, counts.measures
	r.sent = nil
	local changed = not sameRecord(r, written)
	for k in pairs(last) do last[k] = nil end
	for k, v in pairs(r) do last[k] = v end
	if not changed or type(store) ~= "table" then return false end
	local ok, err = pcall(store.set, r)
	if not ok then
		if report then report("groundset", "ground auto: writing the save data failed: " .. tostring(err)) end
		-- the error too, for the diagnostic line (M.diag)
		return false, tostring(err)
	end
	for k in pairs(written) do written[k] = nil end
	for k, v in pairs(r) do written[k] = v end
	return true
end

function M.resetRecord()
	for k in pairs(last) do last[k] = nil end
	for k in pairs(written) do written[k] = nil end
	counts.steps, counts.sends, counts.measures = 0, 0, 0
	observed = nil
end

-- The guiUpdate side.
M.mirror = nil
function M.refreshMirror(store)
	local ok, raw = pcall(store.get)
	if not ok then
		M.mirror = { error = tostring(raw) }
		return false
	end
	M.mirror = M.plainRecord(raw)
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
