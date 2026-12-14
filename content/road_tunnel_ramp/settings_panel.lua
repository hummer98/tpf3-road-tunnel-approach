-- The settings panel's model: what the panel in the ramp's window
-- (content/gui/rtr_settings.script.lua) offers, what a confirm costs, why
-- one is refused, and the read port. Engine-free (the store and `api` come
-- in from outside), so tests/run.lua runs all of it.
--
-- Why a panel of its own (the user, 2026-12-12: 「この「設定」のUIに決定
-- ボタンがないのが他のUIたちと違ってびっくりするので、変更を決定するボタン
-- （確定）を付けたいです。それに合わせて適当な置き換え費用を請求しても
-- いいかな」): the vanilla settings list (postConstructionModifiable)
-- rebuilds on every click, with no confirm and no price. The panel keeps the
-- choices as a draft and rebuilds only on its confirm button; the con
-- params are no longer postConstructionModifiable, so the vanilla list has
-- no second copy of them.

local geometry = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
local median = require "road_tunnel_ramp::/road_tunnel_ramp/median_geometry.lua"
local tram = require "road_tunnel_ramp::/road_tunnel_ramp/approach_tram.lua"
local tunnel = require "road_tunnel_ramp::/road_tunnel_ramp/tunnel_type.lua"

local M = {}

M.SAVE_KEY = "road_tunnel_ramp.settings"

-- The keys the panel changes, in the order it shows them.
M.KEYS = { "rtr_street", "rtr_tram", "rtr_tram_wire", tunnel.KEY }

