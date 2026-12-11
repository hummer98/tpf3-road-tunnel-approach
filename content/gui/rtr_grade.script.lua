-- Adds "Max grade: N%" under the build cursor while placing the tunnel
-- ramp or the median approach (grade.isRamp), so short + deep settings
-- show how steep they are before building,
-- and the slope of the ground under it, in the units of the two ground
-- slope options, so players know what to enter there.
--
-- Same hook as construction_height_tooltip: the cursor text comes from
-- C++, and the only Lua extension point is the action's
-- getProposalStringsFn. Actions are created by the exported
-- construction_react_util.getActionParams, so we wrap it once before the
-- UI starts and chain to whatever other mods put there. Build 40456
-- changed the port (below).
-- Build 40456 replaced getProposalStringsFn with getProposalStringsScript, a
-- script the engine calls in a state of its own: the lines and that script
-- are in rtr_proposal.script.lua, loaded here for 40444 and for the name.
-- base's init.lua stops a GUI script that assigns a global, so the only one
-- here is data(), which the UI loader reads this file for; nothing else may
-- load this file. rtr_proposal.script.lua sets data() for the engine when
-- this require loads it; the data() at the end of this file comes after, so
-- the UI loader still gets this one.
-- The same wrapper also hands each ramp or median action, with the two
-- menu windows getActionParams gets, to the menu memory
-- (road_tunnel_ramp/menu_memory.lua), which keeps the menu's settings per
-- save; in pcall, so the tooltip works without it.
local proposal = require "road_tunnel_ramp::/gui/rtr_proposal.script.lua"

-- 40444: wrap the function the action carries.
local function wrapAction(action)
	local original = action.getProposalStringsFn
	action.getProposalStringsFn = function(p, proposalData)
		local base = original and original(p, proposalData) or {}
		-- Read the live builder each time: params may change while the
		-- same action stays active.
		local lines = proposal.lines(action.constructionBuilder, p)
		if not lines then return base end
		return proposal.appendLine(base, lines)
	end
end

-- 40456: put our script's name in place of the one there. The name says
-- which script was there before ours, so ours calls it first and its lines
-- stay (rtr_proposal.script.lua, "40456 chain"). A name we cannot chain
-- after is left in place, so its lines stay and ours are not shown.
local function useScript(action, current)
	local ours = proposal.scriptFor(current)
	if not ours then
		proposal.report("unknown:" .. tostring(current),
			"script " .. tostring(current) .. " is not one we can chain after: left in place, no grade lines")
		return
	end
	action.getProposalStringsScript = ours
end

-- 40444 has only the Fn port; reading the missing Script field of the
-- engine's action type may throw rather than give nil. This runs inside
-- every tool's getActionParams, so nothing here may throw into it.
local function hook(action)
	local ok, script = pcall(function() return action.getProposalStringsScript end)
	if ok and script ~= nil then
		local okU, err = pcall(useScript, action, script)
		if not okU then proposal.report("useerr", "setting the script failed: " .. tostring(err)) end
	else
		wrapAction(action)
	end
end

-- The menu memory (road_tunnel_ramp/menu_memory.lua): loaded on first use,
-- in pcall, so a module that does not load leaves the tooltip working.
local memory
local function getMemory()
	if memory == nil then
		local ok, m = pcall(require, "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua")
		memory = ok and type(m) == "table" and m or false
		if not memory then proposal.report("memload", "menu memory: cannot load: " .. tostring(m)) end
	end
	return memory or nil
end

-- The API of a menu window from what getActionParams gets: the side window
-- comes as refParams:get() (its getApi), the bottom bar as the ref
-- refBottomParams (get():getApi()), as construction.tl uses them.
local function apiOf(ref)
	if ref == nil then return nil end
	local ok, a = pcall(function() return ref:getApi() end)
	if ok and a ~= nil then return a end
	ok, a = pcall(function() return ref:get():getApi() end)
	if ok and a ~= nil then return a end
	return nil
end

