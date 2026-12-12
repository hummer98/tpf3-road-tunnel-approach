-- The placed mark (ramp_geometry.lua PLACED_KEY): after this mod's
-- construction is built, the game script (rtr_approach_tram.script.lua)
-- replaces it once with the same params and rtr_placed = 1, so that every
-- later rebuild (the approach settings panel's, gui/rtr_settings.script.lua) leaves
-- the handed-over approach and the median's side streets out.
--
-- Why a replacement of its own: the settings panel builds the new params
-- as the vanilla settings window did before it (copies the construction's
-- params, overrides the changed keys, createProposalReplaceConstruction,
-- makeWorldBuildProposalCmd) [source: gui/gui/construction/construction.tl
-- 1281-1296, build 40456], and updateFn cannot tell a first build from a
-- rebuild by itself. Built again, the handed-over streets lay on top of
-- the ones already in the world and every rebuild was refused as a
-- collision [measured 2026-12-08 rtr130, REPORT.md]. The mark replacement
-- itself carries the mark, so it leaves them out too.
--
-- Only constructions with a handed-over approach get it: the median always
-- (median_geometry.spec), the ramp under rtr_approach_hand_over 1 (the
-- initial setting); the e2e's kept and depot-style approaches are the
-- construction's own and are rebuilt with it.
--
-- Engine-free but for the functions that take `api` (the game's, or the
-- tests' stand-in).

local geometry = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
local tram = require "road_tunnel_ramp::/road_tunnel_ramp/approach_tram.lua"
local median = require "road_tunnel_ramp::/road_tunnel_ramp/median_geometry.lua"

local M = {}

M.KEY = geometry.PLACED_KEY
M.isPlaced = geometry.placed
M.EVENT_NAME = "rtr_placed_mark"
-- the game-script state's lists: constructions waiting for their mark
-- (from the build event to update) and the ones a mark was sent for
M.QUEUE_KEY = "placed_mark_queue"
M.QUEUE_MAX = 8 -- a build places one; more is a stuck list
M.TRIED_KEY = "placed_mark_tried"
-- (the load scan sends one for every ramp still without it, and one that
-- failed is kept here so the next load does not send it again: room for
-- every ramp of a large map, not only a few builds)
M.TRIED_MAX = 256

local function value(p, key, default, lo, hi)
	local n = tonumber(p and p[key])
	if not n or n ~= n then n = default end
	return math.floor(math.max(lo, math.min(hi, n)) + 0.5)
end

-- Whether a construction needs the mark: true, or false and why.
function M.needs(fileName, params)
	local kind = tram.kindOf(fileName)
	if not kind then return false, "not this mod's construction" end
	if type(params) ~= "table" or next(params) == nil then return false, "no params" end
	if geometry.placed(params) then return false, "marked already" end
	if kind == "ramp" and value(params, "rtr_approach_hand_over", 1, 0, 2) ~= 1 then
		return false, "the approach is kept in the construction"
	end
	return true
end

-- A copy of the construction's params (tables copied through, an engine
-- record read as a plain table) with the mark. The construction's own are
-- left as they are. On the median (fileName) the mark also records the
-- centre its side streets are laid beside (median_geometry
-- PLACED_CENTRE_KEY): the mark goes with the first build's params, so
-- that is the centre of the build that laid them, and a later rebuild
-- with another centre is checked against it.
local function deep(v, seen)
	if type(v) ~= "table" then return v end
	seen = seen or {}
	if seen[v] then return seen[v] end
	local out = {}
	seen[v] = out
	for k, x in pairs(v) do out[k] = deep(x, seen) end
	return out
end
function M.marked(params, fileName)
	local out
	if type(params) == "table" then
		out = deep(params)
	else
		out = tram.plainParams(params)
	end
	out[M.KEY] = 1
	local isMedian = tram.kindOf(fileName) == "median"
	-- Auto (ramp_geometry.isAutoLength) becomes the length it built: a later
	-- rebuild (the settings panel's, after another street was chosen)
	-- would otherwise look it up again and move the portal and the
	-- tunnel's end, which the player's tunnel is joined to.
	-- 1.5's form pins it under its own length key (ramp_geometry
	-- lengthKeyOf): constructOpt56 holds the grade target there.
	if geometry.isAutoLength(out) then
		local street = isMedian and median.centreOf(out) or value(out, "rtr_street", 3, 1, 8)
		out[geometry.lengthKeyOf(out)] = geometry.lengthOf(out, street)
	end
	if isMedian then
		out[median.PLACED_CENTRE_KEY] = median.centreOf(out)
	end
	return out
end

-- The construction's params as the settings panel takes them
-- (CONSTRUCTION.params), the plain copy (constructionInfo) where they do
-- not read.
function M.rawParams(api, con, info)
	local ok, p = pcall(function()
		return api.engine.getComponent(con, api.type.ComponentType.CONSTRUCTION).params
	end)
	if ok and p ~= nil then
		local okT, plain = pcall(function()
			if type(p) == "userdata" then return p:asTable() end
			return p
		end)
		if okT and type(plain) == "table" then return plain end
	end
	return info and info.params or {}
end

-- The replacement: the engine's own, as the settings panel's (nil and
-- why when it raises).
function M.proposal(api, con, params)
	local ok, p = pcall(function()
		return api.engine.util.proposal.createProposalReplaceConstruction(con, params)
	end)
	if not ok then return nil, "createProposalReplaceConstruction raised: " .. tostring(p) end
	if p == nil then return nil, "createProposalReplaceConstruction gave nothing" end
	return p
end

-- Sends it as the vanilla settings window does (no context, errors not ignored),
-- but not as the player's: the base game's own script replacements
-- (industries.script.tl upgradeIndustryAppearance) send false there.
-- done(success, the engine's messages).
function M.send(api, proposal, done)
	api.cmd.sendCommand(api.cmd.makeWorldBuildProposalCmd(proposal, nil, false, false), function(res, success)
		if done then done(success == true, tram.answerText(res)) end
	end)
end

-- The constructions a mark was sent for (the state's list), each by id
-- and by place: a replacement may give the construction a new entity id
-- [guess], and its build event must still tell a mark that did not stay
-- (sent again, it would loop) from one never sent. The mark's callback on
-- success, and a build that shows the mark there, forget the entry
-- (M.forget), so a ramp placed later at the same spot gets its own.
M.NEAR = 1 -- m: the same place

local function origin(info)
	local m = info and info.m
	if type(m) ~= "table" or type(m[13]) ~= "number" or type(m[14]) ~= "number" then return nil end
	return { x = m[13], y = m[14] }
end
local function matches(entry, con, at)
	if type(entry) ~= "table" then return false end
	if con and tonumber(entry.construction) == con then return true end
	local x, y = tonumber(entry.x), tonumber(entry.y)
	return at ~= nil and x ~= nil and y ~= nil and math.abs(x - at.x) <= M.NEAR and math.abs(y - at.y) <= M.NEAR
end

function M.tried(s, con, info)
	local t = type(s) == "table" and s[M.TRIED_KEY]
	if type(t) ~= "table" then return false end
	local at = origin(info)
	for _, entry in ipairs(t) do
		if matches(entry, tonumber(con), at) then return true end
	end
	return false
end
function M.noteTried(s, con, info)
	local t = type(s[M.TRIED_KEY]) == "table" and s[M.TRIED_KEY] or {}
	while #t >= M.TRIED_MAX do table.remove(t, 1) end
	local at = origin(info)
	t[#t + 1] = { construction = tonumber(con), x = at and at.x, y = at and at.y }
	s[M.TRIED_KEY] = t
end
-- true when an entry went
function M.forget(s, con, info)
	local t = type(s) == "table" and s[M.TRIED_KEY]
	if type(t) ~= "table" then return false end
	local at, kept = origin(info), {}
	for _, entry in ipairs(t) do
		if not matches(entry, tonumber(con), at) then kept[#kept + 1] = entry end
	end
	if #kept == #t then return false end
	s[M.TRIED_KEY] = #kept > 0 and kept or nil
	return true
end

return M
