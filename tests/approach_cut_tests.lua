-- 1.5.0: the approach street's ground at the seam (ramp_geometry
-- APPROACH_CUT). A ridge of soil stayed on the approach street just in front
-- of the trench start on ground rising toward the ramp (measured 2026-12-14:
-- road 27.7m, ground up to 30.8m, x -4.3 .. +1.3; 1.1m at 5%, 2.2m at 10%,
-- 4.2m at 20%; none on level ground or the other slope). The fix is one LESS
-- list at the street's height over its last metres, appended after the
-- body's other lists. Loaded by tests/run.lua.
local test, eq, near, root, h = ...
local rampGeo, medianGeo, medianCap = h.rampGeo, h.medianGeo, h.medianCap
local defaultCap, copy = h.defaultCap, h.copy

local function isCut(l) return l.type == "LESS" and l.slopeLow == 0.45 end
local function cutsOf(r)
	local out = {}
	for li, l in ipairs(r.subconstructions[1].terrainAlignmentLists) do
		if isCut(l) then out[#out + 1] = { li = li, l = l } end
	end
	return out
end
local function bounds(f)
	local b = { x0 = math.huge, x1 = -math.huge, y0 = math.huge, y1 = -math.huge, z0 = math.huge, z1 = -math.huge }
	for _, v in ipairs(f) do
		b.x0, b.x1 = math.min(b.x0, v[1]), math.max(b.x1, v[1])
		b.y0, b.y1 = math.min(b.y0, v[2]), math.max(b.y1, v[2])
		b.z0, b.z1 = math.min(b.z0, v[3]), math.max(b.z1, v[3])
	end
	return b
end
-- the face checked against the layout it must cover: x from the cut's
-- length in front of the trench start to it, across the street(s), at the
-- approach street's height (z 0, the snap point's), banks as the shoulders'
local function checkCut(tag, r, g)
	local cuts = cutsOf(r)
	eq(#cuts, 1, tag .. ": one approach cut")
	local l = cuts[1].l
	eq(l.optional, true, tag .. ": optional")
	eq(l.slopeLow, 0.45, tag .. ": slopeLow as the shoulders'")
	eq(l.slopeHigh, 1, tag .. ": slopeHigh as the shoulders'")
	eq(#l.faces, 1, tag .. ": one face")
	local f = l.faces[1]
	eq(#f, 4, tag .. ": a quad")
	local b = bounds(f)
	local across = g.halfSpread + g.halfWidth
	near(b.x0, -math.min(rampGeo.APPROACH_CUT, g.approach), 1e-9, tag .. ": from the cut's length in front")
	near(b.x1, 0, 1e-9, tag .. ": to the trench start, not past it")
	near(b.y0, -across, 1e-9, tag .. ": the first street's outer edge")
	near(b.y1, across, 1e-9, tag .. ": the last street's outer edge")
	eq(b.z0, 0, tag .. ": at the approach street's height")
	eq(b.z1, 0, tag .. ": level")
	-- counter-clockwise, as the other faces
	local area = 0
	for i = 1, #f do
		local a, c = f[i], f[i % #f + 1]
		area = area + a[1] * c[2] - c[1] * a[2]
	end
	assert(area > 0, tag .. ": counter-clockwise")
	return cuts[1].li
end

test("approach cut: 8m, LESS at the approach street's height, across the street, last of the ramp's lists", function()
	eq(rampGeo.APPROACH_CUT, 8, "8m: a grid row (4m, 5.7m diagonal) past the 4.3m ridge")
	for _, p in ipairs({
		{},
		{ rtr_approach = 30 },
		{ rtr_count = 2 },
		{ rtr_count = 3, rtr_street = 8 },
		{ rtr_tram = 2 },
		{ rtr_placed = 1 },
		{ rtr_placed = 1, rtr_hand_over = 0 },
	}) do
		local tag = "ramp " .. tostring(p.rtr_count or 1) .. " " .. tostring(p.rtr_approach) .. " placed " .. tostring(p.rtr_placed)
		local s = rampGeo.spec(defaultCap(), copy(p))
		local g = rampGeo.layout(s)
		local r = rampGeo.build(s)
		local li = checkCut(tag, r, g)
		eq(li, #r.subconstructions[1].terrainAlignmentLists, tag .. ": appended last")
	end
end)

test("approach cut: short approach is cut over its whole length, never in front of it; count 2 and 3 cover the lanes and the gaps", function()
	for _, c in ipairs({
		{ approach = rampGeo.APPROACH_MIN, len = rampGeo.APPROACH_MIN },
		{ approach = 7, len = 7 },
		{ approach = 8, len = 8 },
		{ approach = 9, len = 8 },
		{ approach = rampGeo.APPROACH_MAX, len = 8 },
	}) do
		for count = 1, 3 do
			local tag = string.format("approach %g count %d", c.approach, count)
			local s = rampGeo.spec(defaultCap(), { rtr_approach = c.approach, rtr_count = count })
			local g = rampGeo.layout(s)
			eq(g.approach, c.approach, tag .. ": approach")
			local r = rampGeo.build(s)
			checkCut(tag, r, g)
			near(bounds(cutsOf(r)[1].l.faces[1]).x0, -c.len, 1e-9, tag .. ": length")
			-- the lanes' outer edges, from the layout's lane centres
			if g.ys then
				local lo, hi = math.huge, -math.huge
				for _, y in ipairs(g.ys) do lo, hi = math.min(lo, y), math.max(hi, y) end
				near(-g.halfSpread - g.halfWidth, lo - g.halfWidth, 1e-9, tag .. ": first lane's outer edge")
				near(g.halfSpread + g.halfWidth, hi + g.halfWidth, 1e-9, tag .. ": last lane's outer edge")
			end
		end
	end
end)

test("approach cut: no approach, no list (a spec with approach 0 cuts nothing in front)", function()
	for _, a in ipairs({ 0, -1 }) do
		local s = rampGeo.spec(defaultCap(), {})
		s.approach = a
		local r = rampGeo.build(s)
		eq(#cutsOf(r), 0, "approach " .. a .. ": no cut")
		eq(#r.subconstructions[1].terrainAlignmentLists, 5, "approach " .. a .. ": the four and the hold")
	end
end)

test("approach cut: the other lists keep their numbers and faces (level ground unchanged)", function()
	for _, p in ipairs({ {}, { rtr_count = 3 }, { rtr_approach = 6 } }) do
		local s = rampGeo.spec(defaultCap(), copy(p))
		local with = rampGeo.build(s)
		local s0 = rampGeo.spec(defaultCap(), copy(p))
		s0.approach = 0
		local without = rampGeo.build(s0)
		local a, b = with.subconstructions[1].terrainAlignmentLists, without.subconstructions[1].terrainAlignmentLists
		eq(#a, #b + 1, "one more list")
		-- without an approach there is no cut: the lists before it keep
		-- their numbers (to the bit against the frozen builds in
		-- ground_removal_tests.lua U1)
		for i = 1, #b do
			eq(a[i].type, b[i].type, "list " .. i .. " type")
			eq(a[i].slopeLow, b[i].slopeLow, "list " .. i .. " slopeLow")
		end
		-- and the only LESS list at z 0 in front of x 0 is the cut, so level
		-- ground (the terrain at the snap point's height there) is untouched
		for i, l in ipairs(a) do
			if l.type == "LESS" and not isCut(l) then
				for _, f in ipairs(l.faces) do
					local bb = bounds(f)
					assert(not (bb.x1 <= 1e-9 and bb.z1 >= -1e-9), "list " .. i .. ": no other cut at the street's height in front")
				end
			end
		end
	end
end)

test("approach cut: the median, across its centre street(s); narrowed after placement, the laid street's width", function()
	for _, p in ipairs({
		{},
		{ rtr_street = 8 },
		{ rtr_count = 2 },
		{ rtr_placed = 1, rtr_placed_street = 8, rtr_street = 8 },
	}) do
		local tag = "median " .. tostring(p.rtr_street) .. " placed " .. tostring(p.rtr_placed)
		local s = medianGeo.spec(medianCap, copy(p))
		local r = medianGeo.build(s, copy(p))
		local lists = r.subconstructions[1].terrainAlignmentLists
		local li = checkCut(tag, r, rampGeo.layout(s))
		-- before the side streets' ground, the median's own last list
		eq(li, #lists - 1, tag .. ": before the side streets' ground")
		eq(lists[#lists].type, "EQUAL", tag .. ": side streets' ground last")
		-- on the street: inside the side streets' ground beside it
		local cutB = bounds(lists[li].faces[1])
		for _, f in ipairs(lists[#lists].faces) do
			local bb = bounds(f)
			if bb.x0 < -1e-9 then
				assert(bb.y0 >= cutB.y1 - 1e-9 or bb.y1 <= cutB.y0 + 1e-9, tag .. ": no overlap with the side ground")
			end
		end
	end
	-- the centre changed after placement: the approach street is the one
	-- laid then, which stays the world's, so the cut is its width
	for _, c in ipairs({
		{ p = { rtr_placed = 1, rtr_placed_street = 2, rtr_street = 8 } },
		{ p = { rtr_placed = 1, rtr_placed_street = 3, rtr_street = 1, rtr_median_entry = 6 } },
	}) do
		local tag = string.format("median laid %d now %d", c.p.rtr_placed_street, c.p.rtr_street)
		local s = medianGeo.spec(medianCap, copy(c.p))
		assert(s.laid, tag .. ": laid")
		local r = medianGeo.build(s, copy(c.p))
		checkCut(tag, r, rampGeo.layout(s.laid))
		local gNow, gLaid = rampGeo.layout(s), rampGeo.layout(s.laid)
		assert(math.abs((gNow.halfSpread + gNow.halfWidth) - (gLaid.halfSpread + gLaid.halfWidth)) > 1e-9,
			tag .. ": the widths differ, so the case tells them apart")
	end
end)