-- getActionParams(definition, params, repository, isGamepad, refParams:get(),
-- entity, accessNotificationCacheFn, refBottomParams, disableLayersIA)
-- (construction.tl 40456): the 5th and 8th are the two windows.
local function remember(builder, sideRef, bottomRef)
	local mem = getMemory()
	if not mem then return end
	local kind = proposal.kind(builder)
	if kind == nil then return end
	local apis = {}
	local side, bottom = apiOf(sideRef), apiOf(bottomRef)
	if side then apis[#apis + 1] = side end
	if bottom then apis[#apis + 1] = bottom end
	mem.onAction(kind, apis, mem.gameStore(), proposal.report)
end

-- The ground slopes' Auto (road_tunnel_ramp/ground_auto.lua). Two parts:
-- - observe: the action's getProposalStringsFn, which the engine calls on
--   the GUI thread once per proposal (builtin.d.tl, 40459), measures the
--   ground where the proposal places the ramp (proposal.measureGround: its
--   transf, so a ramp snapped to a street is measured where and as it is
--   turned there) and keeps it (ga.observe).
-- - measure: writes it into the menu. A react step timer (registered while
--   the action is made, below) does not write itself: its fn runs on a
--   worker ("Main Pool"), where getTerrainPosition and setGuiSaveData
--   threw "API is currently restricted" [measured 40460, 2026-12-11]. It
--   queues the step with react.enqueueJoin, which runs it on the main
--   thread, as base's construction menu does from its own timer
--   (construction.tl 4369, 40460).
-- getActionParams runs inside the construction menu's action recipe
-- (construction.tl actionFn), where a recipe may register a step timer
-- (react.lua onStepTimer asserts it is called in one; the menu's own
-- recipe registers one in each of its renders). The step reads `current`,
-- the last action's context, so a timer from an earlier render writes for
-- the action now shown. All in pcall: nothing may throw into
-- getActionParams or the engine's proposal call.
local MEASURE_EVERY = 0.25  -- s: a few times a second
local groundAuto, current
local function getGroundAuto()
	if groundAuto == nil then
		local ok, g = pcall(require, "road_tunnel_ramp::/road_tunnel_ramp/ground_auto.lua")
		groundAuto = ok and type(g) == "table" and g or false
		if not groundAuto then proposal.report("groundload", "ground auto: cannot load: " .. tostring(g)) end
	end
	return groundAuto or nil
end

-- Where the diagnostic lines go: as proposal.report prints (debugPrint in
-- the GUI states), but every line, not once per key.
local function diagOut(line)
	local out = debugPrint or print
	if type(out) == "function" then pcall(out, line) end
end

-- One proposal's measurement, kept for the step. The params come from
-- the proposal itself (what this transf was made for), else the live
-- builder. Logged once: the first measurement, and each kind of failure
-- (nothing to place is not one).
local function observe(action, p)
	local ga = getGroundAuto()
	if not ga then return end
	local source = proposal.sourceOf(p) or action.constructionBuilder
	local along, b, where = proposal.measureGround(source, p)
	if along then
		ga.observe(along, b, nil, where)
		proposal.report("groundfirst", function()
			return string.format("ground auto: first measurement from the proposal: along=%.1f across=%.1f", along, b)
		end)
	else
		ga.observe(nil, nil, b, where)
		local why = tostring(b)
		if why ~= "no proposal" then
			proposal.report("groundmeasure:" .. (why:match("^[%a ]+") or why),
				"ground auto: no measurement from the proposal: " .. why)
		end
	end
end

-- Wraps the action's getProposalStringsFn for observe; the lines it returns
-- are the original's (none of ours: 40456 and later show ours through the
-- script, 40444 through wrapAction, which this goes around).
local function watchProposals(action)
	local okR, original = pcall(function() return action.getProposalStringsFn end)
	if not okR then
		proposal.report("groundfn", "ground auto: getProposalStringsFn not readable: " .. tostring(original))
		return
	end
	-- 40459+: (proposal, proposalData, proposalStringsInput, strings, params);
	-- what it returns is appended to the script's strings, so every argument
	-- goes on to the original and nothing of ours is added
	action.getProposalStringsFn = function(p, ...)
		local ok, err = pcall(observe, action, p)
		if not ok then proposal.report("groundobserve", "ground auto: measuring the proposal failed: " .. tostring(err)) end
		if original then return original(p, ...) end
		return {}
	end
end

local function measure()
	local c = current
	local ga = getGroundAuto()
	if not (c and ga) then
		-- the step does not run: say why (no ground_auto = the groundload
		-- report already printed, nothing to print with)
		if ga then pcall(ga.diagNote, "step skipped: no ramp action", diagOut) end
		return
	end
	local rec = ga.step({ apis = c.apis, ground = ga.observed() })
	-- changeParam on a slider without a location (both ground slopes) fires
	-- constructionOpenCalloutFromParams, which opens the info callout for a
	-- second (construction.tl changeParam, 40459): a picked option shows it,
	-- a step's send must not flash it while the cursor moves. Suppressing
	-- after the send is what changeParam itself fires for Toolbar sliders.
	-- A failed suppress shows in the diagnostic lines.
	if (tonumber(rec.sent) or 0) > 0 then
		local okR, react = pcall(ug_require, "::/gui/main/react.lua")
		if okR and react then
			local okF, errF = pcall(react.fireEvent, nil, "constructionSetSuppressCallout", true)
			if not okF then rec.calloutErr = tostring(errF) end
		elseif not okR then
			rec.calloutErr = tostring(react)
		end
	end
	local _, writeErr = ga.record(rec, ga.gameStore(), proposal.report)
	-- the diagnostic lines (ground_auto.lua M.diag): on a change only, capped
	pcall(ga.diag, rec, writeErr, diagOut)
end

-- One step queued at a time: the timers of several renders would
-- otherwise queue one each per tick. A join that never runs (react drops
-- the rest of a batch when one join throws, _reactDoExecuteJoins) would
-- leave queued set for good and Auto silent: after STALE_TICKS ticks
-- without the join running (about 2 s at MEASURE_EVERY 0.25 with one
-- timer; every live render's timer ticks it, so sooner with more) it is queued
-- again. Ticks, not a clock: os.clock is CPU time on Linux.
local STALE_TICKS = 8
local queued = false
local waited = 0
local function safeMeasure()
	queued = false
	waited = 0
	local ok, err = pcall(measure)
	if not ok then proposal.report("groundstep", "ground auto: step failed: " .. tostring(err)) end
end

local function queueMeasure()
	if queued then
		waited = waited + 1
		if waited <= STALE_TICKS then return end
		proposal.report("groundstale", "ground auto: a queued step did not run, queued again")
		queued = false
	end
	waited = 0
	local ok, err = pcall(function()
		local react = ug_require "::/gui/main/react.lua"
		react.enqueueJoin(safeMeasure, "rtr ground auto")
	end)
	if ok then
		queued = true
	else
		proposal.report("groundjoin", "ground auto: enqueueJoin failed: " .. tostring(err))
	end
end

local function watchGround(builder, sideRef, bottomRef)
	if not getGroundAuto() then return end
	local apis = {}
	local side, bottom = apiOf(sideRef), apiOf(bottomRef)
	if side then apis[#apis + 1] = side end
	if bottom then apis[#apis + 1] = bottom end
	current = { builder = builder, apis = apis }
	local react = ug_require "::/gui/main/react.lua"
	react.onStepTimer(queueMeasure, MEASURE_EVERY)
	-- the diagnostic lines: the timer was asked for (on a change of the
	-- windows found only; a timer that never fires shows as no line after)
	pcall(getGroundAuto().diagNote, "timer set: windows=" .. #apis, diagOut, "timer")
end

local function install()
	local cru = ug_require "::/gui/construction/construction_react_util.tl"
	if cru.__rtrGradeInstalled then return end
	local originalGetActionParams = cru.getActionParams
	local wrapped = setmetatable({}, { __mode = "k" })
	local lastKind
	cru.getActionParams = function(...)
		local result = originalGetActionParams(...)
		local action = result and result.constructionActionParams
		local ramp = false
		if action and action.constructionBuilder ~= nil then
			local ok, isRamp = pcall(proposal.isRamp, action.constructionBuilder)
			ramp = ok and isRamp
			if ramp then
				-- the other kind of ramp (ramp to median or back): the last
				-- measurement is not this one's. Not on every new action:
				-- changeParam, the step's own send among them, renders the
				-- action anew (construction.tl 1891, updateAction, 40460).
				local okK, kind = pcall(proposal.kind, action.constructionBuilder)
				kind = okK and kind or nil
				if kind ~= lastKind then
					lastKind = kind
					if groundAuto then pcall(groundAuto.clearObservation) end
				end
				if not wrapped[action] then
					wrapped[action] = true
					hook(action)
					-- after hook: on 40444 this goes around wrapAction's Fn
					local okW, errW = pcall(watchProposals, action)
					if not okW then proposal.report("groundwatch", "ground auto: " .. tostring(errW)) end
				end
				-- every time: the menu changes between actions
				local sideRef, bottomRef = select(5, ...), select(8, ...)
				local okM, err = pcall(remember, action.constructionBuilder, sideRef, bottomRef)
				if not okM then proposal.report("memhook", "menu memory: " .. tostring(err)) end
				local okG, errG = pcall(watchGround, action.constructionBuilder, sideRef, bottomRef)
				if not okG then proposal.report("groundhook", "ground auto: " .. tostring(errG)) end
			end
		end
		-- another tool: a timer still running from the ramp's render must
		-- not write into that tool's menu, nor the ramp's last measurement
		-- into the next ramp's before that one has its own
		if not ramp then
			current = nil
			lastKind = nil
			if groundAuto then pcall(groundAuto.clearObservation) end
		end
		return result
	end
	cru.__rtrGradeInstalled = true
end

function data()
	return {
		prepare = function(_replacementApi)
			local ok, err = pcall(install)
			if not ok then debugPrint("[road_tunnel_ramp] grade tooltip install failed: " .. tostring(err)) end
		end,
	}
end
