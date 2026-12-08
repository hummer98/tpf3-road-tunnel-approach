-- e2e (read only, plain tf3ctl eval): every construction of this mod in
-- the world, each with its placed mark and whether the mod would still
-- send one (placed_mark.needs: this mod's, params there, not marked, and
-- a ramp's approach handed over). The load scan of the game script
-- (content/rtr_approach_tram.script.lua, 1.3.2) sends a mark for each
-- "needs" one, one per update, so after a load with the game running a
-- few seconds, needing = 0 (or only ones a mark failed for before: their
-- line is in stdout.txt). Self-contained (not the mod's code), so it
-- reads the engine the same whether or not the mod's code works.
--
--   python3 .../tf3ctl.py --owner mod-keeper eval --file tools/e2e/placed_scan.lua
--
-- Gives listed (false and why when the engine does not list), count,
-- needing, marked, and items[] { construction, kind, marked, needs, why,
-- paramsFrom, rtr_approach_hand_over } in id order.
local CT = api.type.ComponentType
local CONS = { ramp = "road_tunnel_ramp/ramp.con", median = "road_tunnel_ramp/median.con" }

local function try(fn)
	local ok, v = pcall(fn)
	if ok then return v end
	return nil
end
local function kindOf(fileName)
	if type(fileName) ~= "string" then return nil end
	for kind, con in pairs(CONS) do
		if fileName:find(con, 1, true) then return kind end
	end
	return nil
end
local function plainOf(c, field)
	local p = try(function() return c[field] end)
	local t = type(p) == "userdata" and try(function() return p:asTable() end) or p
	if type(t) ~= "table" then return {} end
	return t
end
-- (placed_mark.lua's value: a number, default when missing, clamped, rounded)
local function value(p, key, default, lo, hi)
	local n = tonumber(p and p[key])
	if not n or n ~= n then n = default end
	return math.floor(math.max(lo, math.min(hi, n)) + 0.5)
end

local out = { listed = true, count = 0, needing = 0, marked = 0, items = {} }
local ids = {}
local ok, err = pcall(function()
	api.engine.forEachEntityWithComponent(function(e) ids[#ids + 1] = e end, CT.CONSTRUCTION)
end)
if not ok then
	out.listed, out.why = false, tostring(err)
	return out
end
table.sort(ids, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
for _, e in ipairs(ids) do
	local c = try(function() return api.engine.getComponent(e, CT.CONSTRUCTION) end)
	local kind = c and kindOf(try(function() return c.fileName end))
	if kind then
		-- params_native first, params when that is empty, as the mod reads them
		local used, from = plainOf(c, "params_native"), "params_native"
		if next(used) == nil then used, from = plainOf(c, "params"), "params" end
		if next(used) == nil then from = nil end
		local item = { construction = e, kind = kind, paramsFrom = from,
			marked = tonumber(used.rtr_placed) == 1, rtr_approach_hand_over = used.rtr_approach_hand_over }
		if from == nil then
			item.needs, item.why = false, "no params"
		elseif item.marked then
			item.needs, item.why = false, "marked already"
		elseif kind == "ramp" and value(used, "rtr_approach_hand_over", 1, 0, 2) ~= 1 then
			item.needs, item.why = false, "the approach is kept in the construction"
		else
			item.needs = true
		end
		out.count = out.count + 1
		if item.marked then out.marked = out.marked + 1 end
		if item.needs then out.needing = out.needing + 1 end
		out.items[#out.items + 1] = item
	end
end
return out
