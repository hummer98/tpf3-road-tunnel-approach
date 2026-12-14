-- 1.5.0: the shape no longer follows the ground's slope (PLAN.md of
-- rta150_side_one_edge, 2026-12-14). Both ramps are built from the snap
-- point's height alone, as the old "ground 0% / 0%" built them, and the
-- ground is cut or filled to the shape; the median's side streets are one
-- straight edge each side; the approach street has no walls beside it; the
-- ground slope options and their Auto are gone. Loaded by tests/run.lua.
local test, eq, near, root, h = ...
local rampGeo, medianGeo, medianCap = h.rampGeo, h.medianGeo, h.medianCap
local script, median, defaultCap = h.script, h.median, h.defaultCap
local sameValue, copy, with = h.sameValue, h.copy, h.with
local SIDE_REFS = h.SIDE_REFS
local townSides = h.townSides

-- 90c8a94's geometry, frozen before the removal (tests/fixtures/), run
-- with the ground at 0% / 0%: the shape every build is held to, to the bit.
local oldAuto = assert(loadfile(root .. "/tests/fixtures/ground_auto_before_ground_removal.lua"))()
local oldRamp = assert(loadfile(root .. "/tests/fixtures/ramp_geometry_before_ground_removal.lua"))(oldAuto)
local oldMedian = assert(loadfile(root .. "/tests/fixtures/median_geometry_before_ground_removal.lua"))(oldRamp)

local GROUND_KEYS = { rtr_ground_along = true, rtr_ground_across = true }
local function level(p)
	local q = copy(p)
	q.rtr_ground_along, q.rtr_ground_across = 0, 0
	return q
end
local function oldRampBuild(p)
	local q = level(p)
	return oldRamp.build(oldRamp.spec(defaultCap(), q))
end
local function oldMedianBuild(p)
	local q = level(p)
	return oldMedian.build(oldMedian.spec(medianCap, q), q)
end

