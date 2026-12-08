-- Road Tunnel Approach: the game script that, after a ramp (or the median
-- approach) is built with Tram track Right or Left, lays its handed-over
-- flat approach again with the track only on the chosen side (why and
-- which lanes: road_tunnel_ramp/approach_tram.lua).
--
-- When and where, as the median branch's fork and merge script did it
-- in game [measured 2026-11-23 C3-C6, 4f71da0]:
-- 1. handleEvent, onPostBuildProposal (the engine fires it for every build,
--    from the build menu and tf3ctl build alike [measured C6]): notes each
--    of this mod's constructions the build made, when Right or Left was
--    chosen, in the game-script state. No command may be sent from inside
--    it ("Assertion !m_betweenChanges" [source: Public Roads
--    refund.script.lua; measured 2026-11-23 for subscribeToEvent there]).
-- 2. update: sends this script the event rtr_approach_tram { construction
--    = id } for each noted one, without a callback (a callback from update
--    raised "Callbacks are currently disallowed" [measured C3]), and
--    empties the list. The list lives in the state, not in this file's
--    locals: update and handleEvent run in different Lua states [measured
--    C4].
-- 3. handleEvent, rtr_approach_tram: finds the approach edges, asks the
--    engine (makeProposalData) about the ways of laying them again in turn
--    (approach_tram.lua M.VARIANTS: TC7 and TC8 found which way it takes), and sends
--    the first it takes as one SimpleProposal (edgesToRemove / edgesToAdd), with
--    a callback that logs a refusal [measured C3: a callback from
--    handleEvent goes through].
-- Only failures are logged; nothing to do (no track chosen, Both, already
-- one side) is silent.
--
-- The placed mark (road_tunnel_ramp/placed_mark.lua) goes the same way:
-- the build event notes a construction without it (PLACED_KEY), update
-- sends rtr_placed_mark, and its handler replaces the construction once
-- with the mark. That replacement goes with playerInitiated false, so its
-- build event is not read; the command's callback notes the tram lay-again
-- above (by place) and forgets the sent mark; so a construction is laid
-- again after its mark, not before (the mark replacement leaves the handed-over
-- approach out, and the approach laid again stays). Where the mark is not
-- made (the engine refuses, or it did not stay), the tram lay-again goes
-- on without it and one line says so.
--
-- By hand (tf3ctl script-event road_tunnel_ramp rtr_approach_tram
-- '{"construction": ID}'): the same step 3 for a placed one; dry_run = 1
-- asks the engine (makeProposalData) instead and logs its verdict.

local tram = require "road_tunnel_ramp::/road_tunnel_ramp/approach_tram.lua"
local placed = require "road_tunnel_ramp::/road_tunnel_ramp/placed_mark.lua"

local TAG = "[road_tunnel_ramp] "
local BUILD_EVENT = "onPostBuildProposal"
local FOUND_KEY = "approach_tram_found"
local FOUND_MAX = 8 -- a build places one; more is a stuck list

local function log(msg)
	print(TAG .. "tram approach: " .. msg)
end
local function logMark(msg)
	print(TAG .. "placed mark: " .. msg)
end

local function try(fn)
	local ok, v = pcall(fn)
	if ok then return v end
	return nil
end

local list = tram.list

-- Without a state object (not seen in game) the list lives in this Lua
-- state only.
local fallback = {}
local function readState(state)
	if state ~= nil then
		local ok, v = pcall(function() return state:get() end)
		if ok and type(v) == "table" then return v end
		if ok then return {} end
	end
	return fallback
end
local function writeState(state, s)
	if state == nil or s == fallback then return end
	local ok, err = pcall(function() state:set(s) end)
	if not ok then log("the game-script state does not take the list: " .. tostring(err)) end
end