-- The street labels (the build menu's, ramp.con.lua / median.con.lua).
local STREET_LABELS = {
	[1] = "rtr_street_highway_small", [2] = "rtr_street_country_small", [3] = "rtr_street_town_small",
	[4] = "rtr_street_highway_medium", [5] = "rtr_street_country_medium", [6] = "rtr_street_town_medium",
	[7] = "rtr_street_town_large", [8] = "rtr_street_car_only",
}
local STREETS = {
	ramp = { 1, 2, 3, 4, 5, 6, 7, 8 },
	median = { 1, 2, 3, 8 },
}

-- The fee on top of the price difference: the share of the old price the
-- game itself charges to bulldoze the construction (ramp_geometry.lua
-- M.build, bulldozeCost = cost * 0.1). Only the fallback's (M.price): the
-- button shows what the game itself takes for the replace when the game
-- can work it out (rta150v e2e, 2026-12-13: the button said $8,300, the
-- game took 12,234 for 3->5 and 14,364 for 6->7; the user: 「A: ボタンに、
-- ゲームが取る額を出す」). The formula is left for a build that cannot
-- estimate: the panel books what the game did not take of it (M.toBook),
-- so the player pays the larger of the two; where the game still charges
-- the replace (40460 does), that can be above the button.
M.FEE_SHARE = 0.1
-- When the old price cannot be worked out (params the model cannot read).
M.FEE_FALLBACK = 5000

-- "ramp" / "median" from the construction's fileName, nil for others.
M.kindOf = tram.kindOf

local function int(v)
	local n = tonumber(v)
	if not n or n ~= n or n == math.huge or n == -math.huge then return nil end
	return math.floor(n + 0.5)
end

-- The panel's rows for kind in year: { key, label, options = { { number,
-- label } } } (labels are string keys). current: the built values
-- (M.currentOf), so the tunnel built stays on offer before its year.
function M.fields(kind, year, current)
	if kind ~= "ramp" and kind ~= "median" then return {} end
	current = type(current) == "table" and current or {}
	local streets = {}
	for _, n in ipairs(STREETS[kind]) do streets[#streets + 1] = { number = n, label = STREET_LABELS[n] } end
	local tunnels = {}
	for _, t in ipairs(tunnel.available(year, current[tunnel.KEY])) do
		tunnels[#tunnels + 1] = { number = t.number, label = t.label }
	end
	return {
		{ key = "rtr_street", label = kind == "median" and "rtr_median_street_name" or "rtr_street_name", options = streets, combo = true },
		{ key = "rtr_tram", label = "rtr_tram_name", options = {
			{ number = 1, label = "rtr_tram_none" }, { number = 2, label = "rtr_tram_both" },
			{ number = 3, label = "rtr_tram_right" }, { number = 4, label = "rtr_tram_left" } } },
		{ key = "rtr_tram_wire", label = "rtr_tram_wire_name", options = {
			{ number = 1, label = "rtr_tram_wire_yes" }, { number = 2, label = "rtr_tram_wire_no" } } },
		{ key = tunnel.KEY, label = "rtr_tunnel_name", options = tunnels },
	}
end

-- The built values of the panel's keys, read as the build reads them
-- (the defaults and clamps of ramp_geometry.spec / median_geometry).
function M.currentOf(kind, p)
	p = type(p) == "table" and p or {}
	local street
	if kind == "median" then
		street = median.centreOf(p)
	else
		street = int(geometry.value(p, "rtr_street", 3, 1, 8))
	end
	return {
		rtr_street = street,
		rtr_tram = int(geometry.value(p, "rtr_tram", 1, 1, 4)),
		rtr_tram_wire = int(geometry.value(p, "rtr_tram_wire", 1, 1, 2)),
		[tunnel.KEY] = tunnel.numberOf(p),
	}
end

-- The draft's keys that differ from current (only M.KEYS, numbers only).
function M.changed(current, draft)
	local out = {}
	if type(draft) ~= "table" then return out end
	current = type(current) == "table" and current or {}
	for _, k in ipairs(M.KEYS) do
		local v = int(draft[k])
		if v ~= nil and v ~= current[k] then out[k] = v end
	end
	return out
end

function M.copyParams(p)
	local out = {}
	if type(p) ~= "table" then return out end
	for k, v in pairs(p) do out[k] = v end
	return out
end

-- The params to rebuild with: the built ones, with only the changed keys
-- overwritten (as the vanilla settings list does), so the placed mark and
-- the centre laid beside (placed_mark.lua) stay.
function M.paramsFor(p, changed)
	local out = M.copyParams(p)
	for k, v in pairs(changed or {}) do out[k] = v end
	return out
end

-- A stand-in cap: the price reads no street width or template.
local RAMP_CAP = { streets = {}, tunnelRef = "", tunnelHeight = 10.55 }
for i = 1, 8 do RAMP_CAP.streets[i] = { ref = "", width = 1 } end
local MEDIAN_CAP = { tunnelRef = "", tunnelHeight = 10.55 }

-- What the build with params p costs (M.build's r.cost), or nil when the
-- params cannot be read.
function M.costOf(kind, p)
	if type(p) ~= "table" then return nil end
	local ok, cost = pcall(function()
		if kind == "median" then return geometry.specCost(median.spec(MEDIAN_CAP, p)) end
		if kind == "ramp" then return geometry.specCost(geometry.spec(RAMP_CAP, p)) end
		return nil
	end)
	if ok then return int(cost) end
	return nil
end

-- Why the rebuild with p would not build what it asks for, or nil: the
-- median's centre that would reach the side streets (median_geometry.spec
-- builds the old centre instead, so the confirm is refused here).
function M.refusal(kind, p)
	if kind ~= "median" or type(p) ~= "table" then return nil end
	local ok, s = pcall(median.spec, MEDIAN_CAP, p)
	if ok and type(s) == "table" and s.refused then return "side_streets" end
	return nil
end

-- What a confirm charges: nothing without a change; otherwise the price
-- difference, never below 0 (a cheaper street gives nothing back), and
-- the fee. Returns total, diff, fee.
function M.charge(oldCost, newCost, changed)
	if type(changed) ~= "table" or next(changed) == nil then return 0, 0, 0 end
	local o, n = int(oldCost), int(newCost)
	local diff = math.max(0, (n or 0) - (o or 0))
	if o == nil then diff = 0 end
	local fee = o and math.floor(o * M.FEE_SHARE) or M.FEE_FALLBACK
	return diff + fee, diff, fee
end

-- What the panel books after a rebuild went through: the charge (the
-- price the button showed, M.price) less what the engine took for the
-- rebuild itself, never below 0, so the player pays the button's amount
-- once. With the engine's estimate this is normally 0 (the engine took
-- it); it tops up when the send took less (the refundables the real send
-- carries and the estimate does not), and it is the whole formula's
-- charge on a build that neither estimates nor prices the replace.
-- engineTook: the larger of the proposal's costs and the balance's fall
-- (nil ones count as 0). Infinite money (balanceBefore nil): nothing.
function M.toBook(expected, engineTook, balanceBefore)
	if balanceBefore == nil then return 0 end
	local e = int(expected) or 0
	local took = math.max(0, int(engineTook) or 0)
	return math.max(0, e - took)
end

-- What the button shows and the confirm charges: the game's own estimate
-- of the replace (check: readCheck's table with costs) when it will be
-- built, else the formula's total. Returns total and where it came from:
-- "none" (no change), "engine" or "formula". The engine's 0 is a price
-- (a tram or tunnel change is free in the game, rta150r e2e); a refused
-- replace's costs are not (the collision cases gave a figure for a build
-- that never happens), so they fall back.
function M.price(changed, check, formulaTotal)
	if type(changed) ~= "table" or next(changed) == nil then return 0, "none" end
	if type(check) == "table" and M.verdict(check) == "send" then
		local c = int(check.costs)
		if c ~= nil and c >= 0 then return c, "engine" end
	end
	return int(formulaTotal) or 0, "formula"
end

-- A signature of a params table's plain values (sorted keys), for the
-- estimate's cache: the same params give the same estimate.
function M.paramsKey(p)
	if type(p) ~= "table" then return "" end
	local keys = {}
	for k, v in pairs(p) do
		local t = type(v)
		if type(k) == "string" and (t == "number" or t == "string" or t == "boolean") then keys[#keys + 1] = k end
	end
	table.sort(keys)
	local parts = {}
	for i, k in ipairs(keys) do parts[i] = k .. "=" .. tostring(p[k]) end
	return table.concat(parts, ",")
end

-- The estimates the panel already asked for: one per construction, the
-- last draft's. The window renders many times a frame-step and an
-- estimate builds a whole proposal, so the same draft is asked once; a nil
-- answer is kept too, so a build without the evaluation does not try on
-- every render. The confirm asks again (the world may have changed) and
-- puts its answer here.
function M.newEstimateCache()
	local byEntity = {}
	local c = {}
	function c.lookup(entity, key)
		local e = byEntity[entity]
		if e ~= nil and e.key == key then return true, e.value end
		return false, nil
	end
	function c.store(entity, key, value)
		byEntity[entity] = { key = key, value = value }
	end
	return c
end

-- The whole panel state for a construction: what the panel shows and the
-- button needs. p: its params; draft: the panel's choices (nil or {}:
-- none); balance: nil is infinite money. estimate: optional
-- function(changed, newParams) giving readCheck's table (with costs) or
-- nil; asked only for a change the model allows, and an error in it is
-- the same as nil (the formula's price then).
function M.evaluate(kind, p, year, draft, balance, estimate)
	local current = M.currentOf(kind, p)
	local changed = M.changed(current, draft)
	local newParams = M.paramsFor(p, changed)
	local oldCost = M.costOf(kind, p)
	local newCost = M.costOf(kind, newParams)
	local total, diff, fee = M.charge(oldCost, newCost, changed)
	local refused = next(changed) ~= nil and M.refusal(kind, newParams) or nil
	-- A tunnel not yet available cannot be sent (one built stays, see
	-- tunnel.available).
	local t = changed[tunnel.KEY]
	if t and not refused then
		local ok = false
		for _, a in ipairs(tunnel.available(year, current[tunnel.KEY])) do
			if a.number == t then ok = true end
		end
		if not ok then refused = "tunnel_year" end
	end
	local formulaTotal = total
	local check
	if estimate ~= nil and next(changed) ~= nil and refused == nil then
		local ok, c = pcall(estimate, changed, newParams)
		if ok then check = c end
	end
	local source
	total, source = M.price(changed, check, formulaTotal)
	local money = balance == nil or total <= (tonumber(balance) or 0)
	return {
		kind = kind,
		current = current,
		changed = changed,
		params = newParams,
		oldCost = oldCost,
		newCost = newCost,
		total = total,
		source = source,
		formulaTotal = formulaTotal,
		check = check,
		diff = diff,
		fee = fee,
		refused = refused,
		money = money,
		canConfirm = next(changed) ~= nil and refused == nil and money,
	}
end

------------------------------------------------------------------------
-- The engine's verdict before a confirm is sent (the user, 2026-12-13:
-- 「まぁ一度設置したランプの太さ変更はQoLに近いので、最悪できないパターンが
-- あっても許容します。理由を出して「これはできないので置き直して」と案内で
-- 逃げてもいいので。」). Some street changes of a placed ramp are refused by
-- the game (rta150r e2e, 2026-12-13: a collision with the seam node, or a
-- critical error with no collision partner), and the refusal was hard to
-- read. The script evaluates the replace with makeProposalData without
-- sending it (the same answers as the real sends in that e2e) and, when it
-- would be refused, sends nothing and shows one of these lines instead.
------------------------------------------------------------------------

-- The verdicts that stop the confirm, and their lines.
M.GUARD_TEXT = {
	collision = "rtr_settings_refused_width",
	unbuildable = "rtr_settings_refused_unbuildable",
}

-- What the verdict and the price need from a ProposalData (userdata in
-- the game): { collisions = n, critical = bool, messages = n or nil,
-- costs = n or nil }, or nil and the error when it cannot be read (then
-- the confirm is sent as before).
function M.readCheck(pd)
	if pd == nil then return nil, "no proposal data" end
	local ok, r = pcall(function()
		local out = { collisions = 0, critical = false }
		local es = pd.errorState
		if es ~= nil then
			out.critical = es.critical == true
			-- Read on its own: a missing list leaves the count unknown
			-- rather than making the whole check unreadable.
			local okM, n = pcall(function() return #es.messages end)
			if okM then out.messages = n end
		end
		local info = pd.collisionInfo
		local list = info ~= nil and info.collisionEntities or nil
		if list ~= nil then out.collisions = #list end
		-- Read on its own as well: without a price the verdict still holds
		-- (the button then shows the formula's).
		local okC, c = pcall(function() return pd.costs end)
		if okC then out.costs = int(c) end
		return out
	end)
	if ok then return r end
	return nil, tostring(r)
end

-- "send", "collision", "unbuildable" or "unknown" (no check: sent as
-- before, so a game without the evaluation keeps the old behaviour). A
-- collision is named first: in the e2e the critical refusals had no
-- partner, and a collision says what to change (the width).
function M.verdict(check)
	if type(check) ~= "table" then return "unknown" end
	-- A collision only blocks with an error message beside it: in the e2e
	-- every refused replace had one and every built one had none, and an
	-- entity the build would just clear away (a tree, a house) may be listed
	-- too. An unknown message count keeps the collision as measured.
	local messages = tonumber(check.messages)
	if (tonumber(check.collisions) or 0) > 0 and (messages == nil or messages > 0) then return "collision" end
	if check.critical == true then return "unbuildable" end
	return "send"
end

function M.blocks(verdict)
	return M.GUARD_TEXT[verdict] ~= nil
end

-- The string key for a stopped confirm. The width text only fits a street
-- change; a collision from another pick gets the general one.
function M.guardText(verdict, changed)
	if verdict == "collision" and not (type(changed) == "table" and changed.rtr_street ~= nil) then
		return M.GUARD_TEXT.unbuildable
	end
	return M.GUARD_TEXT[verdict]
end

-- The draft after a stopped confirm: the street picked goes back to the
-- built one (the panel shows what is built again), the other picks stay.
-- With no street change the whole draft goes, as nothing else is known to
-- be the cause.
function M.draftAfterGuard(draft, changed)
	if type(changed) == "table" and changed.rtr_street ~= nil then
		local out = M.copyParams(draft)
		out.rtr_street = nil
		return out
	end
	return {}
end

-- "rtr_street 3->1, rtr_tram 1->2": the changed keys in panel order, for
-- the log line.
function M.comboText(current, changed)
	local out = {}
	current = type(current) == "table" and current or {}
	if type(changed) ~= "table" then return "" end
	for _, k in ipairs(M.KEYS) do
		if changed[k] ~= nil then out[#out + 1] = k .. " " .. tostring(current[k]) .. "->" .. tostring(changed[k]) end
	end
	return table.concat(out, ", ")
end

-- The draft after picking number for key: a pick of the built value is no
-- change. The input is not touched.
function M.applyPick(draft, current, key, number)
	local d = M.copyParams(draft)
	d[key] = number
	if type(current) == "table" and current[key] == number then d[key] = nil end
	return d
end

-- Whether a pick hides the line of a confirm stopped before sending
-- (last): only a pick that changes the draft for key (a new value, or a
-- picked key taken back to the built value; the same value again does not). The combo box may report the built value the stop
-- itself set back (the key was already out of the draft): that one keeps the
-- line, or it would go at once. Taking the other picks back by hand (the
-- tram after a refused street) does hide it: the panel then shows what is
-- built and nothing was refused for it.
function M.pickClearsLast(last, before, after, key)
	if type(last) ~= "table" or not M.blocks(last.guard) then return false end
	before = type(before) == "table" and before or {}
	after = type(after) == "table" and after or {}
	return after[key] ~= before[key]
end

------------------------------------------------------------------------
-- The test confirm (D-20261130-15: a new feature has a test event). The
-- confirm button cannot be pressed from outside (no clicks in a daytime
-- e2e, no button port in tf3ctl), so this react event picks values in an
-- open panel and runs the button's own confirm. Only the panel of that
-- entity, open in its window, hears it; nothing else sends it, so normal
-- play never runs it.
--   tf3ctl event road_tunnel_ramp.settings_confirm --param '{"entity":11231,"rtr_street":1}'
------------------------------------------------------------------------

M.TEST_EVENT = "road_tunnel_ramp.settings_confirm"

local IS_KEY = {}
for _, k in ipairs(M.KEYS) do IS_KEY[k] = true end

-- The event's param read: { entity = id, picks = { key = number } } (picks
-- may be empty: the draft as it is), or nil and why.
function M.testRequest(p)
	if type(p) ~= "table" then return nil, "no param: give { entity = <id>, rtr_street = <n>, ... }" end
	local entity = int(p.entity)
	if entity == nil or entity < 0 then return nil, "no entity id" end
	-- shown: the price a clicked button would have shown, so the e2e can go
	-- the stop of a price that moved (the event has no button of its own).
	local shown = nil
	if p.shown ~= nil then
		shown = int(p.shown)
		if shown == nil or shown < 0 then return nil, "not a price: shown" end
	end
	local picks = {}
	for k, v in pairs(p) do
		if k ~= "entity" and k ~= "shown" then
			if not IS_KEY[k] then return nil, "unknown key " .. tostring(k) end
			local n = int(v)
			if n == nil then return nil, "not a number: " .. tostring(k) end
			picks[k] = n
		end
	end
	return { entity = entity, picks = picks, shown = shown }
end

-- Whether the panel offers number for key (M.fields): the event picks only
-- what a click could.
function M.offered(kind, year, current, key, number)
	for _, f in ipairs(M.fields(kind, year, current)) do
		if f.key == key then
			for _, o in ipairs(f.options) do
				if o.number == number then return true end
			end
			return false
		end
	end
	return false
end

------------------------------------------------------------------------
-- Read port (the shape of menu_memory.lua's): the panel writes the GUI
-- save data when its target, draft or last confirm changes; the guiUpdate
-- script (content/rtr_menu_memory.script.lua) mirrors it.
------------------------------------------------------------------------

local LAST_NUMBERS = { "entity", "newEntity", "booked", "expected", "shown", "formulaTotal", "oldCost", "newCost", "diff", "fee", "engineCost", "engineDelta", "year", "collisions", "messages" }
local GUARDS = { send = true, collision = true, unbuildable = true, unknown = true }
local SOURCES = { none = true, engine = true, formula = true }

local function plainNumbers(t)
	local out = {}
	if type(t) ~= "table" then return out end
	for _, k in ipairs(M.KEYS) do
		local n = int(t[k])
		if n then out[k] = n end
	end
	return out
end

-- The record as a plain table: only these fields.
function M.plainRecord(r)
	local out = {}
	if type(r) ~= "table" then return out end
	out.entity = int(r.entity)
	if r.kind == "ramp" or r.kind == "median" then out.kind = r.kind end
	out.current = plainNumbers(r.current)
	out.draft = plainNumbers(r.draft)
	out.writes = int(r.writes)
	-- What the button shows now and where it came from (the e2e compares
	-- it with the balance's fall after the confirm).
	out.price = int(r.price)
	if SOURCES[r.source] then out.source = r.source end
	if type(r.last) == "table" then
		local l = {}
		for _, k in ipairs(LAST_NUMBERS) do l[k] = int(r.last[k]) end
		l.ok = r.last.ok == true
		if type(r.last.reason) == "string" then l.reason = r.last.reason:sub(1, 300) end
		l.changed = plainNumbers(r.last.changed)
		if GUARDS[r.last.guard] then l.guard = r.last.guard end
		if SOURCES[r.last.source] then l.source = r.last.source end
		if type(r.last.critical) == "boolean" then l.critical = r.last.critical end
		if type(r.last.guardError) == "string" then l.guardError = r.last.guardError:sub(1, 300) end
		out.last = l
	end
	return out
end

local function same(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do if not same(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local written = nil
local writes = 0

-- Writes rec to store when it differs from what was written last. Returns
-- true when written; false (and the error when the write threw).
function M.record(rec, store, report)
	local r = M.plainRecord(rec)
	r.writes = nil
	if written and same(r, written) then return false end
	if type(store) ~= "table" then return false end
	local w = M.copyParams(r)
	w.writes = writes + 1
	local ok, err = pcall(store.set, w)
	if not ok then
		if report then report("settingsset", "settings: writing the save data failed: " .. tostring(err)) end
		return false, tostring(err)
	end
	writes = writes + 1
	written = r
	return true
end

function M.resetRecord()
	written = nil
	writes = 0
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