-- Goal 8's list: GREATER under the tunnel past the cover, the only list
-- with slopeLow 0.45 of that type (the lid support's is 100). Taken out
-- of a copy of r; returned beside it.
-- The approach cut (ramp_geometry, after HOLD_AHEAD, 2026-12-14) is new the
-- same way: the only LESS list with slopeLow 0.45 (the cover's is 100),
-- taken out too and returned third (checked in approach_cut_tests.lua).
local function isHold(l) return l.type == "GREATER" and l.slopeLow == 0.45 end
local function isCut(l) return l.type == "LESS" and l.slopeLow == 0.45 end
local function withoutHold(r)
	local q = copy(r)
	local lists = q.subconstructions[1].terrainAlignmentLists
	local hold, cut
	for i = #lists, 1, -1 do
		if isHold(lists[i]) then
			assert(hold == nil, "one hold list")
			hold = table.remove(lists, i)
		elseif isCut(lists[i]) then
			assert(cut == nil, "one approach cut list")
			cut = table.remove(lists, i)
		end
	end
	return q, hold, cut
end

-- The ground params the shape must ignore: none, 0, either end of the old
-- sliders, past them, and Auto's numbers (1000 and the measured 1000 +- x).
local GROUNDS = {
	{},
	{ rtr_ground_along = 0, rtr_ground_across = 0 },
	{ rtr_ground_along = 20, rtr_ground_across = -20 },
	{ rtr_ground_along = -20, rtr_ground_across = 20 },
	{ rtr_ground_along = -5 },
	{ rtr_ground_across = 12 },
	{ rtr_ground_along = 1000, rtr_ground_across = 1000 },
	{ rtr_ground_along = 1003.7, rtr_ground_across = 996.2 },
	{ rtr_ground_along = 1500, rtr_ground_across = 500 },
	{ rtr_ground_along = "x", rtr_ground_across = 0 / 0 },
}

local RAMP_BASES = {
	{},
	{ rtr_street = 1, rtr_count = 1, constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5 },
	{ rtr_street = 3, rtr_count = 3, constructOpt56 = 200, constructOpt78 = 13, rtr_curvature = 1 },
	{ rtr_street = 4, rtr_count = 2, rtr_direction = 2, rtr_side = 2, rtr_approach = 50 },
	{ rtr_street = 7, rtr_wall = 2, rtr_cover_length = 24 },
	{ rtr_approach_hand_over = 0, rtr_approach = 8 },
	{ rtr_placed = 1 },
}
local MEDIAN_BASES = {
	{},
	{ rtr_median_entry = 2 },
	{ rtr_median_entry = 6, rtr_street = 8, rtr_side = 2 },
	{ rtr_street = 3, rtr_tram = 3, rtr_wall = 2 },
	{ constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5 },
	{ rtr_median_side_extend = 0 },
	{ rtr_median_side_extend = 50, rtr_approach = 50 },
	{ rtr_direction = 2 },
	{ rtr_placed = 1 },
	{ rtr_placed = 1, rtr_median_side_extend = 0 },
	-- laid: the centre narrowed after placement, widened, refused
	{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 8 },
	{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 1, rtr_median_side_extend = 3 },
	{ rtr_placed = 1, rtr_placed_street = 3, rtr_street = 8, rtr_median_entry = 6, rtr_side = 2 },
	{ rtr_placed = 1, rtr_placed_street = 1, rtr_street = 8 },
	{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 3 },
}

-- r's goal-8 list, if any, is GREATER from the cover's far end to holdB
-- (and the 0.25m margin the cover has too) at 0.55m under the snap point;
-- there whenever that lies past the cover.
local function checkHold(hold, g, name)
	local holdB = g.holdB + 0.25
	if holdB > g.coverB + 1e-9 then
		assert(hold, name .. ": the ground over the tunnel past the cover is held")
		eq(#hold.faces, 1, name .. " hold faces")
		for _, v in ipairs(hold.faces[1]) do
			eq(v[3], -0.55, name .. " hold z")
			assert(math.abs(v[1] - g.coverB) < 1e-9 or math.abs(v[1] - holdB) < 1e-9, name .. " hold x " .. v[1])
			near(math.abs(v[2]), g.lidEdge, 1e-9, name .. " hold y")
		end
		eq(hold.slopeHigh, 1, name .. " hold slopeHigh")
		eq(hold.optional, true, name .. " hold optional")
	else
		eq(hold, nil, name .. ": no hold without a stretch past the cover")
	end
end

test("ground removal U1: the full-width ramp builds what 90c8a94 built at 0% / 0%, to the bit, whatever the ground params; only goal 8's list and the approach cut are new", function()
	local n = 0
	for bi, base in ipairs(RAMP_BASES) do
		local old = oldRampBuild(base)
		eq(#old.subconstructions[1].terrainAlignmentLists, 4, "case " .. bi .. ": 0/0 had four lists")
		for gi, gp in ipairs(GROUNDS) do
			local name = string.format("ramp case %d ground %d", bi, gi)
			local p = with(base, gp)
			local r = script.updateFn(defaultCap(), copy(p))
			local rest, hold, cut = withoutHold(r)
			local ok, why = sameValue(rest, old, name)
			assert(ok, why)
			-- the hold list after the four the build had, then the approach cut
			local lists = r.subconstructions[1].terrainAlignmentLists
			assert(cut, name .. " approach cut")
			eq(#lists, hold and 6 or 5, name .. " lists")
			if hold then assert(isHold(lists[5]), name .. " hold fifth") end
			assert(isCut(lists[#lists]), name .. " approach cut last")
			checkHold(hold, rampGeo.layout(rampGeo.spec(defaultCap(), copy(p))), name)
			n = n + 1
		end
	end
	eq(n, #RAMP_BASES * #GROUNDS, "cases")
end)

test("ground removal U1: the median builds what 90c8a94 built at 0% / 0%, to the bit (placed, laid, extension, both sides), whatever the ground params", function()
	local n = 0
	for bi, base in ipairs(MEDIAN_BASES) do
		local old = oldMedianBuild(base)
		for gi, gp in ipairs(GROUNDS) do
			local name = string.format("median case %d ground %d", bi, gi)
			local p = with(base, gp)
			local r = median.updateFn(medianCap, copy(p))
			local rest, hold, cut = withoutHold(r)
			-- (the country-look side streets put back to the town ones
			-- 90c8a94 laid, tests/run.lua's townSides)
			local ok, why = sameValue((townSides(rest)), old, name)
			assert(ok, why)
			-- the body's lists, the hold, the approach cut, then the side
			-- streets' ground
			local lists = r.subconstructions[1].terrainAlignmentLists
			assert(cut and isCut(lists[#lists - 1]), name .. " approach cut before the side streets' ground")
			if hold then
				assert(isHold(lists[#lists - 2]), name .. " hold before the approach cut")
			end
			eq(lists[#lists].type, "EQUAL", name .. " side streets' ground last")
			checkHold(hold, rampGeo.layout(medianGeo.spec(medianCap, copy(p))), name)
			n = n + 1
		end
	end
	eq(n, #MEDIAN_BASES * #GROUNDS, "cases")
end)

test("ground removal goal 8: deep and long enough to reach past the cover, the hold list is there (and level ground under it unchanged)", function()
	local seen = 0
	for _, p in ipairs({ { constructOpt56 = 100, constructOpt78 = 16 }, { constructOpt56 = 40, constructOpt78 = 25 }, {} }) do
		local g = rampGeo.layout(rampGeo.spec(defaultCap(), copy(p)))
		local _, hold = withoutHold(script.updateFn(defaultCap(), copy(p)))
		checkHold(hold, g, "ramp")
		if hold then seen = seen + 1 end
		-- holdB reaches the runout's end, so the tunnel is held from the
		-- cover to where the build ends
		assert(g.holdB >= g.coverB, "holdB past the cover")
	end
	assert(seen > 0, "some case holds the ground past the cover")
end)

-- The median's side streets, per side of the centre line.
local function sidesOf(r)
	local t = { [-1] = {}, [1] = {} }
	for _, e in ipairs(r.edgeLists) do
		if SIDE_REFS[e.params.type] then
			local ys = e.edges[1][1][2]
			local list = t[ys > 0 and 1 or -1]
			list[#list + 1] = e
		end
	end
	return t
end

test("ground removal U2: the median's side street is one straight level edge each side, from the extension's near end to lidB (none when placed)", function()
	local n = 0
	for _, L in ipairs({ 40, 100, 200 }) do
		for _, entry in ipairs({ 2, 4, 6 }) do
			for _, D in ipairs({ 13, 25 }) do
				for _, curv in ipairs({ 1, 5 }) do
					for _, ext in ipairs({ 0, 3, 50 }) do
						for _, extra in ipairs({
							{}, { rtr_street = 8 }, { rtr_street = 3, rtr_tram = 3 },
							{ rtr_placed = 1 },
							{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 8 },
							{ rtr_ground_along = -20, rtr_ground_across = 20 },
						}) do
							local p = with({ constructOpt56 = L, constructOpt78 = D, rtr_curvature = curv,
								rtr_median_entry = entry, rtr_median_side_extend = ext, rtr_approach = 50 }, extra)
							local r = median.updateFn(medianCap, copy(p))
							local sides = sidesOf(r)
							local name = string.format("L %d entry %d D %d curv %d ext %d %s", L, entry, D, curv, ext,
								extra.rtr_placed and "placed" or (extra.rtr_ground_along and "ground" or "fresh"))
							local spec = medianGeo.spec(medianCap, copy(p))
							if spec.placed then
								eq(#sides[-1] + #sides[1], 0, name .. ": placed, no side streets")
							else
								local lay = medianGeo.layout(spec, copy(p))
								for _, s in ipairs({ -1, 1 }) do
									eq(#sides[s], 1, name .. ": one edge list side " .. s)
									local e = sides[s][1]
									eq(#e.edges, 2, name .. ": one edge side " .. s)
									local xs = {}
									for _, node in ipairs(e.edges) do
										eq(node[1][3], 0, name .. " level")
										eq(node[2][3], 0, name .. " level tangent")
										eq(node[2][2], 0, name .. " straight")
										near(node[1][2], s * lay.y, 1e-9, name .. " y")
										xs[#xs + 1] = node[1][1]
									end
									near(math.min(xs[1], xs[2]), lay.x0, 1e-9, name .. " from x0")
									near(math.max(xs[1], xs[2]), lay.x1, 1e-9, name .. " to x1")
								end
							end
							n = n + 1
						end
					end
				end
			end
		end
	end
	eq(n, 3 * 3 * 2 * 2 * 3 * 6, "cases")
end)

test("ground removal U2: the check fails a build with two edges on one side (goal 6)", function()
	-- the same counting as above, on a result with the right side cut in two
	local r = median.updateFn(medianCap, {})
	local sides = sidesOf(r)
	eq(#sides[-1], 1, "fresh: one")
	local e = sides[-1][1]
	local mid = copy(e)
	local a, b = e.edges[1], e.edges[2]
	local m = { { (a[1][1] + b[1][1]) * 0.5, a[1][2], 0 }, copy(a[2]) }
	e.edges = { a, m }
	mid.edges = { copy(m), b }
	r.edgeLists[#r.edgeLists + 1] = mid
	local ok = pcall(function() eq(#sidesOf(r)[-1], 1, "two pieces") end)
	assert(not ok, "two edges on one side must fail the count")
end)

test("ground removal U3: no approach_wall_, approach_coping_ or approach_parapet_ model, and no ground face beside the approach street, on any ground", function()
	local function check(r, name, xFrom)
		for _, m in ipairs(r.subconstructions[1].models) do
			assert(not m.tag:find("^approach_wall_") and not m.tag:find("^approach_coping_")
				and not m.tag:find("^approach_parapet_"), name .. ": " .. m.tag)
		end
		-- the body's own lists (not the median's side streets' ground):
		-- nothing in front of the trench start, but the approach cut, which
		-- lies on the approach street, not beside it (approach_cut_tests.lua)
		local lists = r.subconstructions[1].terrainAlignmentLists
		for li, l in ipairs(lists) do
			if isCut(l) then
				for _, f in ipairs(l.faces) do
					for _, v in ipairs(f) do
						assert(v[1] <= 1e-9, name .. ": approach cut past x 0")
					end
				end
			elseif not (xFrom and li == #lists) then
				for _, f in ipairs(l.faces) do
					for _, v in ipairs(f) do
						assert(v[1] >= -1e-9, name .. ": list " .. li .. " face at x " .. v[1])
					end
				end
			end
		end
	end
	for _, gp in ipairs(GROUNDS) do
		for _, base in ipairs(RAMP_BASES) do
			check(script.updateFn(defaultCap(), with(base, gp)), "ramp")
		end
		for _, base in ipairs(MEDIAN_BASES) do
			check(median.updateFn(medianCap, with(base, gp)), "median", true)
		end
	end
end)

test("ground removal U4: neither menu lists a ground slope param, and the layout carries no ground", function()
	for _, f in ipairs({ "ramp.con.lua", "median.con.lua" }) do
		local saved = data
		data = false
		assert(loadfile(root .. "/content/road_tunnel_ramp/" .. f))()
		local d = data()
		data = saved
		for _, prm in ipairs(d.params) do
			assert(not GROUND_KEYS[prm.key] and not tostring(prm.key):find("ground"), f .. ": " .. tostring(prm.key))
		end
		for _, prm in ipairs(d.updateScript.params) do
			assert(not GROUND_KEYS[prm.key] and not tostring(prm.key):find("ground"), f .. " updateScript: " .. tostring(prm.key))
		end
	end
	local g = rampGeo.layout(rampGeo.spec(defaultCap(), { rtr_ground_along = 10, rtr_ground_across = -10 }))
	for _, k in ipairs({ "gx", "gy", "ground", "surface", "lidZ", "lift", "lifted", "sloped", "approachWall" }) do
		eq(g[k], nil, "layout." .. k)
	end
	eq(rampGeo.GROUND_AUTO, nil, "GROUND_AUTO")
	eq(medianGeo.bankZ, nil, "bankZ")
	eq(medianGeo.PIECE, nil, "PIECE")
	local f = io.open(root .. "/content/road_tunnel_ramp/ground_auto.lua")
	if f then f:close() end
	assert(not f, "ground_auto.lua removed")
end)

test("ground removal U4: old params with rtr_ground_* (a ramp placed on a stated slope by 1.0.0-1.4.1) rebuild without an error, as 0% / 0%", function()
	for _, gp in ipairs(GROUNDS) do
		local p = with({ rtr_placed = 1, rtr_street = 2 }, gp)
		local ok, r = pcall(script.updateFn, defaultCap(), copy(p))
		assert(ok, tostring(r))
		local same, why = sameValue((withoutHold(r)), oldRampBuild(p), "ramp")
		assert(same, why)
		ok, r = pcall(median.updateFn, medianCap, copy(p))
		assert(ok, tostring(r))
		same, why = sameValue((withoutHold(r)), oldMedianBuild(p), "median")
		assert(same, why)
	end
end)

-- Goal 7: the one-sided side streets' outer border is the highway's;
-- the sidewalk's inner border stays the town's. Values as in base's
-- highway.street.lua (40460, street/highway/highway.street.lua:
-- mat/new_highway_border.mtl, { 24, 0.4 }). The highway border alone did
-- not take the curb off the wall side (the user's in-game screenshot,
-- 2026-12-14), so the styles also draw no sidewalkCurb at all, on either
-- side: an empty block, as this mod's town descents' styles write it
-- (the user, 2026-12-14: 「1をやってみましょう」).
test("ground removal goal 7: the median side streets' street and junction borders are the highway's; no curb; the inner border stays", function()
	local HIGHWAY = "::/infrastructure/street/highway/mat/new_highway_border.mtl"
	local dir = root .. "/content/road_tunnel_ramp/streets/"
	for _, n in ipairs({ "median_side_r", "median_side_l", "median_c_side_r", "median_c_side_l" }) do
		local saved = data
		data = nil
		assert(loadfile(dir .. n .. ".street.lua"))()
		local d = data()
		data = saved
		for _, k in ipairs({ "streetBorder", "junctionBorder" }) do
			eq(d.materials[k].name, HIGHWAY, n .. " " .. k)
			eq(d.materials[k].size[1], 24, n .. " " .. k .. " size"); eq(d.materials[k].size[2], 0.4, n .. " " .. k .. " size")
		end
		local curb = d.materials.sidewalkCurb
		assert(type(curb) == "table", n .. " sidewalkCurb block")
		eq(next(curb), nil, n .. " sidewalkCurb empty (no curb on either side)")
		eq(d.materials.sidewalkBorderInner.name, "::/infrastructure/street/town/mat/new_town_sw_in.mtl", n .. " inner border")
		-- every template of this side street (plain, tram, electrified
		-- tram) draws with this style, so all of them get the border
		for _, suffix in ipairs({ "", "_tram", "_tram_electrified" }) do
			local f = assert(io.open(dir .. n .. suffix .. ".street_template.lua"))
			local src = f:read("*a")
			f:close()
			assert(src:find('streetStyle = "road_tunnel_ramp::/road_tunnel_ramp/streets/' .. n .. '.street"', 1, true), n .. suffix .. " style")
		end
	end
end)