-- Adds items to a waiting list in s (one per construction: a second mark
-- event would find the first one's mark not there yet and take it for
-- one that did not stay); the oldest goes past max.
local function push(s, key, items, max, what)
	local q = type(s[key]) == "table" and s[key] or {}
	local waiting = {}
	for _, f in ipairs(q) do
		if type(f) == "table" and f.construction then waiting[tonumber(f.construction)] = true end
	end
	for _, f in ipairs(items) do
		if f.construction and waiting[f.construction] then
		elseif #q >= max then
			local old = table.remove(q, 1)
			what("too many ramps waiting; " .. tostring(old.construction or "one") .. " dropped")
			q[#q + 1] = f
		else
			q[#q + 1] = f
		end
		if f.construction then waiting[f.construction] = true end
	end
	if #q > 0 then s[key] = q end
end

-- The tram lay-again for the next update, where no build event notes it
-- (the mark's own replacement, a mark that went wrong); quiet for a ramp
-- without Right or Left (tram.plan). Whether the state takes a write from
-- a command's callback is not measured.
local function noteLay(state, where, forgetCon, info)
	local ok = pcall(function()
		local s = readState(state)
		-- (a state that does not read here would keep the note in this Lua
		-- state only, which update may never see: a failure, so one line)
		if s == fallback and state ~= nil then error("the state does not read") end
		if forgetCon then placed.forget(s, forgetCon, info) end
		if where then push(s, FOUND_KEY, { where }, FOUND_MAX, log) end
		writeState(state, s)
	end)
	if not ok then log("construction " .. tostring(where and where.construction or forgetCon or "?") .. ": not noted, the track stays on both sides") end
end

-- 1. The build event: notes the constructions to lay the approach of.
-- (param[4] is playerInitiated, construction.md: the mark's replacement is
-- sent with false and so never comes here; its callback notes the tram.)
local function onBuilt(state, param)
	if type(param) ~= "table" and type(param) ~= "userdata" then return end
	if try(function() return param[4] end) == false then return end
	if try(function() return param[2].errorState.critical end) == true then return end
	local ours = {}
	for _, ce in ipairs(list(try(function() return param[1].toAdd end))) do
		local fileName = tostring(try(function() return ce.fileName end) or "")
		if tram.kindOf(fileName) then ours[#ours + 1] = ce end
	end
	-- (most builds stop here: no construction of this mod)
	if #ours == 0 then return end
	local found, marks, seen = {}, {}, {}
	local s = readState(state)
	local forgot = false
	-- what a construction of this mod needs after its build: the mark
	-- first (placed_mark.needs), then the tram lay-again
	local function sort(fileName, params, info, where)
		if placed.needs(fileName, params) then
			marks[#marks + 1] = where
		else
			if placed.isPlaced(params) and placed.forget(s, where.construction, info) then forgot = true end
			if tram.choice(fileName, params) then found[#found + 1] = where end
		end
	end
	local made = list(try(function() return param[3] end))
	for _, e in ipairs(made) do
		local id = tonumber(e)
		local info = id and not seen[id] and tram.constructionInfo(api, id)
		if info and tram.kindOf(info.fileName) then
			seen[id] = true
			sort(info.fileName, info.params, info, { construction = id })
		end
	end
	if next(seen) == nil then
		-- the made entities do not read: where the construction stands
		for _, ce in ipairs(ours) do
			local params = tram.plainParams(try(function() return ce.construction.params end))
			local m = tram.matrix16(try(function() return ce.transf end))
			if m then sort(tostring(ce.fileName), params, { m = m }, { x = m[13], y = m[14], z = m[15] }) end
		end
	end
	if #found == 0 and #marks == 0 then
		if forgot then writeState(state, s) end
		return
	end
	push(s, FOUND_KEY, found, FOUND_MAX, log)
	push(s, placed.QUEUE_KEY, marks, placed.QUEUE_MAX, logMark)
	writeState(state, s)
end

-- 2. update: the event for each noted construction (no callback), the
-- marks' and the tram lay-agains'.
local function sendQueue(state, key, max, name, what, fails, onFail)
	local s = readState(state)
	local q = s[key]
	if q == nil then return end
	s[key] = nil
	writeState(state, s)
	if type(q) ~= "table" then return end
	for k = 1, math.min(#q, max) do
		local param = q[k]
		local ok, err = pcall(function()
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd(tram.SCRIPT, tram.EVENT_ID, name, param))
		end)
		if not ok then
			what("construction " .. tostring(param.construction or "?") .. ": event not sent, " .. fails .. ": " .. tostring(err))
			if onFail then onFail(param) end
		end
	end
end
local function sendFound(state)
	-- (a mark not sent still lets the tram be laid: the tram list goes next)
	sendQueue(state, placed.QUEUE_KEY, placed.QUEUE_MAX, placed.EVENT_NAME, logMark, "not marked",
		function(param) noteLay(state, param) end)
	sendQueue(state, FOUND_KEY, FOUND_MAX, tram.EVENT_NAME, log, "the track stays on both sides")
end

-- One approach edge's lay-again (plan with one edge): the ways in turn.
local function layOne(con, plan, param)
	-- (the ways of laying it again, in order, until the engine takes one:
	-- approach_tram.lua M.VARIANTS; whole records raised in the engine, TC7, TC8)
	local what = tram.describe(plan)
	local context = tram.context(api)
	local proposal, way, fails, k = tram.firstPassing(api, plan, context)
	if not proposal then
		return log(string.format("construction %d (%s): no way taken, the track stays on both sides: %s", con, what,
			table.concat(fails, " | ")))
	end
	if tonumber(param.dry_run) == 1 then
		return log(string.format("dry run, construction %d, %s: the engine takes \"%s\"%s", con, what, way,
			#fails > 0 and (" (not: " .. table.concat(fails, " | ") .. ")") or ""))
	end
	local function answer(success, msg)
		if not success then
			log(string.format("construction %d: refused (%s, the \"%s\" way), the track stays on both sides:%s", con, what, way, msg))
			return
		end
		local okV, left = pcall(tram.stillBoth, api, plan)
		if okV and #left > 0 then
			log(string.format("construction %d: built (%s), but edge %s still has the track on both sides", con, what,
				table.concat(left, ",")))
		end
	end
	-- (a way the engine takes in makeProposalData but whose command raises
	-- goes on to the next way, as a raise in makeProposalData does)
	while true do
		local okS, err = pcall(tram.send, api, proposal, answer)
		if okS then break end
		fails[#fails + 1] = way .. ": not sent: " .. tostring(err)
		-- (not `_`: that is the game's translation function)
		local more
		proposal, way, more, k = tram.firstPassing(api, plan, context, k + 1)
		for _, f in ipairs(more or {}) do fails[#fails + 1] = f end
		if not proposal then
			return log(string.format("construction %d (%s): no way sent, the track stays on both sides: %s", con, what,
				table.concat(fails, " | ")))
		end
	end
	-- (a way after the first is worth a line: the next e2e reads which)
	if #fails > 0 then
		log(string.format("construction %d: laid again the \"%s\" way (not: %s)", con, way, table.concat(fails, " | ")))
	end
end

-- 3. The event: lays the approach edges again.
local function lay(param)
	local con = tonumber(param.construction)
	if not con and tonumber(param.x) and tonumber(param.y) then
		local info = tram.constructionNear(api, tonumber(param.x), tonumber(param.y), tonumber(param.z))
		con = info and info.entity
		if not con then
			return log(string.format("no ramp found at %.1f, %.1f; the track stays on both sides", tonumber(param.x), tonumber(param.y)))
		end
	end
	if not con then return log("event without a construction; nothing done") end
	local plan, why, worth = tram.plan(api, con)
	if not plan then
		if worth then log("construction " .. con .. ": " .. tostring(why) .. "; the track stays on both sides") end
		return
	end
	for _, note in ipairs(plan.notes) do log("construction " .. con .. ": " .. note .. " (left as it is)") end
	-- (one proposal per approach edge: the engine's replacement of each
	-- names its own new edge, and one refused leaves the others' to go)
	for _, item in ipairs(plan.edges) do
		local one = { construction = plan.construction, choice = plan.choice, params = plan.params, edges = { item }, notes = {} }
		layOne(con, one, param)
	end
end

-- 3b. The mark event: replaces the construction once with the mark
-- (placed_mark.lua). What it costs when it goes wrong is only the old
-- way (a rebuild from the settings window is refused), so every failure
-- is one line and the tram lay-again goes on without the mark.
local function mark(state, param)
	local con = tonumber(param.construction)
	if not con and tonumber(param.x) and tonumber(param.y) then
		local near = tram.constructionNear(api, tonumber(param.x), tonumber(param.y), tonumber(param.z))
		con = near and near.entity
		if not con then
			return logMark(string.format("no ramp found at %.1f, %.1f; not marked", tonumber(param.x), tonumber(param.y)))
		end
	end
	if not con then return logMark("event without a construction; nothing done") end
	local info = tram.constructionInfo(api, con)
	if not info then return logMark("construction " .. con .. " does not read; not marked") end
	-- (marked meanwhile, or not ours: nothing to do)
	if not placed.needs(info.fileName, info.params) then return end
	local function without(why)
		logMark("construction " .. con .. ": " .. why .. "; not marked, a rebuild from the settings window may be refused")
		if tram.choice(info.fileName, info.params) then lay({ construction = con }) end
	end
	local s = readState(state)
	-- (sent once already and it did not stay: sending it again would go
	-- round for ever)
	if placed.tried(s, con, info) then return without("the mark sent before did not stay") end
	placed.noteTried(s, con, info)
	writeState(state, s)
	local proposal, why = placed.proposal(api, con, placed.marked(placed.rawParams(api, con, info), info.fileName))
	if not proposal then return without(why) end
	-- (not asked first, as the tram lay-again is: makeProposalData takes
	-- only a SimpleProposal and raised on this Proposal, so every mark was
	-- taken as refused [measured 2026-12-08 E-20261208-rtr130b, build
	-- 40456]; the command's answer below tells a refusal, and lays the tram
	-- then too)
	local ok, err = pcall(placed.send, api, proposal, function(success, msg)
		if success then
			-- (built: its build event is not the player's and never comes, so
			-- the tram is noted here, by place, as the replacement may have a
			-- new id [guess]; the tried entry goes, the mark has stayed)
			local m, where = info.m, nil
			if tram.choice(info.fileName, info.params) then
				where = m and { x = m[13], y = m[14], z = m[15] } or { construction = con }
			end
			noteLay(state, where, con, info)
			return
		end
		logMark("construction " .. con .. ": the replacement refused, not marked:" .. tostring(msg))
		if tram.choice(info.fileName, info.params) then noteLay(state, { construction = con }) end
	end)
	if not ok then return without("not sent: " .. tostring(err)) end
end

-- Subscribed from update only, never from handleEvent, where
-- subscribeToEvent hit "Assertion '!m_betweenChanges' failed" [measured
-- 2026-11-23, the median branch's 4f71da0]. All of them again, whatever is
-- there: the subscriptions are kept in the save [measured 2026-12-09,
-- build 40456, tf3_kb script.md], so asking hasEventSubscriptions and
-- leaving a save that has some as it is (as the base game's scripts do)
-- never added rtr_placed_mark (1.3.0) to a save begun before it, and the
-- engine dropped every mark event unread. Cleared first
-- (subscribeToNoEvents) and then each name once, all in one update call,
-- since what a second subscribeToEvent of a name already there does is
-- not measured: so the set ends the same however often it is done. It is
-- done once per Lua state (the flag is this file's local), and update
-- runs in several Lua states, one per worker thread [measured 2026-11-15,
-- tf3_kb script.md]: a few renewals per load, each ending in the same
-- three. Whatever must happen once per save (the scan below) is kept in
-- the state instead.
local EVENTS = { BUILD_EVENT, tram.EVENT_NAME, placed.EVENT_NAME }
local subscribed, renewed, failLogged = false, false, false
local function engineHasSubscriptions(state)
	local ok, has = pcall(function() return state:hasEventSubscriptions() end)
	if ok then return has and true or false end
	return nil
end
local function subscribe(state)
	if not state or subscribed then return end
	local cleared = pcall(function() state:subscribeToNoEvents() end)
	-- (not cleared and some there: subscribing again would lean on the
	-- unmeasured second subscribeToEvent; left as it is, one line)
	if not cleared and engineHasSubscriptions(state) ~= false then
		subscribed = true
		log("subscriptions not renewed: subscribeToNoEvents failed")
		return
	end
	local ok, err = pcall(function()
		for _, name in ipairs(EVENTS) do state:subscribeToEvent(name) end
	end)
	if ok then
		subscribed, renewed, failLogged = true, true, false
	else
		if not failLogged then log("subscribe failed: " .. tostring(err)) end
		failLogged = true
		-- drop a partial set; the next update tries them all again
		pcall(function() state:subscribeToNoEvents() end)
	end
end

-- Once per save, the constructions of this mod still without the mark
-- (placed_mark.needs): those placed where the mark event never came (a
-- save begun before 1.3.0, see subscribe) or before 1.3.0. Rebuilt from
-- the settings window, such a ramp lays its approach again on top of the
-- one in the world, and the engine crashed on one [measured 2026-12-09];
-- the mark's own replacement does not [measured on ramps built with the
-- mark's version]. The scan's flag (SCAN_KEY) and the ids still to go
-- (BACKLOG_KEY) are in the state, which every Lua state of update shares
-- and the save keeps: done once, and the rest goes on after a save and
-- load. They go one per update into the mark list the build event fills
-- (placed_mark_queue: sendFound sends it), never past it, so none is
-- dropped however many there are. One a mark was sent for before
-- (placed.tried: it did not stay or was refused) is not sent again, or
-- every load would repeat the same failure. The engine call that lists
-- them is measured in the GUI state only, so a failure is one line (per
-- Lua state) and the rest goes on as before; the scan is tried at the
-- next load again.
local SCAN_KEY = "placed_scan"
local SCAN_DONE = 1 -- a later version that must look again counts it up
local BACKLOG_KEY = "placed_backlog"
local BACKFILL_STEP = 1 -- per update: a few replacements at a time
local scanFailed = false
local function queuedIds(s)
	local out = {}
	for _, f in ipairs(type(s[placed.QUEUE_KEY]) == "table" and s[placed.QUEUE_KEY] or {}) do
		if type(f) == "table" and tonumber(f.construction) then out[tonumber(f.construction)] = true end
	end
	return out
end
local SCAN_SLOW = 2 -- s (os.time): a world with many constructions
local function scan(state)
	local started = os.time()
	local ids = {}
	local ok, err = pcall(function()
		if api.engine.forEachEntityWithComponent == nil then error("no forEachEntityWithComponent") end
		-- (ids only inside the engine's loop; read after it)
		api.engine.forEachEntityWithComponent(function(e) ids[#ids + 1] = e end, api.type.ComponentType.CONSTRUCTION)
	end)
	if not ok then
		scanFailed = true
		return logMark("on load, constructions do not list (" .. tostring(err) .. "); those without the mark stay so")
	end
	local s = readState(state)
	local queued = queuedIds(s)
	local backlog, skipped = {}, 0
	table.sort(ids, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
	for _, e in ipairs(ids) do
		local id = tonumber(e)
		-- (the file name first: the whole of every construction's
		-- parameters is not read for the game's own)
		local fileName = id and not queued[id] and try(function()
			return api.engine.getComponent(id, api.type.ComponentType.CONSTRUCTION).fileName
		end)
		local info = fileName and tram.kindOf(tostring(fileName)) and tram.constructionInfo(api, id)
		if info and placed.needs(info.fileName, info.params) then
			if placed.tried(s, id, info) then
				skipped = skipped + 1
			else
				queued[id] = true
				backlog[#backlog + 1] = id
			end
		end
	end
	s[SCAN_KEY] = SCAN_DONE
	s[BACKLOG_KEY] = #backlog > 0 and backlog or nil
	writeState(state, s)
	local took = os.time() - started
	if took >= SCAN_SLOW then logMark(string.format("on load, %d constructions looked at in %d s", #ids, took)) end
	-- (the count is for the e2e; nothing found is quiet)
	if #backlog > 0 or skipped > 0 then
		logMark(string.format("on load, %d without the mark, sent for it one at a time (%d not again: a mark sent before did not stay)",
			#backlog, skipped))
	end
end
local function feed(state)
	local s = readState(state)
	local backlog = type(s[BACKLOG_KEY]) == "table" and s[BACKLOG_KEY] or nil
	if not backlog or #backlog == 0 then return end
	local q = type(s[placed.QUEUE_KEY]) == "table" and s[placed.QUEUE_KEY] or {}
	local queued = queuedIds(s)
	local moved, took = 0, 0
	while #backlog > 0 and moved < BACKFILL_STEP and #q < placed.QUEUE_MAX do
		local id = tonumber(table.remove(backlog, 1))
		took = took + 1
		-- (marked, gone, tried or listed since the scan: dropped quietly)
		local info = id and not queued[id] and tram.constructionInfo(api, id)
		if info and placed.needs(info.fileName, info.params) and not placed.tried(s, id, info) then
			q[#q + 1] = { construction = id }
			queued[id] = true
			moved = moved + 1
		end
	end
	if took == 0 then return end
	if moved > 0 then s[placed.QUEUE_KEY] = q end
	s[BACKLOG_KEY] = #backlog > 0 and backlog or nil
	writeState(state, s)
end
local function backfill(state)
	if state == nil then return end
	if not scanFailed and readState(state)[SCAN_KEY] ~= SCAN_DONE then
		-- (one that raises half-way is not done again in this Lua state, or
		-- every update would log it)
		local ok, err = pcall(scan, state)
		if not ok then scanFailed = true; error(err, 0) end
	end
	feed(state)
end

function data()
	return {
		update = function(_userParams, state, _dt)
			subscribe(state)
			-- (only once the mark event is subscribed: before, or where the
			-- old set was left, a mark sent would go unread)
			if renewed then
				local okB, errB = pcall(backfill, state)
				if not okB then logMark("on load: " .. tostring(errB)) end
			end
			local ok, err = pcall(sendFound, state)
			if not ok then log("error: " .. tostring(err)) end
		end,
		handleEvent = function(_userParams, state, _src, id, name, param)
			if name == BUILD_EVENT then
				local ok, err = pcall(onBuilt, state, param)
				if not ok then log("build event error: " .. tostring(err)) end
			elseif id == tram.EVENT_ID and name == tram.EVENT_NAME and type(param) == "table" then
				local ok, err = pcall(lay, param)
				if not ok then log("error: " .. tostring(err)) end
			elseif id == tram.EVENT_ID and name == placed.EVENT_NAME and type(param) == "table" then
				local ok, err = pcall(mark, state, param)
				if not ok then
					logMark("error: " .. tostring(err))
					-- (the mark went wrong half-way: the tram still goes)
					local okL, errL = pcall(lay, param)
					if not okL then log("error: " .. tostring(errL)) end
				end
			end
		end,
	}
end
