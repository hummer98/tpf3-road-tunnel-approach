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

local function install()
	local cru = ug_require "::/gui/construction/construction_react_util.tl"
	if cru.__rtrGradeInstalled then return end
	local originalGetActionParams = cru.getActionParams
	local wrapped = setmetatable({}, { __mode = "k" })
	cru.getActionParams = function(...)
		local result = originalGetActionParams(...)
		local action = result and result.constructionActionParams
		if action and action.constructionBuilder ~= nil and not wrapped[action] then
			local ok, isRamp = pcall(proposal.isRamp, action.constructionBuilder)
			if ok and isRamp then
				wrapped[action] = true
				hook(action)
			end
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
