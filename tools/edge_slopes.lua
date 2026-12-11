-- The steepest edge of a ramp as the mod builds it, for tools/auto_length.py.
--   luajit tools/edge_slopes.lua [ROOT] < cells
-- Each input line "street curvature depth length" (rtr_street, rtr_curvature,
-- depth m, length m) gives one output line "street curvature depth length
-- slope": the largest of every edge's tangent grades (dz over the horizontal,
-- at both ends) and chord grades, from ramp.script.lua's own updateFn on
-- flat ground (the menu's initial settings otherwise), with that length set
-- explicitly. Why the built edges and not peakSlope x D / L: the edges' nodes
-- sit at the segment splits and the portal, not always at the profile's
-- steepest point, and the game checks the edges it is given [measured
-- 2026-12-11, rta140s_e2e_20261211: refused at tangent grade 0.400000 at 19
-- of 72 headings, taken at 0.39975 at all].
local root = arg[1] or "."

_ = function(s) return s end
api = nil
local luaRequire = require
local loaded = {}
require = function(name)
	local rel = type(name) == "string" and name:match("^road_tunnel_ramp::/(.+)$")
	if not rel then return luaRequire(name) end
	if loaded[rel] == nil then loaded[rel] = assert(loadfile(root .. "/content/" .. rel))() end
	return loaded[rel]
end

data = false
assert(loadfile(root .. "/content/road_tunnel_ramp/ramp.con.lua"))()
local cap = data().updateScript.params
data = false
assert(loadfile(root .. "/content/road_tunnel_ramp/ramp.script.lua"))()
local script = data()

local function grade(dz, dx, dy)
	return math.abs(dz) / math.sqrt(dx * dx + dy * dy)
end

local function steepest(street, curvature, depth, length)
	local p = {
		rtr_street = street, rtr_curvature = curvature,
		constructOpt56 = length, constructOpt78 = depth,
		rtr_count = 1, rtr_approach = 20, rtr_runout = 30, rtr_cover_length = 18,
		rtr_direction = 1, rtr_side = 1, rtr_tram = 1, rtr_tram_wire = 1, rtr_wall = 1,
		rtr_ground_along = 0, rtr_ground_across = 0,
	}
	local r = script.updateFn(cap, p)
	local best = 0
	for _, list in ipairs(r.edgeLists or {}) do
		local e = list.edges
		for i = 1, #e, 2 do
			local p0, t0, p1, t1 = e[i][1], e[i][2], e[i + 1][1], e[i + 1][2]
			best = math.max(best,
				grade(t0[3], t0[1], t0[2]),
				grade(t1[3], t1[1], t1[2]),
				grade(p1[3] - p0[3], p1[1] - p0[1], p1[2] - p0[2]))
		end
	end
	return best
end

for line in io.lines() do
	local s, c, d, l = line:match("^%s*(%d+)%s+(%d+)%s+(%d+)%s+(%d+)%s*$")
	if s then
		io.write(string.format("%s %s %s %s %.12f\n", s, c, d, l,
			steepest(tonumber(s), tonumber(c), tonumber(d), tonumber(l))))
	elseif line:match("%S") then
		error("bad line: " .. line)
	end
end
