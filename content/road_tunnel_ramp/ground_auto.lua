-- The ground slope sliders' Auto (the user: 「地面の勾配を自動で入れる」).
--
-- The two sliders (rtr_ground_along, rtr_ground_across) get a last option,
-- Auto, whose number is AUTO. While Auto is chosen, the GUI measures the
-- ground under the build cursor (gui/rtr_grade.script.lua, M.step here) and
-- writes the measured slope into the param as AUTO + slope, e.g. 1003.7 for
-- +3.7%, with the menu's changeParam. That value is not one the slider
-- offers: the slider shows the option of the nearest number, Auto, as it
-- does for the length's Auto [source: 40456 gui script_param_util.tl
-- findNumberIndex], and the param keeps the number itself, which updateFn
-- reads as it is (a build command's off-table 97 / 63.5 / 3.7 reached
-- updateFn and stayed [measured rta150]; the GUI menu's changeParam passing
-- one through is not measured: docs/e2e.md "地面の勾配の自動"). updateFn
-- (ramp_geometry.spec through M.slopeOf) decodes it, so the placed ramp
-- keeps the slope it was built with in its own params, as the length's
-- Auto keeps its number.
--
-- When nothing is measured (cursor off the map, height not readable, or the
-- menu not keeping the value) the param stays AUTO, which builds level
-- ground (0%), the sliders' initial setting: never a slope that was not
-- measured. Auto is not the initial setting (the user, 2026-12-11): it
-- measures along the cursor's rotation, which can differ from the heading
-- the ramp gets when it snaps to a street end, so it works only when picked.
--
-- No engine access here (the GUI side passes the menu and the terrain in),
-- so the tests run it offline. The read port: M.step's record goes to the
-- GUI save data (SAVE_KEY) and the guiUpdate script mirrors it into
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

function M.reset()
	for k in pairs(resends) do resends[k] = nil end
	for k in pairs(lastSent) do lastSent[k] = nil end
end

-- The first window that has key: its api and getParamByKey's info.
local function findParam(apis, key)
	for _, a in ipairs(apis or {}) do
		local ok, info = pcall(function() return a.getParamByKey(key) end)
		if ok and type(info) == "table" and info.index ~= nil then return a, info end
	end
	return nil
end

-- One measurement. ctx:
--   apis      the menu windows' APIs (getParamByKey, changeParam)
--   params    the ramp params the samples need (length, depth, curvature,
--             street, approach; gui rtr_proposal.script.lua rampParams)
--   position  fn() -> x, y of the cursor on the terrain, or nil (off the map)
--   angle     the construction's rotation (radians, local +x = (cos, sin))
--   heightAt  fn(x, y) -> terrain height
--   grade     road_tunnel_ramp/grade.lua (groundAt)
-- Returns the record for the read port: the keys on Auto, the measured
-- slopes, the point, the values sent, and why nothing was sent (reason).
function M.step(ctx)
	local rec = { reason = nil }
	local auto = {}
	for _, key in ipairs(M.KEYS) do
		local a, info = findParam(ctx.apis, key)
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
	local okP, x, y = pcall(ctx.position)
	if not okP then
		rec.reason = "position failed: " .. tostring(x)
		return rec
	end
	if not (finite(x) and finite(y)) then
		rec.reason = "no terrain position"
		return rec
	end
	rec.x, rec.y = x, y
	local angle = tonumber(ctx.angle)
	if not finite(angle) then
		rec.reason = "no rotation"
		return rec
	end
	rec.angle = angle
	local okG, along, across = pcall(ctx.grade.groundAt, ctx.params, x, y, angle, ctx.heightAt)
	if not okG then
		rec.reason = "height failed: " .. tostring(along)
		return rec
	end
	if not (finite(along) and finite(across)) then
		rec.reason = "height unreadable"
		return rec
	end
	rec.along, rec.across = along, across
	local measured = { rtr_ground_along = along, rtr_ground_across = across }
	local sent = 0
	for _, e in ipairs(auto) do
		local target = M.encode(measured[e.key])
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
				local okC, err = pcall(function() e.api.changeParam(e.info.index, target) end)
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
	end
	rec.sent = sent
	return rec
end

------------------------------------------------------------------------
-- Read port (the same shape as menu_memory.lua's): the record goes to the
-- GUI save data only when what was sent (or why not) changes, the
-- guiUpdate script mirrors it.
------------------------------------------------------------------------

local RECORD_NUMBERS = { "auto", "x", "y", "angle", "along", "across", "sentAlong", "sentAcross", "sent", "steps", "sends" }

-- The record as a plain table: only these fields.
function M.plainRecord(r)
	local out = {}
	if type(r) ~= "table" then return out end
	for _, k in ipairs(RECORD_NUMBERS) do
		local n = tonumber(r[k])
		if finite(n) then out[k] = n end
	end
	if type(r.reason) == "string" then out.reason = r.reason end
	return out
end

-- What makes a write: the values that went to the menu and why nothing
-- went. The point, the rotation, the slopes and the counters change with
-- every move of the cursor (four steps a second); writing on them would
-- call setGuiSaveData that often. They go along with the next write.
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
local counts = { steps = 0, sends = 0 }
M.last = last

-- Keeps rec (a step's result) in M.last, and writes it to store when
-- auto, sentAlong, sentAcross or reason differ from what was written last.
-- The write carries the latest x, y, angle, along, across, steps and sends
-- too, so the mirror shows them as they were at the last write (the step
-- runs in the menu's Lua state, the mirror in guiUpdate's: only the save
-- data goes between them). Returns true when written.
function M.record(rec, store, report)
	counts.steps = counts.steps + 1
	counts.sends = counts.sends + (tonumber(rec.sent) or 0)
	local r = M.plainRecord(rec)
	if r.sentAlong == nil then r.sentAlong = last.sentAlong end
	if r.sentAcross == nil then r.sentAcross = last.sentAcross end
	r.steps, r.sends = counts.steps, counts.sends
	r.sent = nil
	local changed = not sameRecord(r, written)
	for k in pairs(last) do last[k] = nil end
	for k, v in pairs(r) do last[k] = v end
	if not changed or type(store) ~= "table" then return false end
	local ok, err = pcall(store.set, r)
	if not ok then
		if report then report("groundset", "ground auto: writing the save data failed: " .. tostring(err)) end
		return false
	end
	for k in pairs(written) do written[k] = nil end
	for k, v in pairs(r) do written[k] = v end
	return true
end

function M.resetRecord()
	for k in pairs(last) do last[k] = nil end
	for k in pairs(written) do written[k] = nil end
	counts.steps, counts.sends = 0, 0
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
