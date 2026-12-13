-- Offline tests for road_tunnel_ramp. Run:
--   luajit tests/run.lua
-- No game needed: data() is the engine's entry, so we execute the chunk
-- and then call it to get the updateFn.

local root = (arg and arg[0] or "tests/run.lua"):match("^(.*)/tests/[^/]*$") or "."

local failures, passes = 0, 0

-- The GUI hook tests count their own log lines; ground_auto's diagnostic
-- lines (M.diag, M.diagNote, "ground auto diag:") have their own tests.
-- The diagnostic lines and the one success line (the first measurement,
-- once per session) are not failures; tests that count them read them apart.
local function keepNonDiag(logs, m)
	m = tostring(m)
	if m:find("ground auto diag: ", 1, true) then return end
	if m:find("ground auto: first measurement from the proposal", 1, true) then return end
	logs[#logs + 1] = m
end

local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passes = passes + 1
		print("PASS " .. name)
	else
		failures = failures + 1
		print("FAIL " .. name .. "\n     " .. tostring(err))
	end
end
local function eq(a, b, msg)
	if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end
local function near(a, b, tol, msg)
	tol = tol or 1e-6
	if math.abs(a - b) > tol then
		error((msg or "not within tol") .. ": " .. tostring(a) .. " vs " .. tostring(b) .. " (tol " .. tol .. ")", 2)
	end
end

------------------------------------------------------------------------
-- Load the script chunk. The engine ignores the chunk return value and
-- calls the global data(); we do the same.
------------------------------------------------------------------------
_ = function(s) return s end
api = nil  -- the script must cope with api not being populated offline

-- The game's require takes "<modId>::/<path under content/>" (vanilla
-- depot construction scripts: require "::/scripts/construction/constructionutil.lua").
-- Offline, this mod's own names are read from content/ and kept like
-- package.loaded; any other name goes to luajit's require.
local luaRequire = require
local modLoaded = {}
require = function(name)
	local rel = type(name) == "string" and name:match("^road_tunnel_ramp::/(.+)$")
	if not rel then return luaRequire(name) end
	if modLoaded[rel] == nil then
		modLoaded[rel] = assert(loadfile(root .. "/content/" .. rel))()
	end
	return modLoaded[rel]
end

data = false
local scriptChunkResult = assert(loadfile(root .. "/content/road_tunnel_ramp/ramp.script.lua"))()
test("script: data() is a global function; the chunk returns nothing", function()
	assert(type(data) == "function", "data() must be a global function")
	assert(scriptChunkResult == nil, "chunk should not also return a table")
end)
if type(data) ~= "function" then
	print("\n" .. passes .. " passed, " .. failures .. " failed (aborted: data() missing)")
	os.exit(1)
end

local script = data()
test("script: exports updateFn", function()
	assert(type(script.updateFn) == "function", "updateFn missing")
end)

-- 1.0.0's portal cover, 36m long, which the menu no longer offers
-- (rtr_cover_length is LID_MIN-24m, above it reads as 18m): fn runs with every
-- spec read by ramp_geometry.spec (the ramp's, the median's, the tests'
-- own calls) given lidLength 36, so the frozen builds before the option can
-- still be compared bit for bit through the real scripts.
local rampGeo = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
local function lid36(fn)
	return function(...)
		local spec = rampGeo.spec
		rampGeo.spec = function(...)
			local s = spec(...)
			s.lidLength = 36
			return s
		end
		local ok, err = pcall(fn, ...)
		rampGeo.spec = spec
		if not ok then error(err, 0) end
	end
end

-- 1.2.2's approach range, 2-50m: the builds frozen before the approach's
-- lower end was raised (ramp_geometry.lua APPROACH_MIN, 2026-12-05) take
-- 2m approaches and junk clamped to 2m. fn runs with APPROACH_MIN 2, so
-- they still compare the body bit for bit; the lower end itself is checked
-- under "approach min:".
local function approachFrom2(fn)
	return function(...)
		local lo = rampGeo.APPROACH_MIN
		rampGeo.APPROACH_MIN = 2
		local ok, err = pcall(fn, ...)
		rampGeo.APPROACH_MIN = lo
		if not ok then error(err, 0) end
	end
end

-- The body as it was before the descent lost its sidewalks (2026-11-26):
-- fn runs with every spec read by ramp_geometry.spec without the street's
-- descent, so the descent is the chosen street and the walls are M.WALLS as
-- they are. The tests written about that body (and the frozen builds) keep
-- checking every other bit of it; the descent's own tests are under
-- "descent:".
local function withoutDescent(fn)
	return function(...)
		local spec = rampGeo.spec
		rampGeo.spec = function(...)
			local s = spec(...)
			if s.street and s.street.descent then
				local st = {}
				for k, v in pairs(s.street) do if k ~= "descent" then st[k] = v end end
				s.street = st
			end
			return s
		end
		local ok, err = pcall(fn, ...)
		rampGeo.spec = spec
		if not ok then error(err, 0) end
	end
end

-- The walls as they were before they stopped at the portal ring's face
-- (ramp_geometry PORTAL_RING, 2026-12-12): fn runs with no ring known, so
-- every wall runs on to portalX as before and the frozen builds (and the
-- tests written about that body) still compare to the bit; the trim
-- itself is checked under "portal ring:". The panel under the cover
-- (PORTAL_PANEL, 2026-12-12) is left out with it: it is checked under
-- "portal panel:".
local function ringToPortal(fn)
	return function(...)
		local ring, panel = rampGeo.PORTAL_RING, rampGeo.PORTAL_PANEL
		rampGeo.PORTAL_RING, rampGeo.PORTAL_PANEL = {}, {}
		local ok, err = pcall(fn, ...)
		rampGeo.PORTAL_RING, rampGeo.PORTAL_PANEL = ring, panel
		if not ok then error(err, 0) end
	end
end

-- Take the captured params straight from con.lua so the tests can't
-- drift from the street list the game actually passes in.
local function defaultCap()
	local saved = data
	data = false
	assert(loadfile(root .. "/content/road_tunnel_ramp/ramp.con.lua"))()
	local cap = data().updateScript.params
	data = saved
	return cap
end
local function defaultParams(overrides)
	local p = { constructOpt56 = 100, constructOpt78 = 16 }
	for k, v in pairs(overrides or {}) do p[k] = v end
	return p
end
-- The same params with the flat approach kept in the construction
-- (rtr_approach_hand_over 0), the layout every frozen "before" script
-- builds: the comparisons with them hold everything else to one bit.
local function kept(p)
	local q = {}
	for k, v in pairs(p or {}) do q[k] = v end
	q.rtr_approach_hand_over = 0
	return q
end

-- Since 2026-11-24 a wall piece is a stack of boxes (wall_<side>_<i>_<k>,
-- k = 1..n bottom up, ramp_geometry.stackCount) and the portal cover a grid
-- of pieces (portal_top_cover_<i>_<j>, i along, j across), so the mod's own
-- boxes keep their texture scale. oneBox(r) is a copy of a result with each
-- stack and the grid written back as the one box they replace (tag without
-- the piece numbers, the first piece's transf, the heights added up; for
-- the cover the x extents of the first row across and the y extents of the
-- first column along added up, and the centre of that column as the
-- position), the form every test written before then reads. The pieces
-- themselves are checked in "stack:" and "cover pieces:".
local function copyTable(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = copyTable(v) end
	return out
end
local function oneBoxModels(models)
	local out, merged = {}, {}
	local cover
	for _, m in ipairs(models) do
		local tag = type(m.tag) == "string" and m.tag or ""
		local base = tag:match("^(.*wall_%-?%d+_%d+)_%d+$")
		local last = out[#out]
		if base and last and last.tag == base and merged[last] then
			last.transf[11] = last.transf[11] + m.transf[11]
		elseif base then
			local c = copyTable(m)
			c.tag = base
			out[#out + 1] = c
			merged[c] = true
		elseif tag:match("^portal_top_cover_%d+_%d+$") then
			local i, j = tag:match("_(%d+)_(%d+)$")
			i, j = tonumber(i), tonumber(j)
			if not cover then
				cover = copyTable(m)
				cover.tag = "portal_top_cover"
				cover.across = {}
				out[#out + 1] = cover
				merged[cover] = true
			end
			if j == 1 and i > 1 then
				for k = 1, 3 do cover.transf[k] = cover.transf[k] + m.transf[k] end
			end
			if i == 1 then cover.across[#cover.across + 1] = m.transf end
		else
			out[#out + 1] = copyTable(m)
		end
	end
	if cover then
		-- the y column is the widths added up; the position the middle of
		-- the column's two end pieces (their centres are symmetric about the
		-- slab's); one piece: that piece's own numbers, untouched
		local a = cover.across
		if #a > 1 then
			for k = 5, 7 do
				local sum = a[1][k]
				for n = 2, #a do sum = sum + a[n][k] end
				cover.transf[k] = sum
			end
			for k = 13, 15 do cover.transf[k] = (a[1][k] + a[#a][k]) * 0.5 end
		end
		cover.across = nil
	end
	return out, merged
end
-- old: a result built before the pieces; a summed number within 1e-9 of its
-- value there is taken as that value (pieces add up to the box only to the
-- last bits), so the comparisons with frozen builds stay exact elsewhere.
local function oneBox(r, old)
	if type(r) ~= "table" or type(r.subconstructions) ~= "table" then return r end
	local out = copyTable(r)
	for si, sub in ipairs(out.subconstructions) do
		if type(sub.models) == "table" then
			local models, merged = oneBoxModels(sub.models)
			local om = old and old.subconstructions and old.subconstructions[si]
				and old.subconstructions[si].models
			if om then
				for i, m in ipairs(models) do
					local o = om[i]
					if merged[m] and o and o.tag == m.tag then
						for k = 1, 16 do
							local a, b = m.transf[k], o.transf[k]
							if type(a) == "number" and type(b) == "number" and a ~= b
								and math.abs(a - b) <= 1e-9 * math.max(1, math.abs(b)) then
								m.transf[k] = b
							end
						end
					end
				end
			end
			sub.models = models
		end
	end
	return out
end

-- The builds frozen before the mod's own box (tests/fixtures/) place the old
-- walls/concrete.mdl (since 2026-11-24 no longer placed: the borrowed
-- mesh and material were replaced by the mod's own box; the file stays by
-- name only, for old saves' model tables) for every piece;
-- the part models (walls/wall.mdl, slab.mdl for the cover, strip.mdl for
-- the coping and parapet) now stand where it stood. asBefore(r, old) is
-- oneBox(r, old) with those ids written back, so the "builds what it did
-- before" tests keep comparing every other bit of the shape. Any other
-- model is left as it is (and then differs).
local OLD_WALL_MODEL = "road_tunnel_ramp::/road_tunnel_ramp/walls/concrete.mdl"
local DEFAULT_WALL_MODEL = "road_tunnel_ramp::/road_tunnel_ramp/walls/wall.mdl"
local DEFAULT_PART_MODELS = {
	[DEFAULT_WALL_MODEL] = true,
	["road_tunnel_ramp::/road_tunnel_ramp/walls/slab.mdl"] = true,
	["road_tunnel_ramp::/road_tunnel_ramp/walls/strip.mdl"] = true,
}
local function oldId(r)
	if type(r) ~= "table" then return r end
	local out = {}
	for k, v in pairs(r) do
		if k == "id" and DEFAULT_PART_MODELS[v] then out[k] = OLD_WALL_MODEL
		else out[k] = oldId(v) end
	end
	return out
end
local function asBefore(r, old)
	return oldId(oneBox(r, old))
end

-- The frozen builds (tests/fixtures/) read length and depth under the keys of
-- their day (before 1.4: rtr_length, rtr_depth), so they get the params that
-- way; the new keys stay too, as those builds ignore them.
local function oldKeys(p)
	local out = copyTable(p)
	if out.rtr_length == nil then out.rtr_length = p.constructOpt56 end
	if out.rtr_depth == nil then out.rtr_depth = p.constructOpt78 end
	return out
end

------------------------------------------------------------------------
-- Shape of the result
------------------------------------------------------------------------
test("updateFn: returns a construction result with edges, cost, snap and a non-empty subconstruction", function()
	local r = script.updateFn(defaultCap(), defaultParams())
	assert(type(r) == "table", "result must be a table")
	assert(#r.edgeLists > 0, "must emit at least one edge list")
	assert(r.cost and r.cost > 0, "cost must be positive")
	assert(r.bulldozeCost and r.bulldozeCost > 0, "bulldoze cost must be positive")
	assert(r.maintenanceCost and r.maintenanceCost >= 0, "maintenance must be non-negative")
	assert(r.snapPoint, "a snap point is required so the player can connect existing roads")
	-- The engine refuses "Empty Subconstruction" when the subcon has no
	-- fat/thin instance, runway, lot or edge of its own; walls populate
	-- thinInstances via sub.models, so one subconstruction is enough.
	eq(#r.subconstructions, 1, "one subconstruction carries the walls, coping, cover and terrain")
	assert(#r.subconstructions[1].models > 0, "subconstruction must carry at least one model so it is not 'empty'")
end)

------------------------------------------------------------------------
-- Every edge list is a STREET and references the captured template
------------------------------------------------------------------------
-- The template an edge of the ramp is laid with: the chosen street on the
-- flat approach (ends at x <= 0) and on the underground runout (starts at
-- x >= L), its descent (sidewalk-less, 2026-11-26) from x = 0 to L.
local function expectedRefOf(e, street, L)
	local xa, xb = e.edges[1][1][1], e.edges[2][1][1]
	if math.max(xa, xb) <= 1e-9 or math.min(xa, xb) >= L - 1e-9 then return street.ref end
	return street.descent and street.descent.ref or street.ref
end

test("edges: all edges are type STREET and use the selected template; none align terrain (subcon does)", function()
	local cap = defaultCap()
	local r = script.updateFn(cap, defaultParams())
	-- defaultParams omits rtr_street, so the script falls back to idx 3
	-- (town_new_small); its descent is ramp_descent_town_small.
	local street = cap.streets[3]
	local n = { [street.ref] = 0, [street.descent.ref] = 0 }
	for i, e in ipairs(r.edgeLists) do
		eq(e.type, "STREET", "edge " .. i .. " type")
		eq(e.params.type, expectedRefOf(e, street, 100), "edge " .. i .. " template")
		n[e.params.type] = n[e.params.type] + 1
		eq(e.alignTerrain, false, "edge " .. i .. " must not align terrain in Phase 2 (subcon owns it)")
	end
	-- the approach and the one runout piece; the descent's eight or more
	eq(n[street.ref], 2, "approach and runout")
	assert(n[street.descent.ref] >= 8, "descent edges: " .. n[street.descent.ref])
end)

test("edges: selecting a different street index swaps every edge's template", function()
	local cap = defaultCap()
	-- Pick the widest option (town_new_large = 32m) so the template
	-- change is unambiguous and simultaneously forces a wider geometry.
	local r = script.updateFn(cap, defaultParams({ rtr_street = 7 }))
	for i, e in ipairs(r.edgeLists) do
		eq(e.params.type, expectedRefOf(e, cap.streets[7], 100), "edge " .. i .. " template must follow rtr_street")
	end
end)

------------------------------------------------------------------------
-- Parallel streets (Step C)
------------------------------------------------------------------------

test("count: single street (default) matches the legacy single-lane layout exactly", function()
	-- When rtr_count is omitted, the script falls back to 1 and keeps
	-- ys = {0}; every edge must sit on y = 0, exactly the layout tests
	-- in this file predate Step C.
	local r = script.updateFn(defaultCap(), defaultParams())
	for i, e in ipairs(r.edgeLists) do
		eq(e.edges[1][1][2], 0, "edge " .. i .. " start y must be 0 for count=1")
		eq(e.edges[2][1][2], 0, "edge " .. i .. " end y must be 0 for count=1")
	end
end)

test("count: raising to 2 doubles the edge count and lays streets at ±(width+gap)/2", function()
	-- town_new_small (16m) + 2m gap = 18m pitch → ys = {-9, +9}.
	local single = script.updateFn(defaultCap(), defaultParams({ rtr_count = 1 }))
	local double = script.updateFn(defaultCap(), defaultParams({ rtr_count = 2 }))
	eq(#double.edgeLists, 2 * #single.edgeLists, "count=2 must produce twice as many edges")
	local ySeen = {}
	for _, e in ipairs(double.edgeLists) do
		ySeen[e.edges[1][1][2]] = (ySeen[e.edges[1][1][2]] or 0) + 1
	end
	assert(ySeen[-9] and ySeen[9], "count=2 must place streets at y=-9 and y=+9")
	eq(ySeen[-9], #single.edgeLists, "the -y street must carry half of the edges")
	eq(ySeen[9], #single.edgeLists, "the +y street must carry the other half")
end)

test("count: triple lays streets at {-pitch, 0, +pitch}", function()
	-- Three parallel town_new_small streets: pitch = 18m → ys = {-18, 0, +18}.
	local r = script.updateFn(defaultCap(), defaultParams({ rtr_count = 3 }))
	local ySeen = {}
	for _, e in ipairs(r.edgeLists) do
		ySeen[e.edges[1][1][2]] = true
	end
	assert(ySeen[-18] and ySeen[0] and ySeen[18], "count=3 must place streets at y=-18, 0, +18")
end)

test("count: only the first street exposes the external snap node", function()
	-- The external connection point (approach start at x=-approach)
	-- should snap on exactly one lane, otherwise the cursor jumps
	-- between lanes while placing.
	local r = script.updateFn(defaultCap(), defaultParams({ rtr_count = 2 }))
	local approachesWithSnap = 0
	for _, e in ipairs(r.edgeLists) do
		if e.edges[1][1][1] == -20 and e.edges[2][1][1] == 0 then
			if #e.snapNodes > 0 then approachesWithSnap = approachesWithSnap + 1 end
		end
	end
	eq(approachesWithSnap, 1, "exactly one approach edge must carry the external snap")
	-- The snap point itself must sit at ys[1] = -9 (the first street).
	local t = r.snapPoint.transf
	eq(t[13], -20, "snap transf tx = -approach")
	eq(t[14], -9, "snap transf ty = ys[1] = -(pitch/2)")
end)

test("count: kept approach (hand-over 0): ys[2..] expose their approach start as a free node, ys[1] does not", function()
	-- Dangling node preventive measure: an unsnapped approach start
	-- must be marked as a free node so the engine accepts the open
	-- endpoint instead of treating it as a floating node.
	local r = script.updateFn(defaultCap(), kept(defaultParams({ rtr_count = 3 })))
	local approachesSeen = {}
	for _, e in ipairs(r.edgeLists) do
		if e.edges[1][1][1] == -20 and e.edges[2][1][1] == 0 then
			local y = e.edges[1][1][2]
			approachesSeen[y] = { snaps = e.snapNodes, frees = e.freeNodes }
		end
	end
	eq(approachesSeen[-18].snaps[1], 0, "ys[1] approach must snap at node 0 (external connection)")
	eq(#approachesSeen[-18].frees, 0, "ys[1] approach must NOT mark node 0 as free (it is snapped)")
	eq(approachesSeen[0].frees[1], 0, "ys[2] approach must mark node 0 as free")
	eq(#approachesSeen[0].snaps, 0, "ys[2] approach must NOT snap")
	eq(approachesSeen[18].frees[1], 0, "ys[3] approach must mark node 0 as free")
	eq(#approachesSeen[18].snaps, 0, "ys[3] approach must NOT snap")
end)

test("count: cost scales linearly with the parallel count (ramp part only, depth stays fixed)", function()
	-- The formula is (L + approach + runout) * 300 * count + D * 2000,
	-- so cost(count=N) - cost(count=1) == (L+approach+runout) * 300 * (N-1).
	-- Nail this invariant in so flipping the formula to e.g. cost * count
	-- (double-charging the depth) triggers an immediate failure.
	local c1 = script.updateFn(defaultCap(), defaultParams({ rtr_count = 1 })).cost
	local c2 = script.updateFn(defaultCap(), defaultParams({ rtr_count = 2 })).cost
	local c3 = script.updateFn(defaultCap(), defaultParams({ rtr_count = 3 })).cost
	local step = (100 + 20 + 30) * 300  -- L + approach + runout, × 300/lane
	eq(c2 - c1, step, "count 1→2 must add exactly one lane's worth of ramp cost")
	eq(c3 - c1, 2 * step, "count 1→3 must add two lanes' worth of ramp cost")
end)

test("count: portal top cover width tracks halfSpread + halfWidth + 1 + 2.4", function()
	-- The cover slab's y-width is 2 * roofHalf where roofHalf = outer + 2.4
	-- (the coping's outer edge, 2026-11-23; outer + 4 before)
	-- = halfSpread + halfWidth + 3.4. The width is baked into transf[6]
	-- as (2 * roofHalf) / 0.45. Pin that so a future refactor that
	-- forgets to widen the cover for count>1 trips immediately.
	local cap = defaultCap()
	local function coverWidth(cnt)
		local r = oneBox(script.updateFn(cap, defaultParams({ rtr_count = cnt })))
		for _, m in ipairs(r.subconstructions[1].models) do
			if m.tag == "portal_top_cover" then return m.transf[6] * 0.45 end
		end
		error("portal_top_cover missing for count=" .. cnt)
	end
	-- town_new_small: halfWidth=8, pitch=18.
	-- count=1 → halfSpread=0 → roofHalf=11.4 → width=22.8
	-- count=2 → halfSpread=9 → roofHalf=20.4 → width=40.8
	-- count=3 → halfSpread=18 → roofHalf=29.4 → width=58.8
	near(coverWidth(1), 22.8, 1e-6, "count=1 portal cover width must be 22.8m")
	near(coverWidth(2), 40.8, 1e-6, "count=2 portal cover width must widen to 40.8m")
	near(coverWidth(3), 58.8, 1e-6, "count=3 portal cover width must widen to 58.8m")
end)

test("count: walls stretch out to halfSpread + halfWidth + 1 on both sides", withoutDescent(function()
	-- With town_new_small (halfWidth=8) and pitch=18, count=2 gives
	-- halfSpread=9, so outer = 18 and walls sit at y = ±18.
	local cap = defaultCap()
	for _, case in ipairs({ { 1, 9 }, { 2, 18 }, { 3, 27 } }) do
		local cnt, expectedY = case[1], case[2]
		local r = script.updateFn(cap, defaultParams({ rtr_count = cnt }))
		local sub = r.subconstructions[1]
		local wallSeen = {}
		for _, m in ipairs(sub.models) do
			if m.tag:match("^wall_") then wallSeen[m.transf[14]] = true end
		end
		assert(wallSeen[expectedY], string.format("count=%d must place walls at y=%d", cnt, expectedY))
		assert(wallSeen[-expectedY], string.format("count=%d must place walls at y=-%d", cnt, expectedY))
	end
end))

test("walls: outer offset follows the selected street's half-width for every entry", withoutDescent(function()
	local cap = defaultCap()
	-- Cover all six captured streets so a wrong width in any single
	-- entry is caught immediately (half-width + 1.0 clearance).
	local cases = {}
	for i, s in ipairs(cap.streets) do
		cases[#cases + 1] = { i, s.width * 0.5 + 1.0 }
	end
	for _, case in ipairs(cases) do
		local idx, expectedY = case[1], case[2]
		local r = script.updateFn(cap, defaultParams({ rtr_street = idx }))
		local sub = r.subconstructions[1]
		local wallSeen = {}
		for _, m in ipairs(sub.models) do
			if m.tag:match("^wall_") then
				local y = m.transf[14]  -- ty
				wallSeen[y] = true
			end
		end
		assert(wallSeen[expectedY], string.format("idx %d (width %.1fm) must place walls at y=%.1f",
			idx, cap.streets[idx].width, expectedY))
		assert(wallSeen[-expectedY], string.format("idx %d must also place walls at y=-%.1f", idx, expectedY))
	end
end))

------------------------------------------------------------------------
-- The approach segment is flat; the tunnel segments reference the tunnel
-- resource; the endpoints are at the expected elevations.
------------------------------------------------------------------------
test("edges: the approach is flat at z=0 and snaps at its start", function()
	local r = script.updateFn(defaultCap(), defaultParams())
	local approach = r.edgeLists[1]
	eq(approach.edgeType, nil, "approach is a surface edge, not a tunnel")
	eq(approach.edges[1][1][3], 0, "approach start z")
	eq(approach.edges[2][1][3], 0, "approach end z")
	-- snap at index 0: the engine accepts this as the external connection
	local hasZero = false
	for _, s in ipairs(approach.snapNodes) do if s == 0 then hasZero = true end end
	assert(hasZero, "approach must expose snap at index 0")
end)

test("edges: ramp descends from z=0 to z=-D and transitions to a tunnel", function()
	local cap = defaultCap()
	local p = defaultParams()
	local r = script.updateFn(cap, p)
	-- Find all tunnel edges and ensure they all use edgeTypeName == tunnelRef
	local sawSurfaceDescent, sawTunnelDescent, lastZ = false, false, 0
	for _, e in ipairs(r.edgeLists) do
		if e.edgeType == "TUNNEL" then
			eq(e.edgeTypeName, cap.tunnelRef, "tunnel edges must reference the car tunnel resource")
		end
		local za = e.edges[1][1][3]
		local zb = e.edges[2][1][3]
		if zb < za then
			if e.edgeType == "TUNNEL" then sawTunnelDescent = true
			else sawSurfaceDescent = true end
		end
		lastZ = zb
	end
	assert(sawSurfaceDescent, "there must be at least one descending surface edge (the open ramp)")
	assert(sawTunnelDescent, "there must be at least one descending tunnel edge (under the portal)")
	-- The very last edge is the deepest point of the runout.
	near(lastZ, -math.max(p.constructOpt78, cap.tunnelHeight + 2), 1e-6, "runout terminates at full depth")
end)

test("edges: runout extends exactly `runout` metres past L and snaps at its far end", function()
	local r = script.updateFn(defaultCap(), defaultParams())
	-- Scan for the final edge at the deepest level and verify its end x
	local last = r.edgeLists[#r.edgeLists]
	-- The last edge should be the runout terminator with snap at index 1.
	local hasOne = false
	for _, s in ipairs(last.snapNodes) do if s == 1 then hasOne = true end end
	assert(hasOne, "last edge must expose snap at index 1 (underground connection point)")
	near(last.edges[2][1][1], 100 + 30, 1e-6, "runout ends at L + runout")
end)

------------------------------------------------------------------------
-- Coincident nodes between edges, so the engine merges them: each edge's
-- end must coincide with the next edge's start (same x, y, z).
------------------------------------------------------------------------
test("edges: successive edges share endpoints exactly (engine merges by coord)", function()
	local r = script.updateFn(defaultCap(), defaultParams())
	for i = 1, #r.edgeLists - 1 do
		local cur = r.edgeLists[i].edges[2][1]
		local nxt = r.edgeLists[i + 1].edges[1][1]
		near(cur[1], nxt[1], 1e-6, "x mismatch between edge " .. i .. " and " .. (i + 1))
		near(cur[2], nxt[2], 1e-6, "y mismatch between edge " .. i .. " and " .. (i + 1))
		near(cur[3], nxt[3], 1e-6, "z mismatch between edge " .. i .. " and " .. (i + 1))
	end
end)

------------------------------------------------------------------------
-- Length and depth params actually feed through
------------------------------------------------------------------------
test("params: length controls where the runout starts", function()
	for _, L in ipairs({ 40, 42, 60, 98, 100 }) do
		local r = script.updateFn(defaultCap(), defaultParams({ constructOpt56 = L }))
		-- The last edge ends at L + runout (rtr_runout missing: 30m).
		near(r.edgeLists[#r.edgeLists].edges[2][1][1], L + 30, 1e-6, "runout end for L=" .. L)
	end
end)

test("params: depth controls the floor elevation of the tunnel", function()
	-- The requested depth must be at least tunnelHeight + 2 = 12.55m, so
	-- a tiny depth is clamped upward silently; deeper requests pass through.
	local shallow = script.updateFn(defaultCap(), defaultParams({ constructOpt78 = 10 }))
	near(shallow.edgeLists[#shallow.edgeLists].edges[2][1][3], -12.55, 1e-6, "shallow depth is clamped to tunnelHeight+2")
	local deep = script.updateFn(defaultCap(), defaultParams({ constructOpt78 = 25 }))
	near(deep.edgeLists[#deep.edgeLists].edges[2][1][3], -25, 1e-6, "deep depth passes through")
end)

test("params: short ramps (40-80m) stay continuous for every curvature and depth", function()
	-- The UI now offers 40m; nothing in the geometry may assume L >= 100.
	for _, L in ipairs({ 40, 60, 80 }) do
		for c = 1, 5 do
			for _, D in ipairs({ 12, 25 }) do
				local r = oneBox(script.updateFn(defaultCap(), defaultParams({ constructOpt56 = L, constructOpt78 = D, rtr_curvature = c })))
				local tag = string.format("L=%d c=%d D=%d", L, c, D)
				local es = r.edgeLists
				local wantD = math.max(D, 12.55)
				near(es[#es].edges[2][1][1], L + 30, 1e-6, tag .. " runout end x")
				near(es[#es].edges[2][1][3], -wantD, 1e-6, tag .. " runout end z")
				for i = 2, #es do
					local prev, cur = es[i - 1].edges[2][1], es[i].edges[1][1]
					near(cur[1], prev[1], 1e-6, tag .. " edge " .. i .. " x continuity")
					near(cur[3], prev[3], 1e-6, tag .. " edge " .. i .. " z continuity")
					assert(es[i].edges[2][1][1] > cur[1], tag .. " edge " .. i .. " runs forward")
				end
				-- Walls cover 0..portal only; their far end must lie inside the ramp.
				local maxWallX = 0
				for _, m in ipairs(r.subconstructions[1].models) do
					if m.tag and m.tag:match("^wall_") then
						maxWallX = math.max(maxWallX, m.transf[13] + m.transf[1])
					end
				end
				assert(maxWallX > 0 and maxWallX <= L + 1e-6, tag .. " walls end inside the ramp (" .. maxWallX .. ")")
				-- The portal cover reaches past L on short ramps but must
				-- stay over the construction's own runout.
				local coverEnd
				for _, m in ipairs(r.subconstructions[1].models) do
					if m.tag == "portal_top_cover" then coverEnd = m.transf[13] + m.transf[1] end
				end
				assert(coverEnd and coverEnd <= L + 30 + 1e-6, tag .. " portal cover ends within the runout")
			end
		end
	end
end)

test("edges: no sliver edges where the portal lands near a regular split", function()
	-- Regression: splits were deduplicated only within 1e-7 in t, leaving
	-- edges down to 0.07m (L=40, c=5, D=16) and 0.35m at the old 200m default.
	local worst, where = math.huge, ""
	for L = 40, 100, 2 do
		for c = 1, 5 do
			for D = 13, 25 do
				local r = script.updateFn(defaultCap(), defaultParams({ constructOpt56 = L, constructOpt78 = D, rtr_curvature = c }))
				for _, e in ipairs(r.edgeLists) do
					local len = math.abs(e.edges[2][1][1] - e.edges[1][1][1])
					if len < worst then worst, where = len, string.format("L=%d c=%d D=%d", L, c, D) end
				end
			end
		end
	end
	assert(worst >= 2 - 1e-6, string.format("shortest edge %.3fm at %s", worst, where))
end)

test("params: approach length moves the snap point and the approach start", function()
	for _, A in ipairs({ rampGeo.APPROACH_MIN, 20, 36, 50 }) do
		local r = script.updateFn(defaultCap(), defaultParams({ rtr_approach = A }))
		local first = r.edgeLists[1]
		near(first.edges[1][1][1], -A, 1e-6, "approach starts at -A for A=" .. A)
		near(first.edges[2][1][1], 0, 1e-6, "approach ends at the ramp start for A=" .. A)
		near(first.edges[1][2][1], A, 1e-6, "approach tangent length = A for A=" .. A)
		near(r.snapPoint.transf[13], -A, 1e-6, "snap point at -A for A=" .. A)
	end
	local lo = script.updateFn(defaultCap(), defaultParams({ rtr_approach = 0 }))
	near(lo.edgeLists[1].edges[1][1][1], -rampGeo.APPROACH_MIN, 1e-6, "approach clamped to APPROACH_MIN (no zero-length edge)")
	local hi = script.updateFn(defaultCap(), defaultParams({ rtr_approach = 999 }))
	near(hi.edgeLists[1].edges[1][1][1], -50, 1e-6, "approach clamped to max 50m")
	local none = script.updateFn(defaultCap(), { constructOpt78 = 16 })
	near(none.edgeLists[1].edges[1][1][1], -20, 1e-6, "missing approach uses the 20m default")
end)

test("params: out-of-range values are clamped, nil falls back to the default", function()
	local huge = script.updateFn(defaultCap(), defaultParams({ constructOpt56 = 10000 }))
	near(huge.edgeLists[#huge.edgeLists].edges[2][1][1], 400 + 30, 1e-6, "length clamped to max 400m")
	-- Regression: ramps placed with the old 150-400m options must keep
	-- their length on rebuild even though the UI now stops at 100m.
	local old = script.updateFn(defaultCap(), defaultParams({ constructOpt56 = 200 }))
	near(old.edgeLists[#old.edgeLists].edges[2][1][1], 200 + 30, 1e-6, "saved 200m ramp keeps its length")
	local tiny = script.updateFn(defaultCap(), defaultParams({ constructOpt56 = 10 }))
	near(tiny.edgeLists[#tiny.edgeLists].edges[2][1][1], 40 + 30, 1e-6, "length clamped to min 40m")
	local default = script.updateFn(defaultCap(), { constructOpt78 = 16 })  -- length missing
	near(default.edgeLists[#default.edgeLists].edges[2][1][1], 100 + 30, 1e-6, "missing length uses the 100m default")
end)

------------------------------------------------------------------------
-- Vertical profile curvature (Step A)
------------------------------------------------------------------------

-- Scan every ramp edge for a node whose x matches the sample within the
-- tolerance; return its z. We cannot directly call the internal profile
-- function, so we drive it indirectly through the generated edge list.
local function zAtX(r, x, tol)
	tol = tol or 0.5
	for _, e in ipairs(r.edgeLists) do
		for _, side in ipairs(e.edges) do
			if math.abs(side[1][1] - x) < tol then
				return side[1][3]
			end
		end
	end
	return nil
end

test("curvature: omitted parameter falls back to cubic easing (the legacy profile)", function()
	-- Without rtr_curvature, defaultParams gives idx 3 (cubic), and z at
	-- x = L/4 must equal -D * (3*(1/4)^2 - 2*(1/4)^3) = -D * 5/32.
	local r = script.updateFn(defaultCap(), defaultParams())
	local expected = -16 * (3 * 0.25 * 0.25 - 2 * 0.25 * 0.25 * 0.25)  -- = -2.5
	near(zAtX(r, 25), expected, 1e-6, "default curvature must match the legacy cubic easing exactly")
end)

test("curvature: lower indices flatten the slope, higher indices concentrate the descent", function()
	-- At t = 0.25 the five profiles give monotonically shallower |z|:
	-- idx1 ≈ -3.25 (closest to linear), idx3 = -2.5 (cubic), idx5 ≈ -1.67
	-- (quintic). The engine samples t = 0.25 exactly because segments
	-- defaults to 8 for L = 100.
	local function zq(i)
		return zAtX(script.updateFn(defaultCap(), defaultParams({ rtr_curvature = i })), 25)
	end
	local z1, z2, z3, z4, z5 = zq(1), zq(2), zq(3), zq(4), zq(5)
	assert(z1 and z2 and z3 and z4 and z5, "all curvatures must sample x = 25")
	assert(z1 < z2, string.format("idx1 (%.3f) must sit deeper than idx2 (%.3f) at x=L/4", z1, z2))
	assert(z2 < z3, string.format("idx2 (%.3f) must sit deeper than idx3 (%.3f) at x=L/4", z2, z3))
	assert(z3 < z4, string.format("idx3 (%.3f) must sit deeper than idx4 (%.3f) at x=L/4", z3, z4))
	assert(z4 < z5, string.format("idx4 (%.3f) must sit deeper than idx5 (%.3f) at x=L/4", z4, z5))
end)

test("curvature: all indices still hit z = 0 at the portal start and z = -D at the runout", function()
	-- No matter how we bend the middle, the entry (x=0) must stay flush
	-- with the ground, the ramp itself must reach full depth at x=L (so
	-- the runout joins the tunnel floor without a step), and the runout
	-- terminator must still land at -D. Checking all three locks down
	-- f(0)=0 and f(1)=1 against any future blend-table mistake.
	for i = 1, 5 do
		local r = script.updateFn(defaultCap(), defaultParams({ rtr_curvature = i }))
		near(zAtX(r, 0), 0, 1e-6, "idx " .. i .. ": ramp must start at z=0")
		near(zAtX(r, 100), -16, 1e-6, "idx " .. i .. ": ramp itself must reach -D at x=L")
		local last = r.edgeLists[#r.edgeLists]
		near(last.edges[2][1][3], -16, 1e-6, "idx " .. i .. ": runout terminates at -D")
	end
end)

test("curvature: idx 1/2 introduce an end-slope step on BOTH ends (linear mix), idx 3/4/5 stay flat", function()
	-- For blends that include the linear term, the ramp starts (x=0)
	-- AND ends (x=L) with a non-zero z tangent — the gradient steps the
	-- tooltip warns about. Checking both ends catches any asymmetry a
	-- future blend-table edit might introduce. Idx 3-5 are pure
	-- smoothstep blends and keep dz = 0 at both ends.
	for _, case in ipairs({ { 1, true }, { 2, true }, { 3, false }, { 4, false }, { 5, false } }) do
		local idx, expectStep = case[1], case[2]
		local r = script.updateFn(defaultCap(), defaultParams({ rtr_curvature = idx }))
		local firstRamp, lastRamp
		for _, e in ipairs(r.edgeLists) do
			if e.edges[1][1][1] == 0 and e.edges[2][1][1] > 0 then
				firstRamp = e
			end
			if math.abs(e.edges[2][1][1] - 100) < 0.5 and e.edges[1][1][1] < 100 - 0.5 then
				lastRamp = e
			end
		end
		assert(firstRamp, "idx " .. idx .. ": must have a ramp edge starting at x=0")
		assert(lastRamp, "idx " .. idx .. ": must have a ramp edge ending at x=L")
		local dzStart = firstRamp.edges[1][2][3]
		local dzEnd = lastRamp.edges[2][2][3]
		if expectStep then
			assert(math.abs(dzStart) > 1e-6, string.format("idx %d: dz at ramp start must be non-zero (got %.6f)", idx, dzStart))
			assert(math.abs(dzEnd) > 1e-6, string.format("idx %d: dz at ramp end must be non-zero (got %.6f)", idx, dzEnd))
		else
			near(dzStart, 0, 1e-6, "idx " .. idx .. ": dz at ramp start must be 0 (end-flat smoothstep)")
			near(dzEnd, 0, 1e-6, "idx " .. idx .. ": dz at ramp end must be 0 (end-flat smoothstep)")
		end
	end
end)

------------------------------------------------------------------------
-- Snap point
------------------------------------------------------------------------
test("snap point: places at the approach start, lists road transport modes, snaps to STREET", function()
	local r = script.updateFn(defaultCap(), defaultParams())
	local sp = r.snapPoint
	eq(sp.transf[13], -20, "transf tx = -approach")
	eq(sp.transf[14], 0, "transf ty = 0 (single central road)")
	eq(sp.transf[15], 0, "transf tz = 0")
	local modes = {}
	for _, m in ipairs(sp.transportModes) do modes[m] = true end
	assert(modes.CAR, "CAR must be a transport mode")
	assert(modes.BUS, "BUS must be a transport mode")
	assert(modes.TRUCK, "TRUCK must be a transport mode")
	eq(sp.snapToBaseEdgeTypes[1], "STREET", "must snap to STREET edges, not TRACK")
	eq(sp.allowSnapToBaseEdgeEnds, true)
end)

test("snap point: local +Y axis points along the approach tangent (regression against 90-degree snap rotation)", function()
	-- TPF3 engine uses the snap point's local +Y axis as the direction of
	-- the edge it snaps to. The approach runs along world +X, so local +Y
	-- must land on world +X; otherwise the construction places 90° rotated
	-- against the target road (see commit message for the bug report).
	local r = script.updateFn(defaultCap(), defaultParams())
	local t = r.snapPoint.transf
	eq(t[5], 1, "transf[5] = local +Y x-component must be 1 (= approach tangent direction)")
	eq(t[6], 0, "transf[6] = local +Y y-component must be 0")
	eq(t[7], 0, "transf[7] = local +Y z-component must be 0 (snap stays in the ground plane)")
	-- The frame must stay orthonormal and right-handed, so the local +X
	-- axis is the lateral (snap-side) direction and +Z keeps pointing up.
	eq(t[1], 0, "transf[1] = local +X x-component must be 0")
	eq(t[2], -1, "transf[2] = local +X y-component must be -1 (lateral, right-hand to +Y)")
	eq(t[11], 1, "transf[11] = local +Z z-component must be 1 (up)")
end)

------------------------------------------------------------------------
-- The portal lies between the surface descent and the deepest segments
------------------------------------------------------------------------
test("portal: surface ends at the portal depth, tunnel starts there", function()
	local cap = defaultCap()
	local r = script.updateFn(cap, defaultParams())
	-- The surface's lowest point and the tunnel's highest point must meet
	-- at the portal; otherwise the two sections would overlap or leave a gap.
	local minSurfaceZ = 0            -- bottom of the open ramp (most negative)
	local maxTunnelZ = -math.huge    -- top of the tunnel section (least negative)
	for _, e in ipairs(r.edgeLists) do
		local za, zb = e.edges[1][1][3], e.edges[2][1][3]
		local lo, hi = math.min(za, zb), math.max(za, zb)
		if e.edgeType == "TUNNEL" then
			if hi > maxTunnelZ then maxTunnelZ = hi end
		else
			if lo < minSurfaceZ then minSurfaceZ = lo end
		end
	end
	near(minSurfaceZ, maxTunnelZ, 1e-6,
		"surface bottom and tunnel top must meet exactly at the portal")
	-- Given D=16, roof=max(7, 10.55+1)=11.55 and D*0.85=13.6, so cover=11.55
	-- and the portal lies at a depth of ~11.55m.
	near(-maxTunnelZ, 11.55, 0.5, "portal depth close to the roof-cover heuristic")
end)

------------------------------------------------------------------------
-- Phase 2: walls, coping, portal cover, terrain alignment
------------------------------------------------------------------------
local function modelsByTagPrefix(r, prefix)
	local out = {}
	for _, m in ipairs(r.subconstructions[1].models) do
		if type(m.tag) == "string" and m.tag:sub(1, #prefix) == prefix then
			out[#out + 1] = m
		end
	end
	return out
end

test("walls: both sides covered along the whole surface trench", function()
	local r = oneBox(script.updateFn(defaultCap(), defaultParams()))
	local left = modelsByTagPrefix(r, "wall_-1_")
	local right = modelsByTagPrefix(r, "wall_1_")
	assert(#left > 0, "left wall must have at least one segment")
	eq(#left, #right, "left and right walls must have the same number of segments")
	-- 4m segments across the surface portion (portalX ~65m) → tens of segments.
	assert(#left >= 10, "expected many wall segments along a 100m ramp, got " .. #left)
	for _, m in ipairs(left) do
		eq(m.id, DEFAULT_WALL_MODEL, "wall model id")
		-- transf[14] = world y of wall base; left side must be at -outer.
		assert(m.transf[14] < 0, "left wall must sit at y<0 (got " .. m.transf[14] .. ")")
	end
	for _, m in ipairs(right) do
		assert(m.transf[14] > 0, "right wall must sit at y>0 (got " .. m.transf[14] .. ")")
	end
end)

test("walls: wall offset keeps clear of the sidewalk edge", withoutDescent(function()
	-- With halfWidth=8m and outer=halfWidth+1=9m, the wall centreline is
	-- at |y|=9m. Wall mesh half-depth is 0.225 scaled by 2.667 → 0.6m,
	-- so the inner face sits at |y|=8.4m -- 0.4m outside the sidewalk edge.
	local r = oneBox(script.updateFn(defaultCap(), defaultParams()))
	local right = modelsByTagPrefix(r, "wall_1_")
	assert(#right > 0, "need wall segments to check")
	near(right[1].transf[14], 9, 1e-6, "wall centreline must be 9m from road centre")
end))

test("walls: transf stays in sync with the rail-mod scale formulas", withoutDescent(function()
	-- Catches scale-formula regressions the position-only tests miss:
	-- for a straight ramp, each segment's transf must match the Enivia
	-- rail recipe exactly (2.667 thickness scale; height = 0.3 - bottom;
	-- bottom = min(za,zb) - 1.5).
	local r = oneBox(script.updateFn(defaultCap(), defaultParams()))
	local right = modelsByTagPrefix(r, "wall_1_")
	assert(#right >= 2, "need at least two right-wall segments")
	local shallow = right[1]           -- near x=0, z profile ~ 0
	local deep = right[#right]         -- near x=portalX, z profile deepest
	-- Straight segment → local x axis is pure +x; thickness is on local y.
	for _, m in ipairs({ shallow, deep }) do
		assert(m.transf[1] > 0, "transf[1] (dx) must be positive for a forward segment")
		eq(m.transf[2], 0, "transf[2] (dy) must be zero on a straight ramp")
		eq(m.transf[5], 0, "transf[5] must be zero when dy=0")
		near(m.transf[6], 2.667, 1e-6, "transf[6] must equal the 2.667 thickness scale")
		eq(m.transf[9], 0, "transf[9] (local z x-component) must be zero")
		eq(m.transf[10], 0, "transf[10] (local z y-component) must be zero")
	end
	-- Height grows with depth (deeper bottom → larger height).
	assert(deep.transf[11] > shallow.transf[11],
		"wall height must grow with depth: " .. deep.transf[11] .. " vs " .. shallow.transf[11])
	-- Base of the wall sits 1.5m below the ramp profile at that x.
	local approx = shallow.transf[15]  -- = Z + bottom = min(za,zb) - 1.5
	assert(approx <= -1.5 + 1e-6, "shallow wall base must sit at or below -1.5m")
	assert(deep.transf[15] < approx,  "deep wall base must sit below the shallow one")
end))

test("portal cover: one slab over the portal tangent at depth D, laid in 4m pieces", function()
	local cap = defaultCap()
	local r = script.updateFn(cap, defaultParams())
	local covers = modelsByTagPrefix(r, "portal_top_cover")
	-- 18m (rtr_cover_length's initial setting) in pieces of at most 4m
	-- (ramp_geometry.COVER_PIECE) along, five of 3.6m, and the 22.8m width
	-- (the thick wall a spec without rtr_wall gets) in six pieces across
	-- (ramp_geometry.coverAcross)
	eq(#covers, 5 * 6, "the cover in five 3.6m pieces along, six across")
	local one = modelsByTagPrefix(oneBox(r), "portal_top_cover")
	eq(#one, 1, "one slab when added up")
	near(one[1].transf[6] * 0.45, 22.8, 1e-9, "22.8m wide")
	-- transf[15] = Z + bottom = 0 + (-0.3) = -0.3 below ground.
	for k, m in ipairs(covers) do
		eq(m.tag, string.format("portal_top_cover_%d_%d", math.floor((k - 1) / 6) + 1, (k - 1) % 6 + 1), "piece tag")
		near(m.transf[15], -0.3, 1e-6, "cover slab base 30cm below ground")
		near(m.transf[1], 3.6, 1e-9, "piece length")
	end
	near(one[1].transf[1], 18, 1e-9, "18m long")
end)

test("coping: slabs on top of the walls on both sides", withoutDescent(function()
	local r = script.updateFn(defaultCap(), defaultParams())
	local left = modelsByTagPrefix(r, "coping_-1_")
	local right = modelsByTagPrefix(r, "coping_1_")
	assert(#left > 0 and #left == #right, "coping segments on both sides, same count")
	-- Coping lies just outside the wall centreline (inner=outer-0.65,
	-- outside=outer+2.4 → centre at outer+0.875).
	for _, m in ipairs(right) do
		assert(m.transf[14] > 9, "right coping must be outboard of the wall centreline (got " .. m.transf[14] .. ")")
	end
	-- Width and thickness scale regressions: slab() scales local y by
	-- width/0.45 (mesh is 0.45m thick) and local z by thickness. For a
	-- straight ramp the width is (outer+2.4) - (outer-0.65) = 3.05m.
	local sample = right[1]
	eq(sample.transf[5], 0, "straight segment: transf[5] must be zero")
	near(sample.transf[6], 3.05 / 0.45, 1e-6, "coping width scale must be 3.05/0.45 for a 3.05m slab")
	near(sample.transf[11], 0.25, 1e-6, "coping thickness must be 0.25m")
end))

test("terrain: subconstruction carries floor (EQUAL), shoulders (EQUAL), cover (LESS) and lid support (GREATER)", function()
	local r = script.updateFn(defaultCap(), defaultParams())
	local lists = r.subconstructions[1].terrainAlignmentLists
	eq(#lists, 4, "four terrain alignment lists on level ground (no approach face)")
	eq(lists[1].type, "EQUAL", "first list is the trench floor")
	eq(lists[2].type, "EQUAL", "second list keeps the shoulders at ground level")
	eq(lists[3].type, "LESS",  "third list lowers the heightmap under the portal cover")
	eq(lists[4].type, "GREATER", "fourth list holds the ground up to the portal cover")
	for i, al in ipairs(lists) do
		assert(al.optional == true, "list " .. i .. " must be optional so dense builds still succeed")
		assert(#al.faces >= 1, "list " .. i .. " must have at least one face")
	end
	-- The floor should descend: the first face sits near z=0, the last near z=-cover.
	local floor = lists[1].faces
	near(floor[1][1][3], -0.25, 1e-6, "floor face 1 near ground")
	assert(floor[#floor][2][3] < -5, "floor far-end descends well below ground")
end)

------------------------------------------------------------------------
-- Contract between ramp.con.lua and ramp.script.lua
-- The UI default (numbers[defaultIndex]) must line up with the fallback
-- the script uses when a param is missing; otherwise the geometry a
-- first-time placer sees differs from the one the tests exercise.
------------------------------------------------------------------------
test("contract: con.lua agrees with script on defaults and clamp ranges", function()
	data = false
	assert(loadfile(root .. "/content/road_tunnel_ramp/ramp.con.lua"))()
	assert(type(data) == "function", "ramp.con.lua must define data()")
	local spec = data()
	assert(spec.type == "ASSET_DEFAULT", "construction type must be ASSET_DEFAULT")
	assert(spec.snapping and spec.snapping.road == true, "snapping.road must be enabled")
	assert(spec.snapping.rail == false, "snapping.rail must be disabled for a road construction")
	eq(spec.menuCategory.categories[1].category, "street_constructions", "menu category")
	assert(spec.updateScript.fileName:find("@updateFn"), "updateScript must point at @updateFn")
	local streets = spec.updateScript.params.streets
	assert(type(streets) == "table" and #streets >= 1, "streets table must be captured")
	for i, s in ipairs(streets) do
		assert(type(s.ref) == "string" and s.ref:find("street_template", 1, true),
			"streets[" .. i .. "] ref missing or not a street_template")
		assert(type(s.width) == "number" and s.width > 0,
			"streets[" .. i .. "] width must be a positive number")
	end
	assert(spec.updateScript.params.tunnelRef, "tunnelRef must be captured")
	-- Pack params by key for lookup.
	local byKey = {}
	for _, param in ipairs(spec.params) do byKey[param.key] = param end
	-- Street: UI picker must have exactly one entry per captured street,
	-- each number must resolve to a valid streets index, and the UI
	-- default must resolve to the script fallback (2 = town_new_small),
	-- the same pattern length/depth/curvature use.
	local st = byKey.rtr_street
	assert(st, "rtr_street param missing")
	eq(#st.numbers, #streets, "rtr_street numbers must match captured streets count")
	eq(#st.values, #st.numbers, "every street value needs a matching number")
	for i, n in ipairs(st.numbers) do
		assert(streets[n], "rtr_street option " .. i .. " (value " .. tostring(n) .. ") has no matching streets[] entry")
	end
	eq(st.numbers[st.defaultIndex], 3, "rtr_street defaultIndex must resolve to the script fallback 3 (town_new_small)")
	-- 1.5: constructOpt56 is the grade target (1..5, Normal = 3) and the
	-- length moved to rtr_ramp_length, which starts on Auto. Every other
	-- length option is in the script's clamp range (40..400 from value();
	-- the UI stops at 100).
	local target = byKey.constructOpt56
	assert(target, "constructOpt56 param missing")
	eq(table.concat(target.numbers, ","), "1,2,3,4,5", "constructOpt56 holds the five targets")
	eq(target.numbers[target.defaultIndex], 3, "constructOpt56 starts on Normal")
	local len = byKey.rtr_ramp_length
	assert(len, "rtr_ramp_length param missing")
	eq(len.numbers[len.defaultIndex], rampGeo.AUTO_LENGTH, "rtr_ramp_length starts on Auto")
	for i = 1, #len.numbers - 1 do
		local n = len.numbers[i]
		assert(n >= 40 and n <= 100, "length option " .. i .. " (" .. tostring(n) .. ") outside the UI range [40,100]")
	end
	eq(len.numbers[1], 40, "shortest length option is 40m (matches road_bridge_ramp)")
	eq(#len.values, #len.numbers, "every length value needs a matching number")
	-- Depth: UI default matches script fallback. Options below tunnelHeight+2
	-- are allowed in the UI (they clamp up with a tooltip note) but must
	-- still be in the script's broad clamp range.
	local dep = byKey.constructOpt78
	assert(dep, "constructOpt78 param missing")
	eq(dep.numbers[dep.defaultIndex], 16, "constructOpt78 defaultIndex must resolve to the script fallback 16")
	for i, n in ipairs(dep.numbers) do
		assert(n >= 10 and n <= 25, "depth option " .. i .. " (" .. tostring(n) .. ") outside script clamp [10,25]")
	end
	eq(#dep.values, #dep.numbers, "every depth value needs a matching number")
	-- 1m steps from 13m (2026-12-10, the user: 「あと深度は1m刻みにして
	-- ください」; 0.5m before): no option sits below the 12.55m roof-cover
	-- minimum; labels "13m" .. "25m", initial 16m at index 4.
	eq(#dep.numbers, 13, "depth options 13..25 step 1")
	for i, n in ipairs(dep.numbers) do
		eq(n, 12 + i, "depth option " .. i)
		eq(dep.values[i], string.format("%dm", n), "depth label " .. i)
	end
	eq(dep.defaultIndex, 4, "depth initial index")
	eq(dep.values[1], "13m", "first label"); eq(dep.values[13], "25m", "last label")
	-- Length: 2m steps 40..100, then Auto (1.5 dropped Auto gentle).
	for i = 1, #len.numbers - 1 do eq(len.numbers[i], 38 + 2 * i, "length option " .. i) end
	eq(#len.numbers, 32, "length options 40..100 step 2, then Auto")
	-- Approach: default matches the script fallback, options inside its clamp.
	local app = byKey.rtr_approach
	assert(app, "rtr_approach param missing")
	eq(app.numbers[app.defaultIndex], 20, "rtr_approach defaultIndex must resolve to the script fallback 20")
	for i, n in ipairs(app.numbers) do
		assert(n >= rampGeo.APPROACH_MIN and n <= rampGeo.APPROACH_MAX, "approach option " .. i .. " outside script clamp")
	end
	eq(#app.values, #app.numbers, "every approach value needs a matching number")
	-- Count: UI default maps to the script fallback (1 = single), every
	-- option is a valid integer in [1, 3].
	local cnt = byKey.rtr_count
	assert(cnt, "rtr_count param missing")
	eq(cnt.numbers[cnt.defaultIndex], 1, "rtr_count defaultIndex must resolve to the script fallback 1 (single)")
	for i, n in ipairs(cnt.numbers) do
		assert(n >= 1 and n <= 3 and n == math.floor(n),
			"count option " .. i .. " (" .. tostring(n) .. ") must be an integer in [1,3]")
	end
	eq(#cnt.values, #cnt.numbers, "every count value needs a matching number")
	-- Curvature: 1.5 fixes the shape (the grade target replaced the menu);
	-- a new ramp builds the cubic one, the script fallback 3.
	eq(byKey.rtr_curvature, nil, "no rtr_curvature param in 1.5")
	eq(rampGeo.curvatureOf({ constructOpt56 = target.numbers[target.defaultIndex], rtr_ramp_length = 0 }), 3, "the initial menu builds the cubic shape")
end)

------------------------------------------------------------------------
-- Asset path hygiene: the walls were first copied out of the Enivia mod
-- with the paths renamed; no file we distribute may reference that
-- mod's namespace. Catches an accidental re-copy or an incomplete rewrite.
------------------------------------------------------------------------
test("assets: no wall file references the /enivia/ namespace", function()
	local files = {
		"content/road_tunnel_ramp/walls/aom_wall_box.msh",
		"content/road_tunnel_ramp/walls/aom_slab_box.msh",
		"content/road_tunnel_ramp/walls/aom_strip_box.msh",
		"content/road_tunnel_ramp/walls/wall.mdl",
		"content/road_tunnel_ramp/walls/slab.mdl",
		"content/road_tunnel_ramp/walls/strip.mdl",
		"content/road_tunnel_ramp/walls/concrete.mdl",
		"content/road_tunnel_ramp/ramp.script.lua",
		"content/road_tunnel_ramp/ramp_geometry.lua",
	}
	for _, rel in ipairs(files) do
		local f = assert(io.open(root .. "/" .. rel, "r"), "cannot open " .. rel)
		local body = f:read("*a")
		f:close()
		assert(not body:find("/enivia/", 1, true),
			"'/enivia/' string leaked into " .. rel .. " -- rename aborted or regressed")
	end
end)

------------------------------------------------------------------------
-- Street list order and one-way direction handling
------------------------------------------------------------------------
test("streets: picker is ordered by width, highway small (9m) first, only highways are one-way", function()
	local cap = defaultCap()
	eq(cap.streets[1].ref, "::/infrastructure/street/highway/highway_new_small.street_template", "first entry")
	eq(cap.streets[1].width, 9, "highway small = 2+5+2 from laneConfigs")
	-- the seven vanilla entries; the car-only one (8) is appended after them
	eq(#cap.streets, 8, "street entries")
	for i = 2, 7 do
		assert(cap.streets[i].width > cap.streets[i - 1].width, "not width-ordered at " .. i)
	end
	for _, st in ipairs(cap.streets) do
		eq(not not st.oneWay, st.ref:find("/highway/", 1, true) ~= nil, "oneWay flag on " .. st.ref)
	end
end)

local function dirOf(e) return e.edges[2][1][1] > e.edges[1][1][1] and 1 or -1 end
local function edgesAtY(r, y)
	local out = {}
	for _, e in ipairs(r.edgeLists) do if e.edges[1][1][2] == y then out[#out + 1] = e end end
	return out
end

test("one-way: carriageways sit on the driving side, direction picks the snapping one", function()
	local cap = defaultCap()
	-- Independent expectation tables: flows per street (ys order, -Y first)
	-- for right-hand (1) and left-hand (2) traffic.
	local layouts = {
		[1] = { [2] = { 1, -1 }, [3] = { 1, 1, -1 } },
		[2] = { [2] = { -1, 1 }, [3] = { -1, 1, 1 } },
	}
	for _, idx in ipairs({ 1, 4 }) do
		local pitch = cap.streets[idx].width + 2
		for _, side in ipairs({ 1, 2 }) do
			for _, dir in ipairs({ 1, 2 }) do
				local want = dir == 1 and 1 or -1
				for count = 1, 3 do
					local r = (function(o) return script.updateFn(cap, defaultParams(o)) end)({ rtr_street = idx, rtr_count = count, rtr_direction = dir, rtr_side = side })
					local flows = count == 1 and { want } or layouts[side][count]
					local snapK
					for k = 1, count do if flows[k] == want then snapK = k; break end end
					local tag = string.format("idx %d side %d dir %d count %d", idx, side, dir, count)
					for k = 1, count do
						local y = (k - (count + 1) * 0.5) * pitch
						local es = edgesAtY(r, y)
						assert(#es > 0, tag .. ": no edges for street " .. k)
						for _, e in ipairs(es) do
							eq(dirOf(e), flows[k], tag .. " street " .. k .. " direction")
							assert(e.edges[1][2][1] * flows[k] > 0 and e.edges[2][2][1] * flows[k] > 0, "tangent sign")
						end
						-- Driving side: facing its own travel direction, a
						-- carriageway off the centre line is on the right
						-- (RHT) or left (LHT). Right of +X travel is -Y.
						if count > 1 and y ~= 0 then
							local onRight = (y * flows[k]) < 0
							eq(onRight, side == 1, tag .. " street " .. k .. " driving side")
						end
						-- Only the snapping street snaps at the approach start.
						local snapsHere = 0
						for _, e in ipairs(es) do
							for _, n in ipairs(e.snapNodes) do
								if e.edges[n + 1][1][1] < 0 then snapsHere = snapsHere + 1 end
							end
						end
						eq(snapsHere, k == snapK and 1 or 0, tag .. " street " .. k .. " approach snap")
						-- Every other street keeps its approach start as a free
						-- node, also when it is reversed (free index swapped).
						local freesHere = 0
						for _, e in ipairs(es) do
							for _, n in ipairs(e.freeNodes) do
								if e.edges[n + 1][1][1] < 0 then freesHere = freesHere + 1 end
							end
						end
						-- (handed over by default, so the snapping one's too)
						eq(freesHere, 1, tag .. " street " .. k .. " approach free node")
					end
					eq(r.snapPoint.transf[14], (snapK - (count + 1) * 0.5) * pitch, tag .. " snap point y")
				end
			end
		end
	end
end)

test("one-way: reversing keeps snap/free ends, tunnel flags and world slope", function()
	local cap = defaultCap()
	local function summary(r)
		local snaps, frees, tunnels = {}, {}, 0
		for _, e in ipairs(r.edgeLists) do
			for _, n in ipairs(e.snapNodes) do local p = e.edges[n + 1][1]; snaps[#snaps + 1] = p[1] .. "," .. p[2] end
			for _, n in ipairs(e.freeNodes) do local p = e.edges[n + 1][1]; frees[#frees + 1] = p[1] .. "," .. p[2] end
			if e.edgeType == "TUNNEL" then tunnels = tunnels + 1 end
		end
		table.sort(snaps); table.sort(frees)
		return table.concat(snaps, ";"), table.concat(frees, ";"), tunnels
	end
	local fwd = script.updateFn(cap, defaultParams({ rtr_street = 4, rtr_count = 1, rtr_direction = 1 }))
	local rev = script.updateFn(cap, defaultParams({ rtr_street = 4, rtr_count = 1, rtr_direction = 2 }))
	local s1, f1, t1 = summary(fwd)
	local s2, f2, t2 = summary(rev)
	eq(s2, s1, "snap node positions"); eq(f2, f1, "free node positions"); eq(t2, t1, "tunnel edge count")
	for _, e in ipairs(rev.edgeLists) do
		for k = 1, 2 do
			local t = e.edges[k][2]
			if t[1] ~= 0 then assert(t[3] / t[1] <= 1e-12, "world slope toward +X must stay non-positive (descending)") end
		end
	end
end)

test("two-way streets ignore the direction parameter", function()
	local cap = defaultCap()
	for _, idx in ipairs({ 2, 3, 5, 6, 7 }) do
		local a = script.updateFn(cap, defaultParams({ rtr_street = idx, rtr_count = 2 }))
		local b = script.updateFn(cap, defaultParams({ rtr_street = idx, rtr_count = 2, rtr_direction = 2, rtr_side = 2 }))
		eq(#b.edgeLists, #a.edgeLists, "edge count")
		for i, e in ipairs(b.edgeLists) do
			eq(dirOf(e), 1, "street " .. idx .. " edge " .. i .. " must run +X")
			eq(e.edges[1][1][2], a.edgeLists[i].edges[1][1][2], "identical layout")
		end
		eq(b.snapPoint.transf[14], a.snapPoint.transf[14], "snap stays on ys[1]")
	end
end)

test("contract: rtr_direction / rtr_side defaults equal the script fallback (1), options in [1,2]", function()
	data = false
	assert(loadfile(root .. "/content/road_tunnel_ramp/ramp.con.lua"))()
	local byKey = {}
	for _, p in ipairs(data().params) do byKey[p.key] = p end
	for _, key in ipairs({ "rtr_direction", "rtr_side" }) do
		local d = assert(byKey[key], key .. " missing")
		eq(d.numbers[d.defaultIndex], 1, key .. " default")
		eq(#d.values, #d.numbers, key .. " values/numbers")
		for _, n in ipairs(d.numbers) do assert(n == 1 or n == 2, key .. " option " .. n) end
	end
	-- The fallback really is 1: omitting both params must equal passing 1.
	local cap = defaultCap()
	local a = script.updateFn(cap, defaultParams({ rtr_street = 4, rtr_count = 2 }))
	local b = script.updateFn(cap, defaultParams({ rtr_street = 4, rtr_count = 2, rtr_direction = 1, rtr_side = 1 }))
	for i, e in ipairs(a.edgeLists) do eq(dirOf(e), dirOf(b.edgeLists[i]), "edge " .. i) end
	eq(a.snapPoint.transf[14], b.snapPoint.transf[14], "snap y")
end)

test("streets: widths and oneWay flags match vanilla street.zip laneConfigs", function()
	local zip = os.getenv("HOME") .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/infrastructure/street.zip"
	local fh = io.open(zip, "rb")
	if not fh then print("     (skipped: street.zip not found)") return end
	fh:close()
	for _, st in ipairs(defaultCap().streets) do
		local sub = st.ref:match("^::/infrastructure/street(.*)$")
		-- (this mod's own template is checked against its file below)
		if not sub then goto continue end
		local member = "street" .. sub .. ".lua"
		local p = assert(io.popen(string.format("unzip -p %q %q 2>/dev/null", zip, member)))
		local src = p:read("*a"); p:close()
		local lanes = src:match("laneConfigs%s*=%s*(%b{})")
		assert(lanes, "laneConfigs not found for " .. member)
		local total, backwardCar = 0, false
		for lane in lanes:sub(2, -2):gmatch("%b{}") do
			total = total + tonumber(lane:match("width%s*=%s*([%d%.]+)"))
			if lane:find("forward%s*=%s*false") and lane:find('"CAR"') then backwardCar = true end
		end
		eq(st.width, total, member .. " width")
		eq(not not st.oneWay, not backwardCar, member .. " oneWay")
		::continue::
	end
end)

-- The game's 13 UI languages (base/strings/<lang>); a missing language
-- falls back to the raw key, so every key must be in every block.
local LANGS = { "en", "ja", "de", "es", "fr", "it", "ko", "nl", "pl", "pt_BR", "ru", "zh_CN", "zh_TW" }

test("strings: every _() key used by con.lua, its cars-only street and the grade line exists in all 13 languages", function()
	local f = assert(io.open(root .. "/strings.json")); local s = f:read("*a"); f:close()
	local cf = assert(io.open(root .. "/content/road_tunnel_ramp/ramp.con.lua")); local c = cf:read("*a"); cf:close()
	local tf = assert(io.open(root .. "/content/road_tunnel_ramp/streets/ramp_car_only.street_template.lua"))
	c = c .. tf:read("*a"); tf:close()
	-- and the descents' (2026-11-26)
	tf = assert(io.open(root .. "/content/road_tunnel_ramp/streets/ramp_descent_town_small.street_template.lua"))
	c = c .. tf:read("*a"); tf:close()
	assert(c:find("rtr_descent_name", 1, true), "descent name key")
	local keys = { "rtr_grade_label", "rtr_ground_line", "rtr_ground_auto", "rtr_ground_auto_tail" }
	for key in c:gmatch('_%("([%w_]+)"%)') do keys[#keys + 1] = key end
	assert(#keys > 10, "string scan found too few keys")
	local blocks = 0
	for _ in s:gmatch('\n\t"[%w_]+": (%b{})') do blocks = blocks + 1 end
	eq(blocks, #LANGS, "language blocks in strings.json")
	for _, lang in ipairs(LANGS) do
		local block = s:match('\n\t"' .. lang .. '": (%b{})')
		assert(block, "language block missing: " .. lang)
		for _, key in ipairs(keys) do
			local value = block:match('"' .. key .. '"%s*:%s*"([^"]*)"')
			assert(value and value ~= "", lang .. ": " .. key .. " missing or empty")
		end
	end
end)

------------------------------------------------------------------------
-- Build-cursor grade line
------------------------------------------------------------------------
local grade = assert(loadfile(root .. "/content/road_tunnel_ramp/grade.lua"))()
local GROUND_AUTO_NAME = "road_tunnel_ramp::/road_tunnel_ramp/ground_auto.lua"
local groundAuto = require(GROUND_AUTO_NAME)
-- A fresh ground_auto.lua in env (its send and record state start over).
local function freshGroundAuto(env)
	local c = assert(loadfile(root .. "/content/road_tunnel_ramp/ground_auto.lua"))
	if env then setfenv(c, env) end
	return c()
end
-- The GUI hook registers its ground step timer through react (ug_require
-- "::/gui/main/react.lua"); this one keeps what was registered.
local REACT_NAME = "::/gui/main/react.lua"
local function newFakeReact()
	local r = { timers = {} }
	r.onStepTimer = function(fn, interval) r.timers[#r.timers + 1] = { fn = fn, interval = interval } end
	r.fired = {}
	r.fireEvent = function(_, name, value) r.fired[#r.fired + 1] = { name = name, value = value } end
	-- enqueueJoin: run later on the main thread (construction.tl 4369);
	-- the test runs them with drain()
	r.joins = {}
	r.enqueueJoin = function(fn, scope) r.joins[#r.joins + 1] = { fn = fn, scope = scope } end
	r.drain = function()
		local js = r.joins
		r.joins = {}
		for _, j in ipairs(js) do j.fn() end
		return #js
	end
	return r
end

test("grade: maxGrade matches the steepest point of the emitted ramp edges", function()
	-- Pins the tooltip number to the real geometry for every slider value.
	for L = 40, 100, 6 do
		for c = 1, 5 do
			for _, D in ipairs({ 13, 16, 20, 25 }) do
				local p = defaultParams({ constructOpt56 = L, constructOpt78 = D, rtr_curvature = c })
				local r = script.updateFn(defaultCap(), p)
				local maxG = 0
				for _, e in ipairs(r.edgeLists) do
					local p0, t0 = e.edges[1][1], e.edges[1][2]
					local p1, t1 = e.edges[2][1], e.edges[2][2]
					local dxl = p1[1] - p0[1]
					for k = 0, 40 do
						local u = k / 40
						local dz = (6 * u * u - 6 * u) * p0[3] + (3 * u * u - 4 * u + 1) * t0[3]
							+ (-6 * u * u + 6 * u) * p1[3] + (3 * u * u - 2 * u) * t1[3]
						maxG = math.max(maxG, math.abs(dz / dxl))
					end
				end
				local want = grade.maxGrade(p)
				assert(math.abs(maxG - want) <= 0.02 * want,
					string.format("L=%d c=%d D=%d sampled %.4f vs maxGrade %.4f", L, c, D, maxG, want))
			end
		end
	end
end)

test("grade: defaults, clamps and the 12.55m depth floor follow the script", function()
	near(grade.maxGrade({}), 1.5 * 16 / 100, 1e-9, "defaults 100m / 16m / Normal")
	near(grade.maxGrade({ constructOpt56 = 10, constructOpt78 = 10, rtr_curvature = 9 }), 1.875 * 12.55 / 40, 1e-9, "clamped")
	near(grade.maxGrade({ constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5 }), 1.875 * 25 / 40, 1e-9, "worst case")
	near(grade.maxGrade({ constructOpt56 = 200 }), 1.5 * 16 / 200, 1e-9, "old 200m ramps are not clamped to 100")
	eq(grade.formatLine("Max grade", 0.24), "Max grade: 24.0%", "format")
	eq(grade.isRamp({ "road_tunnel_ramp/ramp.con" }), true, "own construction")
	eq(grade.isRamp({ "road_bridge_ramp/ramp.con" }), false, "other construction")
	eq(grade.isRamp(nil), false, "nil list")
end)

-- Minimal stand-in for the GUI state: ug_require returns a fake
-- construction_react_util whose getActionParams yields one action.
-- Fake engine terrain: heightAt(x, y) in world coordinates.
local function fakeApi(heightAt)
	return {
		engine = { terrain = { getBaseHeightAt = function(v) return heightAt(v.x, v.y) end } },
		type = { Vec2f = { new = function(x, y) return { x = x, y = y } end } },
	}
end
-- A proposal whose first construction sits at origin (ox, oy) with its
-- local +x along world angle `angle` (radians); transf is a plain
-- column-major array like Mat4f's 1-based __index.
local function fakeProposal(ox, oy, angle)
	local c, s = math.cos(angle), math.sin(angle)
	local transf = { c, s, 0, 0, -s, c, 0, 0, 0, 0, 1, 0, ox, oy, 50, 1 }
	return { toAdd_native = {
		size = function() return 1 end,
		at = function(_, i) assert(i == 1); return { transf = transf } end,
	} }
end

local function loadGradeHook(constructions, params, apiTable)
	local logs = {}
	local cru = {}
	cru.getActionParams = function()
		return { constructionActionParams = {
			constructionBuilder = { constructions = constructions, params = params },
			getProposalStringsFn = function() return { "base line" } end,
		} }
	end
	local env
	env = setmetatable({
		ug_require = function(name)
			if name == REACT_NAME then return env.fakeReact end
			return cru
		end,
		fakeReact = newFakeReact(),
		-- a fresh rtr_proposal.script.lua per hook, in the same env: its
		-- once-only logs start over
		require = function(name)
			if name == "road_tunnel_ramp::/gui/rtr_proposal.script.lua" then
				local c = assert(loadfile(root .. "/content/gui/rtr_proposal.script.lua"))
				setfenv(c, env)
				return c()
			end
			if name == "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua" then
				-- a fresh one per hook, in the hook's env (its state starts over)
				local c = assert(loadfile(root .. "/content/road_tunnel_ramp/menu_memory.lua"))
				setfenv(c, env)
				return c()
			end
			if name == GROUND_AUTO_NAME then
				-- kept where a test can read it (rawset: some envs refuse globals)
				rawset(env, "groundAutoLoaded", freshGroundAuto(env))
				return rawget(env, "groundAutoLoaded")
			end
			assert(name == "road_tunnel_ramp::/road_tunnel_ramp/grade.lua", "unexpected require " .. name)
			return grade
		end,
		debugPrint = function(m) keepNonDiag(logs, m) end,
		_ = function(k)
			if k == "rtr_grade_label" then return "最大勾配" end
			if k == "rtr_ground_line" then return "地面の勾配: 縦断 {along}、横断 {across}" end
			if k == "rtr_floor_line" then return "トンネル底: 標高 {elevation} m（深さ {depth} m）" end
			return k
		end,
		api = apiTable or fakeApi(function() return 100 end),
	}, { __index = _G })
	local chunk = assert(loadfile(root .. "/content/gui/rtr_grade.script.lua"))
	setfenv(chunk, env)
	chunk()
	env.data().prepare({})
	return cru, logs
end

test("grade hook: appends the grade line for the ramp and keeps earlier lines", function()
	local params = { constructOpt56 = 40, constructOpt78 = 16, rtr_curvature = 3 }
	local cru, logs = loadGradeHook({ "road_tunnel_ramp/ramp.con" }, params)
	local action = cru.getActionParams().constructionActionParams
	local proposal = fakeProposal(0, 0, 0)
	local lines = action.getProposalStringsFn(proposal, {})
	eq(lines[1], "base line", "chained base line kept")
	eq(lines[2], "最大勾配: 60.0%", "grade line uses the live params")
	eq(lines[3], "地面の勾配: 縦断 0.0%、横断 0.0%", "level ground line")
	-- The same action follows later param changes.
	params.constructOpt56 = 80
	eq(action.getProposalStringsFn(proposal, {})[2], "最大勾配: 30.0%", "line follows param changes")
	eq(cru.__rtrGradeInstalled, true, "install flag set")
	-- Only failures may reach stdout.txt; a working install stays silent.
	eq(#logs, 0, "nothing logged on success: " .. tostring(logs[1]))
end)

test("grade hook: the median approach gets both lines too (grade.isRamp)", function()
	eq(grade.isRamp({ "road_tunnel_ramp/median.con" }), true, "median.con is one of them")
	eq(grade.isRamp({ "road_tunnel_ramp/other.con" }), false, "others are not")
	local params = { constructOpt56 = 40, constructOpt78 = 16, rtr_curvature = 3, rtr_approach = 30 }
	local cru, logs = loadGradeHook({ "road_tunnel_ramp/median.con" }, params)
	local lines = cru.getActionParams().constructionActionParams.getProposalStringsFn(fakeProposal(0, 0, 0), {})
	eq(lines[2], "最大勾配: 60.0%", "grade line")
	eq(lines[3], "地面の勾配: 縦断 0.0%、横断 0.0%", "ground line")
	eq(#logs, 0, "nothing logged")
end)

test("grade hook: no line (and one log) when builder params are unreadable", function()
	local cru, logs = loadGradeHook({ "road_tunnel_ramp/ramp.con" }, {})
	local action = cru.getActionParams().constructionActionParams
	local lines = action.getProposalStringsFn(fakeProposal(0, 0, 0), {})
	eq(#lines, 1, "no default-based grade line")
	action.getProposalStringsFn(fakeProposal(0, 0, 0), {})
	local n = 0
	for _, m in ipairs(logs) do if m:find("not readable") then n = n + 1 end end
	eq(n, 1, "reported once")
end)

test("grade hook: other constructions are left untouched", function()
	local cru = loadGradeHook({ "station/rail/modular.con" }, {})
	local lines = cru.getActionParams().constructionActionParams.getProposalStringsFn({}, {})
	eq(#lines, 1, "no line added")
	eq(lines[1], "base line", "base line intact")
end)

------------------------------------------------------------------------
-- 40456: getProposalStringsFn gave way to getProposalStringsScript (a
-- ResName "file.script@fn"). The engine calls that script in a Lua state of
-- its own: the tests call a fresh instance of rtr_proposal.script.lua in an
-- env of its own, where any global assignment fails.
------------------------------------------------------------------------
local PROPOSAL_FILE = root .. "/content/gui/rtr_proposal.script.lua"
local SELF = "road_tunnel_ramp::/gui/rtr_proposal.script"
local OURS = SELF .. "@getProposalStrings"
local VANILLA = "::/gui/construction/proposal_strings.script@getProposalStrings"
local HPS = "hummer_pier_spike::/gui/hps_proposal.script"
local CHT = "hummer_construction_altitude_tooltip::/gui/cht_proposal.script"
local NOVA = "nova_simple_elevated_rail_road_tools::/gui/construction/tools/pier_batch_proposal.script"
local REP = "Reputation: -3%"
local RAMP_PARAMS = { constructOpt56 = 40, constructOpt78 = 16, rtr_curvature = 3 }

-- What a script state has: base's and the other mods' scripts through
-- ug_require, grade.lua through require (opts.noRequire: through
-- ug_require only), terrain, _ and debugPrint into logs. Any global
-- assignment fails, as base's init.lua makes it. Its own _G, as in the game:
-- the file makes the key data with rawset on _G, and must not make it in the
-- test's globals; data is unset there, not one the tests left in theirs.
local function scriptEnv(opts)
	opts = opts or {}
	local logs = {}
	local fields = {
		ug_require = function(name)
			if name == "::/gui/construction/proposal_strings.script.tl" then
				return { getProposalStrings = function() return { REP } end }
			end
			if opts.mods and opts.mods[name] then return opts.mods[name] end
			if opts.noRequire and name == "road_tunnel_ramp::/road_tunnel_ramp/grade.lua" then return grade end
			if opts.noRequire and name == GROUND_AUTO_NAME then return groundAuto end
			error("module '" .. name .. "' not found")
		end,
		require = (not opts.noRequire) and function(name)
			if name == GROUND_AUTO_NAME then return groundAuto end
			assert(name == "road_tunnel_ramp::/road_tunnel_ramp/grade.lua", "unexpected require " .. name)
			return grade
		end or nil,
		debugPrint = (not opts.silent) and function(m) keepNonDiag(logs, m) end or nil,
		print = (not opts.silent) and print or nil,
		_ = function(k)
			if k == "rtr_grade_label" then return "最大勾配" end
			if k == "rtr_ground_line" then return "地面の勾配: 縦断 {along}、横断 {across}" end
			if k == "rtr_floor_line" then return "トンネル底: 標高 {elevation} m（深さ {depth} m）" end
			return k
		end,
		api = opts.api or fakeApi(function() return 100 end),
	}
	local env = setmetatable({}, {
		__index = function(_, k)
			if fields[k] ~= nil then return fields[k] end
			if opts.silent and (k == "print" or k == "debugPrint") then return nil end
			if opts.noRequire and k == "require" then return nil end
			if k == "data" then return nil end
			return _G[k]
		end,
		__newindex = function(_, k) error("global assignment: " .. tostring(k), 2) end,
	})
	rawset(env, "_G", env)
	return env, logs
end
local function loadProposal(opts)
	local env, logs = scriptEnv(opts)
	local chunk = assert(loadfile(PROPOSAL_FILE))
	setfenv(chunk, env)
	return chunk(), logs, env
end
local H = dofile(root .. "/tests/engine_load.lua")
-- A proposal as the engine hands it to the script: the construction's file
-- and params on its first entity, and its transf (fakeProposal).
local function rampProposal(fileName, params)
	local p = fakeProposal(0, 0, 0)
	local e = p.toAdd_native.at(nil, 1)
	e.fileName = fileName or "road_tunnel_ramp/ramp.con"
	e.construction = { params = params or RAMP_PARAMS }
	p.toAdd_native.at = function(_, i) assert(i == 1); return e end
	return p
end
-- what the engine calls for a ResName: the function of that name in a
-- fresh instance of the file
local function engineCall(res, opts, ...)
	local fn = assert(res:match("@(%w+)$"), res)
	-- the engine reads the table from data(), not from the chunk's return
	local _, logs, env = loadProposal(opts)
	local m = assert(rawget(env, "data"), "function data() not defined")()
	assert(type(m[fn]) == "function", "no " .. fn)
	return m[fn](...), logs
end
local function gradeHookFor()
	-- loadGradeHook's cru gives one fixed action; this one gives the
	-- action the test hands in, read when getActionParams is called.
	local holder = {}
	local logs = {}
	local cru = { getActionParams = function() return { constructionActionParams = holder.action } end }
	local env
	env = setmetatable({
		ug_require = function(name)
			if name == REACT_NAME then return env.fakeReact end
			return cru
		end,
		fakeReact = newFakeReact(),
		require = function(name)
			if name == "road_tunnel_ramp::/gui/rtr_proposal.script.lua" then
				local c = assert(loadfile(PROPOSAL_FILE))
				setfenv(c, env)
				return c()
			end
			if name == "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua" then
				-- a fresh one per hook, in the hook's env (its state starts over)
				local c = assert(loadfile(root .. "/content/road_tunnel_ramp/menu_memory.lua"))
				setfenv(c, env)
				return c()
			end
			if name == GROUND_AUTO_NAME then
				-- kept where a test can read it (rawset: some envs refuse globals)
				rawset(env, "groundAutoLoaded", freshGroundAuto(env))
				return rawget(env, "groundAutoLoaded")
			end
			assert(name == "road_tunnel_ramp::/road_tunnel_ramp/grade.lua", "unexpected require " .. name)
			return grade
		end,
		debugPrint = function(m) keepNonDiag(logs, m) end,
		_ = function(k) return k end,
		api = fakeApi(function() return 100 end),
	}, { __index = function(_, k) if k ~= "data" then return _G[k] end end, __newindex = function(t, k, v)
		-- only data(), which the UI loader reads the file for
		if k ~= "data" then error("global assignment: " .. tostring(k), 2) end
		rawset(t, k, v)
	end })
	rawset(env, "_G", env)
	local chunk = assert(loadfile(root .. "/content/gui/rtr_grade.script.lua"))
	setfenv(chunk, env)
	chunk()
	env.data().prepare({})
	return function(a)
		holder.action = a
		cru.getActionParams()
		return a
	end, logs
end
local function rampAction(script)
	return { getProposalStringsScript = script,
		constructionBuilder = { constructions = { "road_tunnel_ramp/ramp.con" }, params = RAMP_PARAMS } }
end

test("40444 port: no getProposalStringsScript, the Fn is wrapped, no script set", function()
	local hook, logs = gradeHookFor()
	local action = rampAction(nil)
	action.getProposalStringsFn = function() return { REP } end
	hook(action)
	local out = action.getProposalStringsFn(fakeProposal(0, 0, 0), {})
	eq(#out, 4); eq(out[1], REP); eq(out[2], "Max grade: 60.0%") ; eq(out[4], "Tunnel floor: elevation 34.0 m (depth 16 m)")
	eq(action.getProposalStringsScript, nil)
	eq(#logs, 0, tostring(logs[1]))
end)

test("40444 port: a Script field that throws on read falls back to the Fn", function()
	local hook = gradeHookFor()
	local action = setmetatable(rampAction(nil), {
		__index = function(_, k) if k == "getProposalStringsScript" then error("no such field") end end })
	action.getProposalStringsFn = function() return { REP } end
	hook(action)
	eq(action.getProposalStringsFn(fakeProposal(0, 0, 0), {})[2], "Max grade: 60.0%")
end)

test("40456 port: our ResName replaces base's; the script gives base's line, then ours", function()
	local hook, guiLogs = gradeHookFor()
	local action = hook(rampAction(VANILLA))
	eq(action.getProposalStringsScript, OURS)
	-- the Fn is there to measure Auto (on the GUI thread), but adds no line:
	-- with no Fn before, it returns none
	eq(type(action.getProposalStringsFn), "function", "Fn for ground auto")
	local added = action.getProposalStringsFn(rampProposal(), {}, {}, { REP }, {})
	eq(#added, 0, "no line added by the Fn")
	local out, logs = engineCall(OURS, nil, rampProposal(), {})
	eq(#out, 4); eq(out[1], REP); eq(out[2], "最大勾配: 60.0%"); eq(out[3], "地面の勾配: 縦断 0.0%、横断 0.0%"); eq(out[4], "トンネル底: 標高 34.0 m（深さ 16 m）")
	eq(#logs, 0, "a working script logs nothing: " .. tostring(logs[1]))
	eq(#guiLogs, 0, "a working install logs nothing: " .. tostring(guiLogs[1]))
end)

test("40456 port: the median approach is ours too; other constructions get base's line only", function()
	local out = engineCall(OURS, nil, rampProposal("road_tunnel_ramp/median.con"), {})
	eq(#out, 4); eq(out[2], "最大勾配: 60.0%"); eq(out[4], "トンネル底: 標高 34.0 m（深さ 16 m）", "median: floor line")
	out = engineCall(OURS, nil, rampProposal("station/rail/modular.con", {}), {})
	eq(#out, 1); eq(out[1], REP)
	-- the GUI sets the script for the ramp's tools only
	local hook = gradeHookFor()
	local other = hook({ getProposalStringsScript = VANILLA, constructionBuilder = { constructions = { "station/rail/modular.con" }, params = {} } })
	eq(other.getProposalStringsScript, VANILLA)
end)

test("40456 port: the line follows the proposal's params; unreadable params give no line, said once", function()
	local m, logs = loadProposal()
	eq(m.getProposalStrings(rampProposal(nil, { constructOpt56 = 80, constructOpt78 = 16, rtr_curvature = 3 }), {})[2], "最大勾配: 30.0%")
	-- params on the entity itself (the ConstructionEntity scripts build)
	local p = rampProposal()
	local e = p.toAdd_native:at(1)
	e.construction = nil
	e.params = { constructOpt56 = 80, constructOpt78 = 16, rtr_curvature = 3 }
	eq(m.getProposalStrings(p, {})[2], "最大勾配: 30.0%")
	eq(#m.getProposalStrings(rampProposal(nil, {}), {}), 1)
	eq(#m.getProposalStrings(rampProposal(nil, {}), {}), 1)
	local n = 0
	for _, l in ipairs(logs) do if l:find("not readable", 1, true) then n = n + 1 end end
	eq(n, 1)
end)

test("40456 port: grade.lua through ug_require when require is missing; neither: base's lines kept, said once", function()
	local out = engineCall(OURS, { noRequire = true }, rampProposal(), {})
	eq(#out, 4); eq(out[2], "最大勾配: 60.0%")
	local env, logs = scriptEnv({ noRequire = true })
	local chunk = assert(loadfile(PROPOSAL_FILE))
	local outer = setmetatable({}, { __index = function(_, k)
		if k == "ug_require" then
			return function(name)
				if name == "::/gui/construction/proposal_strings.script.tl" then return env.ug_require(name) end
				error("not found " .. name)
			end
		end
		return env[k]
	end, __newindex = function(_, k) error("global assignment: " .. tostring(k), 2) end })
	rawset(outer, "_G", outer)
	setfenv(chunk, outer)
	local m = chunk()
	eq(#m.getProposalStrings(rampProposal(), {}), 1)
	eq(m.getProposalStrings(rampProposal(), {})[1], REP)
	local n = 0
	for _, l in ipairs(logs) do if l:find("cannot load road_tunnel_ramp::/road_tunnel_ramp/grade.lua", 1, true) then n = n + 1 end end
	eq(n, 1)
end)

-- The pier spike e2e of 2026-12-04 logged ERRORs for globals set while the
-- GUI loaded a mod's file; the engine's state logs them too.
test("regression: no global is assigned loading the script, installing or drawing", function()
	local m = loadProposal()
	eq(#m.getProposalStrings(rampProposal(), {}), 4)
	eq(#m.getProposalStringsAfterCht(rampProposal(), {}), 4) -- Cht does not load: its lines are missing, base's and ours are not
	local hook = gradeHookFor()
	local action = hook(rampAction(VANILLA))
	hook(action)
	eq(action.getProposalStringsScript, OURS)
	-- the file itself: data() for the engine, the table returned for ug_require
	local src = H.readFile(PROPOSAL_FILE)
	assert(src:find("\nfunction data%(%)\n\treturn M\nend\n"), "data() gives the table")
	assert(src:find("\nreturn M\n*$"), "the file returns its table")
end)

-- The e2e of 2026-12-04 on 40456: "function data() not defined" for each
-- mod's script, as the file only returned its table.
test("40456 engine load: data() gives the table with base's name and the chains, no global made", function()
	-- data unset, and data = false as base's init.lua leaves it
	for _, preset in ipairs({ { data = nil }, { data = false } }) do
		local ok, t, env, ret = H.engineLoad(PROPOSAL_FILE, preset)
		assert(ok, t)
		eq(type(t.getProposalStrings), "function")
		eq(type(t.getProposalStringsAfterChtHpsNova), "function")
		eq(type(t.scriptFor), "function")
		eq(ret, t, "the chunk returns the same table")
	end
end)

test("regression: the file that only returned its table is refused as the engine refused it", function()
	local ok, err = H.engineLoadSource(H.withoutData(H.readFile(PROPOSAL_FILE)), "before")
	eq(ok, false)
	eq(err, "function data() not defined")
end)

test("regression: data() set by plain assignment where data is unset makes a global", function()
	-- init.lua sets data = false first, so in the game this is the spare
	-- path: it guards a state where data has been cleared
	local src = H.readFile(PROPOSAL_FILE)
	local plain, n = src:gsub("\nif data == nil and type%(rawset%)[^\n]*\n", "\n")
	eq(n, 1, "the rawset line")
	local ok, err = H.engineLoadSource(plain, "plain")
	eq(ok, false)
	assert(tostring(err):find("data", 1, true), err)
end)

test("40456 chain: loading the mod before us leaves the data() there was before", function()
	local m, _, env = loadProposal({ silent = true,
		mods = { [CHT .. ".lua"] = { getProposalStrings = function() return { REP, "標高: 5.0 m" } end } } })
	local own = rawget(env, "data")
	local inner = env.ug_require
	rawset(env, "ug_require", function(name)
		-- the other mod's file sets its own data() as it loads, as ours does
		rawset(env, "data", function() return "theirs" end)
		return inner(name)
	end)
	local out = m.getProposalStringsAfterCht(rampProposal(), {})
	eq(out[2], "標高: 5.0 m")
	eq(rawget(env, "data"), own, "data() put back")
end)

test("40456 GUI: rtr_grade loads the script, then its own data() is the one left, no global made", function()
	local env, created = H.env({ globals = { debugPrint = function() end, _ = function(k) return k end,
		api = fakeApi(function() return 100 end) } })
	local mine
	rawset(env, "require", function(name)
		if name == "road_tunnel_ramp::/road_tunnel_ramp/grade.lua" then return grade end
		eq(name, "road_tunnel_ramp::/gui/rtr_proposal.script.lua")
		local c = assert(loadfile(PROPOSAL_FILE))
		setfenv(c, env)
		mine = c()
		return mine
	end)
	local c = assert(loadfile(root .. "/content/gui/rtr_grade.script.lua"))
	setfenv(c, env)
	local gui = c()
	eq(#created, 0, "created: " .. table.concat(created, ", "))
	local fromData = rawget(env, "data")()
	assert(mine and fromData ~= mine and type(fromData.prepare) == "function", "the react loader gets rtr_grade's table")
	if gui ~= nil then eq(fromData, gui) end
end)

test("40456 family: the four mods load the engine's way and chain in every order", function()
	local here, missing = H.checkFamily(root, "Rtr")
	if #missing > 0 then print("     (skipped: " .. table.concat(missing, ", ") .. " not checked out next to this mod)") end
	assert(#here >= 1)
end)

test("40456 chain: after other mods of the family, their lines first, then ours", function()
	local mods = {
		[CHT .. ".lua"] = { getProposalStrings = function() return { REP, "標高: 5.0 m" } end },
		[HPS .. ".lua"] = { getProposalStringsAfterCht = function() return { REP, "標高: 5.0 m", "Deck altitude: 17.0 m" } end },
	}
	local hook = gradeHookFor()
	local a1 = hook(rampAction(CHT .. "@getProposalStrings"))
	local a2 = hook(rampAction(HPS .. "@getProposalStringsAfterCht"))
	eq(a1.getProposalStringsScript, SELF .. "@getProposalStringsAfterCht")
	eq(a2.getProposalStringsScript, SELF .. "@getProposalStringsAfterChtHps")
	local out = engineCall(a2.getProposalStringsScript, { mods = mods }, rampProposal(), {})
	eq(#out, 6); eq(out[1], REP); eq(out[2], "標高: 5.0 m"); eq(out[3], "Deck altitude: 17.0 m"); eq(out[4], "最大勾配: 60.0%"); eq(out[6], "トンネル底: 標高 34.0 m（深さ 16 m）")
	out = engineCall(a1.getProposalStringsScript, { mods = mods }, rampProposal(), {})
	eq(#out, 5); eq(out[2], "標高: 5.0 m"); eq(out[3], "最大勾配: 60.0%")
end)

test("40456 chain: a mod after us calls our function for the chain before us", function()
	local m = loadProposal({ mods = { [CHT .. ".lua"] = { getProposalStrings = function() return { REP, "標高: 5.0 m" } end } } })
	-- what HPS's block does after "…rtr_proposal.script@getProposalStringsAfterCht"
	local out = m.getProposalStringsAfterCht(rampProposal(), {})
	eq(#out, 5); eq(out[2], "標高: 5.0 m"); eq(out[3], "最大勾配: 60.0%")
	-- the other mods' lines for a construction that is not ours pass through
	out = m.getProposalStringsAfterCht(rampProposal("station/rail/modular.con", {}), {})
	eq(#out, 2); eq(out[2], "標高: 5.0 m")
end)

test("40456 chain names: every chain of the other three, none with us, none twice", function()
	local m = loadProposal()
	local n = 0
	for k, v in pairs(m) do
		if type(v) == "function" and k:find("^getProposalStrings") then
			n = n + 1
			assert(not k:find("Rtr", 1, true), k)
		end
	end
	eq(n, 16) -- 1 + 3 + 3*2 + 3*2*1
	for _, k in ipairs({ "getProposalStrings", "getProposalStringsAfterHps", "getProposalStringsAfterNovaChtHps",
		"getProposalStringsAfterChtNova" }) do
		eq(type(m[k]), "function", k)
	end
	eq(m.getProposalStringsAfterChtCht, nil)
end)

test("40456 family: the four mods and their files, as every mod of the family lists them", function()
	local c = loadProposal().chain
	local want = { Hps = HPS, Cht = CHT, Rtr = SELF, Nova = NOVA }
	local n = 0
	for k, v in pairs(c.FAMILY) do n = n + 1; eq(v, want[k], k) end
	eq(n, 4)
	eq(c.SELF, "Rtr")
	eq(c.BASE .. "@" .. c.FN, VANILLA)
	-- our entry names this file
	eq(root .. "/content/" .. SELF:match("::/(.*)$") .. ".lua", PROPOSAL_FILE)
end)

test("40456 names: unknown, odd and repeated names are left in place", function()
	local S = loadProposal().scriptFor
	for _, prev in ipairs({ "other_mod::/gui/x.script@getProposalStrings", "::/gui/construction/proposal_strings.script@other",
		CHT .. "@getProposalStringsAfterXyz", CHT .. "@getProposalStringsAfterHpsHps", CHT .. "@getProposalStringsAfterCht",
		CHT .. "@getProposalStringsAfterhps", CHT .. "@somethingElse", "", "no at sign", 12 }) do
		eq(S(prev), nil, tostring(prev))
	end
	eq(S(nil), nil)
	-- a chain that holds us already is given back as it is
	local ours = SELF .. "@getProposalStringsAfterCht"
	eq(S(ours), ours)
	eq(S(HPS .. "@getProposalStringsAfterRtr"), HPS .. "@getProposalStringsAfterRtr")
	eq(S(VANILLA), OURS)
	eq(S(NOVA .. "@getProposalStringsAfterCht"), SELF .. "@getProposalStringsAfterChtNova")
end)

test("40456 unknown previous script: left in place, said once", function()
	local hook, logs = gradeHookFor()
	local other = "other_mod::/gui/x.script@getProposalStrings"
	local a = hook(rampAction(other))
	local b = hook(rampAction(other))
	eq(a.getProposalStringsScript, other)
	eq(b.getProposalStringsScript, other)
	eq(#logs, 1)
	assert(logs[1]:find("[road_tunnel_ramp] script other_mod::/gui/x.script@getProposalStrings is not one we can chain after", 1, true), logs[1])
end)

test("40456 twice: the same action again and a second prepare do not stack", function()
	local hook = gradeHookFor()
	local action = hook(rampAction(VANILLA))
	hook(action)
	local again = hook(rampAction(OURS))
	eq(again.getProposalStringsScript, OURS)
	eq(action.getProposalStringsScript, OURS)
	eq(#engineCall(OURS, nil, rampProposal(), {}), 4)
end)

test("40456 setting the script throws: the tool still opens, said once", function()
	local hook, logs = gradeHookFor()
	local mt = {
		__index = function(_, k)
			if k == "getProposalStringsScript" then return VANILLA end
			if k == "constructionBuilder" then return { constructions = { "road_tunnel_ramp/ramp.con" }, params = RAMP_PARAMS } end
		end,
		__newindex = function() error("read-only") end }
	hook(setmetatable({}, mt))
	hook(setmetatable({}, mt))
	-- the ground auto's Fn cannot be set either: its own line, also once
	eq(#logs, 2)
	assert(logs[1]:find("setting the script failed", 1, true), logs[1])
	assert(logs[2]:find("ground auto: ", 1, true), logs[2])
end)

test("40456 failures: a previous script that throws, returns no table or does not load; a terrain that throws", function()
	local m, logs = loadProposal({ mods = { [CHT .. ".lua"] = { getProposalStringsAfterHps = function() error("boom") end } } })
	local out = m.getProposalStringsAfterHpsCht(rampProposal(), {})
	eq(#out, 4); eq(out[1], REP); eq(out[2], "最大勾配: 60.0%")
	eq(#m.getProposalStringsAfterHpsCht(rampProposal(), {}), 4)
	eq(#logs, 1, "said once")
	assert(logs[1]:find("previous lines failed", 1, true), logs[1])
	local m2 = loadProposal({ mods = { [CHT .. ".lua"] = { getProposalStringsAfterHps = function() return "x" end } } })
	eq(#m2.getProposalStringsAfterHpsCht(rampProposal(), {}), 4)
	local m3, logs3 = loadProposal()
	eq(#m3.getProposalStringsAfterHpsCht(rampProposal(), {}), 4)
	eq(#m3.getProposalStringsAfterHpsCht(rampProposal(), {}), 4)
	local said = 0
	for _, l in ipairs(logs3) do
		if l:find("cannot load " .. CHT .. ".lua", 1, true) then said = said + 1 end
	end
	eq(said, 1)
	-- terrain throws: the grade line stays, the ground line goes, said
	-- once; the floor line reads no terrain and stays
	local m4, logs4 = loadProposal({ api = fakeApi(function() error("no terrain") end) })
	out = m4.getProposalStrings(rampProposal(), {})
	eq(#out, 3); eq(out[1], REP); eq(out[2], "最大勾配: 60.0%"); eq(out[3], "トンネル底: 標高 34.0 m（深さ 16 m）")
	m4.getProposalStrings(rampProposal(), {})
	eq(#logs4, 1); assert(logs4[1]:find("ground line failed", 1, true), logs4[1])
	-- a proposal that throws on every read: base's lines are kept
	local m5 = loadProposal()
	local bad = setmetatable({}, { __index = function() error("engine says no") end })
	out = m5.getProposalStrings(bad, {})
	eq(#out, 1); eq(out[1], REP)
	eq(#m5.getProposalStrings(nil, nil), 1)
end)

test("40456 odd proposals: empty, userdata, cyclic, toAdd only: no error", function()
	local m = loadProposal()
	eq(#m.getProposalStrings({ toAdd = {} }, {}), 1)
	local ud = newproxy and newproxy(false) or io.stdout
	eq(#m.getProposalStrings({ toAdd = { ud } }, {}), 1)
	eq(#m.getProposalStrings(ud, {}), 1)
	local cyc = { fileName = "road_tunnel_ramp/ramp.con", construction = { params = RAMP_PARAMS } }; cyc.self = cyc
	-- toAdd only: the entity gives the grade; no transf, so no ground line
	local out = m.getProposalStrings({ toAdd = { cyc } }, {})
	eq(#out, 2); eq(out[2], "最大勾配: 60.0%")
	eq(#m.getProposalStrings({ toAdd = { { fileName = 7, construction = { params = RAMP_PARAMS } } } }, {}), 1)
end)

-- 1.5's floor line (統括 2026-12-11: 「設置時のツールチップに、トンネル側の
-- 高さの行を 1 行追加してください。ramp と median の両方です。」): the
-- tunnel's end, D below the proposal's origin, on both paths.
local function newFormParams(target, depth, extra)
	local p = { constructOpt56 = target, constructOpt78 = depth, rtr_ramp_length = 0 }
	for k, v in pairs(extra or {}) do p[k] = v end
	return p
end
local function withTransf(proposal, transf)
	local e = proposal.toAdd_native:at(1)
	e.transf = transf
	return proposal
end

test("floor line: 1.5's params, depths 13 / 18 / 25, ramp and median, on the 40456 path", function()
	local m, logs = loadProposal()
	for _, case in ipairs({ { 13, "37.0", "13" }, { 18, "32.0", "18" }, { 25, "25.0", "25" } }) do
		for _, file in ipairs({ "road_tunnel_ramp/ramp.con", "road_tunnel_ramp/median.con" }) do
			local out = m.getProposalStrings(rampProposal(file, newFormParams(3, case[1])), {})
			eq(#out, 4, file .. " " .. case[1])
			eq(out[4], "トンネル底: 標高 " .. case[2] .. " m（深さ " .. case[3] .. " m）", file .. " " .. case[1])
		end
	end
	-- the grade line of 1.5's Auto: target 3 (20%) at 18m builds 136m
	local out = m.getProposalStrings(rampProposal(nil, newFormParams(3, 18)), {})
	eq(out[2], "最大勾配: 19.9% (Auto: 136m)", "1.5's Auto names its length")
	-- the shallowest menu depth is built at the tunnel's 12.55m
	out = m.getProposalStrings(rampProposal(nil, newFormParams(3, 10)), {})
	eq(out[4], "トンネル底: 標高 37.5 m（深さ 12.6 m）", "10m -> 12.55m")
	eq(#logs, 0, tostring(logs[1]))
end)

test("floor line: the 40444 Fn path gives it too", function()
	local params = newFormParams(3, 18)
	local cru, logs = loadGradeHook({ "road_tunnel_ramp/ramp.con" }, params)
	local lines = cru.getActionParams().constructionActionParams.getProposalStringsFn(fakeProposal(0, 0, 0), {})
	eq(#lines, 4)
	eq(lines[4], "トンネル底: 標高 32.0 m（深さ 18 m）")
	local cruM = loadGradeHook({ "road_tunnel_ramp/median.con" }, newFormParams(1, 25))
	lines = cruM.getActionParams().constructionActionParams.getProposalStringsFn(fakeProposal(0, 0, 0), {})
	eq(lines[4], "トンネル底: 標高 25.0 m（深さ 25 m）", "median")
	eq(#logs, 0, tostring(logs[1]))
end)

test("floor line: a tilted transf moves the tunnel's end (length + runout along local x)", function()
	local m = loadProposal()
	local L = grade.lengthOf(newFormParams(3, 18))
	local tilt = { 1, 0, 0.01, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 50, 1 }
	local out = m.getProposalStrings(withTransf(rampProposal(nil, newFormParams(3, 18, { rtr_runout = 50 })), tilt), {})
	eq(out[4], string.format("トンネル底: 標高 %.1f m（深さ 18 m）", 50 + (L + 50) * 0.01 - 18))
	-- runout missing: ramp_geometry's 30
	out = m.getProposalStrings(withTransf(rampProposal(nil, newFormParams(3, 18)), tilt), {})
	eq(out[4], string.format("トンネル底: 標高 %.1f m（深さ 18 m）", 50 + (L + 30) * 0.01 - 18))
end)

test("floor line: no origin height, nothing to place, odd proposals: no floor line, no error", function()
	local m, logs = loadProposal()
	-- transf without index 15 (and NaN there): grade and ground lines stay
	local noZ = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0 }
	local out = m.getProposalStrings(withTransf(rampProposal(nil, newFormParams(3, 18)), noZ), {})
	eq(#out, 3, "no floor line without z")
	local nanZ = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0 / 0, 1 }
	eq(#m.getProposalStrings(withTransf(rampProposal(nil, newFormParams(3, 18)), nanZ), {}), 3, "NaN z")
	-- a transf whose reads throw: the ground line reports, the floor line is just missing
	local throwing = setmetatable({}, { __index = function() error("no index") end })
	eq(#m.getProposalStrings(withTransf(rampProposal(nil, newFormParams(3, 18)), throwing), {}), 2, "throwing transf")
	-- unreadable params: none of our lines
	eq(#m.getProposalStrings(rampProposal(nil, {}), {}), 1, "no params")
	-- only 1.5's length key read: still ours
	eq(#m.getProposalStrings(rampProposal(nil, { rtr_ramp_length = 60, constructOpt78 = 18 }), {}), 4, "length key alone")
	for _, l in ipairs(logs) do assert(not l:find("floor line failed", 1, true), l) end
end)

test("40456 no output: neither debugPrint nor print, the lines are still made", function()
	local m = loadProposal({ silent = true })
	local ok, out = pcall(m.getProposalStringsAfterCht, rampProposal(nil, {}), {})
	assert(ok, tostring(out))
	eq(#out, 1); eq(out[1], REP)
	ok, out = pcall(m.getProposalStringsAfterCht, rampProposal(), {})
	assert(ok, tostring(out))
	eq(#out, 4); eq(out[1], REP); eq(out[2], "最大勾配: 60.0%")
end)

------------------------------------------------------------------------
-- Ground slope (rtr_ground_along / rtr_ground_across). Bug: on sloped
-- ground the level walls, coping and lid floated on the downhill side.
------------------------------------------------------------------------

-- The script as it was before the ground slope options, frozen, so 0/0
-- can be compared with what older saves were built with.
local legacy
do
	local saved = data
	data = false
	assert(loadfile(root .. "/tests/fixtures/ramp_before_ground_grade.script.lua"))()
	legacy = data()
	data = saved
end

-- The models without the portal cover and the trench coping (tags
-- portal_top_cover, coping_*; approach_coping_* stay).
local function withoutBand(r)
	local out = {}
	for _, m in ipairs(r.subconstructions[1].models) do
		if m.tag ~= "portal_top_cover" and not m.tag:find("^coping_") then out[#out + 1] = m end
	end
	return out
end

local function deepEq(a, b, path)
	if type(a) ~= type(b) then error(path .. ": type " .. type(a) .. " ~= " .. type(b), 0) end
	if type(a) ~= "table" then
		if a ~= b then error(path .. ": " .. tostring(a) .. " ~= " .. tostring(b), 0) end
		return
	end
	for k, v in pairs(a) do deepEq(v, b[k], path .. "." .. tostring(k)) end
	for k in pairs(b) do
		if a[k] == nil then error(path .. "." .. tostring(k) .. ": missing", 0) end
	end
end

-- The plane and road profile the tests expect, written out independently
-- of the script (cubic profile = the default curvature).
local function expectGround(along, across, approach, ySnap)
	return function(x, y) return along / 100 * (x + approach) - across / 100 * (y - ySnap) end
end
local function roadZ(x, L, D)
	local t = math.max(0, math.min(1, x / L))
	return -D * (3 * t * t - 2 * t * t * t)
end
local function portalXOf(r)
	for _, e in ipairs(r.edgeLists) do
		if e.edgeType == "TUNNEL" then return math.min(e.edges[1][1][1], e.edges[2][1][1]) end
	end
end
local function allFinite(t, path)
	for k, v in pairs(t) do
		if type(v) == "number" then
			assert(v == v and v > -math.huge and v < math.huge, path .. "." .. tostring(k) .. " is " .. tostring(v))
		elseif type(v) == "table" then
			allFinite(v, path .. "." .. tostring(k))
		end
	end
end

test("ground 0/0: edges, models, floor, cover, snap and cost match the build before the option (1.2.2's 2m approach, walls to portalX)", ringToPortal(approachFrom2(withoutDescent(function()
	local cap = defaultCap()
	local cases = {}
	for _, st in ipairs({ 1, 3, 7 }) do
		for _, count in ipairs({ 1, 2, 3 }) do
			for _, L in ipairs({ 40, 72, 100, 200 }) do
				cases[#cases + 1] = { rtr_street = st, rtr_count = count, constructOpt56 = L, constructOpt78 = 16 }
			end
		end
	end
	for c = 1, 5 do cases[#cases + 1] = { rtr_curvature = c, constructOpt78 = 25, constructOpt56 = 46, rtr_approach = 2 } end
	cases[#cases + 1] = { rtr_street = 4, rtr_count = 3, rtr_direction = 2, rtr_side = 2, rtr_approach = 50, constructOpt78 = 13 }
	for i, p in ipairs(cases) do
		local old = legacy.updateFn(cap, oldKeys(p))
		for _, extra in ipairs({ {}, { rtr_ground_along = 0, rtr_ground_across = 0 } }) do
			local q = {}
			for k, v in pairs(p) do q[k] = v end
			for k, v in pairs(extra) do q[k] = v end
			local new = asBefore(script.updateFn(cap, kept(q)), old)
			local tag = "case " .. i
			deepEq(new.edgeLists, old.edgeLists, tag .. " edges")
			-- (the cover and the trench coping were narrowed to one band on
			-- 2026-11-23: "lidwidth" checks them against the build before)
			deepEq(withoutBand(new), withoutBand(old), tag .. " models")
			deepEq(new.snapPoint, old.snapPoint, tag .. " snap")
			eq(new.cost, old.cost, tag .. " cost")
			local nl, ol = new.subconstructions[1].terrainAlignmentLists, old.subconstructions[1].terrainAlignmentLists
			deepEq(nl[1], ol[1], tag .. " floor")
			eq(#nl, 4, tag .. ": no approach face on level ground")
			-- Shoulders on level ground stay at z = 0 (only wider / longer).
			for _, f in ipairs(nl[2].faces) do
				for _, v in ipairs(f) do eq(v[3], 0, tag .. " shoulder z") end
			end
		end
	end
end))))

-- along/across cases: uphill + right side high, downhill + left side high.
local slopeCases = {
	{ along = 8, across = 5 },
	{ along = -2, across = -4 },  -- downhill the ramp still gets under
	{ along = -3, across = -7 },  -- just too steep: plane lifted ~0.15m at the lid
	{ along = -8, across = 3 },   -- much too steep: embankment up to the lid
	{ along = 0, across = 12 },
	{ along = 15, across = 0 },
}

-- The lift the script applied (lid bottom over the plane), and the
-- surface the walls, coping and shoulders follow: the plane ramped up by
-- the lift from the trench start to the front of the cover margin, never
-- below the road.
local function liftOf(r, g)
	local lid = modelsByTagPrefix(oneBox(r), "portal_top_cover")[1].transf
	return lid[15] - (g(lid[13], 0) - 0.3)
end
local function expectSurface(r, g, D)
	local lift, px = liftOf(r, g), portalXOf(r)
	return function(x, y)
		return math.max(g(x, y) + lift * math.max(0, math.min(1, x / (px - 6.25))), roadZ(x, 100, D or 16))
	end
end

test("ground: wall tops follow the plane on both sides and at both ends of every segment", withoutDescent(function()
	for _, sc in ipairs(slopeCases) do
		local r = oneBox(script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = sc.along, rtr_ground_across = sc.across })))
		local g = expectGround(sc.along, sc.across, 20, 0)
		local sf = expectSurface(r, g)
		if sc.along >= -2 then near(liftOf(r, g), 0, 1e-9, "no lift while the ramp gets under the ground") end
		for _, side in ipairs({ -1, 1 }) do
			local walls = modelsByTagPrefix(r, "wall_" .. side .. "_")
			assert(#walls >= 2, "wall segments on side " .. side)
			for j, m in ipairs(walls) do
				local t = m.transf
				local xa, xb, y = t[13], t[13] + t[1], t[14]
				near(y, side * 9, 1e-9, "wall line")
				local topA = t[15] + t[11]
				local topB = topA + t[3]
				local tag = string.format("along %d across %d side %d seg %d", sc.along, sc.across, side, j)
				near(topA, sf(xa, y) + 0.3, 1e-9, tag .. " top at start")
				near(topB, sf(xb, y) + 0.3, 1e-9, tag .. " top at end")
				-- Both base corners stay 1.5m under the road.
				local lowRoad = math.min(roadZ(xa, 100, 16), roadZ(xb, 100, 16))
				assert(t[15] <= lowRoad - 1.5 + 1e-9, tag .. " base at start above road - 1.5")
				assert(t[15] + t[3] <= lowRoad - 1.5 + 1e-9, tag .. " base at end above road - 1.5")
				assert(t[11] > 0, tag .. " positive height")
			end
			-- Where the ground is above the road the top is exactly ground + 0.3
			-- (the far end of the trench, near the portal).
			local last = walls[#walls].transf
			near(last[15] + last[11] + last[3], g(last[13] + last[1], last[14]) + liftOf(r, g) + 0.3, 1e-9, "last segment on the (lifted) plane")
		end
	end
end))

test("ground: walls and shoulders run on along the approach to the snap point without a step", withoutDescent(function()
	for _, sc in ipairs(slopeCases) do
		local r = oneBox(script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = sc.along, rtr_ground_across = sc.across })))
		local g = expectGround(sc.along, sc.across, 20, 0)
		local tag = string.format("along %d across %d", sc.along, sc.across)
		for _, side in ipairs({ -1, 1 }) do
			local aw = modelsByTagPrefix(r, "approach_wall_" .. side .. "_")
			eq(#aw, 5, tag .. ": 20m approach in 4m wall segments")
			near(aw[1].transf[13], -20, 1e-9, tag .. " approach wall starts at the snap point")
			near(aw[1].transf[15] + aw[1].transf[11], math.max(g(-20, side * 9), 0) + 0.3, 1e-9, tag .. " top at the snap end")
			local last, first = aw[#aw].transf, modelsByTagPrefix(r, "wall_" .. side .. "_")[1].transf
			near(last[13] + last[1], first[13], 1e-9, tag .. " approach wall meets the trench wall")
			near(last[15] + last[11] + last[3], first[15] + first[11], 1e-9, tag .. " no step in the wall top at x = 0")
			for k = 1, #aw - 1 do
				local a, b = aw[k].transf, aw[k + 1].transf
				near(a[15] + a[11] + a[3], b[15] + b[11], 1e-9, tag .. " approach wall tops continuous")
				assert(a[15] <= -1.5 + 1e-9 and a[15] + a[3] <= -1.5 + 1e-9, tag .. " approach wall base under the road")
			end
			eq(#modelsByTagPrefix(r, "approach_coping_" .. side .. "_"), 5, tag .. " approach coping")
		end
		-- Shoulder heights where the approach strips meet the trench strips.
		local atZero = {}
		for _, f in ipairs(r.subconstructions[1].terrainAlignmentLists[2].faces) do
			for _, v in ipairs(f) do
				if math.abs(v[1]) < 1e-9 then
					local key = string.format("%.6f", v[2])
					if atZero[key] then near(atZero[key], v[3], 1e-9, tag .. " shoulder step at x = 0, y = " .. key) end
					atZero[key] = v[3]
				end
			end
		end
		assert(atZero[string.format("%.6f", 9.65)], tag .. ": shoulders meet at x = 0")
	end
	local flat = script.updateFn(defaultCap(), defaultParams())
	eq(#modelsByTagPrefix(flat, "approach_"), 0, "level ground: no approach walls (the old layout)")
end))

-- Every cover length's ends (rtr_cover_length): the slider's shortest
-- (LID_MIN), the initial 18m and the longest.
test("ground: steep downhill keeps the lid and the ground under it out of the tunnel", withoutDescent(function()
	for _, C in ipairs({ rampGeo.LID_MIN, 18, 24 }) do
	for _, D in ipairs({ 13, 16, 25 }) do
		for _, along in ipairs({ -4, -6, -10, -20 }) do
			for _, across in ipairs({ -10, 0, 10 }) do
				local r = oneBox(script.updateFn(defaultCap(), defaultParams({ constructOpt78 = D, rtr_ground_along = along, rtr_ground_across = across, rtr_cover_length = C })))
				local px = portalXOf(r)
				local function roofAt(x) return roadZ(x, 100, D) + 10.55 end
				local tag = string.format("cover %d D %d along %d across %d", C, D, along, across)
				local lid = modelsByTagPrefix(oneBox(r), "portal_top_cover")[1].transf
				near(lid[1], C, 1e-9, tag .. " lid length")
				local tilt = lid[7] / lid[6]
				for _, u in ipairs({ 6 / C, 1 }) do      -- the portal and the far end
					for _, y in ipairs({ -11.4, 11.4 }) do
						local bottom = lid[15] + lid[3] * u + tilt * y
						local roof = roofAt(px - 6 + C * u)
						assert(bottom >= roof + 0.15 - 1e-9, tag .. string.format(" lid bottom %.2f under roof %.2f", bottom, roof))
					end
				end
				-- The walls rise with the lid: at the portal the wall top is
				-- 0.6m over the lid bottom, as on level ground (no gap).
				-- Since 2026-12-12 the walls end at the portal ring's face
				-- (PORTAL_RING, 2.15m before it) and the cap over the ring
				-- carries the wall's top on to the portal.
				local g = expectGround(along, across, 20, 0)
				local sf = expectSurface(r, g, D)
				for _, side in ipairs({ -1, 1 }) do
					local ws = modelsByTagPrefix(r, "wall_" .. side .. "_")
					near(ws[#ws].transf[13] + ws[#ws].transf[1], px - 2.15, 1e-9, tag .. " last wall ends at the ring's face")
					local caps = modelsByTagPrefix(r, "portal_cap_wall_" .. side .. "_")
					eq(#caps, 1, tag .. " one cap")
					local w = caps[1].transf
					near(w[13], px - 2.15, 1e-9, tag .. " the cap starts where the wall ends")
					near(w[13] + w[1], px, 1e-9, tag .. " the cap ends at the portal")
					local wallTop = w[15] + w[11] + w[3]
					local lidBottom = lid[15] + lid[3] * 6 / C + tilt * side * 9
					near(wallTop - lidBottom, 0.6, 1e-9, tag .. " wall top vs lid bottom at the portal")
				end
				-- Shoulders meet without a step at the front of the lid area.
				local lists = r.subconstructions[1].terrainAlignmentLists
				local front = {}
				for _, f in ipairs(lists[2].faces) do
					for _, v in ipairs(f) do
						if math.abs(v[1] - (px - 6.25)) < 1e-9 and math.abs(math.abs(v[2]) - 16) < 1e-9 then
							front[#front + 1] = v
						end
					end
				end
				assert(#front >= 4, tag .. " shoulder vertices at the front of the lid area")
				for _, v in ipairs(front) do near(v[3], sf(v[1], v[2]), 1e-9, tag .. " no shoulder step at the lid front") end
				for _, li in ipairs({ 3, 4 }) do
					for _, f in ipairs(lists[li].faces) do
						for _, v in ipairs(f) do
							if v[1] >= px - 1e-9 then
								-- (level ground at 13m depth already sits 0.05m in)
								local roofHere = roadZ(v[1], 100, D) + 10.55
								assert(v[3] >= roofHere - 0.1, tag .. " list " .. li .. " face cuts into the tunnel")
							end
						end
					end
				end
			end
		end
	end
	end
end))

test("ground: walls start at the road with no step (downhill keeps them at road + 0.3)", withoutDescent(function()
	for _, sc in ipairs(slopeCases) do
		local r = oneBox(script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = sc.along, rtr_ground_across = sc.across })))
		local g = expectGround(sc.along, sc.across, 20, 0)
		for _, side in ipairs({ -1, 1 }) do
			local first = modelsByTagPrefix(r, "wall_" .. side .. "_")[1].transf
			eq(first[13], 0, "wall starts at the trench start x = 0")
			local top = first[15] + first[11]
			near(top, math.max(g(0, side * 9), 0) + 0.3, 1e-9, "start top")
			assert(top >= 0.3 - 1e-9, "wall top never below road + 0.3 at the start")
		end
	end
end))

test("ground: coping follows the plane along and across", function()
	local r = script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = 8, rtr_ground_across = 5 }))
	local g = expectGround(8, 5, 20, 0)
	for _, side in ipairs({ -1, 1 }) do
		local copings = modelsByTagPrefix(r, "coping_" .. side .. "_")
		for _, m in ipairs({ copings[1], copings[#copings] }) do
			local t = m.transf
			local xa, xb, y = t[13], t[13] + t[1], t[14]
			-- Uphill: the ground is above the road everywhere along the trench.
			near(t[15], g(xa, y) + 0.28, 1e-9, "coping bottom at start")
			near(t[15] + t[3], g(xb, y) + 0.28, 1e-9, "coping bottom at end")
			-- tilt = transf[7] / transf[6] (both scaled by width / 0.45);
			-- across +5% = right side (-y) higher = falls toward +y.
			near(t[7] / t[6], -0.05, 1e-9, "coping cross tilt")
		end
	end
end)

test("ground: the portal lid lies on the plane", function()
	for _, C in ipairs({ rampGeo.LID_MIN, 13, 18, 24 }) do
	for _, sc in ipairs(slopeCases) do
		local r = oneBox(script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = sc.along, rtr_ground_across = sc.across, rtr_cover_length = C })))
		local g = expectGround(sc.along, sc.across, 20, 0)
		local lid = modelsByTagPrefix(oneBox(r), "portal_top_cover")[1].transf
		local px = portalXOf(r)
		near(lid[13], px - 6, 1e-9, "lid starts 6m before the portal")
		near(lid[1], C, 1e-9, "lid length")
		-- Parallel to the plane; lifted only where downhill ground would
		-- take it into the tunnel (see the steep downhill test), never on
		-- uphill or level ground.
		local lift = lid[15] - (g(px - 6, 0) - 0.3)
		assert(lift >= -1e-9, "lid never below the plane")
		if sc.along >= 0 then near(lift, 0, 1e-9, "uphill / cross only: lid on the plane") end
		near(lid[3], g(px - 6 + C, 0) - g(px - 6, 0), 1e-9, "lid rise follows the plane")
		near(lid[7] / lid[6], -sc.across / 100, 1e-9, "lid cross tilt")
	end
	end
end)

test("ground: shoulder, cover and lid-support faces follow the plane", function()
	for _, sc in ipairs(slopeCases) do
		local r = script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = sc.along, rtr_ground_across = sc.across }))
		local g = expectGround(sc.along, sc.across, 20, 0)
		local lists = r.subconstructions[1].terrainAlignmentLists
		local px = portalXOf(r)
		local lift = liftOf(r, g)
		local sf = expectSurface(r, g)
		for _, f in ipairs(lists[2].faces) do
			local x0 = math.min(f[1][1], f[2][1], f[3][1], f[4][1])
			for _, v in ipairs(f) do
				local want = sf(v[1], v[2])
				-- beside and past the lid the shoulders sit at least at the lid
				if x0 >= px - 6.25 - 1e-9 then want = math.max(want, g(v[1], v[2]) + lift) end
				near(v[3], want, 1e-9, "shoulder vertex on the surface")
			end
		end
		for _, li in ipairs({ 3, 4 }) do
			for _, f in ipairs(lists[li].faces) do
				for _, v in ipairs(f) do near(v[3], g(v[1], v[2]) + lift - 0.55, 1e-9, "list " .. li .. " vertex under the lid") end
			end
		end
		eq(lists[5].type, "EQUAL", "sloped: approach face")
		for _, v in ipairs(lists[5].faces[1]) do
			eq(v[3], -0.25, "approach face at the trench floor level under the level street")
			assert(v[1] >= -20 and v[1] <= 0, "approach face spans the approach")
		end
	end
end)

test("ground: shoulders widen, run past the lid and keep out of the lid area; lid support skips the trench mouth", withoutDescent(function()
	for _, C in ipairs({ rampGeo.LID_MIN, 18, 24 }) do
	local r = script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = 5, rtr_cover_length = C }))
	local lists = r.subconstructions[1].terrainAlignmentLists
	local sh = lists[2]
	eq(sh.slopeLow, 0.45, "gentle fill banks")
	eq(sh.slopeHigh, 1, "1:1 cut banks")
	local px = portalXOf(r)
	local coverA, coverB, lidEdge, floorOuter = px - 6.25, px - 6 + C + 0.25, 9 + 2.4 + 0.25, 9 + 0.4
	local maxX, maxY = -math.huge, 0
	local function bbox(f)
		local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
		for _, v in ipairs(f) do
			x0, x1 = math.min(x0, v[1]), math.max(x1, v[1])
			y0, y1 = math.min(y0, v[2]), math.max(y1, v[2])
		end
		return x0, x1, y0, y1
	end
	local function overlaps(f, ax0, ax1, ay0, ay1)
		local x0, x1, y0, y1 = bbox(f)
		return x0 < ax1 - 1e-9 and x1 > ax0 + 1e-9 and y0 < ay1 - 1e-9 and y1 > ay0 + 1e-9
	end
	for _, f in ipairs(sh.faces) do
		local x0, x1, y0, y1 = bbox(f)
		maxX, maxY = math.max(maxX, x1), math.max(maxY, math.abs(y0), math.abs(y1))
		assert(not overlaps(f, coverA, coverB, -lidEdge, lidEdge), "shoulder overlaps the lid area")
		-- counter-clockwise seen from above
		local area = 0
		for k = 1, #f do
			local a, b = f[k], f[k % #f + 1]
			area = area + a[1] * b[2] - b[1] * a[2]
		end
		assert(area > 0, "shoulder face must be counter-clockwise")
	end
	assert(maxX > coverB, "shoulders run on past the lid end")
	near(maxY, 9 + 7, 1e-9, "shoulders reach outer + 7")
	for _, f in ipairs(lists[4].faces) do
		assert(not overlaps(f, coverA, px, -floorOuter, floorOuter), "lid support would fill the trench mouth")
	end
	end
end))

test("ground: the portal search measures the cover from the plane (lower edge of the lid)", function()
	local flat = portalXOf(script.updateFn(defaultCap(), defaultParams()))
	local function check(along, across)
		local r = script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = along, rtr_ground_across = across }))
		local px = portalXOf(r)
		local g = expectGround(along, across, 20, 0)
		local cover = math.min(g(px, -11.65), g(px, 11.65)) - roadZ(px, 100, 16)
		near(cover, 11.55, 1e-6, string.format("cover at the portal (along %d, across %d)", along, across))
		return px
	end
	assert(check(5, 0) < flat - 1, "uphill reaches the cover sooner")
	assert(check(-3, 0) > flat + 1, "downhill pushes the portal on")
	assert(check(0, 10) > flat + 0.5, "a cross slope measures the low side")
	near(check(0, 10), check(0, -10), 1e-9, "cross slope is symmetric for a centred street")
end)

test("ground: the street stays level with the snapped road on a slope", function()
	local flat = script.updateFn(defaultCap(), defaultParams())
	local r = script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = 10, rtr_ground_across = -8 }))
	deepEq(r.snapPoint, flat.snapPoint, "snap point")
	deepEq(r.edgeLists[1], flat.edgeLists[1], "approach edge")
	for _, e in ipairs(r.edgeLists) do
		for _, n in ipairs(e.edges) do
			local x = n[1][1]
			if x <= 100 then near(n[1][3], roadZ(x, 100, 16), 1e-9, "road profile unchanged at x=" .. x) end
		end
	end
end)

test("ground: the plane is anchored at the snap point (parallel one-way lanes)", function()
	-- Two-lane highway x3, right-hand, into tunnel: ys = {-20, 0, 20}, the
	-- snapping carriageway is ys[1] = -20 (see the one-way tests).
	local p = defaultParams({ rtr_street = 4, rtr_count = 3, rtr_ground_across = 10, rtr_ground_along = 4 })
	local r = script.updateFn(defaultCap(), p)
	local ySnap = r.snapPoint.transf[14]
	eq(ySnap, -20, "snapping carriageway")
	local g = expectGround(4, 10, 20, ySnap)
	local outer = 20 + 9 + 1
	local px = portalXOf(r)
	near(math.min(g(px, -outer - 2.65), g(px, outer + 2.65)) - roadZ(px, 100, 16), 11.55, 1e-6, "cover from the snap-anchored plane")
	local lid = modelsByTagPrefix(oneBox(r), "portal_top_cover")[1].transf
	near(lid[15], g(px - 6, 0) - 0.3, 1e-9, "lid on the snap-anchored plane")
end)

test("ground: extreme, out-of-range and odd values stay finite and clamp", function()
	local cap = defaultCap()
	for _, along in ipairs({ -20, -12, 20 }) do
		for _, across in ipairs({ -20, 20 }) do
			for _, approach in ipairs({ 2, 50 }) do
				for _, L in ipairs({ 40, 100 }) do
					local r = script.updateFn(cap, defaultParams({ rtr_ground_along = along, rtr_ground_across = across,
						rtr_approach = approach, constructOpt56 = L, rtr_street = 7, rtr_count = 3 }))
					allFinite(r, string.format("a%d c%d ap%d L%d", along, across, approach, L))
					assert(#modelsByTagPrefix(r, "wall_1_") >= 1, "walls present")
					local lid = modelsByTagPrefix(oneBox(r), "portal_top_cover")[1].transf
					assert(lid[13] >= 2 - 1e-9, "lid stays on the ramp side of x = 0 (portal >= 8m)")
				end
			end
		end
	end
	-- Steep uphill gives the cover at once: the portal holds at 8m.
	-- (20% over the 50m approach = 10m, plus 25m deep over 40m: cover
	-- 11.55m is reached ~5m in.)
	local up = script.updateFn(cap, defaultParams({ rtr_ground_along = 20, rtr_approach = 50, constructOpt56 = 40, constructOpt78 = 25 }))
	near(modelsByTagPrefix(oneBox(up), "portal_top_cover")[1].transf[13], 2, 1e-9, "minimum open trench")
	-- Steep downhill never gets deep enough: the portal sits at the foot,
	-- so the whole descent is open and only the runout is tunnel.
	local down = script.updateFn(cap, defaultParams({ rtr_ground_along = -20 }))
	eq(portalXOf(down), 100, "portal at the ramp foot")
	-- Clamp and fallbacks.
	local function same(a, b, what)
		deepEq(script.updateFn(cap, defaultParams(a)), script.updateFn(cap, defaultParams(b)), what)
	end
	same({ rtr_ground_along = 300, rtr_ground_across = -300 }, { rtr_ground_along = 20, rtr_ground_across = -20 }, "clamped to +-20")
	same({ rtr_ground_along = "x", rtr_ground_across = 0 / 0 }, {}, "non-numbers fall back to 0")
end)

test("contract: ground slope sliders run -20..+20% in 1% steps, then Auto; Auto is the initial setting", function()
	for _, file in ipairs({ "ramp.con.lua", "median.con.lua" }) do
		data = false
		assert(loadfile(root .. "/content/road_tunnel_ramp/" .. file))()
		local byKey = {}
		for _, param in ipairs(data().params) do byKey[param.key] = param end
		for _, key in ipairs({ "rtr_ground_along", "rtr_ground_across" }) do
			local what = file .. " " .. key
			local prm = assert(byKey[key], what .. " missing")
			eq(prm.uiType, "Slider", what .. " ui")
			eq(#prm.numbers, 42, what .. " options")
			eq(#prm.values, #prm.numbers, what .. " labels")
			for i = 1, 41 do eq(prm.numbers[i], i - 21, what .. " option " .. i) end
			eq(prm.values[1], "-20%", what .. " first label")
			eq(prm.values[41], "+20%", what .. " last slope label")
			-- Auto last, on ground_auto's number; P past +20% reaches it
			eq(prm.numbers[42], groundAuto.AUTO, what .. " Auto's number")
			eq(prm.values[42], "rtr_ground_auto", what .. " Auto's label")
			-- Auto initially (the user, 2026-12-11): it measures at the
			-- proposal's transf, the snapped spot and heading
			eq(prm.defaultIndex, 42, what .. " initial setting index")
			eq(prm.numbers[prm.defaultIndex], groundAuto.AUTO, what .. " initial setting Auto")
			eq(prm.values[prm.defaultIndex], "rtr_ground_auto", what .. " initial label")
			eq(groundAuto.isAuto(prm.numbers[prm.defaultIndex]), true, what .. " initial setting is Auto")
			eq(groundAuto.slopeOf({ [key] = prm.numbers[prm.defaultIndex] }, key), 0, what .. " initial, unmeasured = level")
			-- unmeasured Auto builds level ground too
			eq(groundAuto.slopeOf({ [key] = prm.numbers[42] }, key), 0, what .. " Auto unmeasured = level")
			-- the slider's nearest option for any measured slope is Auto
			for _, slope in ipairs({ -20, -0.1, 0, 7.3, 20 }) do
				local v, best, bestD = groundAuto.encode(slope), nil, nil
				for i, n in ipairs(prm.numbers) do
					local d = math.abs(n - v)
					if bestD == nil or d < bestD then best, bestD = i, d end
				end
				eq(best, 42, what .. " nearest option for " .. slope)
			end
		end
	end
end)

test("grade: fitGround recovers a plane in the build-menu sign convention", function()
	local p = { constructOpt56 = 60, rtr_approach = 10 }
	local pts = grade.groundSamples(p)
	eq(#pts, 27, "9 x 3 samples")
	near(pts[1][1], -10, 1e-9, "samples start at the snap end")
	near(pts[#pts][1], 60, 1e-9, "samples end at the ramp foot")
	local zs = {}
	for i, pt in ipairs(pts) do zs[i] = 37 + 0.04 * pt[1] - 0.03 * pt[2] end
	local along, across = grade.fitGround(pts, zs)
	near(along, 4, 1e-9, "along")
	near(across, 3, 1e-9, "across: -y higher = right side higher = positive")
	eq(grade.fitGround({ { 0, 0 }, { 1, 0 }, { 2, 0 } }, { 0, 1, 2 }), nil, "collinear points")
	zs[5] = 0 / 0
	eq(grade.fitGround(pts, zs), nil, "NaN height")
	eq(grade.formatGroundLine("A {along} / C {across}", 3.04, -12.36), "A +3.0% / C -12.4%", "format")
	eq(grade.formatGroundLine("A {along} / C {across}", -0.01, 0.02), "A 0.0% / C 0.0%", "no -0.0%")
end)

test("grade hook: ground line reads the terrain through the placement transf and matches the script's plane", function()
	-- Build the world terrain from the script's own plane (anchored at
	-- the snap point), placed rotated, and check the line reads back the
	-- slope values that make the script fit that terrain.
	local along, across, approach = 6, -4, 20
	local ox, oy, ang = 1000, -500, math.rad(130)
	local c, s = math.cos(ang), math.sin(ang)
	local g = expectGround(along, across, approach, 0)
	local function worldHeight(wx, wy)
		local dx, dy = wx - ox, wy - oy
		local x, y = dx * c + dy * s, -dx * s + dy * c  -- back to local
		return 200 + g(x, y)
	end
	local params = { constructOpt56 = 100, constructOpt78 = 16, rtr_curvature = 3, rtr_approach = approach }
	local cru, logs = loadGradeHook({ "road_tunnel_ramp/ramp.con" }, params, fakeApi(worldHeight))
	local lines = cru.getActionParams().constructionActionParams.getProposalStringsFn(fakeProposal(ox, oy, ang), {})
	eq(lines[3], "地面の勾配: 縦断 +6.0%、横断 -4.0%", "measured line")
	eq(#logs, 0, "silent on success")
end)

test("grade hook: unreadable placement skips only the ground line and logs once", function()
	local params = { constructOpt56 = 40, constructOpt78 = 16, rtr_curvature = 3 }
	local cru, logs = loadGradeHook({ "road_tunnel_ramp/ramp.con" }, params)
	local action = cru.getActionParams().constructionActionParams
	for _ = 1, 3 do
		local lines = action.getProposalStringsFn({}, {})
		eq(#lines, 2, "base + max grade only")
		eq(lines[2], "最大勾配: 60.0%", "max grade still shown")
	end
	-- once for the line, once for Auto (it measures the same transf)
	eq(#logs, 2, "one log line each")
	-- Auto's Fn measures before the line is made
	assert(logs[2]:find("transf not readable", 1, true), logs[2])
	assert(logs[1]:find("ground auto: no measurement from the proposal: notransf", 1, true), logs[1])
	-- An empty proposal (nothing under the cursor yet) is not a failure.
	local cru3, logs3 = loadGradeHook({ "road_tunnel_ramp/ramp.con" }, params)
	local empty = { toAdd_native = { size = function() return 0 end, at = function() error("empty") end } }
	eq(#cru3.getActionParams().constructionActionParams.getProposalStringsFn(empty, {}), 2, "no ground line")
	eq(#logs3, 0, "empty proposal stays silent")
	-- A throwing terrain read is caught the same way.
	local cru2, logs2 = loadGradeHook({ "road_tunnel_ramp/ramp.con" }, params, fakeApi(function() error("boom") end))
	local a2 = cru2.getActionParams().constructionActionParams
	eq(#a2.getProposalStringsFn(fakeProposal(0, 0, 0), {}), 3, "no ground line when the read throws (the floor line reads no terrain)")
	a2.getProposalStringsFn(fakeProposal(0, 0, 0), {})
	eq(#logs2, 2, "logged once each")
	assert(logs2[2]:find("ground line failed", 1, true), logs2[2])
	assert(logs2[1]:find("ground auto: no measurement from the proposal: height failed", 1, true), logs2[1])
end)

------------------------------------------------------------------------
-- The data() of another content file (a con file's or a script's).
------------------------------------------------------------------------
local function loadData(path)
	local saved = data
	data = false
	assert(loadfile(root .. path))()
	local d = data()
	data = saved
	return d
end

------------------------------------------------------------------------
-- Median tunnel approach, rebuilt as a set (2026-11-24; user: 「1. 作り
-- 直してください」): the full-width ramp's body for a two-lane centre
-- (ramp_geometry.lua), a one-way side street either side, handed over
-- (median_geometry.lua). No script joins them: the player lays the fork and
-- the merge (2026-11-24).
------------------------------------------------------------------------
-- Lane list of a template of this mod from its resource name.
local function templateOf(ref)
	local path = ref:match("^road_tunnel_ramp::(/.*)$")
	assert(path, "not a road_tunnel_ramp resource: " .. tostring(ref))
	return loadData("/content" .. path .. ".lua")
end
local function laneWidth(t)
	local w = 0
	for _, lane in ipairs(t.laneConfigs) do w = w + lane.width end
	return w
end
local function hasMode(lane, mode)
	for _, m in ipairs(lane.transportModes) do if m == mode then return true end end
	return false
end

local medianSpec = loadData("/content/road_tunnel_ramp/median.con.lua")
local medianCap = medianSpec.updateScript.params
local median = loadData("/content/road_tunnel_ramp/median.script.lua")
local medianGeo = require "road_tunnel_ramp::/road_tunnel_ramp/median_geometry.lua"
local medianParam = {}
for _, prm in ipairs(medianSpec.params) do medianParam[prm.key] = prm end

-- Exact comparison of two values made of tables, strings, numbers and
-- booleans; the path of the first difference.
local function sameValue(a, b, path)
	path = path or "r"
	if type(a) ~= type(b) then return false, path .. ": " .. type(a) .. " vs " .. type(b) end
	if type(a) ~= "table" then
		if a ~= b then return false, path .. ": " .. tostring(a) .. " vs " .. tostring(b) end
		return true
	end
	for k, v in pairs(a) do
		local ok, why = sameValue(v, b[k], path .. "." .. tostring(k))
		if not ok then return false, why end
	end
	for k in pairs(b) do
		if a[k] == nil then return false, path .. "." .. tostring(k) .. ": missing on the left" end
	end
	return true
end
local function copy(t)
	if type(t) ~= "table" then return t end
	local o = {}
	for k, v in pairs(t) do o[k] = copy(v) end
	return o
end
local function with(p, extra)
	local q = copy(p or {})
	for k, v in pairs(extra or {}) do q[k] = v end
	return q
end
-- The median's result split into the side streets (their template is a
-- side one) and the rest.
local SIDE_REFS = {}
for _, e in pairs(medianGeo.ENTRIES) do
	SIDE_REFS[e.side.right] = true
	SIDE_REFS[e.side.left] = true
end
-- The median's result split into the body, its side streets and the
-- ground held under them (the last terrain list, median_geometry.build
-- appends it after the body's).
local function splitSides(r)
	local body, sides = copy(r), {}
	body.edgeLists = {}
	for _, e in ipairs(r.edgeLists) do
		if SIDE_REFS[e.params.type] then sides[#sides + 1] = e else body.edgeLists[#body.edgeLists + 1] = copy(e) end
	end
	local lists = body.subconstructions[1].terrainAlignmentLists
	local ground = table.remove(lists)
	return body, sides, ground
end
local function sideAt(sides, ySign)
	for _, e in ipairs(sides) do
		if (e.edges[1][1][2] > 0) == (ySign > 0) then return e end
	end
end

-- Settings the body comparison sweeps (each also with the thick wall).
local bodyCases = {
	{},
	{ constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5 },
	{ constructOpt56 = 70, constructOpt78 = 13, rtr_curvature = 1, rtr_approach = 2 },
	{ rtr_approach = 50, rtr_curvature = 4 },
	{ rtr_ground_along = 6, rtr_ground_across = -4 },
	{ rtr_ground_along = -12, rtr_ground_across = 5, constructOpt56 = 60 },
	{ rtr_ground_along = 20, rtr_ground_across = 20 },
	{ rtr_direction = 2, rtr_side = 2 },
	{ rtr_car_only_variant = 2 },
	{ rtr_car_only_variant = 3, rtr_ground_along = 3 },
}

test("median: con offers grade target, depth, direction in the bottom bar, then entry, centre, tram, catenary, slopes, length, approach, side extension, stub, cover, wall, side, nothing else", function()
	local keys = {}
	for _, prm in ipairs(medianSpec.params) do keys[#keys + 1] = prm.key end
	-- bottom bar first, then the settings window (which is which: the menu
	-- layout test below)
	eq(table.concat(keys, " "), "constructOpt56 constructOpt78 rtr_direction "
		.. "rtr_median_entry rtr_street rtr_tram rtr_tram_wire rtr_ground_along rtr_ground_across "
		.. "rtr_ramp_length rtr_approach rtr_median_side_extend rtr_runout rtr_cover_length rtr_wall rtr_side", "menu keys")
	local function pick(prm) return prm.numbers[prm.defaultIndex] end
	eq(table.concat(medianParam.rtr_median_entry.numbers, ","), "2,4,6", "entries")
	eq(pick(medianParam.rtr_median_entry), 4, "entry 4 initially")
	eq(table.concat(medianParam.rtr_street.numbers, ","), "1,2,3,8", "centres: the ramp's two-lane entries")
	eq(pick(medianParam.rtr_street), 8, "cars-only initially")
	eq(table.concat(medianParam.rtr_wall.numbers, ","), "1,2", "walls")
	eq(pick(medianParam.rtr_wall), 1, "1.5m initially")
	-- labels and the street behind each number are the full-width ramp's
	local rampSpec = loadData("/content/road_tunnel_ramp/ramp.con.lua")
	local rampStreet
	for _, prm in ipairs(rampSpec.params) do if prm.key == "rtr_street" then rampStreet = prm end end
	local rampCap = rampSpec.updateScript.params
	for i, n in ipairs(medianParam.rtr_street.numbers) do
		eq(medianParam.rtr_street.values[i], rampStreet.values[n], "label of " .. n)
		local ok, why = sameValue(medianGeo.CENTRES[n], rampCap.streets[n], "centre " .. n)
		assert(ok, why)
		eq(medianGeo.CENTRE_ORDER[i], n, "module order")
	end
	-- the same sliders as the full-width ramp
	for _, prm in ipairs(rampSpec.params) do
		local m = medianParam[prm.key]
		if m and prm.key ~= "rtr_street" and prm.key ~= "rtr_approach" then
			local ok, why = sameValue(m.numbers, prm.numbers, prm.key .. ".numbers")
			assert(ok, why)
			eq(m.defaultIndex, prm.defaultIndex, prm.key .. " initial")
			eq(m.uiType, prm.uiType, prm.key .. " uiType")
		end
	end
	-- the approach from 30m (APPROACH_MIN: room for a fork laid from the
	-- snap point), in the ramp's 2m steps
	eq(medianParam.rtr_approach.numbers[1], 30, "approach from 30m")
	eq(medianParam.rtr_approach.numbers[#medianParam.rtr_approach.numbers], 50, "to 50m")
	eq(pick(medianParam.rtr_approach), 30, "30m initially")
	eq(medianGeo.APPROACH_MIN, 30, "approach min")
	eq(medianCap.tunnelRef, rampCap.tunnelRef, "tunnel")
	eq(medianCap.tunnelHeight, rampCap.tunnelHeight, "tunnel height")
end)

test("median: the centre is exactly the full-width ramp's body for that street (every centre, wall and swept setting)", function()
	local n = 0
	for _, c in ipairs(medianGeo.CENTRE_ORDER) do
		for _, wall in ipairs({ 1, 2 }) do
			for i, base in ipairs(bodyCases) do
				local p = with(base, { rtr_street = c, rtr_wall = wall })
				local body, sides = splitSides(median.updateFn(medianCap, p))
				assert(#sides >= 2, "side streets")
				-- the ramp at the approach the median raises it to
				local ramp = script.updateFn(defaultCap(), with(p, { rtr_count = 1,
					rtr_approach = math.max(p.rtr_approach or 20, 30) }))
				local ok, why = sameValue(body, ramp, string.format("centre %d wall %d case %d", c, wall, i))
				assert(ok, why)
				n = n + 1
			end
		end
	end
	eq(n, 4 * 2 * #bodyCases, "cases")
end)

test("median: the body ignores the ramp-only params (count, hand-over), the median's own (entry) and the removed fork and exit", function()
	local ref = splitSides(median.updateFn(medianCap, {}))
	for _, extra in ipairs({ { rtr_count = 3 }, { rtr_approach_hand_over = 0 }, { rtr_approach_hand_over = 2 },
		{ rtr_median_entry = 2 }, { rtr_median_entry = 6 } }) do
		local body = splitSides(median.updateFn(medianCap, extra))
		local ok, why = sameValue(body, ref, "body")
		assert(ok, why)
	end
	-- the removed settings (and the 2+2 plan) change nothing at all
	for _, extra in ipairs({ { rtr_median_exit = 1 }, { rtr_median_exit = 4 }, { rtr_median_fork = 1 }, { rtr_median_fork = 2 },
		{ rtr_median_fork = 2, rtr_median_fork22_plan = 5 } }) do
		local ok, why = sameValue(median.updateFn(medianCap, extra), median.updateFn(medianCap, {}), "removed setting")
		assert(ok, why)
	end
end)

test("median: defaults and junk read as the menu's initial settings (entry 4, cars-only, 1.5m wall)", function()
	local ref = median.updateFn(medianCap, {
		rtr_median_entry = 4, rtr_street = 8, rtr_wall = 1,
		constructOpt56 = 100, rtr_approach = 30, constructOpt78 = 16, rtr_curvature = 3,
		rtr_direction = 1, rtr_side = 1, rtr_ground_along = 0, rtr_ground_across = 0, rtr_median_side_extend = 3 })
	for _, p in ipairs({ {}, { rtr_street = 4 }, { rtr_median_side_extend = "x" }, { rtr_median_side_extend = 0 / 0 }, { rtr_median_side_extend = 3.2 }, { rtr_street = 7 }, { rtr_street = 0 }, { rtr_street = "x" },
		{ rtr_street = 0 / 0 }, { rtr_street = 8.2 }, { rtr_median_entry = 3.5 }, { rtr_median_entry = "x" },
		{ rtr_wall = "x" }, { rtr_wall = 0 / 0 }, { rtr_approach = 2 }, { rtr_approach = 29 } }) do
		local ok, why = sameValue(median.updateFn(medianCap, p), ref, "params")
		assert(ok, why)
	end
	local s = medianGeo.spec(medianCap, {})
	eq(s.wall.key, "thin", "thin wall without rtr_wall")
	eq(s.street.ref, medianGeo.CENTRES[8].ref, "cars-only centre")
	eq(s.count, 1, "one street")
	eq(s.handOver, true, "approach handed over")
	eq(medianGeo.entryOf({ rtr_median_entry = 1 }), 2, "entry 1 -> 2")
	eq(medianGeo.entryOf({ rtr_median_entry = 3 }), 4, "entry 3 -> 4")
	eq(medianGeo.entryOf({ rtr_median_entry = 5 }), 6, "entry 5 -> 6")
	eq(medianGeo.entryOf({ rtr_median_entry = 9 }), 6, "entry 9 -> 6")
	eq(medianGeo.centreOf({ rtr_street = 2.4 }), 2, "2.4 -> 2")
end)

-- Y with each centre, entry and wall: coping's outer edge + half the side
-- street (GAP 0 since 2026-11-24: 0.5m before; the thin wall 1.5m since
-- then, 2.0m before). Written out so a change to any of them shows.
local Y = {
	-- [centre] = { [entry] = { thin, thick } }
	[1] = { [2] = { 9.25, 11.15 }, [4] = { 9.25, 11.15 }, [6] = { 11.75, 13.65 } },
	[2] = { [2] = { 11.75, 13.65 }, [4] = { 11.75, 13.65 }, [6] = { 14.25, 16.15 } },
	[3] = { [2] = { 12.75, 14.65 }, [4] = { 12.75, 14.65 }, [6] = { 15.25, 17.15 } },
	[8] = { [2] = { 8.75, 10.65 }, [4] = { 8.75, 10.65 }, [6] = { 11.25, 13.15 } },
}

test("median: with the initial settings, entry 4 is the four-lane street's 24m across: 6.5 + 1.5 + 8 + 1.5 + 6.5", function()
	-- (the user, 2026-11-24: 「24mを目指したいですね。そうすると、4車線の幅に
	-- おさまるのでアップグレードツールが可能になるのでは」)
	local p = { rtr_median_entry = 4 }
	local lay = medianGeo.layout(medianGeo.spec(medianCap, p), p)
	local g = lay.g
	eq(g.halfWidth * 2, 8, "centre 8m")
	near(g.copingOut - g.halfWidth, 1.5, 1e-12, "wall 1.5m each side")
	eq(lay.side.width, 6.5, "side street 6.5m")
	near(lay.y + lay.side.width * 0.5, 12, 1e-12, "side streets' outer edges at +-12m")
	near(lay.y - lay.side.width * 0.5, g.copingOut, 1e-12, "side street against the coping")
	eq(medianGeo.ENTRIES[4].street.width, 24, "the four-lane street")
	-- as built: the side streets' outer edges
	local _, sides = splitSides(median.updateFn(medianCap, p))
	for _, ySign in ipairs({ -1, 1 }) do
		near(math.abs(sideAt(sides, ySign).edges[1][1][2]) + 3.25, 12, 1e-12, "built at +-12m, side " .. ySign)
	end
end)

test("median: entry table: 2 and 4 get the one-lane side street (6.5m), 6 the two-lane one (11.5m), sidewalk outside only", function()
	local want = { [2] = { "median_side", 6.5, 1, "town_new_small", 16 }, [4] = { "median_side", 6.5, 1, "town_new_medium", 24 },
		[6] = { "median_c_side", 11.5, 2, "town_new_large", 32 } }
	for entry, w in pairs(want) do
		local E = medianGeo.ENTRIES[entry]
		eq(E.side.right, "road_tunnel_ramp::/road_tunnel_ramp/streets/" .. w[1] .. "_r.street_template", entry .. " right")
		eq(E.side.left, "road_tunnel_ramp::/road_tunnel_ramp/streets/" .. w[1] .. "_l.street_template", entry .. " left")
		eq(E.side.width, w[2], entry .. " width")
		eq(E.side.lanes, w[3], entry .. " lanes")
		eq(E.street.ref, "::/infrastructure/street/town/" .. w[4] .. ".street_template", entry .. " entry street")
		eq(E.street.width, w[5], entry .. " entry street width")
		for _, which in ipairs({ "right", "left" }) do
			local t = templateOf(E.side[which])
			eq(laneWidth(t), w[2], entry .. " " .. which .. ": laneConfigs add up")
			local cars, people = 0, {}
			for i, lane in ipairs(t.laneConfigs) do
				if hasMode(lane, "CAR") then
					cars = cars + 1
					assert(lane.forward, entry .. " " .. which .. ": every car lane forward (one-way)")
				end
				if hasMode(lane, "PERSON") then people[#people + 1] = i end
			end
			eq(cars, w[3], entry .. " " .. which .. ": car lanes")
			eq(#people, 1, entry .. " " .. which .. ": one sidewalk")
			-- laneConfigs run left to right in the build direction
			eq(people[1], which == "right" and #t.laneConfigs or 1, entry .. " " .. which .. ": sidewalk on that side")
			-- the trench side keeps house plots off
			local deco = t.defaultEdgeDecorations[1]
			eq(deco[1], "road_tunnel_ramp::/road_tunnel_ramp/streets/median_inner.edge", "preventParcels decoration")
			eq(deco[2], which == "right", entry .. " " .. which .. ": decoration on the trench side (true = left)")
		end
	end
end)

-- The walls' and the lid's run along x as built: from the first wall
-- model's start to the portal cover slab's far end (its origin + its x
-- column), read off the models, not off the layout, so the side streets
-- are held to what is drawn.
local function wallsAndLid(r)
	r = oneBox(r)
	local x0 = math.huge
	for _, m in ipairs(modelsByTagPrefix(r, "wall_")) do x0 = math.min(x0, m.transf[13]) end
	local lid = modelsByTagPrefix(oneBox(r), "portal_top_cover")[1]
	assert(lid, "the portal cover")
	return x0, lid.transf[13] + lid.transf[1]
end
-- Each side's run along x over all its pieces, and its two end nodes.
local function sideRun(sides, ySign)
	local lo, hi, ends = math.huge, -math.huge, {}
	for _, e in ipairs(sides) do
		if (e.edges[1][1][2] > 0) == (ySign > 0) then
			for k, n in ipairs(e.edges) do
				local x = n[1][1]
				local free = false
				for _, f in ipairs(e.freeNodes) do if f == k - 1 then free = true end end
				local snap = false
				for _, f in ipairs(e.snapNodes) do if f == k - 1 then snap = true end end
				if x < lo - 1e-9 then lo = x; ends.lo = { free = free, snap = snap } end
				if x > hi + 1e-9 then hi = x; ends.hi = { free = free, snap = snap } end
			end
		end
	end
	return lo, hi, ends
end

test("median: the side streets lie straight at +-Y (coping's edge + half the side street), beside the walls and the lid (trench start to the lid's end)", function()
	for _, c in ipairs(medianGeo.CENTRE_ORDER) do
		for _, entry in ipairs({ 2, 4, 6 }) do
			for wall = 1, 2 do
				for _, base in ipairs({ {}, { constructOpt56 = 60, rtr_approach = 2 }, { rtr_approach = 50, constructOpt56 = 40 } }) do
					-- (extension 0: from the trench start; with it, below)
					local p = with(base, { rtr_street = c, rtr_median_entry = entry, rtr_wall = wall, rtr_median_side_extend = 0 })
					local tag = string.format("centre %d entry %d wall %d", c, entry, wall)
					local _, sides = splitSides(median.updateFn(medianCap, p))
					local g = medianGeo.layout(medianGeo.spec(medianCap, p), p).g
					local y = Y[c][entry][wall]
					local E = medianGeo.ENTRIES[entry]
					near(y, g.copingOut + E.side.width * 0.5, 1e-9, tag .. ": Y formula")
					near(y - E.side.width * 0.5 - g.copingOut, 0, 1e-9, tag .. ": inner edge on the coping's and lid's outer edge")
					local L = p.constructOpt56 or 100
					for _, ySign in ipairs({ -1, 1 }) do
						local e = assert(sideAt(sides, ySign), tag .. ": side " .. ySign)
						eq(e.params.type, E.side.right, tag .. ": right-hand template")
						eq(e.type, "STREET", tag .. ": street")
						eq(e.edgeType, nil, tag .. ": on the surface")
						eq(e.alignTerrain, false, tag .. ": no own terrain")
						local a, b = e.edges[1], e.edges[2]
						near(a[1][2], ySign * y, 1e-9, tag .. ": start at Y")
						near(b[1][2], ySign * y, 1e-9, tag .. ": end at Y")
						eq(a[2][2], 0, tag .. ": straight")
						eq(b[2][2], 0, tag .. ": straight")
						local x0, x1 = math.min(a[1][1], b[1][1]), math.max(a[1][1], b[1][1])
						near(x0, 0, 1e-9, tag .. ": starts at the trench start")
						near(x1, g.lidB, 1e-9, tag .. ": ends with the lid")
						near(x1, g.portalX + 12, 1e-9, tag .. ": the lid's end, 12m past the portal (18m in all, initially)")
						assert(x1 < L + 30 - 1e-9, tag .. ": short of the runout's end")
						near(math.abs(a[2][1]), x1 - x0, 1e-9, tag .. ": tangent as long as the edge")
						eq(a[1][3], 0, tag .. ": level ground, z 0")
						eq(b[1][3], 0, tag .. ": level ground, z 0")
					end
				end
			end
		end
	end
end)

-- The user, 2026-11-24: 「側道の長さは、擁壁部＋蓋と同じ長さに自動的に調整
-- されるようにしてください」. Every length and entry, the slider ends among
-- them, with the depth, curvature, centre, wall and slopes that move the
-- portal; downhill the side streets come in pieces, so the run is taken
-- over all of them.
test("median: each side street runs exactly the walls' and the lid's length, whatever the length, entry, depth and slopes; both ends free", function()
	local cases, lengths = 0, {}
	for _, L in ipairs({ 40, 42, 70, 98, 100, 400 }) do
		for _, entry in ipairs({ 2, 4, 6 }) do
			for _, extra in ipairs({ {}, { constructOpt78 = 13, rtr_curvature = 1 }, { constructOpt78 = 25, rtr_curvature = 5 },
				{ rtr_street = 3, rtr_wall = 2 }, { rtr_ground_along = 8, rtr_ground_across = -3 },
				{ rtr_ground_along = -12, rtr_ground_across = 5 }, { rtr_ground_along = -20, rtr_ground_across = -20 },
				{ rtr_approach = 50, rtr_side = 2 } }) do
				-- (extension 0: the walls' and lid's run alone; with it, below)
				local p = with(extra, { constructOpt56 = L, rtr_median_entry = entry, rtr_median_side_extend = 0 })
				local tag = string.format("L %d entry %d case %s", L, entry, table.concat((function()
					local t = {}
					for k, v in pairs(extra) do t[#t + 1] = k .. "=" .. tostring(v) end
					table.sort(t)
					return t
				end)(), ","))
				local r = median.updateFn(medianCap, p)
				local wx0, wx1 = wallsAndLid(r)
				local _, sides = splitSides(r)
				for _, ySign in ipairs({ -1, 1 }) do
					local lo, hi, ends = sideRun(sides, ySign)
					near(lo, wx0, 1e-9, tag .. ": starts with the walls, side " .. ySign)
					near(hi, wx1, 1e-9, tag .. ": ends with the lid, side " .. ySign)
					near(hi - lo, wx1 - wx0, 1e-9, tag .. ": as long as walls + lid, side " .. ySign)
					assert(ends.lo.free and ends.hi.free, tag .. ": both ends free nodes, side " .. ySign)
					assert(not ends.lo.snap and not ends.hi.snap, tag .. ": neither end a snap node, side " .. ySign)
					-- pieces in a row, no gap, no overlap
					local span = 0
					for _, e in ipairs(sides) do
						if (e.edges[1][1][2] > 0) == (ySign > 0) then span = span + math.abs(e.edges[2][1][1] - e.edges[1][1][1]) end
					end
					near(span, hi - lo, 1e-9, tag .. ": the pieces cover the run once, side " .. ySign)
				end
				if next(extra) == nil and entry == 4 then lengths[L] = wx1 - wx0 end
				cases = cases + 1
			end
		end
	end
	eq(cases, 6 * 3 * 8, "cases")
	-- it follows the length (the portal moves with it), not a fixed run
	assert(lengths[40] < lengths[70] and lengths[70] < lengths[100] and lengths[100] < lengths[400], "longer with the length")
	-- the slider's ends, written out (initial settings otherwise): the
	-- portal by the cover search, + 12m of lid (18m from 6m in front)
	for L, len in pairs(lengths) do
		local g = medianGeo.layout(medianGeo.spec(medianCap, { constructOpt56 = L }), {}).g
		near(len, g.portalX + 12, 1e-9, "L " .. L)
	end
end)

-- The side streets' extension in front of the trench start (the user,
-- 2026-12-12: 「側道の手前の道路の長さをスライダーで指定できるようにした
-- いです」「デフォルトは3mで」): 0..50m, 3m initially, cut at the approach
-- street's far end; the body (walls, coping, lid, terrain) as without it.
test("median: side street extension slider: 0..50m in 1m steps, 3m initially, right after the approach", function()
	local prm = medianParam[medianGeo.SIDE_EXTEND_KEY]
	assert(prm, "slider")
	eq(prm.key, "rtr_median_side_extend", "key")
	eq(prm.uiType, "Slider", "uiType")
	eq(prm.numbers[1], 0, "from 0m")
	eq(prm.numbers[#prm.numbers], 50, "to 50m")
	eq(#prm.numbers, 51, "1m steps")
	eq(prm.values[1], "0m", "label 0m")
	eq(prm.values[4], "3m", "label 3m")
	eq(prm.numbers[prm.defaultIndex], 3, "3m initially")
	eq(prm.numbers[prm.defaultIndex], medianGeo.SIDE_EXTEND_DEFAULT, "the module's initial value")
	eq(prm.location, nil, "in the settings window, not the bottom bar")
end)

test("median: the side streets start the extension (3m initially) in front of the trench start, cut at the approach's far end; 1+1 and 2+2", function()
	local cases = 0
	for _, entry in ipairs({ 2, 4, 6 }) do
		for _, c in ipairs({
			{ p = {}, lo = -3 },                                             -- the param missing: 3m
			{ p = { rtr_median_side_extend = 3 }, lo = -3 },
			{ p = { rtr_median_side_extend = 0 }, lo = 0 },
			{ p = { rtr_median_side_extend = 1 }, lo = -1 },
			{ p = { rtr_median_side_extend = 17 }, lo = -17 },
			{ p = { rtr_median_side_extend = 30 }, lo = -30 },                -- the whole 30m approach
			{ p = { rtr_median_side_extend = 50 }, lo = -30 },                -- past it: cut
			{ p = { rtr_median_side_extend = 45, rtr_approach = 40 }, lo = -40 },
			{ p = { rtr_median_side_extend = 50, rtr_approach = 50 }, lo = -50 },
			{ p = { rtr_median_side_extend = 80, rtr_approach = 50 }, lo = -50 }, -- over the slider: 50m, then the approach
			{ p = { rtr_median_side_extend = -4 }, lo = 0 },
			{ p = { rtr_median_side_extend = "x" }, lo = -3 },
			{ p = { rtr_median_side_extend = 2.6 }, lo = -3 },              -- whole metres
			{ p = { rtr_median_side_extend = 3, rtr_approach = 2 }, lo = -3 }, -- the approach read as its 30m minimum
		}) do
			local p = with(c.p, { rtr_median_entry = entry })
			local tag = string.format("entry %d ext %s approach %s", entry, tostring(c.p.rtr_median_side_extend), tostring(c.p.rtr_approach))
			local spec = medianGeo.spec(medianCap, p)
			local lay = medianGeo.layout(spec, p)
			near(lay.x0, c.lo, 1e-9, tag .. ": layout x0")
			if c.lo == 0 then assert(1 / lay.x0 > 0, tag .. ": +0, as before the setting") end
			assert(-lay.x0 <= spec.approach + 1e-9, tag .. ": within the approach")
			local r = median.updateFn(medianCap, p)
			local _, sides, ground = splitSides(r)
			local E = medianGeo.ENTRIES[entry]
			for _, ySign in ipairs({ -1, 1 }) do
				local lo, hi, ends = sideRun(sides, ySign)
				near(lo, c.lo, 1e-9, tag .. ": near end, side " .. ySign)
				near(hi, lay.g.lidB, 1e-9, tag .. ": far end with the lid, side " .. ySign)
				assert(ends.lo.free and ends.hi.free, tag .. ": both ends free, side " .. ySign)
				assert(not ends.lo.snap and not ends.hi.snap, tag .. ": not joined to the approach, side " .. ySign)
				-- level ground: one straight edge, its template, at Y, z 0
				local e = assert(sideAt(sides, ySign), tag)
				eq(#sides, 2, tag .. ": one edge each side")
				eq(e.params.type, E.side.right, tag .. ": same template")
				for _, n in ipairs(e.edges) do
					near(n[1][2], ySign * lay.y, 1e-9, tag .. ": at Y")
					eq(n[1][3], 0, tag .. ": same height")
					eq(n[2][2], 0, tag .. ": straight")
					eq(n[2][3], 0, tag .. ": level")
					near(math.abs(n[2][1]), hi - lo, 1e-9, tag .. ": tangent as long as the edge")
				end
				-- the ground held under it from its near end, beside the
				-- approach from the approach walls' coping line
				local gx0 = math.huge
				for _, f in ipairs(ground.faces) do
					if (f[1][2] + f[3][2]) * ySign > 0 then
						local xa, xb = math.huge, -math.huge
						local ya, yb = math.huge, -math.huge
						for _, v in ipairs(f) do
							xa, xb = math.min(xa, v[1]), math.max(xb, v[1])
							ya, yb = math.min(ya, math.abs(v[2])), math.max(yb, math.abs(v[2]))
							eq(v[3], 0, tag .. ": ground at the street's height")
						end
						gx0 = math.min(gx0, xa)
						if xb <= 1e-9 then
							near(ya, lay.g.approachWall.copingOut, 1e-9, tag .. ": from the approach's coping line")
							near(yb, lay.y + lay.side.width * 0.5 + medianGeo.GROUND_PAD, 1e-9, tag .. ": to the pad")
							assert(xb - xa <= medianGeo.PIECE + 1e-9, tag .. ": in pieces")
						end
					end
				end
				near(gx0, c.lo, 1e-9, tag .. ": ground from the near end, side " .. ySign)
			end
			cases = cases + 1
		end
	end
	eq(cases, 3 * 14, "cases")
end)

test("median: the extension changes only the side streets and their ground: the body (walls, coping, lid, terrain, approach) is as with 0", function()
	for _, base in ipairs(bodyCases) do
		for _, wall in ipairs({ 1, 2 }) do
			for _, entry in ipairs({ 2, 6 }) do
				local p = with(base, { rtr_wall = wall, rtr_median_entry = entry })
				local b0 = splitSides(median.updateFn(medianCap, with(p, { rtr_median_side_extend = 0 })))
				for _, ext in ipairs({ 3, 20, 50 }) do
					local b = splitSides(median.updateFn(medianCap, with(p, { rtr_median_side_extend = ext })))
					local ok, why = sameValue(b, b0, "ext " .. ext)
					assert(ok, why)
				end
			end
		end
	end
end)

test("median: with the extension, the run from the trench start on is split and laid as with 0, sloped and downhill too", function()
	for _, slope in ipairs({ {}, { rtr_ground_along = 6, rtr_ground_across = -4 }, { rtr_ground_along = -12, rtr_ground_across = 5 },
		{ rtr_ground_along = -20, rtr_ground_across = -20 }, { rtr_ground_along = 20, rtr_ground_across = 20 } }) do
		for _, entry in ipairs({ 2, 6 }) do
			local p = with(slope, { rtr_median_entry = entry })
			local _, s0 = splitSides(median.updateFn(medianCap, with(p, { rtr_median_side_extend = 0 })))
			for _, ext in ipairs({ 3, 12, 30 }) do
				local tag = string.format("along %s across %s entry %d ext %d", tostring(slope.rtr_ground_along), tostring(slope.rtr_ground_across), entry, ext)
				local q = with(p, { rtr_median_side_extend = ext })
				local spec = medianGeo.spec(medianCap, q)
				local g = medianGeo.layout(spec, q).g
				local _, s = splitSides(median.updateFn(medianCap, q))
				for _, ySign in ipairs({ -1, 1 }) do
					local lo = sideRun(s, ySign)
					near(lo, -ext, 1e-9, tag .. ": near end, side " .. ySign)
					local function pieces(list)
						local t = {}
						for _, e in ipairs(list) do
							if (e.edges[1][1][2] > 0) == (ySign > 0) then t[#t + 1] = e end
						end
						return t
					end
					local p0, p1 = pieces(s0), pieces(s)
					if #p0 == 1 then
						-- straight: one edge, on the plane from -ext on
						eq(#p1, 1, tag .. ": still one edge")
						local a, b = p1[1].edges[1], p1[1].edges[2]
						local y = a[1][2]
						for _, n in ipairs({ a, b }) do
							near(n[1][3], g.ground(n[1][1], y), 1e-9, tag .. ": on the plane")
						end
						near(a[2][3] / a[2][1], b[2][3] / b[2][1], 1e-12, tag .. ": one straight line")
					else
						-- following the banks: the pieces past the trench
						-- start as with 0, the extension's own in front
						local after, before = {}, 0
						for _, e in ipairs(p1) do
							local xa = math.min(e.edges[1][1][1], e.edges[2][1][1])
							local xb = math.max(e.edges[1][1][1], e.edges[2][1][1])
							assert(xb - xa <= medianGeo.PIECE + 1e-9, tag .. ": piece length")
							if xa >= -1e-9 then after[#after + 1] = e
							else
								assert(xb <= 1e-9, tag .. ": a node at the trench start")
								before = before + 1
								for _, n in ipairs(e.edges) do
									assert(n[1][3] >= g.ground(n[1][1], n[1][2]) - 1e-9, tag .. ": never under the plane")
								end
							end
						end
						eq(before, math.ceil(ext / medianGeo.PIECE), tag .. ": extension pieces")
						local ok, why = sameValue(after, p0, tag)
						assert(ok, why)
					end
				end
			end
		end
	end
end)

test("median: placed, with and without the extension's param: no side streets, their ground from the extension's near end; narrowed, no strip beside the approach", function()
	for _, c in ipairs({
		{ p = { rtr_placed = 1, rtr_placed_street = 8, rtr_street = 8 }, lo = -3 },                         -- placed before the param: 3m
		{ p = { rtr_placed = 1, rtr_placed_street = 8, rtr_street = 8, rtr_median_side_extend = 0 }, lo = 0 },
		{ p = { rtr_placed = 1, rtr_placed_street = 8, rtr_street = 8, rtr_median_side_extend = 10 }, lo = -10 },
		{ p = { rtr_placed = 1, rtr_placed_street = 2, rtr_street = 8 }, lo = -3, narrowed = true },
		{ p = { rtr_placed = 1, rtr_placed_street = 2, rtr_street = 8, rtr_median_side_extend = 20, rtr_ground_along = 6, rtr_ground_across = -8 }, lo = -20, narrowed = true },
		{ p = { rtr_placed = 1, rtr_placed_street = 3, rtr_street = 1, rtr_median_side_extend = 7, rtr_median_entry = 6 }, lo = -7, narrowed = true },
	}) do
		local tag = string.format("placed %d -> %d ext %s", c.p.rtr_placed_street, c.p.rtr_street, tostring(c.p.rtr_median_side_extend))
		local spec = medianGeo.spec(medianCap, copy(c.p))
		eq(spec.laid ~= nil, c.narrowed == true, tag .. ": laid")
		local r, lay = medianGeo.build(spec, copy(c.p))
		local _, sides, ground = splitSides(r)
		eq(#sides, 0, tag .. ": the side streets are the world's")
		near(lay.x0, c.lo, 1e-9, tag .. ": x0")
		for _, ySign in ipairs({ -1, 1 }) do
			local gx0, before = math.huge, 0
			for _, f in ipairs(ground.faces) do
				if (f[1][2] + f[3][2]) * ySign > 0 then
					local xa, xb, ya = math.huge, -math.huge, math.huge
					for _, v in ipairs(f) do
						xa, xb = math.min(xa, v[1]), math.max(xb, v[1])
						ya = math.min(ya, math.abs(v[2]))
					end
					gx0 = math.min(gx0, xa)
					if xb <= 1e-9 then
						before = before + 1
						near(ya, lay.g.approachWall.copingOut, 1e-9, tag .. ": beside the approach from its coping line")
					end
				end
			end
			near(gx0, c.lo, 1e-9, tag .. ": ground from the near end, side " .. ySign)
			-- one face per piece: no strip of its own beside the approach
			-- street, which stays as laid
			eq(before >= (c.lo < 0 and 1 or 0), true, tag .. ": faces in front")
			if c.narrowed and c.lo < 0 and not c.p.rtr_ground_along then
				eq(before, math.ceil(-c.lo / medianGeo.PIECE), tag .. ": one face per piece in front, side " .. ySign)
			end
		end
	end
end)

test("median: right-hand traffic runs the -Y side toward the tunnel and +Y away, sidewalk outside; left-hand mirrors it with the _l templates", function()
	for _, entry in ipairs({ 2, 4, 6 }) do
		for _, sideOpt in ipairs({ 1, 2 }) do
			local _, sides = splitSides(median.updateFn(medianCap, { rtr_median_entry = entry, rtr_side = sideOpt }))
			local E = medianGeo.ENTRIES[entry]
			for _, ySign in ipairs({ -1, 1 }) do
				local e = sideAt(sides, ySign)
				local towardTunnel = e.edges[2][1][1] > e.edges[1][1][1]
				eq(towardTunnel, (ySign == -1) == (sideOpt == 1), string.format("entry %d side %d y %d direction", entry, sideOpt, ySign))
				eq(e.params.type, sideOpt == 1 and E.side.right or E.side.left, "template")
				-- the tangent points the way the edge runs
				eq(e.edges[1][2][1] > 0, towardTunnel, "tangent a")
				eq(e.edges[2][2][1] > 0, towardTunnel, "tangent b")
				-- seen along travel, the sidewalk side (right / left) is
				-- the outside: right of +x is -y
				local rightOfTravel = towardTunnel and -1 or 1
				eq(sideOpt == 1, rightOfTravel == ySign, "sidewalk outside")
			end
		end
	end
end)

test("median: hand-over: the approach and both side streets free at both ends, the descent's start free, the rest kept; one snap point", function()
	for _, c in ipairs(medianGeo.CENTRE_ORDER) do
		for _, p in ipairs({ { rtr_street = c }, { rtr_street = c, rtr_direction = 2 }, { rtr_street = c, rtr_ground_along = 5 } }) do
			local r = median.updateFn(medianCap, p)
			local body, sides = splitSides(r)
			for _, e in ipairs(sides) do
				eq(table.concat(e.freeNodes, ","), "0,1", "side street free at both ends")
				eq(#e.snapNodes, 0, "side street snaps nowhere")
			end
			local approach = 30
			local frees, snaps = {}, 0
			for _, e in ipairs(body.edgeLists) do
				for _, k in ipairs(e.freeNodes) do
					local n = e.edges[k + 1][1]
					frees[#frees + 1] = string.format("%g", n[1])
				end
				snaps = snaps + #e.snapNodes
			end
			table.sort(frees, function(a, b) return tonumber(a) < tonumber(b) end)
			-- the approach (both ends) and the descent's start, which share x = 0
			eq(table.concat(frees, ","), string.format("%g,0,0", -approach), "centre " .. c .. ": free nodes")
			eq(snaps, 2, "centre " .. c .. ": the approach's start and the runout's end snap")
			near(r.snapPoint.transf[13], -approach, 1e-9, "snap point at the approach start")
			near(r.snapPoint.transf[14], 0, 1e-9, "on the centre line")
		end
	end
end)

test("median: level and uphill ground: each side street one straight edge on the plane", function()
	for _, sl in ipairs({ { 0, 0 }, { 6, 0 }, { 20, 0 }, { 3, 0 } }) do
		local p = { rtr_ground_along = sl[1], rtr_ground_across = sl[2], rtr_approach = 30, constructOpt56 = 80 }
		local _, sides = splitSides(median.updateFn(medianCap, p))
		eq(#sides, 2, "one edge each side")
		local gx, gy = sl[1] / 100, -sl[2] / 100
		for _, e in ipairs(sides) do
			for _, n in ipairs(e.edges) do
				local x, y = n[1][1], n[1][2]
				near(n[1][3], gx * (x + 30) + gy * y, 1e-9, "node on the plane")
				near(n[2][3], gx * n[2][1], 1e-9, "tangent along the plane")
			end
		end
	end
end)

-- Review 2026-11-24: on downhill ground the body's banks beside the trench
-- stay at the road near the mouth and rise with a lifted lid, over the
-- plane by metres (-12% along: 8.9m and more), and a side street on the
-- plane had its inner edge buried in them.
test("median: downhill and cross slopes: the side streets follow the banks at their inner edge, never under the plane, in pieces of 5m at most", function()
	local function hermite(a, b, u)
		local h00, h10 = 2 * u ^ 3 - 3 * u ^ 2 + 1, u ^ 3 - 2 * u ^ 2 + u
		local h01, h11 = -2 * u ^ 3 + 3 * u ^ 2, u ^ 3 - u ^ 2
		return h00 * a[1][3] + h10 * a[2][3] + h01 * b[1][3] + h11 * b[2][3],
			h00 * a[1][1] + h10 * a[2][1] + h01 * b[1][1] + h11 * b[2][1]
	end
	local followed = 0
	for _, sl in ipairs({ { -5, 0 }, { -12, 5 }, { -20, -20 }, { 0, 7 }, { -3, -4 } }) do
		for _, depth in ipairs({ 13, 25 }) do
			for _, entry in ipairs({ 4, 6 }) do
				local p = { rtr_ground_along = sl[1], rtr_ground_across = sl[2], constructOpt78 = depth, rtr_median_entry = entry, constructOpt56 = 60 }
				local tag = string.format("along %d across %d depth %d entry %d", sl[1], sl[2], depth, entry)
				local spec = medianGeo.spec(medianCap, p)
				local lay = medianGeo.layout(spec, p)
				local g = lay.g
				local _, sides = splitSides(median.updateFn(medianCap, p))
				local nodesAt, perSide = {}, { [-1] = 0, [1] = 0 }
				for _, e in ipairs(sides) do
					local k = e.edges[1][1][2] > 0 and 1 or -1
					perSide[k] = perSide[k] + 1
				end
				for _, e in ipairs(sides) do
					local a, b = e.edges[1], e.edges[2]
					local y = a[1][2]
					local ySign = y > 0 and 1 or -1
					local yIn = ySign * (lay.y - lay.side.width * 0.5)
					if perSide[ySign] > 1 then
						assert(math.abs(b[1][1] - a[1][1]) <= medianGeo.PIECE + 1e-9, tag .. ": piece length")
					end
					for k = 0, 10 do
						local z, x = hermite(a, b, k / 10)
						local want = math.max(g.ground(x, y), medianGeo.bankZ(g, x, yIn))
						-- within a piece the curve may cut a corner where
						-- the banks kink between nodes (the road meeting the
						-- lifted plane: 0.32m at most in 5m pieces here),
						-- never by metres
						assert(z >= want - 0.35, string.format("%s: x %.1f z %.2f under the bank %.2f", tag, x, z, want))
						assert(z >= g.ground(x, y) - 0.35, tag .. ": under the plane")
					end
					for _, n in ipairs({ a, b }) do
						local x = n[1][1]
						near(n[1][3], math.max(g.ground(x, y), medianGeo.bankZ(g, x, yIn)), 1e-9, tag .. ": node on the bank")
						local key = string.format("%d:%.6f", ySign, x)
						if nodesAt[key] then
							near(nodesAt[key][1], n[2][3] / n[2][1], 1e-9, tag .. ": one slope where pieces meet")
						else
							nodesAt[key] = { n[2][3] / n[2][1] }
						end
					end
				end
				if #sides > 2 then followed = followed + 1 end
			end
		end
	end
	assert(followed >= 10, "downhill cases cut into pieces: " .. followed)
end)

test("median: the ground under each side street is held at its height, coping edge to 0.5m past its outer edge, both sides alike", function()
	-- (the 0.5m strip between the coping and the side street showed as a
	-- ditch on one side and as green ground with cut banks on the other,
	-- the user's manual check 2026-11-24; the body's shoulders end at
	-- shoulderOut, short of the side street's outer edge)
	local cases = { {}, { rtr_median_entry = 6, rtr_wall = 2 }, { rtr_street = 1 }, { rtr_side = 2 },
		{ rtr_ground_along = 6, rtr_ground_across = -4 }, { rtr_ground_along = -12, rtr_ground_across = 5, constructOpt56 = 60 } }
	for k, p in ipairs(cases) do
		local tag = "case " .. k
		local _, sides, ground = splitSides(median.updateFn(medianCap, p))
		local lay = medianGeo.layout(medianGeo.spec(medianCap, p), p)
		local g = lay.g
		eq(ground.type, "EQUAL", tag .. ": EQUAL")
		eq(ground.optional, true, tag .. ": optional, as the body's")
		local yIn, yOut = g.copingOut, lay.y + lay.side.width * 0.5 + medianGeo.GROUND_PAD
		assert(yOut > g.shoulderOut, tag .. ": reaches past the body's shoulders")
		-- the side street's height at x on side ySign, from its pieces
		local function streetZ(ySign, x)
			for _, e in ipairs(sides) do
				local a, b = e.edges[1], e.edges[2]
				if (a[1][2] > 0) == (ySign > 0) then
					local xa, xb = math.min(a[1][1], b[1][1]), math.max(a[1][1], b[1][1])
					if x >= xa - 1e-9 and x <= xb + 1e-9 then
						local za = a[1][1] < b[1][1] and a[1][3] or b[1][3]
						local zb = a[1][1] < b[1][1] and b[1][3] or a[1][3]
						if xb - xa < 1e-9 then return za end
						return za + (zb - za) * (x - xa) / (xb - xa)
					end
				end
			end
		end
		local cover = { [-1] = 0, [1] = 0 }
		for _, f in ipairs(ground.faces) do
			eq(#f, 4, tag .. ": quads")
			local area = 0
			for i = 1, 4 do
				local a, b = f[i], f[i % 4 + 1]
				area = area + a[1] * b[2] - b[1] * a[2]
			end
			assert(area > 0, tag .. ": counter-clockwise")
			local ySign = f[1][2] > 0 and 1 or -1
			local ys = {}
			for _, v in ipairs(f) do
				ys[#ys + 1] = math.abs(v[2])
				local z = streetZ(ySign, v[1])
				-- the straight edge's chord, the pieces' end heights: on level
				-- and uphill ground exact; in pieces the chord is the face's
				assert(z, tag .. ": a vertex where no side street is (x " .. v[1] .. ")")
				near(v[3], z, 1e-6, tag .. ": at the street's height")
			end
			table.sort(ys)
			-- beside the cover from its LESS face's edge, elsewhere from the
			-- coping's: never on the cover's ground (review, 2026-11-24)
			local xm = (f[1][1] + f[2][1]) * 0.5
			local coverA, coverB = g.portalX - 6.25, g.portalX + 30.25
			local besideCover = xm > coverA and xm < coverB
			near(ys[1], besideCover and g.lidEdge or yIn, 1e-9, tag .. ": from the coping's (or the cover's) outer edge")
			if not besideCover then
				assert(math.max(f[1][1], f[2][1]) <= coverA + 1e-9 or math.min(f[1][1], f[2][1]) >= coverB - 1e-9,
					tag .. ": a face from the coping's edge runs into the cover's x range")
			end
			near(ys[4], yOut, 1e-9, tag .. ": to 0.5m past the street's outer edge")
			cover[ySign] = cover[ySign] + math.abs(f[2][1] - f[1][1])
		end
		for _, ySign in ipairs({ -1, 1 }) do
			near(cover[ySign], lay.x1 - lay.x0, 1e-6, tag .. ": the whole run on side " .. ySign)
		end
	end
end)

test("median: the side streets' styles are town_new.street with their street assets on the sidewalk's side only, the light town_old's post-top lamp", function()
	-- (the user, 2026-11-24: the lights both sides met over the 7.5m side
	-- street as an arch; with oneSideOnly the offset runs from the left edge)
	local zip = os.getenv("HOME") .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/infrastructure/street.zip"
	local base
	local fh = io.open(zip, "rb")
	if fh then
		fh:close()
		local pp = assert(io.popen(string.format("unzip -p %q %q 2>/dev/null", zip, "street/town/town_new.street.lua")))
		local src = pp:read("*a"); pp:close()
		local saved = data; data = false; assert(load(src))(); base = data(); data = saved
	end
	local function abs(name)
		if name:match("^mat/") then return "::/infrastructure/street/town/" .. name end
		if name:match("^/") then return "::" .. name end
		return name
	end
	for _, entry in ipairs({ 2, 6 }) do
		for _, which in ipairs({ "right", "left" }) do
			local E = medianGeo.ENTRIES[entry]
			local t = templateOf(E.side[which])
			local tag = entry .. " " .. which
			local stem = t.streetStyle:match("^road_tunnel_ramp::/road_tunnel_ramp/streets/(median_c?_?side_[rl])%.street$")
			assert(stem, tag .. ": its own style: " .. tostring(t.streetStyle))
			eq(stem .. ".street_template", E.side[which]:match("([%w_]+%.street_template)$"), tag .. ": the style named after the template")
			local st = loadData("/content/road_tunnel_ramp/streets/" .. stem .. ".street.lua")
			-- the sidewalk's width and where it is
			local W, sw = laneWidth(t), nil
			for _, lane in ipairs(t.laneConfigs) do if hasMode(lane, "PERSON") then sw = lane.width end end
			local function fromLeft(fromOuter) return which == "right" and W - fromOuter or fromOuter end
			-- (PN6, 2026-11-24: town_new's eu_c at the curb on the right-hand
			-- sidewalk stood by the wall, its arm over the lane, an arch over
			-- the coping: its pole is 2.8m behind its origin. The post-top
			-- eu_a stands at its origin, on the sidewalk 0.6m in from the
			-- curb on either side, as town_old puts it 2.4m in on 3m)
			eq(st.assets.street_light.name, "::/assets/streets/street_light_eu_a.mdl", tag .. ": the post-top lamp")
			near(st.assets.street_light.offsetOrth, fromLeft(sw - 0.6), 1e-9, tag .. ": the light on the sidewalk by the curb")
			local o = st.assets.street_light.offsetOrth
			if which == "right" then
				assert(o > W - sw and o < W, tag .. ": the light inside the right-hand sidewalk")
			else
				assert(o > 0 and o < sw, tag .. ": the light inside the left-hand sidewalk")
			end
			eq(st.assets.street_light.offset, 6.0, tag .. ": town_old's spacing (offset)")
			eq(st.assets.street_light.distance, 12.0, tag .. ": town_old's spacing (distance)")
			near(st.assets.fireplug.offsetOrth, fromLeft(0.35), 1e-9, tag .. ": the fireplug at the outer edge")
			near(st.assets.trash.offsetOrth, fromLeft(0.4), 1e-9, tag .. ": the bin at the outer edge")
			for k, a in pairs(st.assets) do eq(a.oneSideOnly, true, tag .. ": " .. k .. " one side only") end
			if base then
				-- everything else as town_new's, with its paths written out
				for k, m in pairs(base.materials) do
					eq(st.materials[k].name, m.name and abs(m.name) or nil, tag .. ": material " .. k)
				end
				for k, a in pairs(base.assets) do
					local b = st.assets[k]
					-- (the light: its own lamp and spacing, checked above)
					local light = k == "street_light"
					if not light then eq(b.name, abs(a.name), tag .. ": asset " .. k) end
					for _, f in ipairs({ "offset", "distance", "prob", "randRot", "alignToElevation", "avoidFaceEdges", "placeOnBridge" }) do
						if not (light and (f == "offset" or f == "distance")) then
							eq(b[f], a[f], tag .. ": asset " .. k .. " " .. f)
						end
					end
				end
				eq(st.priority, base.priority, tag .. ": priority")
				eq(table.concat(st.categoryList.categories, ","), table.concat(base.categoryList.categories, ","), tag .. ": categories")
			end
		end
	end
end)

test("median: the 1.5m / 3.4m wall moves the side streets with the coping (1.9m each side) and changes the walls as on the ramp", function()
	for _, entry in ipairs({ 2, 4, 6 }) do
		local thin = median.updateFn(medianCap, { rtr_median_entry = entry, rtr_wall = 1 })
		local thick = median.updateFn(medianCap, { rtr_median_entry = entry, rtr_wall = 2 })
		local _, ts = splitSides(thin)
		local _, ks = splitSides(thick)
		for _, ySign in ipairs({ -1, 1 }) do
			near(math.abs(sideAt(ks, ySign).edges[1][1][2]) - math.abs(sideAt(ts, ySign).edges[1][1][2]), 1.9, 1e-9, "1.9m further out")
		end
		local function halfWall(r)
			local m = modelsByTagPrefix(r, "wall_1_")[1]
			return math.abs(m.transf[6]) * 0.225
		end
		near(halfWall(thin), 0.5, 1e-9, "thin wall 1.0m")
		near(halfWall(thick), 0.6, 1e-3, "thick wall 1.2m (scale 2.667, as before the option)")
		eq(#modelsByTagPrefix(thin, "parapet_"), 2 * #modelsByTagPrefix(thin, "coping_1_"), "thin: a parapet on each coping")
		eq(#modelsByTagPrefix(thick, "parapet_"), 0, "thick: none")
	end
end)

test("median: the module keeps no state, leaves the params alone and avoids functions TF3 lacks", function()
	local p = { rtr_median_entry = 6, rtr_street = 3, rtr_ground_along = 4 }
	local before = copy(p)
	local a = median.updateFn(medianCap, p)
	local b = median.updateFn(medianCap, p)
	local ok, why = sameValue(a, b, "twice")
	assert(ok, why)
	ok, why = sameValue(p, before, "params")
	assert(ok, why)
	for _, file in ipairs({ "median_geometry.lua", "median.script.lua", "median.con.lua" }) do
		local f = assert(io.open(root .. "/content/road_tunnel_ramp/" .. file)); local src = f:read("*a"); f:close()
		for _, bad in ipairs({ "rawget", "rawequal", "collectgarbage", "dofile", "loadfile", "debug%.", "os%.clock" }) do
			assert(not src:find(bad), file .. " uses " .. bad)
		end
	end
	local f = assert(io.open(root .. "/content/road_tunnel_ramp/median.script.lua")); local src = f:read("*a"); f:close()
	assert(src:find('require "road_tunnel_ramp::/road_tunnel_ramp/median_geometry.lua"', 1, true), "required by the mod's path")
end)

test("median: the tunnel fallback through api, as on the ramp", function()
	local savedApi = api
	local seen = {}
	api = { res = { tunnelTypeRep = { find = function(ref)
		seen[#seen + 1] = ref
		return ref:find("/tunnel/tunnel/tunnel_", 1, true) and 3 or -1
	end } } }
	local ok, r = pcall(median.updateFn, medianCap, {})
	api = savedApi
	assert(ok, tostring(r))
	local tunnels = 0
	for _, e in ipairs(r.edgeLists) do
		if e.edgeType == "TUNNEL" then
			eq(e.edgeTypeName, "::/infrastructure/tunnel/tunnel/tunnel_a_car.tunnel", "fallback path")
			tunnels = tunnels + 1
		end
	end
	assert(tunnels > 0, "tunnel edges")
end)

test("median: every _() key of the median's con and its side streets exists in all 13 languages; the removed options' keys are gone", function()
	local f = assert(io.open(root .. "/strings.json")); local s = f:read("*a"); f:close()
	local c = ""
	for _, path in ipairs({ "median.con.lua", "streets/median_side_r.street_template.lua", "streets/median_side_l.street_template.lua",
		"streets/median_c_side_r.street_template.lua", "streets/median_c_side_l.street_template.lua", "streets/median_inner.edge.lua" }) do
		local cf = assert(io.open(root .. "/content/road_tunnel_ramp/" .. path)); c = c .. cf:read("*a"); cf:close()
	end
	local keys = {}
	for key in c:gmatch('_%("([%w_]+)"%)') do keys[#keys + 1] = key end
	assert(#keys > 20, "string scan found too few keys")
	for _, lang in ipairs(LANGS) do
		local block = assert(s:match('\n\t"' .. lang .. '": (%b{})'), lang)
		for _, key in ipairs(keys) do
			local value = block:match('"' .. key .. '"%s*:%s*"([^"]*)"')
			assert(value and value ~= "", lang .. ": " .. key .. " missing or empty")
		end
		for _, gone in ipairs({ "rtr_median_lanes_", "rtr_median_join", "rtr_median_link", "rtr_median_tram",
			"rtr_median_side_stub", "rtr_median_split_piece", "rtr_median_ramp_", "rtr_median_exit", "rtr_median_fork" }) do
			assert(not block:find('"' .. gone, 1, true), lang .. ": " .. gone .. " left")
		end
	end
end)

-- The approach's centre street in the build menu too (the user, 2026-12-12:
-- 「中央のランプ部分の道路の話です」, asked whether to put it there: 「はい」),
-- next to the side street; its e2e stand-ins and tram copies stay hidden.
test("car only: ramp_car_only is in the street menu next to the side street; bare, town_style and the tram copies stay hidden", function()
	local STREETS = "road_tunnel_ramp::/road_tunnel_ramp/streets/"
	local t = templateOf(STREETS .. "ramp_car_only.street_template")
	local cats = t.menuCategory and t.menuCategory.categories
	assert(cats and #cats == 1, "one menu category")
	eq(cats[1].category, "roads_small", "with the small streets, as the side street")
	eq(cats[1].order, 147, "after the side street (145), before the base extra-small ones (150)")
	local side = templateOf(STREETS .. "median_side_r.street_template").menuCategory.categories[1]
	eq(side.category, cats[1].category, "the side street's category")
	assert(side.order < cats[1].order and cats[1].order < 150, "between the side street and the extra-small ones")
	eq(t.availability.yearFrom, 0, "yearFrom"); eq(t.availability.yearTo, 0, "yearTo")
	-- not locked, as the side street: no base street in the menu from the
	-- start has initiallyLocked, so it might keep the entry locked [guess]
	eq(t.initiallyLocked, nil, "not locked")
	eq(t.simBuildable, nil, "towns do not build it")
	eq(t.roadType, "STREET", "a street")
	eq(t.description.name, "rtr_ramp_car_only_name", "name key")
	eq(t.description.description, "rtr_ramp_car_only_desc", "description key")
	for _, stem in ipairs({ "ramp_car_only_bare", "ramp_car_only_town_style" }) do
		eq(templateOf(STREETS .. stem .. ".street_template").menuCategory, nil, stem .. " hidden")
	end
	for _, lanes in ipairs({ "b", "f", "k" }) do
		for _, power in ipairs({ "tram", "etram" }) do
			local stem = "tram_ramp_car_only_" .. lanes .. "_" .. power
			local c = templateOf(STREETS .. stem .. ".street_template")
			eq(c.menuCategory, nil, stem .. " hidden")
			eq(c.initiallyLocked, true, stem .. " locked")
			-- the copies drop the menu entry's comment with it
			local f = assert(io.open(root .. "/content/road_tunnel_ramp/streets/" .. stem .. ".street_template.lua"))
			local copy = f:read("*a"); f:close()
			assert(not copy:find("In the build menu", 1, true), stem .. " keeps the menu comment")
		end
	end
	-- the name in the menu, in every language, says what the street is
	local sf = assert(io.open(root .. "/strings.json")); local s = sf:read("*a"); sf:close()
	for _, lang in ipairs(LANGS) do
		local block = assert(s:match('\n\t"' .. lang .. '": (%b{})'), lang)
		local name = block:match('"rtr_ramp_car_only_name"%s*:%s*"([^"]*)"')
		assert(name and name ~= "", lang .. ": name")
		assert(name:find("8", 1, true), lang .. ": name gives the width")
	end
	local ja = s:match('\n\t"ja": (%b{})')
	eq(ja:match('"rtr_ramp_car_only_name"%s*:%s*"([^"]*)"'), "車専用道路（2車線 歩道なし 幅8m）", "ja name, as the setting's 「2車線 車専用 歩道なし 幅8m」")
	eq(s:match('\n\t"en": (%b{})'):match('"rtr_ramp_car_only_name"%s*:%s*"([^"]*)"'), "Motor vehicle street (two lanes, no sidewalk, 8m)", "en name")
end)

-- The side street in the build menu (the user, 2026-11-24: 「側道用の道路を
-- MODで提供します。片側にしか歩道がない一方通行です。ツールシルエットは流用で
-- OK。」), the right-hand one only (「左右二種類いります？一方通行を正しく引いたら
-- いつも右が歩道側になりませんか？」): the others stay hidden.
test("median: median_side_r is in the street menu with the base one-way small streets; _l and the two-lane ones stay hidden", function()
	local STREETS = "road_tunnel_ramp::/road_tunnel_ramp/streets/"
	local t = templateOf(STREETS .. "median_side_r.street_template")
	local cats = t.menuCategory and t.menuCategory.categories
	assert(cats and #cats == 1, "one menu category")
	eq(cats[1].category, "roads_small", "with the small town streets")
	eq(cats[1].order, 145, "after the base one-way small ones (100-140), before the extra-small ones (150)")
	eq(t.availability.yearFrom, 0, "yearFrom"); eq(t.availability.yearTo, 0, "yearTo")
	assert(not t.initiallyLocked, "not locked")
	eq(t.roadType, "STREET", "a street")
	eq(t.description.name, "rtr_median_side_name", "name key")
	eq(t.description.description, "rtr_median_side_desc", "description key")
	-- one lane and no second sidewalk: the base one-way small icon shows two lanes and two
	-- sidewalks, the base small highway one lane with an arrow (user 2026-12-01)
	eq(t.description.icon, "::/infrastructure/street/highway/highway_new_small.tga", "the base small highway icon")
	eq(t.description.previewIcon, "::/infrastructure/street/highway/highway_new_small_preview.tga", "the base small highway preview")
	-- the trench side's parcel stop stays, so built from the menu it takes no
	-- houses on its left either
	eq(t.defaultEdgeDecorations[1][1], STREETS .. "median_inner.edge", "decoration kept")
	eq(t.defaultEdgeDecorations[1][2], true, "on the left")
	for _, stem in ipairs({ "median_side_l", "median_c_side_r", "median_c_side_l" }) do
		eq(templateOf(STREETS .. stem .. ".street_template").menuCategory, nil, stem .. " hidden")
	end
	-- the left-hand twin keeps the same icon and preview, out of the menu or not
	local twin = templateOf(STREETS .. "median_side_l.street_template").description
	eq(twin.icon, t.description.icon, "median_side_l icon as r")
	eq(twin.previewIcon, t.description.previewIcon, "median_side_l preview as r")
	-- the order is not a base small street's
	local zip = os.getenv("HOME") .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/infrastructure/street.zip"
	local fh = io.open(zip, "rb")
	if not fh then print("     (base part skipped: street.zip not found)") return end
	fh:close()
	local lp = assert(io.popen(string.format("unzip -Z1 %q 2>/dev/null", zip)))
	local n, icons = 0, {}
	for member in lp:lines() do
		icons[member] = true
		if member:match("%.street_template%.lua$") then
			local p = assert(io.popen(string.format("unzip -p %q %q 2>/dev/null", zip, member)))
			local src = p:read("*a"); p:close()
			local env = setmetatable({ _ = function(x) return x end }, { __index = _G })
			local chunk = assert(loadstring(src, member)); setfenv(chunk, env); chunk()
			local b = env.data()
			for _, c in ipairs(b.menuCategory and b.menuCategory.categories or {}) do
				if c.category == "roads_small" then
					n = n + 1
					assert(c.order ~= cats[1].order, member .. " has order " .. c.order .. " too")
				end
			end
		end
	end
	lp:close()
	assert(n >= 15, "base small streets seen: " .. n)
	for _, ic in ipairs({ t.description.icon, t.description.previewIcon }) do
		local m = ic:gsub("^::/infrastructure/", ""):gsub("%.tga$", "@2x.tga")
		assert(icons[m], "base icon " .. m)
	end
end)

-- The side streets' lanes are symmetric about their middle (2026-12-12,
-- the user: 「Aにします」): the engine lays a street's node line on the
-- middle of its laneConfigs' width, so lane 3.5 + sidewalk 3 put the lane
-- off that line and it and its tram track stepped sideways where the side
-- street joined another (rta_side_test_1). An empty band on the wall side
-- evens it out within the same width (24m for entry 4).
test("median: every side street and its tram copies: lanes symmetric about the middle, the width kept, an empty band by the wall, the sidewalk outside", function()
	local STREETS = "road_tunnel_ramp::/road_tunnel_ramp/streets/"
	-- (stem, width, the lanes' widths left to right in the build direction)
	local cases = {
		{ "median_side_r", 6.5, { 1.5, 3.5, 1.5 } },
		{ "median_side_l", 6.5, { 1.5, 3.5, 1.5 } },
		{ "median_c_side_r", 11.5, { 1.75, 4, 4, 1.75 } },
		{ "median_c_side_l", 11.5, { 1.75, 4, 4, 1.75 } },
	}
	local n = 0
	for _, c in ipairs(cases) do
		local stem, W, widths = c[1], c[2], c[3]
		local right = stem:sub(-2) == "_r"
		for _, suffix in ipairs({ "", "_tram", "_tram_electrified" }) do
			local name = stem .. suffix
			local t = templateOf(STREETS .. name .. ".street_template")
			local L = t.laneConfigs
			n = n + 1
			eq(#L, #widths, name .. ": lane count")
			near(laneWidth(t), W, 1e-9, name .. ": the width kept")
			for i = 1, #L do
				near(L[i].width, widths[i], 1e-9, name .. " lane " .. i .. " width")
				-- mirrored about the middle
				near(L[i].width, L[#L + 1 - i].width, 1e-9, name .. " lane " .. i .. ": the same width as its mirror")
			end
			-- what lies left of the middle is as wide as what lies right of it
			local acc, mid = 0, nil
			for i = 1, #L do
				if math.abs(acc - W * 0.5) < 1e-9 then mid = i end
				acc = acc + L[i].width
			end
			-- (an odd count has a lane across the middle; it is the middle one)
			if #L % 2 == 1 then
				local before = 0
				for i = 1, (#L - 1) / 2 do before = before + L[i].width end
				near(before + L[(#L + 1) / 2].width * 0.5, W * 0.5, 1e-9, name .. ": the middle lane on the middle")
			else
				eq(mid, #L / 2 + 1, name .. ": a lane boundary on the middle")
			end
			-- the wall side (left of travel on _r, right on _l) carries nothing;
			-- the sidewalk is the other outer lane, the car lanes between
			local band = right and 1 or #L
			local sw = right and #L or 1
			local b = L[band]
			eq(#b.transportModes, 0, name .. ": the wall side's band carries nothing")
			eq(b.height, 0, name .. ": the band flat")
			eq(b.offset, 0, name .. ": the band's offset 0")
			assert(hasMode(L[sw], "PERSON"), name .. ": the sidewalk on the outer side")
			eq(L[sw].height, 0.15, name .. ": the sidewalk's height as before")
			eq(L[sw].offset, right and -0.15 or 0.15, name .. ": the sidewalk's offset as before")
			for i = 1, #L do
				if i ~= band and i ~= sw then
					assert(hasMode(L[i], "CAR") and not hasMode(L[i], "PERSON"), name .. " lane " .. i .. ": a car lane inside")
					assert(#L[i].transportModes > 0, name .. " lane " .. i .. ": no empty inner lane (\"Sidewalk in inner lane\")")
				end
			end
			-- the tram goes on a car lane only
			for i = 1, #L do
				if hasMode(L[i], "TRAM") then
					assert(hasMode(L[i], "CAR"), name .. " lane " .. i .. ": the track on a car lane")
				end
			end
			-- the decoration still on the wall side (true = left)
			eq(t.defaultEdgeDecorations[1][2], right, name .. ": no-houses decoration on the band's side")
		end
	end
	eq(n, 12, "four side streets, three kinds each")
end)

-- The side streets' tram copies (2026-12-08, 案 A: the game's Tram Track
-- Tool on a side street after the build). Written by
-- tools/make_tram_templates.py, named and styled as the base game's tram
-- streets are (X -> X_tram, X_tram_electrified, X's streetStyle): the
-- side street as it is, with the track on the car lane by the sidewalk.
test("median: each side street has a tram and an electrified tram copy: its style, lanes, sidewalk and wall-side decoration, the track on the car lane by the sidewalk, hidden", function()
	local STREETS = "road_tunnel_ramp::/road_tunnel_ramp/streets/"
	-- (stem, the 1-based lane with the track)
	-- (since 2026-12-12 an empty band on the wall side comes before the
	-- car lanes on _r and after them on _l)
	local cases = { { "median_side_r", 2 }, { "median_side_l", 2 }, { "median_c_side_r", 3 }, { "median_c_side_l", 2 } }
	local n = 0
	for _, c in ipairs(cases) do
		local stem, track = c[1], c[2]
		local src = templateOf(STREETS .. stem .. ".street_template")
		for _, power in ipairs({ "tram", "tram_electrified" }) do
			local name = stem .. "_" .. power
			local t = templateOf(STREETS .. name .. ".street_template")
			n = n + 1
			eq(t.streetStyle, src.streetStyle, name .. ": the side street's style")
			eq(t.streetStyle, STREETS .. stem .. ".street", name .. ": the style is the side street's own")
			eq(t.roadType, src.roadType, name .. ": roadType")
			eq(#t.laneConfigs, #src.laneConfigs, name .. ": lane count")
			near(laneWidth(t), laneWidth(src), 1e-9, name .. ": width")
			for i, lane in ipairs(t.laneConfigs) do
				local o = src.laneConfigs[i]
				local tag = name .. " lane " .. i
				for _, f in ipairs({ "forward", "height", "offset", "speed", "width" }) do
					eq(lane[f], o[f], tag .. " " .. f)
				end
				-- the source's modes, in order, then the track's on that lane only
				local want = {}
				for _, m in ipairs(o.transportModes) do want[#want + 1] = m end
				if i == track then
					assert(hasMode(o, "CAR") and not hasMode(o, "PERSON"), tag .. ": the track goes on a car lane")
					want[#want + 1] = "TRAM"
					if power == "tram_electrified" then want[#want + 1] = "ELECTRIC_TRAM" end
				end
				eq(table.concat(lane.transportModes, ","), table.concat(want, ","), tag .. " modes")
			end
			-- the car lane with the track is the one next to the sidewalk
			local sw
			for i, lane in ipairs(t.laneConfigs) do if hasMode(lane, "PERSON") then sw = i end end
			assert(sw == 1 or sw == #t.laneConfigs, name .. ": the sidewalk on an outer lane")
			eq(math.abs(sw - track), 1, name .. ": the track by the sidewalk")
			eq(hasMode(t.laneConfigs[track], "ELECTRIC_TRAM"), power == "tram_electrified", name .. ": catenary")
			-- the wall side keeps its no-houses decoration (the tool's
			-- modifier overrides edge decorations, construction_react_util.tl)
			eq(#t.defaultEdgeDecorations, 1, name .. ": one decoration")
			eq(t.defaultEdgeDecorations[1][1], STREETS .. "median_inner.edge", name .. ": decoration")
			eq(t.defaultEdgeDecorations[1][2], src.defaultEdgeDecorations[1][2], name .. ": decoration side")
			-- hidden and not locked: as the hidden side streets
			eq(t.menuCategory, nil, name .. ": hidden")
			eq(t.availability.yearFrom, 0, name .. ": yearFrom"); eq(t.availability.yearTo, 0, name .. ": yearTo")
			eq(t.initiallyLocked, nil, name .. ": not locked")
			eq(t.simBuildable, nil, name .. ": towns do not build it")
			for _, f in ipairs({ "cost", "maintenanceCost", "priority", "borderGroundTex", "fillGroundTex", "sidewalkFillGroundTex", "builderAudioRes" }) do
				eq(t[f], src[f], name .. ": " .. f)
			end
			eq(t.description.name, src.description.name, name .. ": name key")
			eq(t.description.description, src.description.description, name .. ": description key")
			eq(t.description.icon, src.description.icon, name .. ": icon")
		end
		-- the source keeps no track
		for _, lane in ipairs(src.laneConfigs) do
			assert(not hasMode(lane, "TRAM") and not hasMode(lane, "ELECTRIC_TRAM"), stem .. ": no track on the side street itself")
		end
	end
	eq(n, 8, "eight copies")
end)

-- 2026-11-24: 「プリセット設置が不可能ならスクリプト接続は無し。」 The game
-- script that laid the fork and the merge, its layout module, its settings
-- and its streets are gone; nothing in the mod names them any more.
test("median: no game script joins the side streets: no game script file, no fork / merge module, settings or streets", function()
	local p = assert(io.popen(string.format("cd %q && find content tools -type f | sort", root)))
	local n = 0
	for path in p:lines() do
		n = n + 1
		-- (the one game script left is the approach's tram lay-again (Unreleased):
		-- it joins nothing; rtr_menu_memory.gs.lua registers a guiUpdate only,
		-- the menu memory's read port)
		assert(not path:match("%.gs%.lua$") or path == "content/rtr_approach_tram.gs.lua"
			or path == "content/rtr_menu_memory.gs.lua", path .. ": a game script")
		for _, gone in ipairs({ "rtr_median_close", "median_close", "median_fork_", "fork22" }) do
			assert(not path:find(gone, 1, true), path .. ": " .. gone)
		end
		if path:match("%.lua$") then
			local f = assert(io.open(root .. "/" .. path)); local src = f:read("*a"); f:close()
			for _, gone in ipairs({ "rtr_median_close", "median_close", "median_fork_", "rtr_median_fork", "rtr_median_exit",
				"FORK22", "FORK_22", "fork22" }) do
				assert(not src:find(gone, 1, true), path .. " names " .. gone)
			end
		end
	end
	p:close()
	assert(n > 20, "files seen: " .. n)
	for _, k in ipairs({ "FORK_S", "FORK_22", "FORK22", "OPEN", "EXIT_SAME", "EXIT_SPLIT", "forkOf", "fork22PlanOf" }) do
		eq(medianGeo[k], nil, "median_geometry." .. k)
	end
	local lay = medianGeo.layout(medianGeo.spec(medianCap, {}), {})
	eq(lay.exit, nil, "no exit in the layout"); eq(lay.fork, nil, "no fork in the layout")
	-- the 2+2 plan's fixed 110m approach is gone with it: the slider is read
	eq(medianGeo.spec(medianCap, { rtr_median_fork = 2, rtr_approach = 40 }).approach, 40, "approach from the slider")
end)

test("median: no content file names a street template, mesh or script that is not there", function()
	local p = io.popen('find "' .. root .. '/content" -name "*.lua"')
	local n = 0
	for path in p:lines() do
		local f = assert(io.open(path)); local src = f:read("*a"); f:close()
		do
			for ref in src:gmatch('road_tunnel_ramp::(/[%w_/]+%.[%w_]+)') do
				local file = root .. "/content" .. ref
				local ok = io.open(file) or io.open(file .. ".lua")
				assert(ok, path:match("content/.*$") .. " names " .. ref)
				ok:close()
				n = n + 1
			end
			for stem in src:gmatch('streets/([%w_]+)%.street_template') do
				local ok = io.open(root .. "/content/road_tunnel_ramp/streets/" .. stem .. ".street_template.lua")
				assert(ok, path:match("content/.*$") .. " names " .. stem)
				ok:close()
				n = n + 1
			end
		end
	end
	p:close()
	assert(n > 10, "references checked: " .. n)
end)


------------------------------------------------------------------------
-- lidwidth (2026-11-23): the retaining-wall band and the portal cover
-- band end on one line. Asked: 「擁壁エリアと蓋のエリアの幅が違うと間に地面
-- が見えるので、この2つのエリアの幅は合わせてしまったほうがいいかもしれ
-- ません」. On the full-width ramp the cover reached outer + 4 and the coping
-- outer + 2.4, so ground showed in a 1.6m notch in front of the cover; the
-- cover now ends at the coping's edge (the narrower one), and the trench
-- coping stops where the cover starts.
------------------------------------------------------------------------
do
	local rampBefore = loadData("/tests/fixtures/ramp_before_lidwidth.script.lua")
	-- y range of a concrete.mdl piece (y -0.225..0.225) and its x range.
	local function concreteY(m)
		local t = m.transf
		local hw = math.abs(t[6]) * 0.225
		return t[14] - hw, t[14] + hw, t[13], t[13] + t[1]
	end
	local cases = {}
	for st = 1, 7 do
		for _, count in ipairs({ 1, 2, 3 }) do
			cases[#cases + 1] = { rtr_street = st, rtr_count = count, constructOpt56 = 100, constructOpt78 = 16 }
		end
	end
	for _, L in ipairs({ 40, 72, 400 }) do cases[#cases + 1] = { rtr_street = 3, constructOpt56 = L, constructOpt78 = 25, rtr_curvature = 5 } end
	cases[#cases + 1] = { rtr_street = 4, rtr_count = 3, rtr_direction = 2, rtr_side = 2, rtr_approach = 50, constructOpt78 = 13 }
	cases[#cases + 1] = { rtr_street = 1, rtr_count = 2, rtr_approach = 2, rtr_curvature = 1 }
	local slopes = { { 0, 0 }, { 8, 5 }, { -8, 3 }, { 0, 12 }, { -20, -20 }, { 15, 0 } }

	test("lidwidth: the coping's and the cover's outer edges are one line, and the cover starts where the coping ends", function()
		for i, p in ipairs(cases) do
			for _, sl in ipairs(slopes) do
				local q = {}
				for k, v in pairs(p) do q[k] = v end
				q.rtr_ground_along, q.rtr_ground_across = sl[1], sl[2]
				local r = oneBox(script.updateFn(defaultCap(), q))
				local tag = string.format("case %d along %d across %d", i, sl[1], sl[2])
				local cover = modelsByTagPrefix(r, "portal_top_cover")
				eq(#cover, 1, tag .. ": one cover")
				local ly0, ly1, lx0 = concreteY(cover[1])
				near(ly0, -ly1, 1e-9, tag .. ": cover centred")
				for _, side in ipairs({ -1, 1 }) do
					local walls = modelsByTagPrefix(r, "wall_" .. side .. "_")
					local copings = modelsByTagPrefix(r, "coping_" .. side .. "_")
					assert(#walls > 0 and #copings > 0, tag .. ": walls and coping on side " .. side)
					-- the wall line, and its faces (the wall is 1.2m thick)
					local wallY = walls[1].transf[14]
					local wIn, wOut = math.abs(wallY) - 0.6, math.abs(wallY) + 0.6
					local endX = 0
					for _, m in ipairs(copings) do
						local y0, y1, x0, x1 = concreteY(m)
						local cin, cout = math.min(math.abs(y0), math.abs(y1)), math.max(math.abs(y0), math.abs(y1))
						near(cout, ly1, 1e-9, tag .. " side " .. side .. ": coping edge on the cover edge")
						assert(cin < wIn and cout > wOut, tag .. ": the coping covers the wall top")
						endX = math.max(endX, x1)
					end
					near(endX, lx0, 1e-9, tag .. " side " .. side .. ": coping ends where the cover starts")
				end
				-- the terrain under the cover and the shoulders beside it
				-- keep the 0.25m margin past the new edge
				local lists = r.subconstructions[1].terrainAlignmentLists
				for _, v in ipairs(lists[3].faces[1]) do near(math.abs(v[2]), ly1 + 0.25, 1e-9, tag .. ": cover face edge") end
				for _, f in ipairs(lists[4].faces) do
					for _, v in ipairs(f) do assert(math.abs(v[2]) <= ly1 + 0.25 + 1e-9, tag .. ": lid support inside the margin") end
				end
			end
		end
	end)

	test("lidwidth: on level ground and along-only slopes the edges, snap, cost, walls and floor are those of the build before (1.0.0's 36m cover, 1.2.2's 2m approach, walls to portalX)", ringToPortal(approachFrom2(lid36(withoutDescent(function()
		for i, p in ipairs(cases) do
			for _, sl in ipairs({ { nil, nil }, { 0, 0 }, { 8, 0 }, { -8, 0 } }) do
				local q = {}
				for k, v in pairs(p) do q[k] = v end
				q.rtr_ground_along, q.rtr_ground_across = sl[1], sl[2]
				local old = rampBefore.updateFn(defaultCap(), oldKeys(q))
				local new = asBefore(script.updateFn(defaultCap(), kept(q)), old)
				local tag = string.format("case %d along %s", i, tostring(sl[1]))
				deepEq(new.edgeLists, old.edgeLists, tag .. " edges")
				deepEq(new.snapPoint, old.snapPoint, tag .. " snap")
				eq(new.cost, old.cost, tag .. " cost")
				eq(new.bulldozeCost, old.bulldozeCost, tag .. " bulldoze cost")
				eq(new.maintenanceCost, old.maintenanceCost, tag .. " maintenance")
				deepEq(withoutBand(new), withoutBand(old), tag .. " models other than the cover and the trench coping")
				local nl, ol = new.subconstructions[1].terrainAlignmentLists, old.subconstructions[1].terrainAlignmentLists
				eq(#nl, #ol, tag .. " terrain lists")
				deepEq(nl[1], ol[1], tag .. " floor")
				if #nl > 4 then deepEq(nl[5], ol[5], tag .. " approach face") end
				-- the cover: same place along and in height, 1.6m narrower each side
				local nc = modelsByTagPrefix(new, "portal_top_cover")[1].transf
				local oc = modelsByTagPrefix(old, "portal_top_cover")[1].transf
				for k = 1, 16 do
					if k ~= 6 and k ~= 7 then eq(nc[k], oc[k], tag .. " cover transf[" .. k .. "]") end
				end
				near((oc[6] - nc[6]) * 0.225, 1.6, 1e-9, tag .. ": cover 1.6m narrower each side")
				-- the coping keeps its cross-section; only its run is shorter
				local ncp, ocp = modelsByTagPrefix(new, "coping_1_"), modelsByTagPrefix(old, "coping_1_")
				eq(ncp[1].transf[6], ocp[1].transf[6], tag .. " coping width")
				eq(ncp[1].transf[14], ocp[1].transf[14], tag .. " coping line")
				eq(ncp[1].transf[11], ocp[1].transf[11], tag .. " coping thickness")
			end
		end
	end)))))

	test("lidwidth: the model footprint gets narrower, never wider", function()
		local function maxY(r)
			local m = 0
			for _, mdl in ipairs(r.subconstructions[1].models) do
				local y0, y1 = concreteY(mdl)
				m = math.max(m, math.abs(y0), math.abs(y1))
			end
			return m
		end
		for i, p in ipairs(cases) do
			local old = rampBefore.updateFn(defaultCap(), oldKeys(p))
			local new = script.updateFn(defaultCap(), p)
			near(maxY(old) - maxY(new), 1.6, 1e-9, "case " .. i .. ": 1.6m narrower each side")
		end
	end)

end

------------------------------------------------------------------------
-- geometry (2026-11-23): the full-width ramp's shape moved to
-- ramp_geometry.lua, the first stage of rebuilding the median approach on
-- it (user: 「1. 作り直してください」). The move must not change one value
-- the script returns; the script before it is frozen in the fixture.
------------------------------------------------------------------------
do
	local rampBefore = loadData("/tests/fixtures/ramp_before_geometry.script.lua")
	local geometry = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
	-- slope, length, depth, curvature, approach and the one-way options,
	-- with the corners of each range and values the clamps must catch
	local variants = {
		{},
		{ constructOpt56 = 100, constructOpt78 = 16 },
		{ constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5, rtr_approach = 2 },
		{ constructOpt56 = 72, constructOpt78 = 13, rtr_curvature = 1, rtr_ground_along = 8, rtr_ground_across = 5 },
		{ constructOpt56 = 400, rtr_curvature = 2, rtr_ground_along = -8, rtr_ground_across = 3, rtr_direction = 2, rtr_side = 2 },
		{ constructOpt56 = 46, constructOpt78 = 25, rtr_curvature = 4, rtr_ground_along = -20, rtr_ground_across = -20, rtr_approach = 50 },
		{ constructOpt56 = 88, rtr_ground_along = 15, rtr_ground_across = 0, rtr_direction = 2 },
		{ constructOpt56 = 60, rtr_ground_along = -3, rtr_ground_across = -7, rtr_curvature = 4, rtr_side = 2 },
		{ rtr_ground_along = 0, rtr_ground_across = 12, constructOpt78 = 20 },
		{ rtr_ground_along = 20, rtr_ground_across = 20, constructOpt56 = 40, constructOpt78 = 10 },
		{ constructOpt56 = "abc", constructOpt78 = 0 / 0, rtr_curvature = 9, rtr_approach = -5, rtr_ground_along = 99 },
		{ constructOpt56 = "74", constructOpt78 = "14.5", rtr_curvature = 2.4, rtr_direction = 1.6 },
		-- steep uphill with a long approach: the portal is held at 8 / L
		{ constructOpt56 = 40, rtr_ground_along = 20, rtr_approach = 50 },
	}
	-- deepEq, but -0 and +0 differ too: the move must not change one bit
	local function sameBits(a, b, path)
		if type(a) ~= type(b) then error(path .. ": type " .. type(a) .. " ~= " .. type(b), 0) end
		if type(a) ~= "table" then
			if a ~= b or (a == 0 and 1 / a ~= 1 / b) then error(path .. ": " .. tostring(a) .. " ~= " .. tostring(b), 0) end
			return
		end
		for k, v in pairs(a) do sameBits(v, b[k], path .. "." .. tostring(k)) end
		for k in pairs(b) do
			if a[k] == nil then error(path .. "." .. tostring(k) .. ": missing", 0) end
		end
	end

	test("geometry: ramp.script returns exactly what it did before the move (7 streets x 1-3 x slope, length, depth, curvature) (1.0.0's 36m cover, 1.2.2's 2m approach, walls to portalX)", ringToPortal(approachFrom2(lid36(withoutDescent(function()
		local cap = defaultCap()
		local n = 0
		for st = 1, 7 do
			for count = 1, 3 do
				for i, v in ipairs(variants) do
					local p = { rtr_street = st, rtr_count = count }
					for k, x in pairs(v) do p[k] = x end
					local old = rampBefore.updateFn(cap, oldKeys(p))
					sameBits(asBefore(script.updateFn(cap, kept(p)), old), old,
						string.format("street %d count %d variant %d", st, count, i))
					n = n + 1
				end
			end
		end
		-- an empty menu (every value defaulted) too
		local old = rampBefore.updateFn(cap, {})
		sameBits(asBefore(script.updateFn(cap, kept({})), old), old, "empty params")
		assert(n == 7 * 3 * #variants, "cases run: " .. n)
	end)))))

	test("geometry: the tunnel fallback through api gives the same result as before (1.0.0's 36m cover, walls to portalX)", ringToPortal(lid36(withoutDescent(function()
		local cap = defaultCap()
		local savedApi = api
		local found = {}
		-- only the alternate path exists: both scripts must switch to it
		api = { res = { tunnelTypeRep = { find = function(ref)
			found[#found + 1] = ref
			return ref:find("/tunnel/tunnel/tunnel_", 1, true) and 7 or -1
		end } } }
		local ok, err = pcall(function()
			local p = { rtr_street = 4, rtr_count = 2, rtr_ground_along = 5 }
			local new, old = script.updateFn(cap, kept(p)), rampBefore.updateFn(cap, oldKeys(p))
			sameBits(asBefore(new, old), old, "alternate tunnel")
			local tunnels = 0
			for _, e in ipairs(new.edgeLists) do
				if e.edgeType == "TUNNEL" then
					eq(e.edgeTypeName, "::/infrastructure/tunnel/tunnel/tunnel_a_car.tunnel", "alternate name")
					tunnels = tunnels + 1
				end
			end
			assert(tunnels > 0, "tunnel edges")
			-- neither path: both refuse with the same message
			api.res.tunnelTypeRep.find = function() return -1 end
			local okNew, errNew = pcall(script.updateFn, cap, p)
			local okOld, errOld = pcall(rampBefore.updateFn, cap, p)
			assert(not okNew and not okOld, "a missing tunnel resource must stop both")
			eq(tostring(errNew):match("road_tunnel_ramp: .*$"), tostring(errOld):match("road_tunnel_ramp: .*$"), "same message")
		end)
		api = savedApi
		assert(ok, err)
	end))))

	-- half the y extent of a concrete.mdl piece (the mesh is 0.45m wide)
	local function halfY(m) return math.abs(m.transf[6]) * 0.225 end
	-- (own helpers: the median's tests above shadow portalXOf)
	local function tagged(r, prefix)
		local out = {}
		for _, m in ipairs(r.subconstructions[1].models) do
			if m.tag:sub(1, #prefix) == prefix then out[#out + 1] = m end
		end
		return out
	end
	local function firstTunnelX(r)
		local px
		for _, e in ipairs(r.edgeLists) do
			if e.edgeType == "TUNNEL" then
				local x = math.min(e.edges[1][1][1], e.edges[2][1][1])
				px = px and math.min(px, x) or x
			end
		end
		return px
	end

	test("geometry: layout's dimensions are the ones the built body uses", function()
		local cap = defaultCap()
		for st = 1, 7 do
			for count = 1, 3 do
				for i, v in ipairs(variants) do
					local p = { rtr_street = st, rtr_count = count }
					for k, x in pairs(v) do p[k] = x end
					local tag = string.format("street %d count %d variant %d", st, count, i)
					local spec = geometry.spec(cap, p)
					local r, g = geometry.build(spec)
					deepEq(r, script.updateFn(cap, p), tag .. ": build = ramp.script")
					-- the layout alone gives the same numbers
					local g2 = geometry.layout(spec)
					for _, k in ipairs({ "outer", "copingOut", "portalX", "lidA", "lidB", "runoutEnd", "D", "lift", "floorOuter", "shoulderOut" }) do
						eq(g2[k], g[k], tag .. ": layout." .. k)
					end
					-- wall centreline
					local walls = tagged(r, "wall_1_")
					eq(walls[1].transf[14], g.outer, tag .. ": wall on outer")
					eq(tagged(r, "wall_-1_")[1].transf[14], -g.outer, tag .. ": wall on -outer")
					-- coping's and lid's outer edge, lid's run
					local lids = tagged(r, "portal_top_cover_")
					local lid, lidEnd = tagged(oneBox(r), "portal_top_cover")[1], lids[#lids]
					near(halfY(lid), g.copingOut, 1e-9, tag .. ": lid edge on copingOut")
					local cp = tagged(r, "coping_1_")[1]
					near(cp.transf[14] + halfY(cp), g.copingOut, 1e-9, tag .. ": coping edge on copingOut")
					eq(lid.transf[13], g.lidA, tag .. ": lidA")
					eq(lidEnd.transf[13] + lidEnd.transf[1], g.lidB, tag .. ": lidB")
					-- portal and the runout's end
					-- (a portal within 1e-7 of the foot merges with t = 1, so
					-- the tunnel then starts at L: the script's own dedup)
					near(firstTunnelX(r), g.portalX, 1e-7 * g.L + 1e-9, tag .. ": portalX")
					local far = -math.huge
					for _, e in ipairs(r.edgeLists) do
						for _, nd in ipairs(e.edges) do
							if nd[1][1] > far then far = nd[1][1] end
							if nd[1][1] == g.runoutEnd then eq(nd[1][3], -g.D, tag .. ": runout end at -D") end
						end
					end
					eq(far, g.runoutEnd, tag .. ": runoutEnd")
					-- the floor's and the shoulders' outer edges
					local lists = r.subconstructions[1].terrainAlignmentLists
					near(math.abs(lists[1].faces[1][1][2]), g.floorOuter, 1e-12, tag .. ": floorOuter")
					local far2 = 0
					for _, f in ipairs(lists[2].faces) do
						for _, v in ipairs(f) do far2 = math.max(far2, math.abs(v[2])) end
					end
					near(far2, g.shoulderOut, 1e-12, tag .. ": shoulderOut")
					if i == #variants then near(g.portalX, 8, 1e-12, tag .. ": portal held at 8m") end
					-- the lid's height function is the one the lid is laid on
					near(lid.transf[15], g.lidZ(g.lidA, 0) - 0.3, 1e-12, tag .. ": lidZ")
				end
			end
		end
	end)

	test("geometry: a spec with another street type, count and width builds a body of that width", function()
		-- (what the median will pass: its own centre street, not a menu entry)
		local spec = geometry.spec(defaultCap(), {})
		spec.street = { ref = "road_tunnel_ramp::/test/centre.street_template", width = 20 }
		spec.count = 2
		local r, g = geometry.build(spec)
		for i, e in ipairs(r.edgeLists) do eq(e.params.type, spec.street.ref, "edge " .. i .. " template") end
		-- pitch 22 -> ys -11, 11; outer = 11 + 10 + 1; copingOut = outer + 2.4
		eq(g.ys[1], -11, "ys[1]")
		eq(g.ys[2], 11, "ys[2]")
		eq(g.outer, 22, "outer")
		near(g.copingOut, 24.4, 1e-12, "copingOut")
		eq(g.runoutEnd, spec.L + 30, "runoutEnd")
		-- two-way: both streets run toward the tunnel; one-way: divided
		eq(g.flows[1], 1, "two-way flow 1")
		eq(g.flows[2], 1, "two-way flow 2")
		spec.street = { ref = "x", width = 9, oneWay = true }
		local _, g1 = geometry.build(spec)
		eq(g1.flows[1], 1, "right-hand: -Y carriageway toward +X")
		eq(g1.flows[2], -1, "right-hand: +Y carriageway toward -X")
	end)

	test("geometry: a spec with a number missing is refused, not laid out from nil", function()
		for _, k in ipairs({ "L", "D", "count", "approach", "gx", "gy", "curvature", "direction", "side", "tunnelHeight" }) do
			local spec = geometry.spec(defaultCap(), {})
			spec[k] = nil
			local ok, err = pcall(geometry.layout, spec)
			assert(not ok and tostring(err):find("spec." .. k, 1, true), k .. ": " .. tostring(err))
		end
		local spec = geometry.spec(defaultCap(), {})
		spec.street = { ref = "x" }
		assert(not pcall(geometry.build, spec), "a street without a width")
	end)

	test("geometry: the module keeps no state, touches no engine global and leaves the spec alone", function()
		local spec = geometry.spec(defaultCap(), { rtr_street = 5, rtr_count = 3, rtr_ground_along = -6, rtr_ground_across = 4 })
		local before = {}
		for k, x in pairs(spec) do before[k] = x end
		local savedApi = api
		api = setmetatable({}, { __index = function(_, k) error("engine accessed: api." .. tostring(k)) end })
		local ok, err = pcall(function()
			local a = geometry.build(spec)
			local b = geometry.build(spec)
			deepEq(a, b, "same spec, same result")
			assert(a ~= b and a.edgeLists ~= b.edgeLists, "a fresh result each call")
		end)
		api = savedApi
		assert(ok, err)
		for k, x in pairs(before) do eq(spec[k], x, "spec." .. k) end
		eq(spec.D, 16, "spec keeps the menu depth; the clamp is the layout's")
		assert(require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua" == geometry, "one module table")
	end)

	test("geometry: ramp.script requires the module by the mod's own path and the module avoids functions TF3 lacks", function()
		local function read(rel)
			local f = assert(io.open(root .. "/" .. rel, "r"))
			local body = f:read("*a")
			f:close()
			return body
		end
		local scriptSrc = read("content/road_tunnel_ramp/ramp.script.lua")
		assert(scriptSrc:find('require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"', 1, true), "require line")
		local modSrc = read("content/road_tunnel_ramp/ramp_geometry.lua")
		for _, src in ipairs({ scriptSrc, modSrc }) do
			for _, bad in ipairs({ "dofile", "loadfile", "rawget", "rawequal", "collectgarbage", "debug%." , "os%.clock" }) do
				assert(not src:find(bad), "uses " .. bad)
			end
		end
		assert(not modSrc:find("api%."), "the module must not call the engine")
		assert(modSrc:find("\nreturn M\n?$"), "the module returns its table")
	end)
end

------------------------------------------------------------------------
-- car only (2026-11-23): rtr_street 8, two lanes with no sidewalk,
-- appended after the seven vanilla entries. User: 「一旦歩道ありはそのまま
-- 置いておいて、「歩道無し」版のパーツを作る感じですかね」「車専用でいいです」.
-- First it was the median's 8m centre (median_ramp_two_way, car lanes at
-- -2/+2); with town_new_small, country_new_small, town_new_medium or
-- highway_new_small snapped to its near end no car got through either way
-- [measured 2026-11-23 PS, reach drive]. Then its own 14m template
-- (streets/ramp_car_only) whose car lanes are town_new_small's, with 2m
-- shoulders for PERSON and CARGO, since with bare ones no car got in from a
-- snapped town_new_small while the approach was kept [measured PW]. With the
-- approach handed over cars pass [measured PC, PJ], so since 2026-11-24 the
-- shoulders are 0.5m and carry nothing and the lanes 3.5m: 0.5m, 3.5m,
-- 3.5m, 0.5m, 8m (the user: 「中央の道の幅がずいぶん太いイメージです」, then
-- 24m across from a four-lane street). These tests pin the layout.
------------------------------------------------------------------------
do
	local CAR_ONLY = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_car_only.street_template"
	local STREET_ZIP = os.getenv("HOME") .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/infrastructure/street.zip"
	local function zipText(member)
		local fh = io.open(STREET_ZIP, "rb")
		if not fh then return nil end
		fh:close()
		local p = assert(io.popen(string.format("unzip -p %q %q 2>/dev/null", STREET_ZIP, member)))
		local src = p:read("*a"); p:close()
		assert(src ~= "", "not in street.zip: " .. member)
		return src
	end
	-- Lane centres across the street, left to right: the widths laid side
	-- by side from -total/2, then the lane's offset added. This reproduces
	-- the measured lanes where a street meets the ramp (around --lanes,
	-- 2026-11-23): town_new_small sidewalk -6.35, cars -3/+3, sidewalk +6.35.
	local function lanesAcross(t)
		local total = 0
		for _, l in ipairs(t.laneConfigs) do total = total + l.width end
		local out, from = {}, -total / 2
		for _, l in ipairs(t.laneConfigs) do
			out[#out + 1] = { centre = from + l.width / 2 + l.offset, lane = l }
			from = from + l.width
		end
		return out
	end
	local function carLaneList(t)
		local out = {}
		for _, x in ipairs(lanesAcross(t)) do
			if hasMode(x.lane, "CAR") then out[#out + 1] = x end
		end
		return out
	end

	test("car only: the lane-centre rule gives the measured lanes of town_new_small", function()
		local src = zipText("street/town/town_new_small.street_template.lua")
		if not src then print("     (vanilla part skipped: street.zip not found)") return end
		local saved = data; data = false; assert(load(src))(); local t = data(); data = saved
		local got = {}
		for _, x in ipairs(lanesAcross(t)) do got[#got + 1] = string.format("%.2f", x.centre) end
		eq(table.concat(got, " "), "-6.35 -3.00 3.00 6.35", "town_new_small lanes as measured")
	end)

	test("car only: entry 8 is the 8m cars-only template, no raised sidewalk, 0.5m shoulders that carry nothing", function()
		local cap = defaultCap()
		local st = cap.streets[8]
		eq(st.ref, CAR_ONLY, "ref")
		eq(st.oneWay, nil, "two-way")
		local t = templateOf(CAR_ONLY)
		eq(st.width, laneWidth(t), "width = the template's lanes")
		eq(st.width, 8, "8m")
		eq(#t.laneConfigs, 4, "shoulder, two car lanes, shoulder")
		for i, lane in ipairs(t.laneConfigs) do
			eq(lane.height, 0, "lane " .. i .. ": no raised sidewalk")
		end
		-- the shoulders: 0.5m, nothing on them (2026-11-24; pedestrian
		-- shoulders were needed only while the approach was kept, PW / PC / PJ)
		for _, i in ipairs({ 1, 4 }) do
			eq(#t.laneConfigs[i].transportModes, 0, "shoulder " .. i .. " carries nothing")
			eq(t.laneConfigs[i].width, 0.5, "shoulder " .. i .. " 0.5m")
		end
		eq(t.pedestrianWalkPenalty, nil, "no walk penalty: no pedestrian lane")
		for _, i in ipairs({ 2, 3 }) do
			eq(table.concat(t.laneConfigs[i].transportModes, ","), "CAR,BUS,TRUCK", "lane " .. i .. " modes")
		end
		-- the menu: an eighth label and number, the default still 3
		local spec
		for _, prm in ipairs(loadData("/content/road_tunnel_ramp/ramp.con.lua").params) do
			if prm.key == "rtr_street" then spec = prm end
		end
		eq(#spec.values, 8, "labels")
		eq(spec.values[8], "rtr_street_car_only", "label key")
		eq(spec.numbers[8], 8, "number")
		eq(spec.numbers[spec.defaultIndex], 3, "default")
	end)

	test("car only: two 3.5m car lanes, one each way, at -1.75 / +1.75, with town_new_small's modes and speed", function()
		-- (3.5m since 2026-11-24, so the median from a four-lane street is 24m
		-- across; town_new_small's 5m lanes at -3 / +3 before. Off its
		-- centres, cars from a Small Street are for the e2e's reach [guess:
		-- the handed-over approach's start is an ordinary node])
		local own = carLaneList(templateOf(CAR_ONLY))
		eq(#own, 2, "two car lanes")
		near(own[1].centre, -1.75, 1e-9, "left car lane centre")
		near(own[2].centre, 1.75, 1e-9, "right car lane centre")
		for k = 1, 2 do
			eq(own[k].lane.width, 3.5, "car lane " .. k .. " 3.5m")
			eq(own[k].lane.offset, 0, "car lane " .. k .. " no offset")
		end
		eq(own[1].lane.forward, false, "left lane backward")
		eq(own[2].lane.forward, true, "right lane forward")
		local src = zipText("street/town/town_new_small.street_template.lua")
		if not src then print("     (vanilla part skipped: street.zip not found)") return end
		local saved = data; data = false; assert(load(src))(); local t = data(); data = saved
		local v = carLaneList(t)
		for k = 1, 2 do
			eq(table.concat(own[k].lane.transportModes, ","), table.concat(v[k].lane.transportModes, ","), "car lane " .. k .. " modes")
			eq(own[k].lane.speed, v[k].lane.speed, "car lane " .. k .. " speed")
		end
	end)

	test("car only: the shoulders are narrower than country_new_small's and the town sidewalk; the style draws no sidewalk", function()
		local t = templateOf(CAR_ONLY)
		local country = zipText("street/country/country_new_small.street_template.lua")
		if not country then print("     (vanilla part skipped: street.zip not found)") return end
		local town = zipText("street/town/town_new_small.street_template.lua")
		local saved = data; data = false
		assert(load(country))(); local c = data()
		assert(load(town))(); local w = data()
		data = saved
		assert(t.laneConfigs[1].width < c.laneConfigs[1].width, "left shoulder narrower than the country road's")
		assert(t.laneConfigs[4].width < c.laneConfigs[4].width, "right shoulder narrower than the country road's")
		assert(c.laneConfigs[1].width < w.laneConfigs[1].width, "the country road's narrower than the town sidewalk")
		-- a style without sidewalk materials, paved with town_new's
		local style = assert(t.streetStyle:match("^::/infrastructure/(street/.+)$"), t.streetStyle)
		local s = assert(zipText(style .. ".lua"))
		local paving = assert(s:match("sidewalkPaving%s*=%s*(%b{})"), "sidewalkPaving block")
		assert(not paving:find("name"), "the style draws no sidewalk paving")
		local curb = assert(s:match("sidewalkCurb%s*=%s*(%b{})"), "sidewalkCurb block")
		assert(not curb:find("name"), "the style draws no curb")
		assert(s:find("town_new_street_paving.mtl", 1, true), "town_new's paving")
		assert(t.borderGroundTex:find("town_street_border", 1, true), "town border ground")
		assert(t.fillGroundTex:find("town_street_fill", 1, true), "town fill ground")
		eq(t.country, nil, "not a country road")
	end)

	-- The e2e's stand-ins for entry 8 (rtr_car_only_variant, not in the menu).
	local BARE = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_car_only_bare.street_template"
	local TOWN_STYLE = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_car_only_town_style.street_template"
	local function streetZipMembers()
		local zip = STREET_ZIP
		local fh = io.open(zip, "rb")
		if not fh then return nil end
		fh:close()
		local p = assert(io.popen(string.format("unzip -Z1 %q 2>/dev/null", zip)))
		local out = {}
		for line in p:lines() do
			if line:match("%.street_template%.lua$") then out[#out + 1] = line end
		end
		p:close()
		return out
	end
	local function loadSrc(src)
		local saved = data; data = false; assert(load(src))(); local t = data(); data = saved
		return t
	end
	local function twoWayCars(t)
		local back, fwd = false, false
		for _, l in ipairs(t.laneConfigs) do
			if hasMode(l, "CAR") then
				if l.forward then fwd = true else back = true end
			end
		end
		return back and fwd
	end

	test("car only: every two-way street of the base game has pedestrian lanes first and last; entry 8 and its stand-ins have none (motor vehicles only)", function()
		local members = streetZipMembers()
		if not members then print("     (vanilla part skipped: street.zip not found)") else
			local n = 0
			for _, member in ipairs(members) do
				local t = loadSrc(zipText(member))
				if twoWayCars(t) then
					local lanes = t.laneConfigs
					assert(hasMode(lanes[1], "PERSON"), member .. ": first lane for pedestrians")
					assert(hasMode(lanes[#lanes], "PERSON"), member .. ": last lane for pedestrians")
					for i, l in ipairs(lanes) do
						assert(#l.transportModes > 0, member .. ": lane " .. i .. " carries something")
					end
					n = n + 1
				end
			end
			assert(n >= 20, "two-way base streets found: " .. n)
			-- the base game's road without a sidewalk: flat pedestrian lanes
			local c = loadSrc(zipText("street/country/country_new_small.street_template.lua"))
			eq(table.concat(c.laneConfigs[1].transportModes, ","), "PERSON,CARGO", "country_new_small shoulder")
			eq(c.laneConfigs[1].height, 0, "country_new_small shoulder flat")
		end
		for _, ref in ipairs({ CAR_ONLY, BARE, TOWN_STYLE }) do
			for i, l in ipairs(templateOf(ref).laneConfigs) do
				assert(not hasMode(l, "PERSON") and not hasMode(l, "CARGO"), ref .. ": lane " .. i .. " for no pedestrian or cargo")
			end
			eq(laneWidth(templateOf(ref)), 8, ref .. ": 8m, the width the body is laid for")
		end
	end)

	test("car only: the stand-ins are entry 8's template (bare, the same street since 2026-11-24) and it under the town style", function()
		local function strip(t, keepStyle)
			local q = {}
			for k, v in pairs(t) do q[k] = v end
			q.pedestrianWalkPenalty = nil
			-- entry 8's own template is in the build menu (2026-12-12), its stand-ins are not
			q.menuCategory = nil
			if not keepStyle then q.streetStyle = nil end
			local lanes = {}
			for i, l in ipairs(t.laneConfigs) do
				local m = {}
				for k, v in pairs(l) do m[k] = v end
				if i == 1 or i == #t.laneConfigs then m.transportModes = {} end
				lanes[i] = m
			end
			q.laneConfigs = lanes
			return q
		end
		local fixed, bare, town = templateOf(CAR_ONLY), templateOf(BARE), templateOf(TOWN_STYLE)
		deepEq(strip(bare, true), strip(fixed, true), "bare")
		eq(bare.pedestrianWalkPenalty, nil, "bare: no walk penalty (as at 6549c59)")
		eq(bare.streetStyle, fixed.streetStyle, "bare: the same style")
		deepEq(strip(town, false), strip(fixed, false), "town style")
		eq(town.streetStyle, "::/infrastructure/street/town/town_new.street", "town style: the base town style")
		eq(#town.laneConfigs[1].transportModes, 0, "town style: bare shoulders")
		-- not menu entries: no category, the same name and description keys
		for _, t in ipairs({ bare, town }) do
			eq(t.menuCategory, nil, "hidden")
			eq(t.description.name, fixed.description.name, "name key")
			eq(t.description.description, fixed.description.description, "description key")
		end
	end)

	test("car only: rtr_car_only_variant (not in the menu) swaps entry 8's edges for a stand-in and nothing else; entries 1-7 ignore it", function()
		local cap = defaultCap()
		eq(cap.streets[8].variants[1], BARE, "variant 2")
		eq(cap.streets[8].variants[2], TOWN_STYLE, "variant 3")
		for i = 1, 7 do eq(cap.streets[i].variants, nil, "entry " .. i .. " has no variants") end
		for _, prm in ipairs(loadData("/content/road_tunnel_ramp/ramp.con.lua").params) do
			assert(prm.key ~= "rtr_car_only_variant", "not a menu option")
		end
		local function types(r)
			local seen = {}
			for _, e in ipairs(r.edgeLists) do seen[e.params.type] = true end
			local out = {}
			for k in pairs(seen) do out[#out + 1] = k end
			table.sort(out)
			return table.concat(out, " ")
		end
		local function retyped(r, ref)
			for _, e in ipairs(r.edgeLists) do e.params.type = ref end
			return r
		end
		for _, extra in ipairs({ {}, { rtr_count = 3, constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5, rtr_approach = 2 },
		                         { rtr_count = 2, rtr_ground_along = 8, rtr_ground_across = 5, rtr_wall = 1 } }) do
			local function run(v)
				local p = { rtr_street = 8 }
				for k, x in pairs(extra) do p[k] = x end
				p.rtr_car_only_variant = v
				return script.updateFn(cap, p)
			end
			local base = run(nil)
			eq(types(base), CAR_ONLY, "no variant: entry 8's template")
			for _, v in ipairs({ 1, 0, -4, 1.4, "x" }) do
				deepEq(run(v), base, "variant " .. tostring(v) .. " = none")
			end
			eq(types(run(2)), BARE, "2: bare")
			eq(types(run(3)), TOWN_STYLE, "3: town style")
			eq(types(run(9)), TOWN_STYLE, "clamped to the last")
			eq(types(run(2.4)), BARE, "rounded")
			-- only the type changes: walls, lid, terrain, snap, cost the same
			deepEq(retyped(run(2), CAR_ONLY), base, "2: the same body")
			deepEq(retyped(run(3), CAR_ONLY), base, "3: the same body")
		end
		for i = 1, 7 do
			deepEq(script.updateFn(cap, { rtr_street = i, rtr_car_only_variant = 2 }), script.updateFn(cap, { rtr_street = i }), "entry " .. i)
		end
	end)

	test("car only: entries 1-7 keep their vanilla templates and widths", function()
		local want = {
			{ "::/infrastructure/street/highway/highway_new_small.street_template", 9 },
			{ "::/infrastructure/street/country/country_new_small.street_template", 14 },
			{ "::/infrastructure/street/town/town_new_small.street_template", 16 },
			{ "::/infrastructure/street/highway/highway_new_medium.street_template", 18 },
			{ "::/infrastructure/street/country/country_new_medium.street_template", 22 },
			{ "::/infrastructure/street/town/town_new_medium.street_template", 24 },
			{ "::/infrastructure/street/town/town_new_large.street_template", 32 },
		}
		local cap = defaultCap()
		for i, w in ipairs(want) do
			eq(cap.streets[i].ref, w[1], "entry " .. i)
			eq(cap.streets[i].width, w[2], "entry " .. i .. " width")
			local r = script.updateFn(cap, { rtr_street = i })
			-- the approach and runout; the descent is its sidewalk-less one
			for _, e in ipairs(r.edgeLists) do eq(e.params.type, expectedRefOf(e, cap.streets[i], 100), "entry " .. i .. " edges") end
		end
	end)

	-- A digest of the whole updateFn result: keys sorted, numbers to 10
	-- significant digits, so a change anywhere in edges, models, terrain or
	-- cost shows.
	local function serialize(v, out)
		local t = type(v)
		if t == "number" then out[#out + 1] = string.format("%.10g", v)
		elseif t == "string" then out[#out + 1] = string.format("%q", v)
		elseif t == "table" then
			local keys = {}
			for k in pairs(v) do keys[#keys + 1] = k end
			table.sort(keys, function(a, b)
				if type(a) == type(b) then return a < b end
				return type(a) < type(b)
			end)
			out[#out + 1] = "{"
			for _, k in ipairs(keys) do
				serialize(k, out); out[#out + 1] = "="; serialize(v[k], out); out[#out + 1] = ","
			end
			out[#out + 1] = "}"
		else out[#out + 1] = t .. ":" .. (t == "function" and "" or tostring(v)) end
	end
	local function digest(r)
		local out = {}
		serialize(r, out)
		local s = table.concat(out)
		local h = 5381
		for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
		return string.format("%d:%d", #s, h)
	end
	local DIGEST_VARIANTS = {
		{},
		{ rtr_count = 3, constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5, rtr_approach = 2 },
		{ rtr_count = 2, rtr_ground_along = 8, rtr_ground_across = 5, rtr_direction = 2, rtr_side = 2 },
	}
	-- Written by the same digest from 14daf1a (the commit before the
	-- cars-only template), entries 1-7 x the variants above.
	local BEFORE = {
		["1/1"] = "25744:729079730",
		["1/2"] = "17797:580990373",
		["1/3"] = "31370:215820704",
		["2/1"] = "25556:17799052",
		["2/2"] = "17710:95107883",
		["2/3"] = "31218:1558933238",
		["3/1"] = "25490:1390720038",
		["3/2"] = "17530:67046264",
		["3/3"] = "30990:1484340066",
		["4/1"] = "25763:1578554175",
		["4/2"] = "17760:1517251827",
		["4/3"] = "31166:214699055",
		["5/1"] = "25754:1710882019",
		["5/2"] = "17740:271263509",
		["5/3"] = "31170:1191063830",
		["6/1"] = "25697:1305470959",
		["6/2"] = "17552:284200333",
		["6/3"] = "31483:343614729",
		["7/1"] = "25686:729588324",
		["7/2"] = "17530:392816914",
		["7/3"] = "31817:1977434074",
	}

	test("car only: entries 1-7 build exactly what they built before the cars-only template (whole result digest) (1.0.0's 36m cover, 1.2.2's 2m approach, walls to portalX)", ringToPortal(approachFrom2(lid36(withoutDescent(function()
		local cap = defaultCap()
		local got = {}
		for i = 1, 7 do
			for v, extra in ipairs(DIGEST_VARIANTS) do
				local p = { rtr_street = i }
				for k, x in pairs(extra) do p[k] = x end
				got[#got + 1] = string.format('["%d/%d"] = "%s",', i, v, digest(asBefore(script.updateFn(cap, kept(p)))))
			end
		end
		if os.getenv("RTR_PRINT_DIGESTS") then print(table.concat(got, "\n")) end
		local n = 0
		for _, line in ipairs(got) do
			local key, d = line:match('^%["([%d/]+)"%] = "([^"]+)",$')
			eq(d, BEFORE[key], "entry/variant " .. key)
			n = n + 1
		end
		eq(n, 21, "cases")
	end)))))

	test("car only: every edge is the 8m template, each street one unbroken chain from the snapped near end to the runout", function()
		local cap = defaultCap()
		local n = 0
		for count = 1, 3 do
			for _, v in ipairs({ {}, { constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5, rtr_approach = 2 },
			                      { rtr_ground_along = 8, rtr_ground_across = 5, rtr_direction = 2, rtr_side = 2 } }) do
				local p = { rtr_street = 8, rtr_count = count }
				for k, x in pairs(v) do p[k] = x end
				local r = script.updateFn(cap, p)
				local tag = "count " .. count .. " case " .. n
				-- (pitch 10: the 8m street plus the 2m gap)
				local ys = {}
				for i = 1, count do ys[i] = (i - (count + 1) * 0.5) * 10 end
				for _, e in ipairs(r.edgeLists) do eq(e.params.type, CAR_ONLY, tag .. ": template") end
				for si, y in ipairs(ys) do
					local chain = edgesAtY(r, y)
					table.sort(chain, function(a, b) return a.edges[1][1][1] < b.edges[1][1][1] end)
					assert(#chain > 2, tag .. ": edges on y " .. y)
					for k, e in ipairs(chain) do
						local a, b = e.edges[1], e.edges[2]
						-- two-way: never reversed, so every edge runs toward the tunnel
						assert(b[1][1] > a[1][1], tag .. ": edge " .. k .. " runs toward +X")
						assert(a[2][1] > 0 and b[2][1] > 0, tag .. ": tangents toward +X")
						if k > 1 then
							local prev = chain[k - 1].edges[2]
							for c = 1, 3 do eq(prev[1][c], a[1][c], tag .. ": joint " .. k .. " coordinate " .. c) end
						end
					end
					-- the near end: the snapped street's node 0 at the snap point
					local first = chain[1]
					eq(first.edges[1][1][1], -math.max(p.rtr_approach or 20, rampGeo.APPROACH_MIN), tag .. ": near end x")
					if si == 1 then
						eq(first.snapNodes[1], 0, tag .. ": near end snaps")
						eq(r.snapPoint.transf[13], first.edges[1][1][1], tag .. ": snap point x")
						eq(r.snapPoint.transf[14], y, tag .. ": snap point y")
						eq(r.snapPoint.transportModes[1], "CAR", tag .. ": snap for cars")
					else
						eq(#first.snapNodes, 0, tag .. ": other near ends stay free")
						eq(first.freeNodes[1], 0, tag .. ": free near end")
					end
					-- the far end: tunnel, snappable for the player's tunnel
					local last = chain[#chain]
					eq(last.edgeType, "TUNNEL", tag .. ": runout in tunnel")
					eq(last.snapNodes[1], 1, tag .. ": far end snaps")
				end
				-- the body: walls 1m outside the outer carriageway edge
				local outer = (count - 1) * 5 + 4 + 1
				local wall
				for _, m in ipairs(r.subconstructions[1].models) do
					if m.tag == "wall_1_0_1" then wall = m end
				end
				eq(wall.transf[14], outer, tag .. ": wall line")
				n = n + 1
			end
		end
		eq(n, 9, "cases run")
	end)
end

------------------------------------------------------------------------
-- wall width (2026-11-23): rtr_wall picks the retaining wall per side,
-- street edge to the outer edge of its top. User: 「擁壁幅を選べるように
-- するのは面倒？」, then yes to two buttons, thin (2.0m: 0.5m clear, 1.0m
-- wall, 0.5m top band, a 0.25m parapet 1.1m over the ground; research
-- notes median_ramp_widths/retaining_wall_research.md) and thick (3.4m,
-- the earlier body), short labels, thin first.
------------------------------------------------------------------------
do
	local geometry = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
	-- the script frozen before the option (and before the module)
	local wallBefore = loadData("/tests/fixtures/ramp_before_geometry.script.lua")
	local function halfY(m) return math.abs(m.transf[6]) * 0.225 end
	local function tagged(r, prefix)
		local out = {}
		for _, m in ipairs(r.subconstructions[1].models) do
			if m.tag:sub(1, #prefix) == prefix then out[#out + 1] = m end
		end
		return out
	end
	local VARIANTS = {
		{},
		{ rtr_count = 3, constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5, rtr_approach = 2 },
		{ rtr_count = 2, rtr_ground_along = 8, rtr_ground_across = 5, rtr_direction = 2, rtr_side = 2 },
		{ rtr_ground_along = -8, rtr_ground_across = -6, constructOpt56 = 60 },
	}
	local function with(p, extra)
		local q = {}
		for k, x in pairs(p) do q[k] = x end
		for k, x in pairs(extra) do q[k] = x end
		return q
	end

	test("wall: the menu offers 1.5m and 3.4m as buttons, thin first and the initial setting", function()
		local spec
		for _, prm in ipairs(loadData("/content/road_tunnel_ramp/ramp.con.lua").params) do
			if prm.key == "rtr_wall" then spec = prm end
		end
		assert(spec, "rtr_wall param")
		eq(spec.uiType, "Button", "buttons")
		eq(table.concat(spec.values, ","), "rtr_wall_thin,rtr_wall_thick", "labels")
		eq(table.concat(spec.numbers, ","), "1,2", "numbers")
		eq(spec.numbers[spec.defaultIndex], 1, "thin by default")
		eq(geometry.WALLS[1].key, "thin", "1 = thin")
		eq(geometry.WALLS[2].key, "thick", "2 = thick")
		-- the wall model is 0.45 wide, so its y scale and half thickness agree
		for _, w in ipairs(geometry.WALLS) do near(w.scale * 0.225, w.half, 1e-3, w.key .. ": scale and half") end
		local f = assert(io.open(root .. "/strings.json")); local s = f:read("*a"); f:close()
		for _, lang in ipairs(LANGS) do
			local block = s:match('\n\t"' .. lang .. '": (%b{})')
			eq(block:match('"rtr_wall_thin"%s*:%s*"([^"]*)"'), "1.5m", lang .. " thin label")
			eq(block:match('"rtr_wall_thick"%s*:%s*"([^"]*)"'), "3.4m", lang .. " thick label")
		end
	end)

	test("wall: spec reads rtr_wall (1 thin, 2 thick, clamped); without it the thick wall, as before the option", function()
		local cap = defaultCap()
		eq(geometry.spec(cap, { rtr_wall = 1 }).wall, geometry.WALLS[1], "1")
		eq(geometry.spec(cap, { rtr_wall = 2 }).wall, geometry.WALLS[2], "2")
		eq(geometry.spec(cap, {}).wall, geometry.WALLS[2], "missing")
		eq(geometry.spec(cap, { rtr_wall = 9 }).wall, geometry.WALLS[2], "clamped high")
		eq(geometry.spec(cap, { rtr_wall = -3 }).wall, geometry.WALLS[1], "clamped low")
		eq(geometry.spec(cap, { rtr_wall = "x" }).wall, geometry.WALLS[2], "not a number")
		local spec = geometry.spec(cap, {})
		spec.wall = nil
		local ok, err = pcall(geometry.layout, spec)
		assert(not ok and tostring(err):find("spec.wall", 1, true), "no wall: " .. tostring(err))
		spec.wall = { centre = 1 }
		ok, err = pcall(geometry.layout, spec)
		assert(not ok and tostring(err):find("spec.wall.half", 1, true), "incomplete wall: " .. tostring(err))
	end)

	test("wall: thick (3.4m) builds exactly what the ramp built before the option (every entry, whole result) (1.0.0's 36m cover, 1.2.2's 2m approach, walls to portalX)", ringToPortal(approachFrom2(lid36(withoutDescent(function()
		local cap = defaultCap()
		local n = 0
		for st = 1, #cap.streets do
			for _, v in ipairs(VARIANTS) do
				local p = with(v, { rtr_street = st })
				-- against the frozen script, so it holds whatever a missing key means
				local old = wallBefore.updateFn(cap, oldKeys(p))
				deepEq(asBefore(script.updateFn(cap, with(p, { rtr_wall = 2, rtr_approach_hand_over = 0 })), old), old, "street " .. st)
				n = n + 1
			end
		end
		eq(n, 8 * #VARIANTS, "cases")
		-- written out: 0.4m clear, the 1.2m wall, the coping 1.8m past it
		local g = geometry.layout(geometry.spec(cap, { rtr_wall = 2 }))
		near(g.copingOut - (g.outer - 1.0), 3.4, 1e-12, "3.4m from the street edge")
		eq(#tagged(geometry.build(geometry.spec(cap, { rtr_wall = 2 })), "parapet_"), 0, "no parapet")
	end)))))

	test("wall: thin (1.5m) is the wall on the street edge, a 1.0m wall and a 0.5m top band; the lid, floor and banks follow", withoutDescent(function()
		local cap = defaultCap()
		local n = 0
		for st = 1, #cap.streets do
			for vi, v in ipairs(VARIANTS) do
				local p = with(v, { rtr_street = st, rtr_wall = 1 })
				local tag = string.format("street %d variant %d", st, vi)
				local spec = geometry.spec(cap, p)
				local r, g = geometry.build(spec)
				deepEq(r, script.updateFn(cap, p), tag .. ": build = ramp.script")
				local g2 = geometry.layout(spec)
				for _, k in ipairs({ "outer", "copingOut", "portalX", "lidA", "lidB", "floorOuter", "shoulderOut", "shoulderIn" }) do
					eq(g2[k], g[k], tag .. ": layout." .. k)
				end
				local edge = g.halfSpread + g.halfWidth  -- the outermost street's outer edge
				near(g.outer - edge, 0.5, 1e-12, tag .. ": wall centre 0.5m out (half the wall, no clearance)")
				near(g.copingOut - edge, 1.5, 1e-12, tag .. ": 1.5m from the street edge")
				for _, side in ipairs({ -1, 1 }) do
					local walls = tagged(r, "wall_" .. side .. "_")
					assert(#walls > 0, tag .. ": walls")
					for _, w in ipairs(walls) do
						eq(w.transf[14], side * g.outer, tag .. ": wall line")
						near(halfY(w) * 2, 1.0, 1e-12, tag .. ": wall 1.0m thick")
						near(math.abs(w.transf[14]) - halfY(w) - edge, 0, 1e-12, tag .. ": the wall's inner face on the street edge")
					end
					local copings = tagged(r, "coping_" .. side .. "_")
					assert(#copings > 0, tag .. ": copings")
					for _, c in ipairs(copings) do
						local cin = math.abs(c.transf[14]) - halfY(c)
						local cout = math.abs(c.transf[14]) + halfY(c)
						near(cout, g.copingOut, 1e-9, tag .. ": coping edge on copingOut")
						near(cout - (g.outer + 0.5), 0.5, 1e-9, tag .. ": the top band 0.5m past the wall")
						assert(cin < g.outer - 0.5, tag .. ": coping covers the wall's inner edge")
					end
					-- the parapet: 0.25m, its inner face over the wall's, its
					-- top 1.1m over the ground, along the coping's run
					local pp = tagged(r, "parapet_" .. side .. "_")
					eq(#pp, #copings, tag .. ": a parapet piece per coping piece")
					for i, m in ipairs(pp) do
						near(halfY(m) * 2, 0.25, 1e-12, tag .. ": parapet 0.25m")
						near(math.abs(m.transf[14]) - halfY(m), g.outer - 0.5, 1e-12, tag .. ": parapet on the wall's inner edge")
						eq(m.transf[13], copings[i].transf[13], tag .. ": parapet starts with the coping")
						near(m.transf[15] + m.transf[11], g.surface(m.transf[13], m.transf[14]) + 1.1, 1e-9, tag .. ": parapet top 1.1m over the ground")
					end
				end
				local lid = tagged(oneBox(r), "portal_top_cover")[1]
				near(halfY(lid), g.copingOut, 1e-9, tag .. ": lid as wide as the walls")
				local lists = r.subconstructions[1].terrainAlignmentLists
				near(math.abs(lists[1].faces[1][1][2]), g.outer + 0.4, 1e-12, tag .. ": floor under the wall")
				local far, near2 = 0, math.huge
				for _, f in ipairs(lists[2].faces) do
					for _, v in ipairs(f) do
						far = math.max(far, math.abs(v[2]))
						near2 = math.min(near2, math.abs(v[2]))
					end
				end
				near(far, g.outer + 5.6, 1e-12, tag .. ": banks out to outer + 5.6 (the band 4.6m past the top, as on the thick wall)")
				near(g.shoulderIn, g.outer + 0.55, 1e-12, tag .. ": banks from just outside the wall")
				assert(near2 <= g.shoulderIn + 1e-12, tag .. ": banks reach in to the wall")
				for _, v in ipairs(lists[3].faces[1]) do near(math.abs(v[2]), g.copingOut + 0.25, 1e-12, tag .. ": cover face") end
				-- the street is the same: the edges do not move with the wall
				-- (but for a cross slope: the portal reads the ground at the
				-- lid's edges, so a narrower lid moves it)
				local thick = script.updateFn(cap, with(p, { rtr_wall = 2 }))
				if g.gy == 0 then
					deepEq(r.edgeLists, thick.edgeLists, tag .. ": edges as with the thick wall")
				end
				n = n + 1
			end
		end
		eq(n, 8 * #VARIANTS, "cases")
	end))

	test("wall: on a stated slope the thin wall's approach walls get parapets too; level ground has none", function()
		local cap = defaultCap()
		local level = script.updateFn(cap, { rtr_wall = 1 })
		eq(#tagged(level, "approach_parapet_"), 0, "level: none")
		local sloped = script.updateFn(cap, { rtr_wall = 1, rtr_ground_along = 6 })
		eq(#tagged(sloped, "approach_parapet_"), #tagged(sloped, "approach_coping_"), "sloped: one per approach coping")
		assert(#tagged(sloped, "approach_parapet_") > 0, "sloped: some")
	end)
end

------------------------------------------------------------------------
-- The near joint. Bug: a road of another type joined at the ramp's near
-- end let pedestrians in but no car (any ramp type, country_new_small
-- too), while the same type passed [measured 2026-11-23 PS, PW, PC]. The
-- flat approach is now handed over (both nodes free), so the joined road
-- meets an ordinary street's node, and the kept descent starts at a free
-- node, as the median's kept ramp does after its handed-over first piece.
------------------------------------------------------------------------
do
	local geometry = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
	-- every node of the result with its flags, keyed by position
	local function flagsAt(r)
		local out = {}
		for i, e in ipairs(r.edgeLists) do
			for n = 0, 1 do
				local pos = e.edges[n + 1][1]
				local key = string.format("%.6f,%.6f,%.6f", pos[1], pos[2], pos[3])
				local f = out[key] or { x = pos[1], y = pos[2], edges = {}, snap = 0, free = 0, kept = 0 }
				f.edges[#f.edges + 1] = i
				for _, k in ipairs(e.snapNodes) do if k == n then f.snap = f.snap + 1 end end
				for _, k in ipairs(e.freeNodes) do if k == n then f.free = f.free + 1 end end
				out[key] = f
			end
		end
		return out
	end
	local function isApproach(e, approach)
		local xa, xb = e.edges[1][1][1], e.edges[2][1][1]
		return math.min(xa, xb) < -1e-9 and math.abs(math.max(xa, xb)) < 1e-9
			and math.abs(math.abs(xa - xb) - approach) < 1e-9
	end
	local CASES = {}
	for st = 1, 8 do
		for count = 1, 3 do
			for _, dir in ipairs({ 1, 2 }) do
				for _, side in ipairs({ 1, 2 }) do
					CASES[#CASES + 1] = { rtr_street = st, rtr_count = count, rtr_direction = dir, rtr_side = side }
				end
			end
		end
	end
	CASES[#CASES + 1] = { rtr_approach = 2, constructOpt56 = 40, constructOpt78 = 25 }
	CASES[#CASES + 1] = { rtr_approach = 50, rtr_ground_along = 8, rtr_ground_across = -5, rtr_count = 2 }
	CASES[#CASES + 1] = {}

	test("joint: every street's flat approach is handed over (both nodes free); only the snapping one snaps, at its start", function()
		local cap = defaultCap()
		for ci, p in ipairs(CASES) do
			local r = script.updateFn(cap, p)
			local g = geometry.layout(geometry.spec(cap, p))
			local tag = "case " .. ci
			local approaches, snaps = 0, 0
			for _, e in ipairs(r.edgeLists) do
				if isApproach(e, g.approach) then
					approaches = approaches + 1
					eq(e.edgeType, nil, tag .. ": approach is a surface edge")
					local f = {}
					for _, k in ipairs(e.freeNodes) do f[k] = true end
					assert(f[0] and f[1] and #e.freeNodes == 2, tag .. ": both approach nodes free, got {" .. table.concat(e.freeNodes, ",") .. "}")
					for _, k in ipairs(e.snapNodes) do
						near(e.edges[k + 1][1][1], -g.approach, 1e-9, tag .. ": the snap node is the approach start")
						near(e.edges[k + 1][1][2], g.ys[g.snapIdx], 1e-9, tag .. ": on the snapping street")
						snaps = snaps + 1
					end
				end
			end
			eq(approaches, g.count, tag .. ": one approach per street")
			eq(snaps, 1, tag .. ": one snap node")
			near(r.snapPoint.transf[13], -g.approach, 1e-9, tag .. ": the snap point stays at the approach start")
		end
	end)

	test("joint: the kept descent starts at a free node at x = 0; no other node of the kept edges is free; the runout end still snaps", function()
		local cap = defaultCap()
		for ci, p in ipairs(CASES) do
			local r = script.updateFn(cap, p)
			local g = geometry.layout(geometry.spec(cap, p))
			local tag = "case " .. ci
			-- the kept edges' free nodes are only the descents' starts
			for i, e in ipairs(r.edgeLists) do
				if not isApproach(e, g.approach) then
					for _, k in ipairs(e.freeNodes) do
						near(e.edges[k + 1][1][1], 0, 1e-9, tag .. " edge " .. i .. ": a kept edge's free node lies at x = 0")
						eq(e.edgeType, nil, tag .. " edge " .. i .. ": the descent's first piece is open (not tunnel)")
					end
				end
			end
			local junctions, runoutEnds = 0, 0
			for _, f in pairs(flagsAt(r)) do
				if math.abs(f.x) < 1e-9 then
					junctions = junctions + 1
					eq(#f.edges, 2, tag .. ": the approach and the descent meet at x = 0")
					eq(f.free, 2, tag .. ": free in both lists at x = 0")
					eq(f.snap, 0, tag .. ": no snap at x = 0")
				elseif f.x > g.L then
					if #f.edges == 1 then
						runoutEnds = runoutEnds + 1
						eq(f.snap, 1, tag .. ": runout end snaps")
						eq(f.free, 0, tag .. ": runout end kept")
					end
				end
			end
			eq(junctions, g.count, tag .. ": one joint per street")
			eq(runoutEnds, g.count, tag .. ": one runout end per street")
		end
	end)

	test("joint: hand-over 0 keeps the approach (the layout before); the two differ in free nodes only", function()
		local cap = defaultCap()
		local function strip(r)
			local q = {}
			for k, v in pairs(r) do q[k] = v end
			q.edgeLists = {}
			for i, e in ipairs(r.edgeLists) do
				local c = {}
				for k, v in pairs(e) do c[k] = v end
				c.freeNodes = nil
				q.edgeLists[i] = c
			end
			return q
		end
		for ci, p in ipairs(CASES) do
			local on, off = script.updateFn(cap, p), script.updateFn(cap, kept(p))
			deepEq(strip(on), strip(off), "case " .. ci)
			local g = geometry.layout(geometry.spec(cap, p))
			-- kept: the snapping approach start not free, the others' starts free, nothing else
			for i, e in ipairs(off.edgeLists) do
				local want = {}
				if isApproach(e, g.approach) and #e.snapNodes == 0 then
					for k = 0, 1 do if e.edges[k + 1][1][1] < 0 then want[#want + 1] = k end end
				end
				eq(table.concat(e.freeNodes, ","), table.concat(want, ","), "case " .. ci .. " kept edge " .. i .. " free nodes")
			end
		end
	end)

	test("joint: rtr_approach_hand_over reads 1 / missing / junk as hand over, 0 and below 0.5 as kept, 1.5 and up as depot style", function()
		local cap = defaultCap()
		for _, v in ipairs({ { nil, true }, { 1, true }, { "1", true }, { "abc", true }, { 0 / 0, true },
				{ 0.5, true }, { 1.4, true }, { 0, false }, { "0", false }, { 0.4, false }, { -5, false } }) do
			local spec = geometry.spec(cap, { rtr_approach_hand_over = v[1] })
			eq(spec.handOver, v[2], "value " .. tostring(v[1]))
			eq(spec.approachDepotStyle, false, "value " .. tostring(v[1]) .. ": not depot style")
		end
		-- a spec made elsewhere without the field hands the approach over
		local spec = geometry.spec(cap, {})
		spec.handOver = nil
		local r = geometry.build(spec)
		eq(#r.edgeLists[1].freeNodes, 2, "nil handOver: approach handed over")
		spec.handOver = false
		eq(#geometry.build(spec).edgeLists[1].freeNodes, 0, "false: approach kept, the snapping start not free")
		-- 2 and the values rounding to it (above 2 clamps to 2)
		for _, v in ipairs({ 2, "2", 1.5, 99 }) do
			local d = geometry.spec(cap, { rtr_approach_hand_over = v })
			eq(d.handOver, false, "value " .. tostring(v) .. ": not handed over")
			eq(d.approachDepotStyle, true, "value " .. tostring(v) .. ": depot style")
		end
		-- depot style is read only with handOver false
		local d = geometry.spec(cap, { rtr_approach_hand_over = 2 })
		d.handOver = nil
		eq(#geometry.build(d).edgeLists[1].freeNodes, 2, "nil handOver builds as 1")
		d.handOver, d.approachDepotStyle = false, nil
		eq(#geometry.build(d).edgeLists[1].freeNodes, 0, "nil approachDepotStyle: kept as 0")
	end)

	local function depot(p)
		local q = {}
		for k, v in pairs(p or {}) do q[k] = v end
		q.rtr_approach_hand_over = 2
		return q
	end

	test("joint: hand-over 2 (depot style) frees each approach's outer end only; the snapping one snaps there; x = 0 and the descent stay kept", function()
		local cap = defaultCap()
		for ci, p in ipairs(CASES) do
			local r = script.updateFn(cap, depot(p))
			local g = geometry.layout(geometry.spec(cap, depot(p)))
			local tag = "case " .. ci
			local approaches, snaps, frees = 0, 0, 0
			for i, e in ipairs(r.edgeLists) do
				if isApproach(e, g.approach) then
					approaches = approaches + 1
					eq(e.edgeType, nil, tag .. ": approach is a surface edge")
					local outer = e.edges[1][1][1] < 0 and 0 or 1
					eq(table.concat(e.freeNodes, ","), tostring(outer), tag .. " edge " .. i .. ": only the outer end free")
					near(e.edges[outer + 1][1][1], -g.approach, 1e-9, tag .. ": the free node is the approach start")
					frees = frees + 1
					if #e.snapNodes > 0 then
						eq(table.concat(e.snapNodes, ","), tostring(outer), tag .. ": snaps at the same end it frees, as the depots' entrance")
						near(e.edges[outer + 1][1][2], g.ys[g.snapIdx], 1e-9, tag .. ": on the snapping street")
						snaps = snaps + 1
					end
				else
					eq(#e.freeNodes, 0, tag .. " edge " .. i .. ": a ramp edge stays in the construction")
				end
			end
			eq(approaches, g.count, tag .. ": one approach per street")
			eq(frees, g.count, tag .. ": every street's outer end free")
			eq(snaps, 1, tag .. ": one snap node")
			near(r.snapPoint.transf[13], -g.approach, 1e-9, tag .. ": the snap point stays at the approach start")
			local junctions, runoutEnds = 0, 0
			for _, f in pairs(flagsAt(r)) do
				if math.abs(f.x) < 1e-9 then
					junctions = junctions + 1
					eq(#f.edges, 2, tag .. ": the approach and the descent meet at x = 0")
					eq(f.free, 0, tag .. ": x = 0 not free")
					eq(f.snap, 0, tag .. ": no snap at x = 0")
				elseif f.x > g.L and #f.edges == 1 then
					runoutEnds = runoutEnds + 1
					eq(f.snap, 1, tag .. ": runout end snaps")
					eq(f.free, 0, tag .. ": runout end kept")
				end
			end
			eq(junctions, g.count, tag .. ": one joint per street")
			eq(runoutEnds, g.count, tag .. ": one runout end per street")
		end
	end)

	test("joint: hand-over 2 differs from 0 only in the snapping approach's free nodes", function()
		local cap = defaultCap()
		for ci, p in ipairs(CASES) do
			local k0, k2 = script.updateFn(cap, kept(p)), script.updateFn(cap, depot(p))
			eq(#k2.edgeLists, #k0.edgeLists, "case " .. ci .. ": edge count")
			local changed = 0
			for i, e in ipairs(k2.edgeLists) do
				local o = k0.edgeLists[i]
				if table.concat(e.freeNodes, ",") ~= table.concat(o.freeNodes, ",") then
					changed = changed + 1
					eq(#e.snapNodes, 1, "case " .. ci .. " edge " .. i .. ": only the snapping approach changes")
				end
				local a, b = {}, {}
				for k, v in pairs(e) do a[k] = v end
				for k, v in pairs(o) do b[k] = v end
				a.freeNodes, b.freeNodes = nil, nil
				deepEq(a, b, "case " .. ci .. " edge " .. i)
			end
			eq(changed, 1, "case " .. ci .. ": one edge changed")
			local a, b = {}, {}
			for k, v in pairs(k2) do a[k] = v end
			for k, v in pairs(k0) do b[k] = v end
			a.edgeLists, b.edgeLists = nil, nil
			deepEq(a, b, "case " .. ci .. ": models, terrain and snap point the same")
		end
	end)

	-- ramp_geometry.lua as it stood with the 0 / 1 switch only
	-- (tests/fixtures/ramp_geometry_before_depotstyle.lua).
	test("joint: adding hand-over 2 leaves 0, 1, missing and junk below 1.5 as they were (1.0.0's 36m cover, 1.2.2's 2m approach, walls to portalX)", ringToPortal(approachFrom2(lid36(withoutDescent(function()
		local cap = defaultCap()
		local before = assert(loadfile(root .. "/tests/fixtures/ramp_geometry_before_depotstyle.lua"))()
		for ci, p in ipairs(CASES) do
			-- the values that read as 0 or 1 before (above 1.5 now reads as 2)
			for _, v in ipairs({ 0, 1, "nil", 0.5, 0.4, 1.4, "abc", "1", -5, 0 / 0 }) do
				local q = {}
				for k, x in pairs(p) do q[k] = x end
				if v ~= "nil" then q.rtr_approach_hand_over = v end
				local old = before.build(before.spec(cap, oldKeys(q)))
				deepEq(asBefore(geometry.build(geometry.spec(cap, q)), old), old,
					"case " .. ci .. " hand-over " .. tostring(v))
			end
		end
	end)))))
end

------------------------------------------------------------------------
-- The street menu (1.0.0): the streets of this mod a player can pick there
-- are the one-lane side street with its sidewalk on the right
-- (median_side_r) and, since 2026-12-12, the approach's cars-only centre
-- (ramp_car_only); the other side streets, the descents, the stand-ins and
-- the tram copies are laid by the constructions only. The test streets
-- tried in the game on 2026-11-24 (test_*, "(test)" names) were removed
-- before release, with their strings.
------------------------------------------------------------------------
test("street menu: only median_side_r and ramp_car_only are in the build menu, no test streets are left", function()
	local p = assert(io.popen(string.format("cd %q && find content -name '*.street_template.lua' | sort", root)))
	local inMenu, n = {}, 0
	for path in p:lines() do
		local stem = path:match("([%w_]+)%.street_template%.lua$")
		assert(not stem:match("^test_"), path .. ": a test street is left")
		local t = loadData("/" .. path)
		assert(not tostring(t.description and t.description.name or ""):match("^rtr_test_"), path .. ": a test name key")
		local cats = t.menuCategory and t.menuCategory.categories or {}
		if #cats > 0 then inMenu[#inMenu + 1] = stem end
		n = n + 1
	end
	p:close()
	assert(n >= 7, "found only " .. n .. " templates")
	table.sort(inMenu)
	eq(table.concat(inMenu, ", "), "median_side_r, ramp_car_only", "templates in the menu")
	local t = templateOf("road_tunnel_ramp::/road_tunnel_ramp/streets/median_side_r.street_template")
	eq(t.menuCategory.categories[1].category, "roads_small", "with the small streets")
	eq(t.description.name, "rtr_median_side_name", "name key")
end)

------------------------------------------------------------------------
-- The engine's laneConfigs check (2026-11-24 crash: picking "(test) 24m 2+2
-- gap1" in the road tool, stdout 2026-11-23 18:43:16Z "Sidewalk in inner
-- lane" then "Assertion 'Valid(result.laneConfigs)' failed",
-- StreetShapeFactory.cpp:1042 CreateStreetContext) [measured]. Valid, read
-- from the TransportFever3 binary (build 40444; the function at 0x37901b0
-- called just before that assertion) [source]:
--   no lanes                                       -> "Too few lanes", false
--   1 or 2 lanes                                   -> true (nothing checked)
--   every lane but the first and the last: its transportModes bit set
--   must not be empty and must not have bit 0 (PERSON, the first
--   TransportMode in api/tealdef/api/type.d.tl)    -> else "Sidewalk in inner lane", false
-- Not checked by it (so not here): forward order, widths, heights, which
-- side a sidewalk is on. All 81 base templates pass; so do the 1684 on
-- mod.io in this cache (2026-11-24) [measured].
------------------------------------------------------------------------
-- TransportMode names (api/tealdef/api/type.d.tl): a misspelt one would set
-- no bit, so a lane of only that would carry nothing in the game.
local TRANSPORT_MODES = { PERSON = true, CARGO = true, CAR = true, BUS = true, TRUCK = true, TRAM = true,
	ELECTRIC_TRAM = true, TRAIN = true, ELECTRIC_TRAIN = true, AIRCRAFT = true, SHIP = true,
	SMALL_AIRCRAFT = true, SMALL_SHIP = true, HELICOPTER = true, TRAM_TRACK = true, ELECTRIC_TRAM_TRACK = true }
local function laneConfigsValid(lanes)
	if type(lanes) ~= "table" or #lanes == 0 then return false, "Too few lanes" end
	for i, l in ipairs(lanes) do
		for _, m in ipairs(l.transportModes or {}) do
			if not TRANSPORT_MODES[m] then return false, "lane " .. i .. ": unknown transport mode " .. tostring(m) end
		end
	end
	for i = 2, #lanes - 1 do
		local modes = lanes[i].transportModes or {}
		if #modes == 0 then return false, "Sidewalk in inner lane (lane " .. i .. " carries nothing)" end
		for _, m in ipairs(modes) do
			if m == "PERSON" then return false, "Sidewalk in inner lane (lane " .. i .. " has PERSON)" end
		end
	end
	return true
end

test("laneConfigs Valid: the check itself (the crashed gap1 layout fails, the kept ones pass)", function()
	local C = { "CAR", "BUS", "TRUCK" }
	local function L(fwd, modes, w) return { forward = fwd, transportModes = modes, width = w } end
	eq(laneConfigsValid({}), false, "no lanes")
	-- test_gap24_hw as it was: the 1m strip, carrying nothing, is lane 4 of 7
	local gap1 = { L(false, {}, 1), L(false, C, 5.25), L(false, C, 5.25), L(false, {}, 1), L(true, C, 5.25), L(true, C, 5.25), L(true, {}, 1) }
	local ok, why = laneConfigsValid(gap1)
	eq(ok, false, "gap1"); assert(why:find("lane 4", 1, true), why)
	eq((laneConfigsValid({ L(false, { "PERSON" }, 3), L(false, { "PERSON" }, 3), L(true, C, 5), L(true, { "PERSON" }, 3) })), false, "inner sidewalk")
	eq((laneConfigsValid({ L(true, C, 3.5) })), true, "one lane")
	eq((laneConfigsValid({ L(true, { "CRA" }, 3.5) })), false, "misspelt mode")
	eq((laneConfigsValid({ L(true, {}, 1), L(true, { "PERSON" }, 3) })), true, "two lanes: nothing checked")
	eq((laneConfigsValid({ L(false, {}, 1.5), L(false, C, 5.25), L(true, C, 5.25), L(true, {}, 1.5) })), true, "empty shoulders outside")
end)

test("street templates: every laneConfigs of this mod passes the engine's Valid", function()
	local p = assert(io.popen(string.format("cd %q && find content -name '*.street_template.lua' | sort", root)))
	local n, seen = 0, {}
	for path in p:lines() do
		local t = loadData("/" .. path)
		local ok, why = laneConfigsValid(t.laneConfigs)
		assert(ok, path .. ": " .. tostring(why))
		seen[path:match("([%w_]+)%.street_template%.lua$")] = true
		n = n + 1
	end
	p:close()
	-- the find really saw the templates (7 after the test streets went before 1.0.0), the menu one among them
	assert(n >= 7, "found only " .. n .. " templates")
	for _, stem in ipairs({ "ramp_car_only", "ramp_car_only_bare", "ramp_car_only_town_style",
		"median_side_r", "median_side_l", "median_c_side_r", "median_c_side_l",
		-- the side streets' tram copies (a sidewalk stays outermost)
		"median_side_r_tram", "median_side_l_tram", "median_c_side_r_tram", "median_c_side_l_tram",
		"median_side_r_tram_electrified", "median_side_l_tram_electrified",
		"median_c_side_r_tram_electrified", "median_c_side_l_tram_electrified" }) do
		assert(seen[stem], stem .. " not found")
	end
end)

test("street templates: every base template in street.zip passes the same check (the check is not stricter than the game)", function()
	local zip = os.getenv("HOME") .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/infrastructure/street.zip"
	local fh = io.open(zip, "rb")
	if not fh then print("     (skipped: street.zip not found)") return end
	fh:close()
	local lp = assert(io.popen(string.format("unzip -Z1 %q 2>/dev/null", zip)))
	local n = 0
	for member in lp:lines() do
		if member:match("%.street_template%.lua$") then
			local p = assert(io.popen(string.format("unzip -p %q %q 2>/dev/null", zip, member)))
			local src = p:read("*a"); p:close()
			local env = setmetatable({ _ = function(x) return x end }, { __index = _G })
			local chunk = assert(loadstring(src, member)); setfenv(chunk, env); chunk()
			local ok, why = laneConfigsValid(env.data().laneConfigs)
			assert(ok, member .. ": " .. tostring(why))
			n = n + 1
		end
	end
	lp:close()
	assert(n >= 80, "found only " .. n .. " base templates")
end)

------------------------------------------------------------------------
-- Part models (2026-11-24): the wall, the portal cover (slab) and the
-- coping and parapet (strip) each get their own .mdl, written by
-- tools/wall_models.py, so each can get a mesh with texture coordinates
-- baked for its own base size (the one box stretched the cover's top
-- about 18 times across). All take the base game's light concrete: a Wall
-- colour setting (dark concrete, brick, stone) was tried and dropped
-- before release (the user: 「白以外は微妙ですね」「白だけ採用」).
------------------------------------------------------------------------
do
	local geometry = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
	local PARTS = geometry.WALL_MODELS
	-- the part a model's tag belongs to
	local function partOf(tag)
		if tag:find("wall_%-?%d+_%d+_%d+$") then return "wall" end
		-- the panel under the cover is of the walls' concrete (PORTAL_PANEL)
		if tag:find("^portal_under_panel_%d+_%d+$") then return "wall" end
		if tag:find("^portal_top_cover_%d+_%d+$") then return "slab" end
		if tag:find("coping_%-?%d+_%d+$") or tag:find("parapet_%-?%d+_%d+$") then return "strip" end
	end
	local function readMdl(rel)
		local env = setmetatable({}, { __index = _G })
		local chunk = assert(loadfile(root .. "/content" .. rel))
		setfenv(chunk, env)
		chunk()
		return env.data()
	end

	test("parts: three part models, the wall's the tests' default id", function()
		local n = 0
		for _ in pairs(PARTS) do n = n + 1 end
		eq(n, 3, "parts")
		eq(PARTS.wall, DEFAULT_WALL_MODEL, "wall")
		eq(PARTS.slab, "road_tunnel_ramp::/road_tunnel_ramp/walls/slab.mdl", "slab")
		eq(PARTS.strip, "road_tunnel_ramp::/road_tunnel_ramp/walls/strip.mdl", "strip")
		assert(PARTS.wall ~= PARTS.slab and PARTS.slab ~= PARTS.strip and PARTS.wall ~= PARTS.strip, "three files")
	end)

	test("parts: walls place the wall model, the cover the slab, the coping and parapet the strip (ramp and median)", function()
		local cap = defaultCap()
		for _, wall in ipairs({ 1, 2 }) do
			for _, extra in ipairs({ {}, { rtr_ground_along = 8, rtr_ground_across = -5 }, { rtr_count = 3, rtr_ground_along = -20 } }) do
				local p = { rtr_wall = wall }
				for k, v in pairs(extra) do p[k] = v end
				for _, b in ipairs({ { "ramp", script.updateFn(cap, p) }, { "median", median.updateFn(medianCap, p) } }) do
					local seen = {}
					local what = b[1] .. " wall " .. wall
					for _, m in ipairs(b[2].subconstructions[1].models) do
						local part = partOf(m.tag)
						assert(part, what .. ": a model of no part: " .. tostring(m.tag))
						eq(m.id, PARTS[part], what .. " " .. m.tag)
						seen[part] = (seen[part] or 0) + 1
					end
					for _, part in ipairs({ "wall", "slab", "strip" }) do
						assert((seen[part] or 0) > 0, what .. ": no " .. part)
					end
					if wall == 1 then assert(#modelsByTagPrefix(b[2], "parapet_") > 0, what .. ": parapet missing") end
				end
			end
		end
	end)

	test("parts: the colour setting is gone from both menus and from the strings", function()
		for _, con in ipairs({ "/content/road_tunnel_ramp/ramp.con.lua", "/content/road_tunnel_ramp/median.con.lua" }) do
			for _, prm in ipairs(loadData(con).params) do
				assert(prm.key ~= "rtr_wall_color", con .. ": rtr_wall_color still offered")
			end
		end
		local f = assert(io.open(root .. "/strings.json"))
		local body = f:read("*a"); f:close()
		assert(not body:find("rtr_wall_color", 1, true), "strings.json still has rtr_wall_color")
		-- a leftover value in old params changes nothing
		local cap = defaultCap()
		deepEq(script.updateFn(cap, { rtr_wall_color = 3 }), script.updateFn(cap, {}), "rtr_wall_color ignored")
	end)

	test("parts: every model exists, on the box the transforms scale, with its own mesh path and the one base-game material", function()
		local material
		for _, part in ipairs({ "wall", "slab", "strip" }) do
			local rel = PARTS[part]:match("^road_tunnel_ramp::(/.+)$")
			assert(rel, "not this mod's: " .. PARTS[part])
			eq(rel, "/road_tunnel_ramp/walls/" .. part .. ".mdl", "file name")
			local d = readMdl(rel)
			eq(table.concat(d.boundingInfo.bbMin, ","), "0,-0.225,0", part .. " bbMin")
			eq(table.concat(d.boundingInfo.bbMax, ","), "1,0.225,1", part .. " bbMax")
			eq(#d.lods, 1, part .. " lods")
			eq(#d.lods[1].node.children, 1, part .. " children")
			local child = d.lods[1].node.children[1]
			eq(child.name, part, part .. ": node name")
			local fh = io.open(root .. "/content" .. child.mesh, "rb")
			assert(fh, part .. ": mesh missing " .. child.mesh); fh:close()
			fh = io.open(root .. "/content" .. child.mesh .. ".blob", "rb")
			assert(fh, part .. ": mesh blob missing"); fh:close()
			eq(#child.materials, 1, part .. " materials")
			assert(child.materials[1]:match("^::/[%w_/]+%.mtl$"), part .. ": material " .. child.materials[1])
			material = material or child.materials[1]
			eq(child.materials[1], material, part .. ": one material for all parts")
		end
		eq(material, "::/warehouses/wh_goods/mat/warehouse_goods_concrete.mtl", "light concrete")
	end)

	test("parts: the old walls/concrete.mdl stays for old saves, as the wall model, and no build places it", function()
		-- saves from before the mod's own box name it in their model table;
		-- a missing file brings up the game's "models are missing" window
		-- on load (2026-11-25)
		local d = readMdl("/road_tunnel_ramp/walls/concrete.mdl")
		deepEq(d, readMdl(PARTS.wall:match("::(/.+)$")), "same as wall.mdl")
		local child = d.lods[1].node.children[1]
		eq(child.mesh, "/road_tunnel_ramp/walls/aom_wall_box.msh", "the mod's own box")
		eq(#child.materials, 1, "materials")
		eq(child.materials[1], "::/warehouses/wh_goods/mat/warehouse_goods_concrete.mtl", "the base game's light concrete")
		for _, v in pairs(PARTS) do assert(v ~= OLD_WALL_MODEL, "a part is the old name") end
		local cap = defaultCap()
		for _, b in ipairs({ script.updateFn(cap, {}), median.updateFn(medianCap, {}), script.updateFn(cap, { rtr_wall = 2, rtr_count = 3 }) }) do
			for _, m in ipairs(b.subconstructions[1].models) do
				assert(m.id ~= OLD_WALL_MODEL, "placed the old name: " .. tostring(m.tag))
			end
		end
	end)

	test("parts: the material exists in the base game, in the form its models use (skipped without the game)", function()
		local base = os.getenv("HOME") .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content"
		local probe = io.open(base .. "/infrastructure/street.zip", "rb")
		if not probe then print("     (skipped: base game not found)") return end
		probe:close()
		for _, part in ipairs({ "wall", "slab", "strip" }) do
			local m = readMdl(PARTS[part]:match("::(/.+)$")).lods[1].node.children[1].materials[1]
			-- ::/<dir>/<zip stem>/<rest> lives in content/<dir>/<zip stem>.zip
			-- as <zip stem>/<rest>, or ::/<zip stem>/<rest> in content/<zip stem>.zip
			local rel = m:sub(4)
			local found = false
			local parts = {}
			for piece in rel:gmatch("[^/]+") do parts[#parts + 1] = piece end
			for cut = 1, #parts - 1 do
				local dir = table.concat(parts, "/", 1, cut - 1)
				local zip = base .. "/" .. (dir ~= "" and dir .. "/" or "") .. parts[cut] .. ".zip"
				local member = table.concat(parts, "/", cut)
				local fh = io.open(zip, "rb")
				if fh then
					fh:close()
					local lp = assert(io.popen(string.format("unzip -Z1 %q %q 2>/dev/null", zip, member)))
					local out = lp:read("*a"); lp:close()
					if out:find(member, 1, true) then
						-- the form the base game's models use (samplers under
						-- fragmentSamplers)
						local mp = assert(io.popen(string.format("unzip -p %q %q 2>/dev/null", zip, member)))
						local body = mp:read("*a"); mp:close()
						assert(body:find("fragmentSamplers", 1, true), part .. ": " .. m .. " is not in the models' material form")
						found = true
						break
					end
				end
			end
			assert(found, part .. ": " .. m .. " not in the base game")
		end
	end)
end

------------------------------------------------------------------------
-- The mod's own wall box (2026-11-24). The borrowed wall mesh and
-- material (Enivia's Railway Tunnel Approach) were replaced with
-- walls/aom_wall_box.msh, made for this mod, because no
-- permission to use them came (the user: 「擁壁部分のモデルの使用許可が来
-- ないので、自力作成するのはどう思いますか？」「自力で作って色を選べるよう
-- に」). Its texture coordinates are baked for a 4m x 6m wall piece, so a
-- wall is stacked in boxes of about 6m and the cover laid in 4m pieces.
------------------------------------------------------------------------
do
	local geometry = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
	local function models(r) return r.subconstructions[1].models end
	-- every stack, keyed by its base tag, its pieces in order
	local function stacks(r)
		local out, order = {}, {}
		for _, m in ipairs(models(r)) do
			local base, k = m.tag:match("^(.*wall_%-?%d+_%d+)_(%d+)$")
			if base then
				if not out[base] then out[base] = {}; order[#order + 1] = base end
				local st = out[base]
				st[#st + 1] = { k = tonumber(k), m = m }
			end
		end
		return out, order
	end
	local CASES = {
		{},
		{ rtr_wall = 2 },
		{ constructOpt56 = 400, constructOpt78 = 25 },
		{ constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5, rtr_count = 3 },
		{ constructOpt56 = 40, constructOpt78 = 13, rtr_curvature = 1 },
		{ rtr_ground_along = 8, rtr_ground_across = 5 },
		{ rtr_ground_along = -20, rtr_ground_across = -20, rtr_wall = 2 },
		{ rtr_ground_along = 20, rtr_ground_across = 20, constructOpt56 = 40, rtr_approach = 50 },
		{ rtr_ground_along = -8, rtr_ground_across = 3, rtr_direction = 2, rtr_side = 2 },
	}
	local function builds(p)
		return { { "ramp", script.updateFn(defaultCap(), p) }, { "median", median.updateFn(medianCap, p) } }
	end

	test("stack: n = max(1, round(H / 6)) at the ends of its range", function()
		eq(geometry.WALL_STACK, 6, "the box's baked height")
		for _, c in ipairs({
			{ 0, 1 }, { -2, 1 }, { 0.5, 1 }, { 2.99, 1 }, { 3, 1 },   -- under 6m: one box
			{ 6, 1 }, { 8.99, 1 },                                  -- exactly 6, up to 9
			{ 9, 2 }, { 12, 2 }, { 14.99, 2 }, { 15, 3 }, { 18, 3 }, { 36, 6 }, { 100, 17 },
		}) do
			eq(geometry.stackCount(c[1]), c[2], "stackCount(" .. c[1] .. ")")
		end
	end)

	test("stack: every wall piece is boxes of one height that add up to it, base to top with no gap or overlap (ramp and median)", function()
		local maxN = 0
		for ci, p in ipairs(CASES) do
			for _, b in ipairs(builds(p)) do
				local tag0 = b[1] .. " case " .. ci
				local merged = {}
				for _, m in ipairs(models(oneBox(b[2]))) do merged[m.tag] = m end
				local all, order = stacks(b[2])
				assert(#order > 0, tag0 .. ": walls")
				for _, base in ipairs(order) do
					local st, tag = all[base], tag0 .. " " .. base
					local n = #st
					local first, one = st[1].m.transf, merged[base].transf
					local H = 0
					for j, piece in ipairs(st) do
						eq(piece.k, j, tag .. ": pieces numbered 1..n bottom up")
						H = H + piece.m.transf[11]
					end
					near(H, one[11], 1e-12, tag .. ": the heights add up to the piece")
					eq(n, geometry.stackCount(H), tag .. ": n from the height")
					maxN = math.max(maxN, n)
					if H >= 4.5 then
						local h = H / n
						assert(h >= 4.5 - 1e-9 and h < 9 + 1e-9, tag .. ": box height " .. h)
					end
					for j, piece in ipairs(st) do
						local t = piece.m.transf
						near(t[11], H / n, 1e-9, tag .. ": box " .. j .. " of one height")
						eq(piece.m.id, st[1].m.id, tag .. ": one model")
						-- the same footprint and shear: each top runs on the next base
						for _, k in ipairs({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 16 }) do
							eq(t[k], first[k], tag .. ": box " .. j .. " transf[" .. k .. "]")
						end
						if j > 1 then
							local below = st[j - 1].m.transf
							near(t[15], below[15] + below[11], 1e-9, tag .. ": box " .. j .. " on the one below")
						end
					end
					near(first[15], one[15], 0, tag .. ": the stack starts at the piece's base")
					local top = st[n].m.transf
					near(top[15] + top[11], one[15] + one[11], 1e-9, tag .. ": and ends at its top")
				end
			end
		end
		assert(maxN >= 3, "some walls are stacked three high (deepest " .. maxN .. ")")
	end)

	test("cover pieces: coverAcross(W) = max(1, round(W / 4)) at the ends of its range", function()
		for _, c in ipairs({
			{ -5, 1 }, { 0, 1 }, { 1, 1 }, { 5.99, 1 },     -- under 6m: one piece (the slab as it was)
			{ 6, 2 }, { 9.99, 2 }, { 10, 3 }, { 19, 5 }, { 20, 5 }, { 59, 15 }, { 200, 50 },
		}) do
			eq(geometry.coverAcross(c[1]), c[2], "coverAcross(" .. c[1] .. ")")
		end
	end)

	test("cover pieces: the cover in 4m pieces along and W / round(W / 4) across, edge to edge, as long, as wide and as high as the one slab (1.0.0's 36m cover)", lid36(function()
		local widths = {}
		for ci, p in ipairs(CASES) do
			for _, b in ipairs(builds(p)) do
				local tag = b[1] .. " case " .. ci
				local r = b[2]
				local _, g = geometry.build(geometry.spec(defaultCap(), p))
				local pieces = modelsByTagPrefix(r, "portal_top_cover_")
				local one = modelsByTagPrefix(oneBox(r), "portal_top_cover")
				eq(#one, 1, tag .. ": one slab")
				one = one[1].transf
				local W = one[6] * 0.45
				local nA = geometry.coverAcross(W)
				widths[#widths + 1] = W
				eq(#pieces, 9 * nA, tag .. ": 36m in 4m pieces, " .. nA .. " across")
				local grid = {}
				for k, m in ipairs(pieces) do
					local i, j = math.floor((k - 1) / nA) + 1, (k - 1) % nA + 1
					eq(m.tag, string.format("portal_top_cover_%d_%d", i, j), tag .. ": numbered along, then across")
					grid[i] = grid[i] or {}
					grid[i][j] = m.transf
				end
				local first = grid[1][1]
				for i = 1, 9 do
					local width = 0
					for j = 1, nA do
						local t, what = grid[i][j], tag .. " piece " .. i .. "_" .. j
						near(t[1], 4, 1e-9, what .. ": 4m along")
						near(t[6] * 0.45, W / nA, 1e-9, what .. ": W / n across")
						width = width + t[6] * 0.45
						-- the same box at the same scale, along x and on one plane
						for _, k in ipairs({ 2, 4, 5, 8, 9, 10, 11, 12, 16 }) do
							eq(t[k], first[k], what .. " transf[" .. k .. "]")
						end
						near(t[3] / t[1], first[3] / first[1], 1e-9, what .. ": rises as the slab")
						near(t[7] / t[6], first[7] / first[6], 1e-12, what .. ": tilts as the slab")
						if j > 1 then
							-- no gap and no overlap across, and the faces meet in height
							local o = grid[i][j - 1]
							near(t[14] - t[6] * 0.225, o[14] + o[6] * 0.225, 1e-9, what .. ": starts where the one beside ends")
							near(t[15] - t[7] * 0.225, o[15] + o[7] * 0.225, 1e-9, what .. ": at its height")
							eq(t[13], o[13], what .. ": same x")
						end
						if i > 1 then
							local o = grid[i - 1][j]
							near(t[13], o[13] + o[1], 1e-9, what .. ": starts where the one before ended")
							near(t[15], o[15] + o[3], 1e-9, what .. ": and at its height")
							eq(t[14], o[14], what .. ": same y")
						end
					end
					near(width, W, 1e-9, tag .. " row " .. i .. ": as wide as the slab")
					-- the row's outer edges are the slab's
					near(grid[i][1][14] - grid[i][1][6] * 0.225, -W / 2, 1e-9, tag .. " row " .. i .. ": from -W/2")
					near(grid[i][nA][14] + grid[i][nA][6] * 0.225, W / 2, 1e-9, tag .. " row " .. i .. ": to W/2")
				end
				local len = 0
				for i = 1, 9 do len = len + grid[i][1][1] end
				near(len, 36, 1e-9, tag .. ": 36m in all")
				near(len, one[1], 1e-12, tag .. ": the length of the one slab")
				near(one[14], 0, 1e-9, tag .. ": the slab centred")
				if b[1] == "ramp" then
					near(W, g.roofHalf * 2, 1e-9, tag .. ": as wide as roofHalf * 2")
					eq(first[13], g.lidA, tag .. ": starts at lidA")
					local last = grid[9][nA]
					eq(last[13] + last[1], g.lidB, tag .. ": ends at lidB")
				end
			end
		end
		-- the cases cover narrow and wide covers
		table.sort(widths)
		assert(widths[1] < 22 and widths[#widths] > 40, "cover widths " .. widths[1] .. ".." .. widths[#widths])
	end))

	test("cover pieces: one piece across is the one slab (y 0, the full width) bit for bit, and the split adds up to it (1.0.0's 36m cover)", lid36(function()
		-- a cover under 6m wide is one piece: the y position 0 and the
		-- width roofHalf * 2 exactly, as the one slab had (the frozen-build
		-- comparisons hold the slab to the earlier builds)
		local s = geometry.spec(defaultCap(), {})
		local r, g = geometry.build(s)
		local W = g.roofHalf * 2
		local pieces = modelsByTagPrefix(r, "portal_top_cover_")
		local nA = geometry.coverAcross(W)
		assert(nA > 1, "the default cover is split across")
		-- the same build with coverAcross giving one piece across
		local coverAcross = geometry.coverAcross
		geometry.coverAcross = function() return 1 end
		local ok, r1 = pcall(geometry.build, s)
		geometry.coverAcross = coverAcross
		assert(ok, tostring(r1))
		local p1 = modelsByTagPrefix(r1, "portal_top_cover_")
		eq(#p1, 9, "one across: nine pieces")
		for i, m in ipairs(p1) do
			eq(m.tag, "portal_top_cover_" .. i .. "_1", "tag")
			eq(m.transf[14], 0, "centred on y 0")
			eq(m.transf[6], W / 0.45, "the full width")
			eq(m.transf[15], g.lidZ(m.transf[13], 0) - 0.3, "on the plane at y 0")
		end
		-- and the split one adds back to it within the last bits
		local merged = modelsByTagPrefix(oneBox(r), "portal_top_cover")[1].transf
		local whole = modelsByTagPrefix(oneBox(r1), "portal_top_cover")[1].transf
		for k = 1, 16 do near(merged[k], whole[k], 1e-9 * math.max(1, math.abs(whole[k])), "transf[" .. k .. "]") end
		eq(#pieces, 9 * nA, "split")
	end))

	test("cover pieces: pieces() splits a run into equal pieces ending on its end", function()
		local function check(x0, x1, len, wantN)
			local xs, n = geometry.pieces(x0, x1, len)
			eq(n, wantN, string.format("pieces(%g, %g, %g)", x0, x1, len))
			eq(xs[0], x0, "first end")
			eq(xs[n], x1, "last end is x1 itself")
			for i = 1, n do near(xs[i] - xs[i - 1], (x1 - x0) / n, 1e-9, "equal") end
			for i = 1, n do assert(xs[i] - xs[i - 1] <= len + 1e-9, "at most len") end
		end
		check(10, 46, 4, 9)        -- 36 exactly: no tenth sliver
		check(0, 10, 4, 3)
		check(0, 3, 4, 1)          -- shorter than one piece
		check(5, 5, 4, 1)          -- empty run: one piece
		check(0.1, 36.1, 4, 9)
		check(0, 4.0000001, 4, 2)
	end)

	test("stack: the number of pieces stays bounded (walls and cover, ramp and median) (1.0.0's 36m cover)", lid36(function()
		-- 2026-11-24 the default ramp went from 65 to 83 models (wall
		-- stacks, the cover in 4m pieces along), then to 128 (the 22.8m
		-- cover also in 6 pieces across: 9 x 6 for 9). The walls and the rest at most
		-- double; the cover is 9 x coverAcross(W) pieces
		local function n(r) return #models(r) end
		-- (132 since 2026-12-12: beside the portal ring the wall's part past
		-- the ring's side, ramp_geometry PORTAL_RING side, runs on to portalX
		-- in its own stack of 2 boxes each side; 135 the same day: the panel
		-- under the cover, ramp_geometry PORTAL_PANEL, 3 pieces across)
		eq(n(script.updateFn(defaultCap(), {})), 135, "the default ramp")
		local most = 0
		-- the widest cover (three Large Streets) with the tallest walls:
		-- the most models of any menu setting (577, against 352 before the
		-- split across; counted over every street, count, wall, slope and
		-- depth 2026-11-24)
		local cases = {}
		for _, p in ipairs(CASES) do cases[#cases + 1] = p end
		cases[#cases + 1] = { rtr_street = 7, rtr_count = 3, rtr_wall = 1, rtr_ground_along = -20,
			rtr_ground_across = -20, constructOpt78 = 13, rtr_approach = 50 }
		for ci, p in ipairs(cases) do
			for _, b in ipairs(builds(p)) do
				local what = b[1] .. " case " .. ci
				local covers = #modelsByTagPrefix(b[2], "portal_top_cover_")
				local one = modelsByTagPrefix(oneBox(b[2]), "portal_top_cover")[1].transf
				eq(covers, 9 * geometry.coverAcross(one[6] * 0.45), what .. ": cover pieces")
				local merged = n(oneBox(b[2])) - 1
				local rest = n(b[2]) - covers
				assert(rest <= merged * 2, what .. ": " .. rest .. " models for " .. merged .. " boxes before")
				most = math.max(most, n(b[2]))
			end
		end
		-- (579 since 2026-11-26: the descent's walls stand 2.5m further in
		-- and are sheared across with the coping, so on the cross slope their
		-- heights, and two stacks' box counts, differ; 584 since 2026-12-12:
		-- the walls end at the portal ring's face, ramp_geometry PORTAL_RING,
		-- and a cap of one box each side stands on the ring up to portalX;
		-- 594 the same day: the walls' part past the ring's side runs on to
		-- portalX in stacks of its own, 3 and 7 boxes on this cross slope)
		-- 670 the same day: the panel under the cover, ramp_geometry
		-- PORTAL_PANEL, 24 pieces across the 95m, up to 28m high on this
		-- cross slope (its stacks 2 to 5 boxes, 76 in all). The bound was
		-- 600 (ours, f42d780, not a limit known of the game); 4m pieces
		-- and 6m stacks keep the panel's concrete at the walls' scale, and
		-- even unstacked in 8m pieces it would be over 600 here. 36m is
		-- not offered (lidLengthOf reads above 24m as 18m), so 700 bounds
		-- only the 1.0.0 shape these frozen tests build; the menu's longest,
		-- 24m, keeps 600 (the test below)
		eq(n(script.updateFn(defaultCap(), cases[#cases])), 670, "the widest, tallest ramp")
		assert(most <= 700, "at most " .. most .. " models")
		if os.getenv("RTR_PRINT_COUNTS") then
			print("     most models in the cases: " .. most)
			for _, p in ipairs({ { rtr_wall = 1 }, { rtr_wall = 2 }, { rtr_wall = 2, rtr_street = 7, rtr_count = 3, rtr_ground_along = -20 } }) do
				for _, b in ipairs(builds(p)) do
					local covers = #modelsByTagPrefix(b[2], "portal_top_cover_")
					local W = modelsByTagPrefix(oneBox(b[2]), "portal_top_cover")[1].transf[6] * 0.45
					print(string.format("     %s wall %d street %s count %s: W %.2f, %d models (%d before the split across)",
						b[1], p.rtr_wall, tostring(p.rtr_street), tostring(p.rtr_count), W, n(b[2]), n(b[2]) - covers + 9))
				end
			end
		end
	end))

	test("stack: with the menu's longest cover (24m) no setting passes 600 models, the panel under the cover (rock or concrete) counted", function()
		local function n(r) return #models(r) end
		local cases = {}
		for _, p in ipairs(CASES) do cases[#cases + 1] = p end
		local widest = { rtr_street = 7, rtr_count = 3, rtr_wall = 1, rtr_ground_along = -20,
			rtr_ground_across = -20, constructOpt78 = 13, rtr_approach = 50 }
		cases[#cases + 1] = widest
		local most = 0
		for _, tunnel in ipairs({ false, 2 }) do
			for _, base in ipairs(cases) do
				local p = {}
				for k, v in pairs(base) do p[k] = v end
				p.rtr_cover_length, p.rtr_tunnel = 24, tunnel or nil
				for _, b in ipairs(builds(p)) do most = math.max(most, n(b[2])) end
			end
		end
		-- (592 on 2026-12-12: the widest, tallest ramp, rock)
		local p = { rtr_cover_length = 24 }
		for k, v in pairs(widest) do p[k] = v end
		eq(n(script.updateFn(defaultCap(), p)), 592, "the widest, tallest ramp")
		assert(most <= 600, "at most " .. most .. " models")
	end)

	test("assets: the borrowed wall files are gone; the wall models use the mod's own box", function()
		-- concrete.mdl stays by name on the mod's box (the old-saves test above)
		for _, f in ipairs({ "wall.msh", "wall.msh.blob", "concrete_albedo.dds", "concrete_mga.dds", "concrete.mtl" }) do
			local h = io.open(root .. "/content/road_tunnel_ramp/walls/" .. f, "rb")
			if h then h:close() end
			assert(not h, "walls/" .. f .. " (Enivia's) is still in the mod")
		end
		for part, id in pairs(geometry.WALL_MODELS) do
			local f = assert(io.open(root .. "/content" .. id:match("^road_tunnel_ramp::(/.+)$")))
			local body = f:read("*a"); f:close()
			-- the mod's own meshes (aom_wall_box, or the slab and strip boxes made for it)
			assert(body:find('"/road_tunnel_ramp/walls/aom_[%w_]+%.msh"'), part .. ": the mod's own box")
			assert(not body:find("/road_tunnel_ramp/walls/concrete.mtl", 1, true), part .. ": no borrowed material")
		end
		-- nothing that builds the walls still names the old model
		for _, rel in ipairs({ "ramp_geometry.lua", "median_geometry.lua", "ramp.script.lua", "median.script.lua" }) do
			local f = assert(io.open(root .. "/content/road_tunnel_ramp/" .. rel))
			local body = f:read("*a"); f:close()
			assert(not body:find("walls/concrete.mdl", 1, true), rel .. " names walls/concrete.mdl")
			assert(not body:find("wall.msh", 1, true), rel .. " names wall.msh")
		end
	end)
end

------------------------------------------------------------------------
-- Portal cover length (rtr_cover_length, 2026-11-26): the cover's whole
-- length, LID_MIN-24m in 1m steps, 18 initially, from 6m in front of the portal
-- (lidA) as before; 1.0.0's 36m is not offered. A mod.io comment asked why
-- a road needs that huge slab; the user: 「しかし、現在は確かに長過ぎる気が
-- します」「30とかそもそもいらないので、6-18ぐらいをスライダーにするとかは？」
-- 「全体の長さにしてください」.
------------------------------------------------------------------------
do
	local rampSpec = loadData("/content/road_tunnel_ramp/ramp.con.lua")
	local MIN = rampGeo.LID_MIN
	local LENGTHS = { MIN, MIN + 1, 12, 18, 23, 24 }

	-- 1.1.1: the lower end raised from 6m. At 6m the lid ended on the portal
	-- and the top of the game's tunnel portal piece (tunnel_a_car) showed
	-- past it [in game, picture, 2026-11-26]; the user: 「6mはなんかおかしい
	-- ですよね」「下限を上げて隠す、ということですね」「OKです。その方針で」.
	-- e2e chose 12 [measured 2026-11-26: the piece showed at 6-10m, not at
	-- 11 or 12m]; 8 and 10 stay allowed here so tests/test_cover_range.py
	-- can run this file with them in a copy. 18m initially and 24m at most
	-- stay.
	test("cover length: the range is 8, 10 or 12 to 24m, 18m initially; the shortest reaches past the portal", function()
		assert(MIN == 8 or MIN == 10 or MIN == 12, "LID_MIN " .. tostring(MIN))
		eq(rampGeo.LID_MAX, 24, "max")
		eq(rampGeo.LID_DEFAULT, 18, "initial")
		assert(MIN > rampGeo.LID_BEHIND, "the shortest lid starts in front of the portal and ends past it")
		local p = defaultParams()
		p.rtr_cover_length = MIN
		local _, g = rampGeo.build(rampGeo.spec(defaultCap(), p))
		near(g.lidB - g.portalX, MIN - 6, 1e-9, "the shortest lid's run past the portal")
		assert(g.lidB - g.portalX >= 2 - 1e-9, "at least 2m past the portal")
	end)

	test("cover length: both menus offer rtr_cover_length LID_MIN-24m in 1m steps just before the wall, 18m initially", function()
		for _, spec in ipairs({ rampSpec, medianSpec }) do
			local keys, prm = {}, nil
			for i, q in ipairs(spec.params) do
				keys[#keys + 1] = q.key
				if q.key == "rtr_cover_length" then
					prm = q
					eq(spec.params[i + 1].key, "rtr_wall", "right before the wall")
				end
			end
			assert(prm, "rtr_cover_length in " .. table.concat(keys, " "))
			eq(prm.uiType, "Slider", "a slider, as constructOpt56")
			eq(prm.name, "rtr_cover_length_name", "name key")
			eq(prm.tooltip, "rtr_cover_length_tooltip", "tooltip key")
			eq(#prm.numbers, 24 - MIN + 1, "LID_MIN..24")
			eq(#prm.values, #prm.numbers, "a label for each")
			for i, n in ipairs(prm.numbers) do
				eq(n, MIN - 1 + i, "numbers")
				eq(prm.values[i], (MIN - 1 + i) .. "m", "labels")
			end
			eq(prm.numbers[prm.defaultIndex], 18, "18m initially")
			eq(prm.numbers[prm.defaultIndex], rampGeo.LID_DEFAULT, "the same as the script's")
			eq(prm.numbers[1], rampGeo.LID_MIN, "min")
			eq(prm.numbers[#prm.numbers], rampGeo.LID_MAX, "max")
		end
	end)

	-- Below the range: LID_MIN. A ramp placed with 1.1.0's 6-11m keeps that
	-- value in its params and is rebuilt with the shortest length, which is
	-- also what its settings window's slider shows (the nearest of its
	-- numbers: gui script_param_util.tl findNumberIndex1).
	test("cover length: below the range reads as LID_MIN, 1.1.0's 6-11m too, and builds as LID_MIN", function()
		for _, v in ipairs({ 6, 7, 8, 9, 9.99, 10, 11, 11.6, MIN - 0.01, 5, 5.99, 0, -6, -math.huge, "6" }) do
			if tonumber(v) < MIN then
				local p = { rtr_cover_length = v }
				eq(rampGeo.lidLengthOf(p), MIN, "value " .. tostring(v))
				eq(rampGeo.spec(defaultCap(), p).lidLength, MIN, "spec, value " .. tostring(v))
				eq(medianGeo.spec(medianCap, p).lidLength, MIN, "median spec, value " .. tostring(v))
			end
		end
		local ref = script.updateFn(defaultCap(), defaultParams({ rtr_cover_length = MIN }))
		local mref = median.updateFn(medianCap, { rtr_cover_length = MIN })
		for _, v in ipairs({ 6, MIN - 1, 0 }) do
			deepEq(script.updateFn(defaultCap(), defaultParams({ rtr_cover_length = v })), ref, "ramp " .. v)
			deepEq(median.updateFn(medianCap, { rtr_cover_length = v }), mref, "median " .. v)
		end
		local _, g = rampGeo.build(rampGeo.spec(defaultCap(), defaultParams({ rtr_cover_length = 6 })))
		assert(g.lidB > g.portalX, "1.1.0's 6m rebuilt past the portal")
	end)

	test("cover length: missing, junk and above the range read as 18m; in range to the whole metre", function()
		for _, v in ipairs({ "nil", "abc", 0 / 0, 24.01, 25, 30, 36, 1e9, math.huge, true }) do
			local p = {}
			if v ~= "nil" then p.rtr_cover_length = v end
			eq(rampGeo.lidLengthOf(p), 18, "value " .. tostring(v))
			eq(rampGeo.spec(defaultCap(), p).lidLength, 18, "spec, value " .. tostring(v))
			eq(medianGeo.spec(medianCap, p).lidLength, 18, "median spec, value " .. tostring(v))
		end
		eq(rampGeo.lidLengthOf(nil), 18, "no params")
		for _, c in ipairs({ { MIN, MIN }, { 24, 24 }, { 13, 13 }, { "13", 13 }, { 12.4, 12 }, { 12.5, 13 }, { MIN + 0.2, MIN }, { 23.6, 24 } }) do
			eq(rampGeo.lidLengthOf({ rtr_cover_length = c[1] }), c[2], "value " .. tostring(c[1]))
		end
		-- and the whole build: nil and out of range build the 18m ramp and median
		local ref = script.updateFn(defaultCap(), defaultParams({ rtr_cover_length = 18 }))
		local mref = median.updateFn(medianCap, { rtr_cover_length = 18 })
		for _, v in ipairs({ "nil", 25, 36, "abc" }) do
			local p = defaultParams()
			local q = {}
			if v ~= "nil" then p.rtr_cover_length = v; q.rtr_cover_length = v end
			deepEq(script.updateFn(defaultCap(), p), ref, "ramp " .. tostring(v))
			deepEq(median.updateFn(medianCap, q), mref, "median " .. tostring(v))
		end
		-- layout refuses a lid that would end before the portal
		local sp = rampGeo.spec(defaultCap(), {})
		sp.lidLength = 5.9
		assert(not pcall(rampGeo.layout, sp), "lidLength under 6 refused")
		sp.lidLength = "18"
		assert(not pcall(rampGeo.layout, sp), "a string refused")
		sp.lidLength = nil
		eq(rampGeo.layout(sp).lidLength, 18, "a spec without it: 18")
	end)

	-- The ramp's cases: level, uphill, cross, a downhill the ramp gets under,
	-- one too steep (the lid lifted), short and deep, three wide streets.
	local RAMP_CASES = {
		{}, { rtr_ground_along = 8, rtr_ground_across = 5 }, { rtr_ground_along = -3, rtr_ground_across = -7 },
		{ rtr_ground_along = -10, rtr_ground_across = 10, constructOpt78 = 13 }, { constructOpt56 = 40, constructOpt78 = 25 },
		{ rtr_street = 7, rtr_count = 3, rtr_wall = 1 },
	}
	local function lists(r) return r.subconstructions[1].terrainAlignmentLists end
	local function xRange(faces)
		local lo, hi = math.huge, -math.huge
		for _, f in ipairs(faces) do
			for _, v in ipairs(f) do lo, hi = math.min(lo, v[1]), math.max(hi, v[1]) end
		end
		return lo, hi
	end

	test("cover length: the lid, its terrain faces and the banks past it end at lidA + length; the start stays 6m before the portal", function()
		for _, C in ipairs(LENGTHS) do
			for ci, base in ipairs(RAMP_CASES) do
				local p = defaultParams(base)
				p.rtr_cover_length = C
				local tag = string.format("cover %d case %d", C, ci)
				local r, g = rampGeo.build(rampGeo.spec(defaultCap(), p))
				deepEq(script.updateFn(defaultCap(), p), r, tag .. ": the script builds the module's result")
				local px = portalXOf(r)
				eq(g.portalX, px, tag .. ": portal")
				eq(g.lidLength, C, tag .. ": lidLength")
				eq(g.lidA, px - 6, tag .. ": lidA 6m before the portal")
				near(g.lidB - g.lidA, C, 1e-9, tag .. ": lidB = lidA + length")
				eq(g.coverA, px - 6.25, tag .. ": coverA")
				near(g.coverB, g.lidB + 0.25, 1e-9, tag .. ": coverB 0.25m past the lid")
				near(g.lidB - px, C - 6, 1e-9, tag .. ": C - 6 past the portal")
				-- the slab: pieces of at most 4m from lidA to lidB
				local pieces = modelsByTagPrefix(r, "portal_top_cover_")
				local nA = rampGeo.coverAcross(g.roofHalf * 2)
				local nL = math.ceil(C / 4 - 1e-9)
				eq(#pieces, nL * nA, tag .. ": " .. nL .. " pieces along")
				for _, m in ipairs(pieces) do
					assert(m.transf[1] <= 4 + 1e-9, tag .. ": a piece at most 4m")
				end
				local lid = modelsByTagPrefix(oneBox(r), "portal_top_cover")[1].transf
				eq(lid[13], g.lidA, tag .. ": the slab from lidA")
				near(lid[13] + lid[1], g.lidB, 1e-9, tag .. ": the slab to lidB")
				-- terrain: LESS under the cover, GREATER lid support, both to coverB
				local tl = lists(r)
				local lo, hi = xRange(tl[3].faces)
				near(lo, g.coverA, 1e-9, tag .. ": cover face from coverA")
				near(hi, g.coverB, 1e-9, tag .. ": cover face to coverB")
				lo, hi = xRange(tl[4].faces)
				near(lo, g.coverA, 1e-9, tag .. ": lid support from coverA")
				near(hi, g.coverB, 1e-9, tag .. ": lid support to coverB")
				-- the lid support's part past the portal: portalX .. coverB, never inside out
				local past = tl[4].faces[1]
				near(past[1][1], px, 1e-9, tag .. ": support past the portal from the portal")
				assert(past[2][1] > past[1][1], tag .. ": support past the portal runs forward")
				-- the banks: beside the lid to coverB, then the end face past it
				local sh = tl[2].faces
				local endFace = sh[#sh]
				near(math.min(endFace[1][1], endFace[2][1]), g.coverB, 1e-9, tag .. ": end bank from coverB")
				near(math.max(endFace[1][1], endFace[2][1]), g.coverB + (g.shoulderOut - g.lidEdge), 1e-9, tag .. ": end bank's far edge")
				lo, hi = xRange({ sh[#sh - 1] })
				near(hi, g.coverB, 1e-9, tag .. ": the bank beside the lid to coverB")
				-- nothing of the lid's past the stub's end, and the stub unchanged
				assert(g.lidB < g.runoutEnd, tag .. ": lid ends short of the stub's end")
				eq(g.runoutEnd, g.L + 30, tag .. ": the stub 30m")
			end
		end
	end)

	-- The lift is found over the tunnel's first HOLD_AHEAD (30m) past the
	-- portal whatever the lid's length (review 2026-11-26: with only the
	-- lid's run, the stub came out of steep downhill ground), so the walls,
	-- coping and banks that rise to it do not change either.
	test("cover length: the edges, the stub, the floor, the lift, the walls, the coping and the cost do not depend on it", function()
		local lifted = 0
		for ci, base in ipairs(RAMP_CASES) do
			local ref, gRef = rampGeo.build(rampGeo.spec(defaultCap(), defaultParams(with(base, { rtr_cover_length = 18 }))))
			if gRef.lift > 0 then lifted = lifted + 1 end
			for _, C in ipairs(LENGTHS) do
				local tag = string.format("cover %d case %d", C, ci)
				local r, g = rampGeo.build(rampGeo.spec(defaultCap(), defaultParams(with(base, { rtr_cover_length = C }))))
				deepEq(r.edgeLists, ref.edgeLists, tag .. ": edges")
				deepEq(r.snapPoint, ref.snapPoint, tag .. ": snap")
				eq(r.cost, ref.cost, tag .. ": cost")
				eq(g.portalX, gRef.portalX, tag .. ": portal")
				eq(g.lift, gRef.lift, tag .. ": lift")
				deepEq(lists(r)[1], lists(ref)[1], tag .. ": floor")
				for _, prefix in ipairs({ "wall_", "coping_", "parapet_", "approach_" }) do
					deepEq(modelsByTagPrefix(r, prefix), modelsByTagPrefix(ref, prefix), tag .. ": " .. prefix)
				end
			end
		end
		assert(lifted > 0, "a lifted case among them")
	end)

	-- The review's case (2026-11-26): steep downhill puts the portal at the
	-- descent's foot, and past a short lid the plane ran under the tunnel
	-- roof over the stub. The ground the faces hold over the tunnel (the
	-- lid support, the hold face past the lid) is over the roof all the way
	-- from the portal to 30m past it, at every length; the hold face only
	-- when lifted and the lid is short of that.
	test("cover length: on steep downhill the ground over the tunnel's first 30m past the portal stays over the roof at every length", function()
		local checked = 0
		for _, C in ipairs({ 6, 12, 18, 24, 36 }) do
			for _, D in ipairs({ 13, 16, 25 }) do
				for _, L in ipairs({ 40, 100 }) do
					for _, along in ipairs({ -2, -4, -6, -10, -20 }) do
						for _, across in ipairs({ -10, 0, 10 }) do
							local s = rampGeo.spec(defaultCap(), defaultParams({ constructOpt78 = D, constructOpt56 = L,
								rtr_ground_along = along, rtr_ground_across = across }))
							s.lidLength = C
							local r, g = rampGeo.build(s)
							local tag = string.format("cover %d D %d L %d along %d across %d", C, D, L, along, across)
							local tl = lists(r)
							local hold = nil
							for k = 5, #tl do
								if tl[k].type == "GREATER" then hold = tl[k] end
							end
							local want = g.lift > 0 and g.lidB < g.portalX + 30 - 1e-9
							eq(hold ~= nil, want, tag .. ": hold face only when lifted and short")
							-- where the faces hold the ground: under the lid (lid
							-- support) and past it (hold), as a function of x
							local function heldAt(x, y)
								local z = -math.huge
								local faces = { tl[4].faces[1] }
								if hold then faces[#faces + 1] = hold.faces[1] end
								for _, f in ipairs(faces) do
									local x0, x1 = f[1][1], f[2][1]
									if x >= x0 - 1e-9 and x <= x1 + 1e-9 then
										-- planar: under the lid 0.55 below the lid's plane,
										-- past it on the plane
										z = math.max(z, g.lidZ(x, y) - (f == tl[4].faces[1] and 0.55 or 0))
									end
								end
								return z
							end
							for k = 0, 30 do
								local x = g.portalX + k
								local z = heldAt(x, 0)
								local roof = g.roadZ(x) + g.tunnelHeight
								if g.lift > 0 then
									-- (as under the lid before: at 13m deep the held ground
									-- sits up to 0.06m into the roof, the steep downhill test)
									assert(z >= roof - 0.1, tag .. string.format(": x %.1f held %.2f, roof %.2f", x, z, roof))
								else
									-- not lifted: the plane itself is over the roof
									assert(math.min(g.ground(x, -g.lidEdge), g.ground(x, g.lidEdge)) >= roof - 0.1, tag .. ": plane over the roof at " .. x)
								end
							end
							if hold then
								local f = hold.faces[1]
								near(f[1][1], g.coverB, 1e-9, tag .. ": hold from the lid's terrain end")
								near(f[2][1], g.portalX + 30.25, 1e-9, tag .. ": to 30.25m past the portal")
								eq(hold.slopeLow, 0.45, tag .. ": gentle fill banks")
								for _, v in ipairs(f) do near(v[3], g.lidZ(v[1], v[2]), 1e-9, tag .. ": on the lifted plane (no slab)") end
								checked = checked + 1
							end
						end
					end
				end
			end
		end
		assert(checked > 0, "some hold faces")
	end)

	-- (6m given to the module itself: the slider no longer offers it, the
	-- layout still takes any length from LID_BEHIND on)
	test("cover length: the lift is the same at every length (36m too), finite and never below the plane, at 6m as well", function()
		for _, base in ipairs(RAMP_CASES) do
			local prev = -1
			for _, C in ipairs({ 6, MIN, 12, 18, 24 }) do
				local s = rampGeo.spec(defaultCap(), defaultParams(base))
				s.lidLength = C
				local g = rampGeo.layout(s)
				assert(g.lift == g.lift and g.lift < math.huge, "finite lift")
				assert(g.lift >= 0, "never lowered")
				if prev >= 0 then eq(g.lift, prev, "the same lift at " .. C) end
				prev = g.lift
			end
			local s = rampGeo.spec(defaultCap(), defaultParams(base))
			s.lidLength = 36
			eq(rampGeo.layout(s).lift, prev, "36m lifted as 24m")
		end
	end)

	test("cover length: the default ramp has 111 models (1.0.0: 128; the 18m cover in 5 x 6 pieces instead of 9 x 6; 2026-12-12: + 4, the walls' part past the portal ring's side, + 3, the panel under the cover)", function()
		-- RING_SIDE: the 2 x 2 boxes of the walls' part past the portal ring's
		-- side (ramp_geometry PORTAL_RING) and the panel's 3 pieces under the
		-- cover (PORTAL_PANEL), counted in the 1.0.0 128 below
		local RING_SIDE = 4 + 3
		eq(#script.updateFn(defaultCap(), {}).subconstructions[1].models, 104 + RING_SIDE, "the default ramp")
		local n = {}
		for _, C in ipairs({ MIN, 24 }) do n[C] = #script.updateFn(defaultCap(), { rtr_cover_length = C }).subconstructions[1].models end
		local along = math.ceil(MIN / 4 - 1e-9)
		eq(n[MIN], 128 + RING_SIDE - 9 * 6 + along * 6, "the shortest: " .. along .. " x 6 pieces")
		eq(n[24], 128 + RING_SIDE - 9 * 6 + 6 * 6, "24m: 6 x 6 pieces")
	end)

	test("cover length: 36 passed to the module lays 1.0.0's lid (portalX - 6 .. portalX + 30, faces to + 30.25) to the bit", function()
		for ci, base in ipairs(RAMP_CASES) do
			local s = rampGeo.spec(defaultCap(), defaultParams(base))
			s.lidLength = 36
			local g = rampGeo.layout(s)
			eq(g.lidA, g.portalX - 6, "case " .. ci .. ": lidA")
			eq(g.lidB, g.portalX + 30, "case " .. ci .. ": lidB")
			eq(g.coverB, g.portalX + 30.25, "case " .. ci .. ": coverB")
		end
	end)

	test("median: the side streets end with the lid and their ground cuts at its terrain end, for every cover length", function()
		for _, C in ipairs(LENGTHS) do
			for ci, base in ipairs({ {}, { rtr_ground_along = 6, rtr_ground_across = -4 }, { rtr_ground_along = -12, rtr_ground_across = 5, constructOpt56 = 60 },
				{ rtr_median_entry = 6, rtr_wall = 2 }, { rtr_ground_along = -20, rtr_ground_across = -20 } }) do
				local p = with(base, { rtr_cover_length = C, rtr_median_side_extend = 0 })
				local tag = string.format("cover %d case %d", C, ci)
				local r = median.updateFn(medianCap, p)
				local lay = medianGeo.layout(medianGeo.spec(medianCap, p), p)
				local g = lay.g
				eq(g.lidLength, C, tag .. ": lidLength")
				near(g.lidB, g.portalX - 6 + C, 1e-9, tag .. ": lidB")
				local wx0, wx1 = wallsAndLid(r)
				near(wx1, g.lidB, 1e-9, tag .. ": the lid's end")
				local _, sides, ground = splitSides(r)
				for _, ySign in ipairs({ -1, 1 }) do
					local lo, hi = sideRun(sides, ySign)
					near(lo, 0, 1e-9, tag .. ": from the trench start")
					eq(lo, wx0, tag .. ": with the walls")
					near(hi, g.lidB, 1e-9, tag .. ": to the lid's end, side " .. ySign)
				end
				-- the side streets' ground: up to the lid's end, from the
				-- lid's terrain edge beside the cover, from the coping's
				-- outside it (coverB in the run unless the run ends first)
				local lo, hi = xRange(ground.faces)
				near(lo, 0, 1e-9, tag .. ": ground from the trench start")
				near(hi, g.lidB, 1e-9, tag .. ": ground to the lid's end")
				for _, f in ipairs(ground.faces) do
					local xm = (f[1][1] + f[2][1]) * 0.5
					local inner = math.min(math.abs(f[1][2]), math.abs(f[3][2]))
					local want = (xm > g.coverA and xm < g.coverB) and g.lidEdge or g.copingOut
					near(inner, want, 1e-9, tag .. ": inner edge at x " .. xm)
				end
				-- the body is the full-width ramp's body for the same length
				local s = medianGeo.spec(medianCap, p)
				local body = rampGeo.build(s)
				deepEq(lists(body)[3], lists(r)[3], tag .. ": the cover face is the body's")
			end
		end
	end)
end

------------------------------------------------------------------------
-- The mod setting Initial portal cover length (mod.json params
-- rtr_cover_length_default; the user, 2026-11-26: 「1.1.0にMODの設定を入れて
-- OKです」): the slider's starting value in both constructions, set by
-- mod.script.lua's loadConstruction modifier; placed ramps keep theirs.
------------------------------------------------------------------------
do
	local setting = require "road_tunnel_ramp::/road_tunnel_ramp/cover_setting.lua"
	local rampConData = loadData("/content/road_tunnel_ramp/ramp.con.lua")

	local MIN = rampGeo.LID_MIN
	local N = rampGeo.LID_MAX - MIN + 1   -- the positions

	test("mod setting: the mod param (1-based position in LID_MIN..24m) to a length; missing, junk and out of range are 18m", function()
		for i = 1, N do eq(setting.lengthFromModParam(i), MIN - 1 + i, "position " .. i) end
		eq(setting.lengthFromModParam(1), MIN, "position 1: the shortest")
		eq(setting.lengthFromModParam(N), 24, "the last position: 24m")
		eq(setting.lengthFromModParam("1"), MIN, "a numeric string")
		eq(setting.lengthFromModParam(18 - MIN + 1), 18, "the mod.json default (defaultIndex 18 - LID_MIN) arrives one up")
		for _, v in ipairs({ "nil", 0, -1, N + 1, 19, 20, 100, 1.5, 12.9, 0 / 0, math.huge, "abc", true }) do
			eq(setting.lengthFromModParam(v ~= "nil" and v or nil), 18, "value " .. tostring(v))
		end
	end)

	test("mod setting: lengths to mod.json's 0-based and a .con's 1-based defaultIndex", function()
		for _, c in ipairs({ { MIN, 0, 1 }, { MIN + 1, 1, 2 }, { 18, 18 - MIN, 19 - MIN }, { 23, 23 - MIN, 24 - MIN }, { 24, N - 1, N } }) do
			eq(setting.modDefaultIndex(c[1]), c[2], "mod.json index of " .. c[1])
			eq(setting.conDefaultIndex(c[1]), c[3], ".con index of " .. c[1])
		end
		-- the .con's own: numbers[defaultIndex] is the length (1-based)
		for _, spec in ipairs({ rampConData, medianSpec }) do
			for _, q in ipairs(spec.params) do
				if q.key == "rtr_cover_length" then
					for len = MIN, 24 do eq(q.numbers[setting.conDefaultIndex(len)], len, "numbers at " .. len) end
					eq(q.defaultIndex, setting.conDefaultIndex(18), "the file's own default is 18m")
				end
			end
		end
		-- round trip: mod.json's default index, as the game hands it (+ 1)
		for len = MIN, 24 do eq(setting.lengthFromModParam(setting.modDefaultIndex(len) + 1), len, "round trip " .. len) end
	end)

	test("mod setting: this mod's params from runFn's 2nd or 3rd argument, by modId or folder name", function()
		eq(setting.modParamsFrom(nil, { road_tunnel_ramp = { a = 1 } }).a, 1, "3rd")
		eq(setting.modParamsFrom({ road_tunnel_ramp = { a = 2 } }, nil).a, 2, "2nd")
		eq(setting.modParamsFrom({ road_tunnel_ramp_1 = { a = 3 } }).a, 3, "folder name")
		eq(next(setting.modParamsFrom(nil, nil, "x", 5)), nil, "nothing: empty")
		eq(next(setting.modParamsFrom({ other = { a = 1 } })), nil, "another mod's only")
	end)

	test("mod setting: the file names it applies to", function()
		for _, n in ipairs({ "road_tunnel_ramp/ramp.con", "road_tunnel_ramp/ramp.con.lua",
			"road_tunnel_ramp::/road_tunnel_ramp/ramp.con", "/x/res/construction/road_tunnel_ramp/ramp.con",
			"road_tunnel_ramp::road_tunnel_ramp/median.con",
			-- the form AoM's log shows for the base game's (::/depots/rail/rail_depot.con.lua)
			"road_tunnel_ramp::/road_tunnel_ramp/ramp.con.lua", "road_tunnel_ramp::/road_tunnel_ramp/median.con.lua" }) do
			assert(setting.conOf(n), n)
		end
		eq(setting.conOf("road_tunnel_ramp/median.con.lua"), "median", "median")
		for _, n in ipairs({ "road_tunnel_ramp/ramp.con.bak", "my_road_tunnel_ramp/ramp.con",
			"road_tunnel_ramp/other.con", "road_tunnel_ramp/ramp.script.lua", "ramp.con",
			"station/rail/road_tunnel_ramp_x/ramp.con", "" }) do
			eq(setting.conOf(n), nil, n)
		end
		eq(setting.conOf(nil), nil, "nil")
		eq(setting.conOf(5), nil, "a number")
	end)

	test("mod setting: the modifier moves only the cover slider's defaultIndex in both constructions", function()
		for _, file in ipairs({ "ramp", "median" }) do
			for _, len in ipairs({ MIN, MIN + 1, 18, 24 }) do
				local d = loadData("/content/road_tunnel_ramp/" .. file .. ".con.lua")
				local before = loadData("/content/road_tunnel_ramp/" .. file .. ".con.lua")
				local out = setting.modifier(len)("road_tunnel_ramp/" .. file .. ".con", d)
				local tag = file .. " " .. len
				assert(out == d, tag .. ": the same table back")
				local cover
				for i, q in ipairs(out.params) do
					if q.key == "rtr_cover_length" then
						cover = q
						eq(q.numbers[q.defaultIndex], len, tag .. ": starts on the length")
						eq(q.defaultIndex, setting.conDefaultIndex(len), tag .. ": 1-based")
						before.params[i].defaultIndex = q.defaultIndex
					end
				end
				assert(cover, tag .. ": the slider")
				deepEq(out, before, tag .. ": nothing else changed")
			end
		end
		-- other files: untouched
		local other = { params = { { key = "rtr_cover_length", numbers = { 6, 18 }, defaultIndex = 2 } } }
		eq(setting.modifier(6)("street/other.con", other), other, "other: same table")
		eq(other.params[1].defaultIndex, 2, "other: untouched")
		-- odd data: nothing raises
		for _, d in ipairs({ {}, { params = 5 }, { params = { 5, { key = "rtr_cover_length" } } } }) do
			setting.modifier(6)("road_tunnel_ramp/ramp.con", d)
		end
		eq(setting.modifier(6)("road_tunnel_ramp/ramp.con", nil), nil, "nil data passes through")
		-- a length the slider lacks leaves it
		local d = loadData("/content/road_tunnel_ramp/ramp.con.lua")
		eq(setting.applyToCon(d, 36), false, "36 is not on the slider")
		eq(setting.applyToCon(d, MIN - 1), false, "below the shortest is not on it (1.1.0's 6m)")
	end)

	test("mod setting: mod.script runFn adds one loadConstruction modifier from the mod params; a failing addModifier is logged, not raised", function()
		local saved = { data = data, addModifier = addModifier, print = print }
		local function run(second, third, add)
			data = false
			assert(loadfile(root .. "/content/mod.script.lua"))()
			local fns = data()
			data = saved.data
			addModifier = add
			local ok, err = pcall(fns.runFn, {}, second, third)
			addModifier = saved.addModifier
			return ok, err, fns
		end
		for _, c in ipairs({ { nil, 18 }, { 1, MIN }, { 18 - MIN + 1, 18 }, { N, 24 }, { N + 1, 18 }, { "abc", 18 } }) do
			local got = {}
			local ok, err = run({}, { road_tunnel_ramp = { rtr_cover_length_default = c[1] } },
				function(kind, fn) got[#got + 1] = { kind, fn } end)
			assert(ok, tostring(err))
			eq(#got, 1, "one modifier")
			eq(got[1][1], "loadConstruction", "kind")
			local d = loadData("/content/road_tunnel_ramp/median.con.lua")
			d = got[1][2]("road_tunnel_ramp::/road_tunnel_ramp/median.con", d)
			for _, q in ipairs(d.params) do
				if q.key == "rtr_cover_length" then eq(q.numbers[q.defaultIndex], c[2], "param " .. tostring(c[1])) end
			end
		end
		local lines = {}
		print = function(m) lines[#lines + 1] = m end
		local ok = run(nil, nil, function() error("no such kind") end)
		print = saved.print
		assert(ok, "runFn does not raise")
		eq(#lines, 1, "one line logged")
		assert(lines[1]:find("addModifier failed", 1, true), lines[1])
		-- quiet when it works
		lines = {}
		print = function(m) lines[#lines + 1] = m end
		run(nil, nil, function() end)
		print = saved.print
		eq(#lines, 0, "nothing logged")
	end)

	test("mod setting: a placed ramp keeps its length: the scripts build from their own params and never read the setting", function()
		for _, rel in ipairs({ "ramp_geometry.lua", "median_geometry.lua", "ramp.script.lua", "median.script.lua" }) do
			local f = assert(io.open(root .. "/content/road_tunnel_ramp/" .. rel))
			local body = f:read("*a"); f:close()
			assert(not body:find("rtr_cover_length_default", 1, true), rel .. " reads the mod setting")
			assert(not body:find("cover_setting", 1, true), rel .. " requires cover_setting")
		end
		-- and the modifier leaves the update script's own params (what a
		-- placed ramp is rebuilt with, beside its own params) as they are
		local d = loadData("/content/road_tunnel_ramp/ramp.con.lua")
		local before = loadData("/content/road_tunnel_ramp/ramp.con.lua")
		assert(setting.applyToCon(d, MIN), "the shortest is on the slider")
		deepEq(d.updateScript, before.updateScript, "updateScript untouched")
	end)
end

------------------------------------------------------------------------
-- Descent without sidewalks (2026-11-26). With the thin wall a narrow
-- groove showed along the top's outer edge, deeper toward the portal: the
-- terrain's 1m points under the wall are at the trench floor, those outside
-- at the ground, and the slope between them reached about 0.4m past the
-- top [measured TC4]. The user: 「擁壁に沿って、だんだん深くなるような細い溝が
-- みえます。」「要望として全体の幅を増やすのはしたくない」「まず「地下傾斜路に
-- 歩道」はいらないと思います。そもそも歩行者が通る理由がないのでは？」.
-- So the descent (x = 0 to L) is the chosen street's lanes with 0.5m
-- shoulders (streets/ramp_descent_*), the width taken off goes to the
-- walls, the outer edge stays, and the floor and the banks meet halfway
-- across the wider band.
------------------------------------------------------------------------
do
	local geometry = rampGeo
	local GR = geometry.GRID_REACH
	local cap = defaultCap()
	-- a copy of a cap street without its descent (the body before)
	local function bare(st)
		local t = {}
		for k, v in pairs(st) do if k ~= "descent" then t[k] = v end end
		return t
	end
	local function specFor(i, p)
		local sp = geometry.spec(cap, p)
		return sp
	end
	local SLOPES = { { 0, 0 }, { 8, 5 }, { -6, -10 }, { 20, 20 } }

	local STREET_ZIP = os.getenv("HOME") .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/infrastructure/street.zip"
	local function baseTemplate(ref)
		local sub = ref:match("^::/infrastructure/street(.*)$")
		local fh = io.open(STREET_ZIP, "rb")
		if not (sub and fh) then return nil end
		fh:close()
		local p = assert(io.popen(string.format("unzip -p %q %q 2>/dev/null", STREET_ZIP, "street" .. sub .. ".lua")))
		local src = p:read("*a"); p:close()
		if src == "" then return nil end
		local env = setmetatable({ _ = function(x) return x end }, { __index = _G })
		local chunk = assert(loadstring(src, sub)); setfenv(chunk, env); chunk()
		return env.data()
	end

	test("descent: entries 1-7 have a sidewalk-less descent, the cars-only one none; the median's centres the same", function()
		for i = 1, 7 do
			local st = cap.streets[i]
			assert(st.descent, "entry " .. i .. " descent")
			assert(st.descent.ref:find("^road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_"), st.descent.ref)
			assert(st.descent.width < st.width, "entry " .. i .. " narrower")
		end
		eq(cap.streets[8].descent, nil, "cars-only: no sidewalk to take off")
		for n, c in pairs(medianGeo.CENTRES) do
			local ok, why = sameValue(c.descent, cap.streets[n].descent, "centre " .. n)
			assert(ok, why)
		end
	end)

	test("descent: each template is the base street's car lanes, as they are, between 0.5m shoulders that carry nothing; hidden", function()
		local seenBase = 0
		for i = 1, 7 do
			local st = cap.streets[i]
			local t = templateOf(st.descent.ref)
			eq(laneWidth(t), st.descent.width, "entry " .. i .. " width")
			local lanes = t.laneConfigs
			for k, lane in ipairs(lanes) do
				assert(not hasMode(lane, "PERSON") and not hasMode(lane, "CARGO"), "entry " .. i .. " lane " .. k .. " carries people")
				eq(lane.height, 0, "entry " .. i .. " lane " .. k .. " no raised sidewalk")
			end
			for _, k in ipairs({ 1, #lanes }) do
				eq(lanes[k].width, 0.5, "entry " .. i .. " shoulder " .. k)
				eq(#lanes[k].transportModes, 0, "entry " .. i .. " shoulder " .. k .. " carries nothing")
			end
			eq(t.menuCategory, nil, "entry " .. i .. " not in the build menu")
			eq(t.availability.yearFrom, 0, "entry " .. i .. " availability")
			eq(t.availability.yearTo, 0, "entry " .. i .. " availability")
			eq(t.initiallyLocked, true, "entry " .. i .. " locked")
			eq(t.simBuildable, nil, "entry " .. i .. " towns do not build it")
			eq(t.description.name, "rtr_descent_name", "entry " .. i .. " name")
			-- the base town styles draw curbs and sidewalk paving on the outer
			-- lanes: the town descents have this mod's copies without them
			assert(not t.streetStyle:find("^::/infrastructure/street/town/"), "entry " .. i .. " style " .. t.streetStyle)
			local base = baseTemplate(st.ref)
			if base then
				seenBase = seenBase + 1
				local bl = base.laneConfigs
				eq(#lanes, #bl, "entry " .. i .. " same lane count as the base")
				for k = 2, #bl - 1 do
					for _, f in ipairs({ "forward", "offset", "width", "speed", "height" }) do
						eq(lanes[k][f], bl[k][f], "entry " .. i .. " lane " .. k .. " " .. f)
					end
					local ok, why = sameValue(lanes[k].transportModes, bl[k].transportModes, "entry " .. i .. " lane " .. k)
					assert(ok, why)
				end
				-- the base's outer lanes are its sidewalks or shoulders
				eq(st.width - st.descent.width, bl[1].width + bl[#bl].width - 1, "entry " .. i .. " width taken off")
			end
		end
		if seenBase == 0 then print("     (base part skipped: street.zip not found)") end
	end)

	test("descent: the walls' outer edge, the cover, the banks and the portal are where 1.1.0 had them (every entry, wall, count, slope)", function()
		for i = 1, 8 do
			for _, wall in ipairs({ 1, 2 }) do
				for count = 1, 3 do
					for _, sl in ipairs(SLOPES) do
						local p = { rtr_street = i, rtr_wall = wall, rtr_count = count,
							rtr_ground_along = sl[1], rtr_ground_across = sl[2] }
						local sp = geometry.spec(cap, p)
						local g = geometry.layout(sp)
						sp.street = bare(sp.street)
						local g0 = geometry.layout(sp)
						local tag = string.format("street %d wall %d count %d slope %d/%d", i, wall, count, sl[1], sl[2])
						for _, k in ipairs({ "copingOut", "roofHalf", "lidEdge", "shoulderOut", "portalX", "lidA", "lidB",
							"lift", "halfSpread", "pitch", "coverA", "coverB", "runoutEnd" }) do
							near(g[k], g0[k], 1e-9, tag .. " " .. k)
						end
						-- the whole width: the street, and the wall each side
						local street = cap.streets[i]
						near(g.copingOut, g.halfSpread + street.width * 0.5 + (wall == 1 and 1.5 or 3.4), 1e-9, tag .. " C")
						for k = 1, count do eq(g.ys[k], g0.ys[k], tag .. " street " .. k) end
					end
				end
			end
		end
	end)

	test("descent: the cover, its terrain and the banks past it are built as without the descent (ramp)", function()
		for i = 1, 7 do
			for _, wall in ipairs({ 1, 2 }) do
				local p = { rtr_street = i, rtr_wall = wall, rtr_ground_along = 8, rtr_ground_across = 5 }
				local r = script.updateFn(cap, p)
				local r0
				withoutDescent(function() r0 = script.updateFn(defaultCap(), p) end)()
				local tag = string.format("street %d wall %d", i, wall)
				local a, b = modelsByTagPrefix(r, "portal_top_cover_"), modelsByTagPrefix(r0, "portal_top_cover_")
				local ok, why = sameValue(a, b, tag .. " cover")
				assert(ok, why)
				-- cover (LESS) and lid support (GREATER) lists
				local la, lb = r.subconstructions[1].terrainAlignmentLists, r0.subconstructions[1].terrainAlignmentLists
				eq(#la, #lb, tag .. " lists")
				ok, why = sameValue(la[3], lb[3], tag .. " cover face"); assert(ok, why)
				eq(r.cost, r0.cost, tag .. " cost")
			end
		end
	end)

	-- I, F, S and C of a built ramp's descent, read off the result: the
	-- walls' inner face (the wall models), the floor faces' edge, the
	-- banks' inner edge (shoulder faces along the trench) and the coping's
	-- outer edge.
	local function bandOf(r, g)
		local function halfY(m) return 0.225 * math.sqrt(m.transf[5] ^ 2 + m.transf[6] ^ 2) end
		local I, C = math.huge, -math.huge
		for _, m in ipairs(modelsByTagPrefix(r, "wall_1_")) do I = math.min(I, m.transf[14] - halfY(m)) end
		local outerFace = -math.huge
		for _, m in ipairs(modelsByTagPrefix(r, "wall_1_")) do outerFace = math.max(outerFace, m.transf[14] + halfY(m)) end
		for _, m in ipairs(modelsByTagPrefix(r, "coping_1_")) do C = math.max(C, m.transf[14] + halfY(m)) end
		local copingIn = math.huge
		for _, m in ipairs(modelsByTagPrefix(r, "coping_1_")) do copingIn = math.min(copingIn, m.transf[14] - halfY(m)) end
		local lists = r.subconstructions[1].terrainAlignmentLists
		local F = 0
		for _, f in ipairs(lists[1].faces) do for _, v in ipairs(f) do F = math.max(F, v[2]) end end
		local S = math.huge
		for _, f in ipairs(lists[2].faces) do
			local xmax, ymin = -math.huge, math.huge
			for _, v in ipairs(f) do xmax = math.max(xmax, v[1]); ymin = math.min(ymin, v[2]) end
			-- the trench's banks (from x = 0 to the cover's front), right side
			if xmax <= g.coverA + 1e-9 and ymin > 0 and f[1][1] >= -1e-9 then S = math.min(S, ymin) end
		end
		return { I = I, F = F, S = S, C = C, outerFace = outerFace, copingIn = copingIn }
	end

	test("descent: no groove: the floor's and the banks' slopes (GRID_REACH each way) lie under the wall and its top", function()
		assert(GR >= math.sqrt(2), "a triangle across the 1m grid spans sqrt(2)")
		local rows = {}
		for i = 1, 7 do
			for _, wall in ipairs({ 1, 2 }) do
				for count = 1, 3 do
					for _, sl in ipairs(SLOPES) do
						local p = { rtr_street = i, rtr_wall = wall, rtr_count = count,
							rtr_ground_along = sl[1], rtr_ground_across = sl[2] }
						local r = script.updateFn(cap, p)
						local g = geometry.layout(geometry.spec(cap, p))
						local b = bandOf(r, g)
						local tag = string.format("street %d wall %d count %d slope %d/%d", i, wall, count, sl[1], sl[2])
						-- the wall's inner face on the descent's edge (its 0.4m
						-- clearance with the thick wall)
						local edge = g.halfSpread + cap.streets[i].descent.width * 0.5
						near(b.I, edge + (wall == 1 and 0 or 0.4), 1e-9, tag .. " I on the descent's edge")
						near(b.I, g.wallInner, 1e-9, tag .. " I")
						near(b.C, g.copingOut, 1e-9, tag .. " C")
						assert(b.I + GR <= b.F + 1e-9, tag .. string.format(" I %.3f + %.2f > F %.3f", b.I, GR, b.F))
						assert(b.I + GR <= b.S + 1e-9, tag .. string.format(" I %.3f + %.2f > S %.3f", b.I, GR, b.S))
						assert(b.F + GR <= b.C + 1e-9, tag .. string.format(" F %.3f + %.2f > C %.3f", b.F, GR, b.C))
						assert(b.F <= b.S + 1e-9, tag .. " no ground left loose between the floor and the banks")
						-- the top still covers the wall: 0.05m in past its inner
						-- face, and out past its outer face
						near(b.copingIn, b.I - 0.05, 1e-9, tag .. " coping over the inner face")
						assert(b.C > b.outerFace, tag .. " top past the wall")
						if count == 1 and sl[1] == 0 and sl[2] == 0 then
							rows[#rows + 1] = string.format("%d %s I %.2f F %.2f C %.2f", i, wall == 1 and "thin" or "thick", b.I, b.F, b.C)
						end
					end
				end
			end
		end
		if os.getenv("RTR_PRINT_BANDS") then for _, l in ipairs(rows) do print("     " .. l) end end
	end)

	test("descent: the wall's outer face stands where it stood; only its inner face moves in, by the width taken off", function()
		for i = 1, 7 do
			for _, wall in ipairs({ 1, 2 }) do
				local p = { rtr_street = i, rtr_wall = wall }
				local r = script.updateFn(cap, p)
				local g = geometry.layout(geometry.spec(cap, p))
				local r0, g0
				withoutDescent(function()
					r0 = script.updateFn(defaultCap(), p)
					g0 = geometry.layout(geometry.spec(defaultCap(), p))
				end)()
				local b, b0 = bandOf(r, g), bandOf(r0, g0)
				local st = cap.streets[i]
				local extra = (st.width - st.descent.width) * 0.5
				local tag = string.format("street %d wall %d", i, wall)
				-- (1e-4: the thick wall's model scale was 2.667, not 1.2 / 0.45,
				-- kept to the bit before; the descent's is exact)
				near(b.outerFace, b0.outerFace, 1e-4, tag .. " outer face")
				near(b.C, b0.C, 1e-9, tag .. " C")
				near(b0.I - b.I, extra, 1e-4, tag .. " inner face")
				eq(#modelsByTagPrefix(r, "wall_"), #modelsByTagPrefix(r0, "wall_"), tag .. " wall pieces")
				if wall == 1 then
					-- the parapet on the inner face, as before
					for _, m in ipairs(modelsByTagPrefix(oneBox(r), "parapet_1_")) do
						local half = 0.225 * math.sqrt(m.transf[5] ^ 2 + m.transf[6] ^ 2)
						near(m.transf[14] - half, b.I, 1e-9, tag .. " parapet")
					end
				end
			end
		end
	end)

	test("descent: the flat approach keeps the chosen street, sidewalks and all, and its walls on a slope stand beside it as before", function()
		for i = 1, 8 do
			for _, wall in ipairs({ 1, 2 }) do
				for count = 1, 3 do
					local p = { rtr_street = i, rtr_wall = wall, rtr_count = count, rtr_ground_along = 8, rtr_ground_across = 5, rtr_approach = 20 }
					local r = script.updateFn(cap, p)
					local r0
					withoutDescent(function() r0 = script.updateFn(defaultCap(), p) end)()
					local tag = string.format("street %d wall %d count %d", i, wall, count)
					local approaches = 0
					for k, e in ipairs(r.edgeLists) do
						local xa, xb = e.edges[1][1][1], e.edges[2][1][1]
						if math.max(xa, xb) <= 1e-9 then
							approaches = approaches + 1
							eq(e.params.type, cap.streets[i].ref, tag .. " approach")
							local ok, why = sameValue(e, r0.edgeLists[k], tag .. " approach edge " .. k)
							assert(ok, why)
						end
					end
					eq(approaches, count, tag .. " one approach a street")
					for _, prefix in ipairs({ "approach_wall_", "approach_coping_", "approach_parapet_" }) do
						local ok, why = sameValue(modelsByTagPrefix(r, prefix), modelsByTagPrefix(r0, prefix), tag .. " " .. prefix)
						assert(ok, why)
					end
					assert(#modelsByTagPrefix(r, "approach_wall_") > 0, tag .. " approach walls")
					-- the approach's own floor face (the 5th list on a slope)
					local la, lb = r.subconstructions[1].terrainAlignmentLists, r0.subconstructions[1].terrainAlignmentLists
					local ok, why = sameValue(la[5], lb[5], tag .. " approach floor"); assert(ok, why)
				end
			end
		end
		-- the town street's approach really has its sidewalks
		local base = baseTemplate(cap.streets[3].ref)
		if base then assert(hasMode(base.laneConfigs[1], "PERSON"), "town_new_small sidewalk") end
	end)

	test("descent: the runout under ground stays the chosen street, so a tunnel of that type meets its own type at its end", function()
		for i = 1, 7 do
			local r = script.updateFn(cap, { rtr_street = i, constructOpt56 = 100 })
			local runouts, descents = 0, 0
			for _, e in ipairs(r.edgeLists) do
				local xa = math.min(e.edges[1][1][1], e.edges[2][1][1])
				local xb = math.max(e.edges[1][1][1], e.edges[2][1][1])
				if xa >= 100 - 1e-9 then
					runouts = runouts + 1
					eq(e.params.type, cap.streets[i].ref, "entry " .. i .. " runout")
				elseif xa >= -1e-9 then
					descents = descents + 1
					eq(e.params.type, cap.streets[i].descent.ref, "entry " .. i .. " descent")
				end
			end
			assert(runouts >= 1 and descents >= 8, "entry " .. i)
		end
	end)

	test("descent: the median's side streets lie where they did (24m kept) and its centre's descent loses the sidewalks too", function()
		for _, c in ipairs(medianGeo.CENTRE_ORDER) do
			for _, wall in ipairs({ 1, 2 }) do
				for _, entry in ipairs({ 2, 4, 6 }) do
					local p = { rtr_street = c, rtr_wall = wall, rtr_median_entry = entry }
					local r = median.updateFn(medianCap, p)
					local r0
					withoutDescent(function() r0 = median.updateFn(medianCap, p) end)()
					local tag = string.format("centre %d wall %d entry %d", c, wall, entry)
					local sides, sides0, descent = {}, {}, 0
					local centre = medianGeo.CENTRES[c]
					for _, e in ipairs(r.edgeLists) do
						if e.params.type:find("median_") then sides[#sides + 1] = e
						elseif centre.descent and e.params.type == centre.descent.ref then descent = descent + 1 end
					end
					for _, e in ipairs(r0.edgeLists) do
						if e.params.type:find("median_") then sides0[#sides0 + 1] = e end
					end
					local ok, why = sameValue(sides, sides0, tag .. " side streets")
					assert(ok, why)
					assert(#sides >= 2, tag)
					if centre.descent then assert(descent >= 8, tag .. " descent edges") else eq(descent, 0, tag) end
					-- the side streets' ground, the last list, as before
					local la, lb = r.subconstructions[1].terrainAlignmentLists, r0.subconstructions[1].terrainAlignmentLists
					ok, why = sameValue(la[#la], lb[#lb], tag .. " side ground"); assert(ok, why)
				end
			end
		end
	end)

	test("descent: extra 0 (cars-only, the approach) keeps M.WALLS as they are", function()
		for _, w in ipairs(geometry.WALLS) do
			eq(geometry.descentWall(w, 0), w, w.key)
			eq(geometry.descentWall(w, nil), w, w.key)
		end
		local d = geometry.descentWall(geometry.WALLS[1], 2.5)
		near(d.half * 2, 1.0 + 2.5, 1e-12, "thin wall 3.5m thick for a town street")
		near(d.scale * 0.45, d.half * 2, 1e-12, "the model's scale")
	end)
end

------------------------------------------------------------------------
-- Tram track (2026-11-26; the user: 「高架線 あり・なし／トラム 両方・
-- 右・左・なし／みたいな選択ですかね」, 「デフォルトは外側ですが任意の車線に
-- つけれます」). The track comes with the street (streets/tram_*, written
-- by tools/make_tram_templates.py); the edges carry no tramTrackType.
------------------------------------------------------------------------
do
	local geometry = rampGeo
	local cap = defaultCap()
	local function lanesWith(t, mode)
		local out = {}
		for k, lane in ipairs(t.laneConfigs) do if hasMode(lane, mode) then out[#out + 1] = k end end
		return out
	end
	local function carLanes(t)
		local out = {}
		for k, lane in ipairs(t.laneConfigs) do if hasMode(lane, "CAR") then out[#out + 1] = k end end
		return out
	end
	-- every street a ramp or median edge can be laid with
	-- (with whether it is one-way: those have no b copies)
	local function sources()
		local out, oneWay = {}, {}
		for i = 1, 8 do
			out[#out + 1] = cap.streets[i].ref
			oneWay[cap.streets[i].ref] = cap.streets[i].oneWay
			if cap.streets[i].descent then
				out[#out + 1] = cap.streets[i].descent.ref
				oneWay[cap.streets[i].descent.ref] = cap.streets[i].oneWay
			end
		end
		return out, oneWay
	end
	-- a base street's template: from street.zip when there, else nil
	local STREET_ZIP = os.getenv("HOME") .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/infrastructure/street.zip"
	local function sourceTemplate(ref)
		if ref:find("^road_tunnel_ramp::") then return templateOf(ref) end
		local sub = ref:match("^::/infrastructure/street(.*)$")
		local fh = io.open(STREET_ZIP, "rb")
		if not (sub and fh) then return nil end
		fh:close()
		local p = assert(io.popen(string.format("unzip -p %q %q 2>/dev/null", STREET_ZIP, "street" .. sub .. ".lua")))
		local src = p:read("*a"); p:close()
		if src == "" then return nil end
		local env = setmetatable({ _ = function(x) return x end }, { __index = _G })
		local chunk = assert(loadstring(src, sub)); setfenv(chunk, env); chunk()
		return env.data()
	end

	test("tram: rtr_tram and rtr_tram_wire pick the copies' lanes and power (both, right, left by traffic side; none)", function()
		eq(geometry.tramLanes(1, 1), nil, "none")
		eq(geometry.tramLanes(2, 1), "b", "both"); eq(geometry.tramLanes(2, 2), "b", "both, left-hand")
		eq(geometry.tramLanes(3, 1), "f", "right, right-hand"); eq(geometry.tramLanes(4, 1), "k", "left, right-hand")
		eq(geometry.tramLanes(3, 2), "k", "right, left-hand"); eq(geometry.tramLanes(4, 2), "f", "left, left-hand")
		-- one-way: Both is the outer lane, as the base one-way tram streets
		eq(geometry.tramLanes(2, 1, true), "f", "one-way both, right-hand")
		eq(geometry.tramLanes(2, 2, true), "k", "one-way both, left-hand")
		eq(geometry.spec(cap, { rtr_street = 4, rtr_tram = 2 }).tramLanes, "f", "Two-Lane Highway both")
		local s = geometry.spec(cap, {})
		eq(s.tramLanes, nil, "no track initially")
		s = geometry.spec(cap, { rtr_tram = 3 })
		eq(s.tramLanes, "f", "right"); eq(s.tramPower, "etram", "with catenary initially")
		eq(geometry.spec(cap, { rtr_tram = 3, rtr_tram_wire = 2 }).tramPower, "tram", "without")
		-- junk reads as none / with catenary; the e2e's stand-ins get none
		eq(geometry.spec(cap, { rtr_tram = "x" }).tramLanes, nil, "junk")
		eq(geometry.spec(cap, { rtr_tram = 2, rtr_tram_wire = "x" }).tramPower, "etram", "junk wire")
		eq(geometry.spec(cap, { rtr_street = 8, rtr_car_only_variant = 2, rtr_tram = 2 }).tramLanes, nil, "stand-in")
		eq(geometry.tramRef("::/infrastructure/street/town/town_new_small.street_template", "f", "tram"),
			"road_tunnel_ramp::/road_tunnel_ramp/streets/tram_town_new_small_f_tram.street_template", "name")
		eq(geometry.tramRef("x.street_template", nil, "tram"), "x.street_template", "no lanes: the street itself")
		-- both menus offer them alike, none and with catenary initially
		for _, spec in ipairs({ loadData("/content/road_tunnel_ramp/ramp.con.lua"), medianSpec }) do
			local found = {}
			for _, prm in ipairs(spec.params) do found[prm.key] = prm end
			eq(table.concat(found.rtr_tram.numbers, ","), "1,2,3,4", "tram numbers")
			eq(found.rtr_tram.numbers[found.rtr_tram.defaultIndex], 1, "none initially")
			eq(table.concat(found.rtr_tram_wire.numbers, ","), "1,2", "wire numbers")
			eq(found.rtr_tram_wire.numbers[found.rtr_tram_wire.defaultIndex], 1, "with catenary initially")
		end
	end)

	test("tram: every copy is its street with TRAM (and ELECTRIC_TRAM) on the outer car lanes asked for, hidden, the rest as it was", function()
		local n, compared = 0, 0
		local refs, oneWay = sources()
		for _, ref in ipairs(refs) do
			for _, lanes in ipairs(oneWay[ref] and { "f", "k" } or { "b", "f", "k" }) do
				for _, power in ipairs({ "tram", "etram" }) do
					local copyRef = geometry.tramRef(ref, lanes, power)
					local t = templateOf(copyRef)
					local cars = carLanes(t)
					local want = ({ b = { cars[1], cars[#cars] }, f = { cars[#cars] }, k = { cars[1] } })[lanes]
					if want[1] == want[2] then want = { want[1] } end
					local tag = copyRef:match("(tram_[%w_]+)%.street_template$")
					eq(table.concat(lanesWith(t, "TRAM"), ","), table.concat(want, ","), tag .. " TRAM lanes")
					eq(table.concat(lanesWith(t, "ELECTRIC_TRAM"), ","), power == "etram" and table.concat(want, ",") or "", tag .. " catenary")
					eq(t.menuCategory, nil, tag .. " menu"); eq(t.simBuildable, nil, tag .. " towns")
					eq(t.availability.yearFrom, 0, tag); eq(t.availability.yearTo, 0, tag)
					eq(t.initiallyLocked, true, tag .. " locked")
					local src = sourceTemplate(ref)
					if src then
						compared = compared + 1
						eq(#t.laneConfigs, #src.laneConfigs, tag .. " lanes")
						for k, lane in ipairs(src.laneConfigs) do
							for _, f in ipairs({ "forward", "width", "offset", "height", "speed" }) do
								eq(t.laneConfigs[k][f], lane[f], tag .. " lane " .. k .. " " .. f)
							end
							local modes = {}
							for _, m in ipairs(t.laneConfigs[k].transportModes) do
								if m ~= "TRAM" and m ~= "ELECTRIC_TRAM" then modes[#modes + 1] = m end
							end
							local ok, why = sameValue(modes, lane.transportModes, tag .. " lane " .. k)
							assert(ok, why)
						end
						eq(t.streetStyle, src.streetStyle, tag .. " style")
						eq(t.description.name, src.description.name, tag .. " name")
					end
					n = n + 1
				end
			end
		end
		eq(n, 82, "copies")
		-- no b copy of a one-way street
		for _, ref in ipairs(refs) do
			if oneWay[ref] then
				local path = geometry.tramRef(ref, "b", "tram"):match("^road_tunnel_ramp::(/.*)$")
				eq(io.open(root .. "/content" .. path .. ".lua"), nil, "b copy of " .. ref)
			end
		end
		if compared < n then print("     (base part skipped for " .. (n - compared) .. ": street.zip not found)") end
	end)

	-- an edge's part: the flat approach (ends at x <= 0), the runout (from
	-- x >= L), the descent between
	local function roleOf(e, L)
		local xa, xb = e.edges[1][1][1], e.edges[2][1][1]
		if math.max(xa, xb) <= 1e-9 then return "approach" end
		if math.min(xa, xb) >= L - 1e-9 then return "runout" end
		return "descent"
	end

	-- What an edge of each part gets with a track under rtr_tram_edge mode
	-- (ramp_geometry M.tramEdgeTypes): its tramTrackType (t or nil), and
	-- for the runout whether it is the descent's copy.
	local function tramExpect(mode, role, street, t)
		local tt
		if mode == 2 then tt = t
		elseif mode == 3 then tt = role ~= "descent" and t or nil
		elseif mode == 1 then tt = (role == "approach" and street.sidewalks) and t or nil end
		return tt, (mode == 1 or mode == 2)
	end

	test("tram: sidewalks marks exactly the streets whose template has footways (PERSON lanes)", function()
		for i = 1, 8 do
			local st = cap.streets[i]
			local t = st.ref:find("^road_tunnel_ramp::") and templateOf(st.ref) or sourceTemplate(st.ref)
			if t then
				local walk = false
				for _, lane in ipairs(t.laneConfigs) do if hasMode(lane, "PERSON") then walk = true end end
				eq(st.sidewalks == true, walk, "entry " .. i)
			end
		end
		for n, c in pairs(medianGeo.CENTRES) do eq(c.sidewalks, cap.streets[n].sidewalks, "centre " .. n) end
	end)

	test("tram: rtr_tram_edge (e2e only): tramTrackType by part and the runout's street per mode; the lanes stay", function()
		for _, i in ipairs({ 1, 3, 4, 6, 8 }) do
			for _, wire in ipairs({ 1, 2 }) do
				local want = wire == 1 and "ELECTRIC" or "YES"
				local street = cap.streets[i]
				local base = script.updateFn(cap, { rtr_street = i, rtr_tram = 3, rtr_tram_wire = wire })
				for mode = 0, 3 do
					local p = { rtr_street = i, rtr_tram = 3, rtr_tram_wire = wire, rtr_tram_edge = mode }
					local r = script.updateFn(cap, p)
					local seen = {}
					for k, e in ipairs(r.edgeLists) do
						local role = roleOf(e, 100)
						seen[role] = true
						local tt, runoutDescent = tramExpect(mode, role, street, want)
						local tag = string.format("street %d wire %d mode %d edge %d (%s)", i, wire, mode, k, role)
						eq(e.params.tramTrackType, tt, tag)
						-- the street the edge is laid with: the runout the
						-- descent's copy in modes 1 and 2, the street's otherwise
						local src = (role == "approach" or (role == "runout" and not runoutDescent)) and street.ref
							or (street.descent and street.descent.ref or street.ref)
						eq(e.params.type, geometry.tramRef(src, "f", wire == 1 and "etram" or "tram"), tag .. " type")
						assert(e.params.type:find("streets/tram_", 1, true), tag .. " a tram copy: " .. e.params.type)
						local t = templateOf(e.params.type)
						local cars = carLanes(t)
						eq(table.concat(lanesWith(t, "TRAM"), ","), tostring(cars[#cars]), tag .. " TRAM on the last car lane")
					end
					assert(seen.approach and seen.descent and seen.runout, "all three parts")
				end
				-- missing and junk read as 1
				local ok, why = sameValue(script.updateFn(cap, { rtr_street = i, rtr_tram = 3, rtr_tram_wire = wire, rtr_tram_edge = 1 }), base, "street " .. i)
				assert(ok, why)
				ok, why = sameValue(script.updateFn(cap, { rtr_street = i, rtr_tram = 3, rtr_tram_wire = wire, rtr_tram_edge = "x" }), base, "junk")
				assert(ok, why)
			end
		end
		-- no track: no tramTrackType and the streets as they were, whatever the mode
		for mode = 0, 3 do
			local ok, why = sameValue(script.updateFn(cap, { rtr_tram_edge = mode }), script.updateFn(cap, {}), "no track, mode " .. mode)
			assert(ok, why)
			for _, e in ipairs(script.updateFn(cap, { rtr_tram_edge = mode }).edgeLists) do eq(e.params.tramTrackType, nil, "no track") end
		end
	end)

	-- Where a lane lies across its street: the centre of lane k from the
	-- street's centre line, as the lanes are laid side by side.
	local function laneCentre(t, k)
		local total = laneWidth(t)
		local y = -total * 0.5
		for i = 1, k - 1 do y = y + t.laneConfigs[i].width end
		return y + t.laneConfigs[k].width * 0.5
	end

	test("tram: every street, count, side, direction, track and catenary: approach, descent and stub carry it on the same lane", function()
		local n = 0
		for i = 1, 8 do
			local street = cap.streets[i]
			for count = 1, 3 do
				for side = 1, 2 do
					for direction = 1, 2 do
						for tram = 1, 4 do
							for wire = 1, 2 do
								local p = { rtr_street = i, rtr_count = count, rtr_side = side, rtr_direction = direction,
									rtr_tram = tram, rtr_tram_wire = wire, constructOpt56 = 100 }
								local r = script.updateFn(cap, p)
								local lanes = geometry.tramLanes(tram, side, street.oneWay)
								local power = geometry.TRAM_POWER[wire]
								local tag = string.format("street %d count %d side %d dir %d tram %d wire %d", i, count, side, direction, tram, wire)
								local places = {}
								for k, e in ipairs(r.edgeLists) do
									-- initially (rtr_tram_edge 1) only the approach of a
									-- street with footways gets tramTrackType with a track
									local role = roleOf(e, 100)
									local wantTT = nil
									if lanes then wantTT = tramExpect(1, role, street, wire == 1 and "ELECTRIC" or "YES") end
									eq(e.params.tramTrackType, wantTT, tag .. " edge " .. k .. " (" .. role .. ") tramTrackType")
									-- (with a track the runout is the descent's copy, rtr_tram_edge 1)
									local srcRef = expectedRefOf(e, street, 100)
									if lanes and role == "runout" and street.descent then srcRef = street.descent.ref end
									local want = geometry.tramRef(srcRef, lanes, power)
									eq(e.params.type, want, tag .. " edge " .. k)
									local own = e.params.type:find("^road_tunnel_ramp::")
									if not lanes then
										-- a base street (no TRAM lanes) or this mod's own, without
										if own then eq(#lanesWith(templateOf(e.params.type), "TRAM"), 0, tag .. " no track") end
									else
										local t = templateOf(e.params.type)
										local tr = lanesWith(t, "TRAM")
										assert(#tr >= 1, tag .. " edge " .. k .. " track")
										local pos = {}
										for _, l in ipairs(tr) do
											pos[#pos + 1] = string.format("%.3f%s", laneCentre(t, l), tostring(t.laneConfigs[l].forward))
										end
										places[table.concat(pos, " ")] = true
										eq(#lanesWith(t, "ELECTRIC_TRAM") > 0, wire == 1, tag .. " catenary")
									end
								end
								if lanes then
									local k = 0
									for _ in pairs(places) do k = k + 1 end
									eq(k, 1, tag .. " one lane all the way (the same place across the street)")
								end
								n = n + 1
							end
						end
					end
				end
			end
		end
		assert(n == 8 * 3 * 2 * 2 * 4 * 2, "cases " .. n)
	end)

	test("tram: right is the lane on the right facing the tunnel with right-hand traffic (the forward one), left the other", function()
		-- town_new_small: the backward car lane is lane 2, the forward lane 3
		local function trackOf(p)
			local r = script.updateFn(cap, p)
			return lanesWith(templateOf(r.edgeLists[2].params.type), "TRAM")
		end
		eq(table.concat(trackOf({ rtr_street = 3, rtr_tram = 3 }), ","), "3", "right")
		eq(table.concat(trackOf({ rtr_street = 3, rtr_tram = 4 }), ","), "2", "left")
		eq(table.concat(trackOf({ rtr_street = 3, rtr_tram = 2 }), ","), "2,3", "both")
		eq(table.concat(trackOf({ rtr_street = 3, rtr_tram = 3, rtr_side = 2 }), ","), "2", "right, left-hand traffic")
		-- the Large Street: the outer lanes, not the inner ones
		eq(table.concat(trackOf({ rtr_street = 7, rtr_tram = 2 }), ","), "2,7", "Large Street both")
	end)

	test("tram: no track builds exactly what it did (ramp and median)", function()
		for i = 1, 8 do
			local ok, why = sameValue(script.updateFn(cap, { rtr_street = i, rtr_tram = 1, rtr_tram_wire = 2 }),
				script.updateFn(cap, { rtr_street = i }), "street " .. i)
			assert(ok, why)
		end
		for _, c in ipairs(medianGeo.CENTRE_ORDER) do
			local ok, why = sameValue(median.updateFn(medianCap, { rtr_street = c, rtr_tram = 1 }),
				median.updateFn(medianCap, { rtr_street = c }), "centre " .. c)
			assert(ok, why)
		end
	end)

	test("tram: on the median the centre carries the track, the side streets do not", function()
		for _, c in ipairs(medianGeo.CENTRE_ORDER) do
			local r = median.updateFn(medianCap, { rtr_street = c, rtr_tram = 2 })
			local r0 = median.updateFn(medianCap, { rtr_street = c })
			local tracks = 0
			for k, e in ipairs(r.edgeLists) do
				if e.params.type:find("median_") then
					local ok, why = sameValue(e, r0.edgeLists[k], "centre " .. c .. " side edge " .. k)
					assert(ok, why)
				else
					assert(e.params.type:find("streets/tram_"), "centre " .. c .. " edge " .. k .. " " .. e.params.type)
					tracks = tracks + 1
				end
			end
			assert(tracks >= 10, "centre " .. c)
		end
	end)
end

------------------------------------------------------------------------
-- Underground depth: 0.5m steps from 2026-11-26, 1m steps from 1.4
-- (2026-12-10). The halves placed before 1.4 still reach the scripts as
-- numbers on a rebuild; everything built from the depth must take them.
------------------------------------------------------------------------
test("depth: every half-metre depth (the 1m options, and halves placed before 1.4) builds the ramp and the median down to that depth, the grade line and portal following", function()
	local cap = defaultCap()
	local grade = require "road_tunnel_ramp::/road_tunnel_ramp/grade.lua"
	for D = 13, 25, 0.5 do
		local p = { constructOpt78 = D, constructOpt56 = 100 }
		local r = script.updateFn(cap, p)
		local g = rampGeo.layout(rampGeo.spec(cap, p))
		eq(g.D, D, "D " .. D)
		-- the runout lies at -D
		local deepest = 0
		for _, e in ipairs(r.edgeLists) do
			for _, n in ipairs(e.edges) do deepest = math.min(deepest, n[1][3]) end
		end
		near(deepest, -D, 1e-9, "runout at " .. D)
		-- the portal on the descent, the trench open in front of it
		assert(g.portalX >= 8 - 1e-9 and g.portalX <= 100 + 1e-9, "portal at " .. D)
		eq(r.edgeLists[2].edges[1][1][3], 0, "descent starts at the road at " .. D)
		near(grade.maxGrade(p), 1.5 * D / 100, 1e-9, "grade at " .. D)
		local m = median.updateFn(medianCap, p)
		assert(#m.edgeLists > 0, "median at " .. D)
	end
end)

test("descent: on a cross slope the thickened wall's top runs under the coping all across (no wall over the top band)", function()
	local cap = defaultCap()
	-- the top box of a wall piece, or a coping piece: z of its top (and
	-- bottom) at x, y (pieces run along x; model y -0.225..0.225, z 0..1)
	local function at(m, x, y)
		local t = m.transf
		local u = (x - t[13]) / t[1]
		local v = (y - t[14]) / t[6]
		local base = t[15] + u * t[3] + v * t[7]
		return base + t[11], base, u, v
	end
	local worst, n = -math.huge, 0
	for i = 1, 7 do
		for _, wall in ipairs({ 1, 2 }) do
			for _, sl in ipairs({ { 0, 20 }, { 0, -20 }, { 8, 10 }, { -6, -15 }, { 20, 20 }, { -12, 5 } }) do
				local p = { rtr_street = i, rtr_wall = wall, rtr_ground_along = sl[1], rtr_ground_across = sl[2] }
				local r = script.updateFn(cap, p)
				local g = rampGeo.layout(rampGeo.spec(cap, p))
				for _, side in ipairs({ -1, 1 }) do
					local tops = {}
					for _, m in ipairs(modelsByTagPrefix(r, "wall_" .. side .. "_")) do
						local seg, k = m.tag:match("_(%d+)_(%d+)$")
						if not tops[seg] or tonumber(k) > tops[seg][1] then tops[seg] = { tonumber(k), m } end
					end
					local copings = modelsByTagPrefix(r, "coping_" .. side .. "_")
					for _, top in pairs(tops) do
						local m = top[2]
						local xm = m.transf[13] + m.transf[1] * 0.5
						if xm < g.lidA then
							for _, y in ipairs({ side * g.wallInner, side * g.outer, side * (2 * g.outer - g.wallInner) }) do
								local wz = at(m, xm, y)
								for _, c in ipairs(copings) do
									local ct, cb, u = at(c, xm, y)
									if u >= 0 and u <= 1 then
										local tag = string.format("street %d wall %d slope %d/%d side %d x %.1f y %.2f", i, wall, sl[1], sl[2], side, xm, y)
										assert(wz <= ct + 1e-6, tag .. string.format(": wall top %.3f over the coping top %.3f", wz, ct))
										-- (the coping's pieces run 4m along on their own, their
										-- tilt taken at their middle: up to about 0.05m apart)
										assert(wz >= cb - 0.1, tag .. string.format(": wall top %.3f under the coping %.3f", wz, cb))
										worst = math.max(worst, wz - ct)
										n = n + 1
									end
								end
							end
						end
					end
				end
			end
		end
	end
	assert(n > 1000, "points checked: " .. n)
end)

------------------------------------------------------------------------
-- The descent's street style matches the street in front (2026-11-26; the
-- user: 「導入路と手前の道の種類が合ってないきがしますが」, chose 1): the town
-- streets' descents have the base town style's lines without its curbs and
-- sidewalk paving (streets/ramp_descent_town*.street), the country roads'
-- and highways' their base street's own style.
------------------------------------------------------------------------
do
	local cap = defaultCap()
	local STREET_ZIP = os.getenv("HOME") .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/infrastructure/street.zip"
	local function zipData(member)
		local fh = io.open(STREET_ZIP, "rb")
		if not fh then return nil end
		fh:close()
		local p = assert(io.popen(string.format("unzip -p %q %q 2>/dev/null", STREET_ZIP, member)))
		local src = p:read("*a"); p:close()
		if src == "" then return nil end
		local env = setmetatable({ _ = function(x) return x end }, { __index = _G })
		local chunk = assert(loadstring(src, member)); setfenv(chunk, env); chunk()
		return env.data()
	end
	-- the base street styles the base town streets use, and their descents' copies
	local TOWN_STYLES = {
		["::/infrastructure/street/town/town_new.street"] = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_town.street",
		["::/infrastructure/street/town/town_new_large.street"] = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_town_large.street",
	}
	-- what each entry's street uses (street.zip; written out for when it is missing)
	local BASE_STYLE = {
		"::/infrastructure/street/highway/highway_small.street",
		"::/infrastructure/street/country/country_new_small.street",
		"::/infrastructure/street/town/town_new.street",
		"::/infrastructure/street/highway/highway.street",
		"::/infrastructure/street/country/country_new_large.street",
		"::/infrastructure/street/town/town_new_large.street",
		"::/infrastructure/street/town/town_new_large.street",
	}

	test("style: each descent is drawn as the street in front: town lines for the town streets, the base style for the others (and their tram copies)", function()
		for i = 1, 7 do
			local st = cap.streets[i]
			local base = zipData("street" .. st.ref:match("^::/infrastructure/street(.*)$") .. ".lua")
			local baseStyle = base and base.streetStyle or BASE_STYLE[i]
			eq(baseStyle, BASE_STYLE[i], "entry " .. i .. " base style")
			local want = TOWN_STYLES[baseStyle] or baseStyle
			local isTown = st.ref:find("/town/", 1, true) ~= nil
			eq(TOWN_STYLES[baseStyle] ~= nil, isTown, "entry " .. i .. ": town streets have the town styles")
			eq(templateOf(st.descent.ref).streetStyle, want, "entry " .. i .. " descent")
			for _, lanes in ipairs(st.oneWay and { "f", "k" } or { "b", "f", "k" }) do
				for _, power in ipairs({ "tram", "etram" }) do
					eq(templateOf(rampGeo.tramRef(st.descent.ref, lanes, power)).streetStyle, want, "entry " .. i .. " tram copy")
					-- the approach's copy keeps the base street's own style
					eq(templateOf(rampGeo.tramRef(st.ref, lanes, power)).streetStyle, baseStyle, "entry " .. i .. " approach copy")
				end
			end
		end
	end)

	-- a style with the base paths written out, as this mod's styles write them
	local function normal(v)
		if type(v) == "string" then
			if v:find("^/") then return "::" .. v end
			if v:find("^mat/") then return "::/infrastructure/street/town/" .. v end
			return v
		end
		if type(v) ~= "table" then return v end
		local out = {}
		for k, x in pairs(v) do out[k] = normal(x) end
		return out
	end
	local SIDEWALK = { sidewalkPaving = true, sidewalkLane = true, sidewalkBorderInner = true, sidewalkBorderOuter = true,
		sidewalkCurb = true, sidewalkWall = true }

	test("style: the town descents' styles are the base town styles without sidewalk materials, assets or the withSidewalk category", function()
		for baseRef, modRef in pairs(TOWN_STYLES) do
			local mine = loadData("/content" .. modRef:match("^road_tunnel_ramp::(/.*)$") .. ".lua")
			local tag = modRef:match("([%w_]+)%.street$")
			for k, m in pairs(mine.materials) do
				if SIDEWALK[k] then
					eq(next(m), nil, tag .. " " .. k .. " empty")
				end
			end
			eq(next(mine.assets), nil, tag .. " no street assets")
			for _, c in ipairs(mine.categoryList.categories) do assert(c ~= "withSidewalk", tag .. " category") end
			assert(mine.materials.streetStripe and mine.materials.streetStripe.name:find("new_town_", 1, true), tag .. " town stripes")
			local base = zipData("street" .. baseRef:match("^::/infrastructure/street(.*)$") .. ".lua")
			if base then
				base = normal(base)
				for k, m in pairs(base.materials) do
					if not SIDEWALK[k] then
						local ok, why = sameValue(mine.materials[k], m, tag .. ".materials." .. k)
						assert(ok, why)
					end
				end
				for k in pairs(mine.materials) do assert(base.materials[k], tag .. " extra material " .. k) end
				local ok, why = sameValue(mine.catenary, base.catenary, tag .. ".catenary"); assert(ok, why)
				for _, k in ipairs({ "roadType", "priority" }) do eq(mine[k], base[k], tag .. " " .. k) end
				ok, why = sameValue(mine.arrowIndices, base.arrowIndices, tag .. ".arrowIndices"); assert(ok, why)
				local cats = {}
				for _, c in ipairs(base.categoryList.categories) do if c ~= "withSidewalk" then cats[#cats + 1] = c end end
				ok, why = sameValue(mine.categoryList.categories, cats, tag .. " categories"); assert(ok, why)
			else
				print("     (base part skipped: street.zip not found)")
			end
		end
	end)
end

------------------------------------------------------------------------
-- The approach's lower end (ramp_geometry.lua APPROACH_MIN, 2026-12-05):
-- 1.2.2 offered 2m, and a 60m ramp with a 2m approach crashed the game on
-- placing, joined to a short street's side as a T (4m did not, 2026-12-05),
-- and 4m and 5m could not be built (refused with any grade or curve, and on
-- flat open ground; 6m could, 2026-12-12).
-- The slider starts there, and the script
-- builds no shorter approach from any value (1.2.2's 2-8m, the menu's
-- remembered setting, junk, a number that is no option). Read from the
-- module, so changing the one constant needs no test edits.
------------------------------------------------------------------------
-- The first edge of each edge list (its first two points, e.edges[1] and
-- [2]) when it starts before the descent (x < 0) and ends at or before it:
-- each street's approach edge. Later edges in a list are not looked at.
local function firstApproachEdges(r)
	local out = {}
	for _, e in ipairs(r.edgeLists) do
		local ed = e.edges
		if ed[1][1][1] < -1e-9 and ed[2][1][1] <= 1e-9 then out[#out + 1] = ed end
	end
	return out
end

test("approach min: the slider starts at APPROACH_MIN in 2m steps up to APPROACH_MAX, 20m initially", function()
	local app
	for _, prm in ipairs(loadData("/content/road_tunnel_ramp/ramp.con.lua").params) do
		if prm.key == "rtr_approach" then app = prm end
	end
	assert(app, "rtr_approach param")
	eq(app.numbers[1], rampGeo.APPROACH_MIN, "first option")
	eq(app.values[1], string.format("%dm", rampGeo.APPROACH_MIN), "first label")
	eq(app.numbers[#app.numbers], rampGeo.APPROACH_MAX, "last option")
	for i, n in ipairs(app.numbers) do
		eq(n, rampGeo.APPROACH_MIN + 2 * (i - 1), "option " .. i)
		eq(app.values[i], string.format("%dm", n), "label " .. i)
	end
	eq(app.defaultIndex, math.floor(app.defaultIndex), "whole defaultIndex")
	eq(app.numbers[app.defaultIndex], 20, "20m initially (1-based)")
	eq(rampGeo.APPROACH_DEFAULT, 20, "the script's fallback")
	assert(rampGeo.APPROACH_MIN > 2, "above 1.2.2's 2m")
end)

test("approach min: a value below it (1.2.2's 2m, a remembered setting), junk or a number that is no option builds the approach at APPROACH_MIN or more", function()
	local MIN = rampGeo.APPROACH_MIN
	local cap = defaultCap()
	local raws = { 2, 4, MIN - 2, MIN - 0.5, 1, 0, -5, "x", 0 / 0, "2" }
	-- every slider position read as a number (1 .. past the end)
	for i = 1, (rampGeo.APPROACH_MAX - MIN) / 2 + 6 do raws[#raws + 1] = i end
	local n = 0
	for _, raw in ipairs(raws) do
		for _, extra in ipairs({ {}, { constructOpt56 = 60 }, { constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5 },
		                         { rtr_count = 3, rtr_street = 7 }, { rtr_street = 8, rtr_count = 2, constructOpt56 = 46 },
		                         { rtr_ground_along = 8, rtr_ground_across = -5, constructOpt56 = 60 } }) do
			local p = with(defaultParams(extra), { rtr_approach = raw })
			local tag = "rtr_approach " .. tostring(raw)
			local want = rampGeo.spec(cap, p).approach
			assert(want >= MIN, tag .. ": spec " .. want)
			local r = script.updateFn(cap, p)
			local eds = firstApproachEdges(r)
			assert(#eds >= (p.rtr_count or 1), tag .. ": an approach edge per street")
			local from = 0
			for _, ed in ipairs(eds) do from = math.min(from, ed[1][1][1]) end
			assert(-from >= MIN - 1e-9, tag .. ": approach " .. -from .. "m")
			near(-from, want, 1e-9, tag .. ": as the spec reads it")
			near(r.snapPoint.transf[13], from, 1e-9, tag .. ": snap point at the approach's start")
			-- the slope line samples from where the approach starts
			near(grade.groundSamples(p)[1][1], from, 1e-9, tag .. ": ground samples start")
			n = n + 1
		end
	end
	assert(n > 100, "cases " .. n)
	-- below the range is the lower end itself, not the initial 20m
	eq(rampGeo.spec(cap, { rtr_approach = 2 }).approach, MIN, "2m -> APPROACH_MIN")
	eq(rampGeo.spec(cap, { rtr_approach = 999 }).approach, rampGeo.APPROACH_MAX, "past the end -> APPROACH_MAX")
	eq(rampGeo.spec(cap, {}).approach, 20, "missing -> 20m")
	eq(rampGeo.spec(cap, { rtr_approach = "x" }).approach, 20, "junk -> 20m")
end)

test("approach min: the initial 20m (and every option, and the median's 30-50m) builds what it built with 1.2.2's 2m lower end", function()
	local cap = defaultCap()
	local app
	for _, prm in ipairs(loadData("/content/road_tunnel_ramp/ramp.con.lua").params) do
		if prm.key == "rtr_approach" then app = prm end
	end
	local initial = app.numbers[app.defaultIndex]
	local cases = {}
	for _, extra in ipairs({ {}, { rtr_count = 3, rtr_street = 7 }, { rtr_street = 8, constructOpt56 = 40, constructOpt78 = 25 },
	                         { rtr_ground_along = 8, rtr_ground_across = -5, constructOpt56 = 60, rtr_wall = 1 },
	                         { rtr_direction = 2, rtr_side = 2, rtr_approach_hand_over = 0 } }) do
		cases[#cases + 1] = defaultParams(extra)                                  -- missing: 20m
		cases[#cases + 1] = with(defaultParams(extra), { rtr_approach = initial }) -- the menu's initial
		for _, A in ipairs(app.numbers) do cases[#cases + 1] = with(defaultParams(extra), { rtr_approach = A }) end
	end
	local before = {}
	approachFrom2(function()
		for i, p in ipairs(cases) do before[i] = { script.updateFn(cap, p), grade.groundSamples(p) } end
	end)()
	for i, p in ipairs(cases) do
		local tag = "case " .. i .. " approach " .. tostring(p.rtr_approach)
		deepEq(script.updateFn(cap, p), before[i][1], tag)
		deepEq(grade.groundSamples(p), before[i][2], tag .. " samples")
	end
	-- the median keeps its own lower end (median_geometry.lua APPROACH_MIN 30)
	for _, raw in ipairs({ 2, 20, 30, 40, 50 }) do
		local p = { rtr_approach = raw, rtr_street = 8 }
		local old
		approachFrom2(function() old = median.updateFn(medianCap, p) end)()
		local ok, why = sameValue(median.updateFn(medianCap, p), old, "median " .. raw)
		assert(ok, why)
		eq(medianGeo.spec(medianCap, p).approach, math.max(raw, medianGeo.APPROACH_MIN), "median approach " .. raw)
	end
end)

-- 4m, 1.2.3's lower end, did not crash but could not be built with any
-- grade or curve, nor could 5m; 6m could [measured 2026-12-12, build 40460,
-- tf3ctl build --dry-run --engine-check on flat open ground].
test("approach min: 6m, the shortest measured to build: the slider starts at 6m, 20m initially, and 2m, 4m and 5m build 6m", function()
	eq(rampGeo.APPROACH_MIN, 6, "APPROACH_MIN")
	local app
	for _, prm in ipairs(loadData("/content/road_tunnel_ramp/ramp.con.lua").params) do
		if prm.key == "rtr_approach" then app = prm end
	end
	eq(app.numbers[1], 6, "first option")
	eq(app.values[1], "6m", "first label")
	eq(#app.numbers, 23, "6, 8, ... 50m")
	eq(app.defaultIndex, 8, "defaultIndex")
	eq(app.numbers[app.defaultIndex], 20, "20m initially")
	eq(app.values[app.defaultIndex], "20m", "20m label")
	for _, n in ipairs(app.numbers) do assert(n ~= 4 and n ~= 5, "no unbuildable option " .. n) end
	local cap = defaultCap()
	-- 1.2.2's 2m, 1.2.3's 4m (both remembered by the menu) and the refused 5m,
	-- with the 60m ramp of the 2026-12-05 crash and the initial parameters
	for _, raw in ipairs({ 2, 4, 5 }) do
		for _, extra in ipairs({ { constructOpt56 = 60 }, {} }) do
			local p = with(defaultParams(extra), { rtr_approach = raw })
			local tag = raw .. "m"
			eq(rampGeo.spec(cap, p).approach, 6, tag .. ": spec")
			local r = script.updateFn(cap, p)
			local eds = firstApproachEdges(r)
			assert(#eds >= 1, tag .. ": an approach edge")
			near(eds[1][1][1][1], -6, 1e-9, tag .. ": approach starts 6m before the descent")
			near(eds[1][2][1][1], 0, 1e-9, tag .. ": and ends at the descent")
			near(r.snapPoint.transf[13], -6, 1e-9, tag .. ": snap point")
			near(grade.groundSamples(p)[1][1], -6, 1e-9, tag .. ": ground samples start")
		end
	end
	eq(rampGeo.spec(cap, { rtr_approach = 6 }).approach, 6, "6m stays 6m")
	eq(rampGeo.spec(cap, { rtr_approach = 7 }).approach, 7, "7m (no option) is not raised")
end)

test("approach min: grade.lua without require or ug_require loads, keeps 1.2.2's 2-50m and makes no global", function()
	local chunk = assert(loadfile(root .. "/content/road_tunnel_ramp/grade.lua"))
	local made = {}
	local env = setmetatable({}, {
		__index = function(_, k) if k ~= "require" and k ~= "ug_require" then return _G[k] end end,
		__newindex = function(t, k, v) made[#made + 1] = tostring(k); rawset(t, k, v) end,
	})
	setfenv(chunk, env)
	local ok, g = pcall(chunk)
	assert(ok, "loads: " .. tostring(g))
	assert(type(g) == "table" and type(g.groundSamples) == "function", "returns the module")
	local cases = { [2] = 2, [10] = 10, [1] = 2, [0] = 2, [-5] = 2, [50] = 50, [999] = 50 }
	for raw, want in pairs(cases) do
		local pts = g.groundSamples({ rtr_approach = raw, constructOpt56 = 60 })
		assert(type(pts) == "table" and #pts == 27, "samples for " .. raw)
		near(pts[1][1], -want, 1e-9, "approach start for " .. raw)
		assert(-pts[1][1] >= 2 and -pts[1][1] <= 50, "within 2-50 for " .. raw)
	end
	near(g.groundSamples({})[1][1], -20, 1e-9, "missing -> 20m")
	near(g.groundSamples({ rtr_approach = "x" })[1][1], -20, 1e-9, "junk -> 20m")
	near(g.groundSamples({ rtr_approach = 0 / 0 })[1][1], -20, 1e-9, "NaN -> 20m")
	eq(#made, 0, "globals made: " .. table.concat(made, ","))
end)

test("approach min: grade.lua falls back to ug_require when require fails, as getGrade does", function()
	local chunk = assert(loadfile(root .. "/content/road_tunnel_ramp/grade.lua"))
	local asked = {}
	local env = setmetatable({
		require = function(name) asked[#asked + 1] = "require"; error("no module " .. name) end,
		ug_require = function(name) asked[#asked + 1] = "ug_require"; return rampGeo end,
	}, { __index = _G })
	setfenv(chunk, env)
	local g = chunk()
	eq(table.concat(asked, ","), "require,ug_require", "order")
	near(g.groundSamples({ rtr_approach = 2 })[1][1], -rampGeo.APPROACH_MIN, 1e-9, "uses the geometry's lower end")
end)

------------------------------------------------------------------------
-- Settings changeable after placement: the street and the tram on both
-- (the median's centre only as far as it stays off its side streets,
-- below), and the tunnel (rtr_tunnel, not a menu param), through the
-- mod's settings panel (gui/rtr_settings.script.lua). None is
-- postConstructionModifiable any more, so the vanilla settings list shows
-- no second copy that rebuilds without the confirm. The panel rebuilds the
-- construction from its stored params with the changed keys overwritten
-- (createProposalReplaceConstruction), so the rebuild must be the same as
-- a fresh build with those params, hidden keys included.
------------------------------------------------------------------------
local MODIFIABLE_RAMP = { rtr_street = true, rtr_tram = true, rtr_tram_wire = true }
local MODIFIABLE_MEDIAN = { rtr_street = true, rtr_tram = true, rtr_tram_wire = true }
local function modifiableOf(spec)
	return spec == medianSpec and MODIFIABLE_MEDIAN or MODIFIABLE_RAMP
end

local function rampSpecFresh()
	local saved = data
	data = false
	assert(loadfile(root .. "/content/road_tunnel_ramp/ramp.con.lua"))()
	local spec = data()
	data = saved
	return spec
end

test("modifiable: street, tram and catenary are menu params on both, and none opens the vanilla settings list", function()
	for name, spec in pairs({ ramp = rampSpecFresh(), median = medianSpec }) do
		local MODIFIABLE = modifiableOf(spec)
		local found = {}
		for _, prm in ipairs(spec.params) do
			eq(prm.postConstructionModifiable, nil, name .. " " .. prm.key .. " only through the panel")
			if MODIFIABLE[prm.key] then found[prm.key] = true end
			assert(prm.key ~= "rtr_tunnel", name .. ": the tunnel is not a menu param")
		end
		for key in pairs(MODIFIABLE) do assert(found[key], name .. ": " .. key .. " missing") end
	end
end)

-- The params a placed construction holds: every menu key at a value
-- (not the initial one, so a dropped key would show), the hidden ones the
-- mod or the e2e may have set, and a key the engine adds.
local function placedParams(spec, extra)
	local p = { seed = 12345 }
	for _, prm in ipairs(spec.params) do
		p[prm.key] = prm.numbers[prm.defaultIndex % #prm.numbers + 1]
	end
	-- a two-way street, so every tram option differs (on a one-way
	-- street "both" and one side are the same lane)
	p.rtr_street = 2
	for k, v in pairs(extra or {}) do p[k] = v end
	return p
end
local function edgeTypes(r)
	local t = {}
	for _, e in ipairs(r.edgeLists) do t[#t + 1] = tostring(e.params.type) end
	return table.concat(t, ",")
end

test("modifiable: a build from stored params (hidden and engine-added keys included) equals a fresh build; every option shows in the edges", function()
	local cap = defaultCap()
	local cases = {
		{ "ramp", rampSpecFresh(), function(p) return script.updateFn(cap, p) end, {} },
		{ "ramp depot style", rampSpecFresh(), function(p) return script.updateFn(cap, p) end, { rtr_approach_hand_over = 2 } },
		{ "ramp kept", rampSpecFresh(), function(p) return script.updateFn(cap, p) end, { rtr_approach_hand_over = 0 } },
		{ "median", medianSpec, function(p) return median.updateFn(medianCap, p) end, {} },
	}
	local n = 0
	for _, c in ipairs(cases) do
		local name, spec, build, hidden = c[1], c[2], c[3], c[4]
		local before = placedParams(spec, hidden)
		local first = build(copy(before))
		local MODIFIABLE = modifiableOf(spec)
		for _, prm in ipairs(spec.params) do
			if MODIFIABLE[prm.key] then
				for _, v in ipairs(prm.numbers) do
					local after = copy(before)
					after[prm.key] = v
					local fresh = copy(after)
					fresh.seed = nil
					local ok, why = sameValue(build(after), build(fresh), name .. " " .. prm.key .. "=" .. v)
					assert(ok, why)
					if v ~= before[prm.key] then
						-- every option shows in the edges' types (street
						-- templates or their tram copies)
						assert(edgeTypes(build(after)) ~= edgeTypes(first), name .. " " .. prm.key .. "=" .. v .. " changes nothing")
					end
					n = n + 1
				end
			end
		end
		-- the stored params are not changed by a build
		local held = copy(before)
		build(held)
		local ok, why = sameValue(held, before, name .. " params")
		assert(ok, why)
	end
	assert(n >= 2 * (8 + 4 + 2), "cases: " .. n)
end)

-- The handed-over flat approach stays where it was when the ramp is
-- rebuilt (only the ramp is rebuilt), so with one street its ends must not
-- move with the street or the tram. They do move with two or three
-- streets (the spacing follows the width), the known limit.
local function approachEnds(r)
	local t = {}
	for _, e in ipairs(r.edgeLists) do
		if e.freeNodes and #e.freeNodes > 0 then
			for _, pair in ipairs(e.edges) do
				local x, y, z = pair[1][1], pair[1][2], pair[1][3]
				if math.max(x, 0) <= 1e-9 then
					t[#t + 1] = string.format("%.6f,%.6f,%.6f", x, y, z)
				end
			end
		end
	end
	table.sort(t)
	return table.concat(t, " ")
end

test("modifiable: with one street the approach's ends stay put whatever the street or tram", function()
	local cap = defaultCap()
	local ref = approachEnds(script.updateFn(cap, { rtr_street = 1 }))
	assert(ref ~= "", "no handed-over approach found")
	for street = 1, 8 do
		for tram = 1, 4 do
			eq(approachEnds(script.updateFn(cap, { rtr_street = street, rtr_tram = tram })), ref, "street " .. street .. " tram " .. tram)
		end
	end
end)

test("modifiable: a changed key that is missing or junk reads as the menu's initial setting", function()
	local cap = defaultCap()
	local ramp = rampSpecFresh()
	for name, c in pairs({
		ramp = { ramp, function(p) return script.updateFn(cap, p) end },
		median = { medianSpec, function(p) return median.updateFn(medianCap, p) end } }) do
		local spec, build = c[1], c[2]
		local MODIFIABLE = modifiableOf(spec)
		for _, prm in ipairs(spec.params) do
			if MODIFIABLE[prm.key] then
				local base = placedParams(spec)
				local initial = copy(base)
				initial[prm.key] = prm.numbers[prm.defaultIndex]
				for _, junk in ipairs({ false, "x", 0 / 0 }) do
					local p = copy(base)
					if junk == false then p[prm.key] = nil else p[prm.key] = junk end
					local ok, why = sameValue(build(p), build(initial), name .. " " .. prm.key .. " " .. tostring(junk))
					assert(ok, why)
				end
			end
		end
		-- an empty set of params still builds
		assert(#build({}).edgeLists > 0, name .. " empty params")
	end
end)

------------------------------------------------------------------------
-- Placed (rtr_placed = 1, ramp_geometry PLACED_KEY): the game script marks
-- a placed ramp with one replacement; from then on every rebuild leaves the
-- handed-over approach (and the median's side streets) out, since they are
-- the world's streets and building them again collided with themselves
-- (rtr130 2026-12-08). The rest of the build is the same.
------------------------------------------------------------------------
-- an edge list lying wholly at x <= 0: the flat approach
local function isApproach(e)
	for _, pair in ipairs(e.edges) do
		if pair[1][1] > 1e-9 then return false end
	end
	return true
end
-- the edge lists but the approach, with their snap nodes dropped: what a
-- placed build must keep of an unplaced one
local function withoutApproach(r)
	local t = {}
	for _, e in ipairs(r.edgeLists) do
		if not isApproach(e) then
			local c = copy(e)
			c.snapNodes = nil
			t[#t + 1] = c
		end
	end
	return t
end
-- the snap nodes on x = 0, z = 0 (the descent's start), as "x,y" strings
local function snapsAtStart(r)
	local t = {}
	for _, e in ipairs(r.edgeLists) do
		for _, i in ipairs(e.snapNodes or {}) do
			local pt = e.edges[i + 1][1]
			if math.abs(pt[1]) < 1e-9 and math.abs(pt[3]) < 1e-9 and not isApproach(e) then
				t[#t + 1] = string.format("%.6f", pt[2])
				local free = false
				for _, j in ipairs(e.freeNodes or {}) do if j == i then free = true end end
				assert(free, "a snapped start that is not free too")
			end
		end
	end
	table.sort(t)
	return table.concat(t, " ")
end

test("placed: the mark reads 1 (number or string) only; nil, junk and other values are unplaced", function()
	eq(rampGeo.PLACED_KEY, "rtr_placed", "key")
	eq(rampGeo.placed({ rtr_placed = 1 }), true, "1")
	eq(rampGeo.placed({ rtr_placed = "1" }), true, "'1'")
	for _, v in ipairs({ 0, 2, "x", true, 0 / 0 }) do
		eq(rampGeo.placed({ rtr_placed = v }), false, tostring(v))
	end
	eq(rampGeo.placed({}), false, "empty")
	eq(rampGeo.placed(nil), false, "nil")
	eq(rampGeo.placed("x"), false, "not a table")
	eq(rampGeo.spec(defaultCap(), {}).placed, false, "spec without the key")
	eq(rampGeo.spec(defaultCap(), { rtr_placed = 1 }).placed, true, "spec with it")
end)

test("placed: the handed-over approach is left out, each descent snaps (and frees) its start, the rest unchanged", function()
	local cap = defaultCap()
	local n = 0
	for street = 1, 8 do
		for count = 1, 3 do
			for direction = 1, 2 do
				local p = { rtr_street = street, rtr_count = count, rtr_direction = direction, rtr_tram = 2 }
				local before = script.updateFn(cap, copy(p))
				local q = copy(p)
				q.rtr_placed = 1
				local after = script.updateFn(cap, q)
				local name = string.format("street %d count %d direction %d", street, count, direction)
				local approaches = 0
				for _, e in ipairs(before.edgeLists) do if isApproach(e) then approaches = approaches + 1 end end
				assert(approaches >= count, name .. ": approaches before " .. approaches)
				for _, e in ipairs(after.edgeLists) do assert(not isApproach(e), name .. ": an approach is left") end
				eq(#after.edgeLists, #before.edgeLists - approaches, name .. " edge lists")
				local ok, why = sameValue(withoutApproach(after), withoutApproach(before), name)
				assert(ok, why)
				-- one snapping start per street (all of them: each
				-- handed-over approach left a street's node at x = 0)
				local starts = snapsAtStart(after)
				local k = 0
				for _ in starts:gmatch("%S+") do k = k + 1 end
				eq(k, #rampGeo.layout(rampGeo.spec(cap, q)).ys, name .. " snapping starts " .. starts)
				eq(snapsAtStart(before), "", name .. " no snapping start before")
				-- models and terrain stay as they were
				local ok2, why2 = sameValue(after.models, before.models, name .. " models")
				assert(ok2, why2)
				local ok3, why3 = sameValue(after.subconstructions, before.subconstructions, name .. " subconstructions")
				assert(ok3, why3)
				n = n + 1
			end
		end
	end
	assert(n == 48, "cases " .. n)
end)

test("placed: a kept or depot-style approach is the construction's own and stays", function()
	local cap = defaultCap()
	for _, mode in ipairs({ 0, 2 }) do
		local p = { rtr_approach_hand_over = mode, rtr_count = 2 }
		local q = copy(p)
		q.rtr_placed = 1
		local ok, why = sameValue(script.updateFn(cap, q), script.updateFn(cap, p), "mode " .. mode)
		assert(ok, why)
	end
end)

test("placed: a changed street or tram on a placed ramp still leaves the approach out", function()
	local cap = defaultCap()
	for street = 1, 8 do
		for tram = 1, 4 do
			local r = script.updateFn(cap, { rtr_placed = 1, rtr_street = street, rtr_tram = tram, rtr_tram_wire = 2 })
			assert(#r.edgeLists > 0, "no edges")
			for _, e in ipairs(r.edgeLists) do assert(not isApproach(e), "street " .. street .. " tram " .. tram) end
		end
	end
end)

test("placed: the median leaves out its approach and side streets, keeps the body, the ground under the side streets and the models", function()
	for _, entry in ipairs({ 2, 4, 6 }) do
		for _, tram in ipairs({ 1, 3 }) do
			local p = { rtr_median_entry = entry, rtr_tram = tram }
			local before = median.updateFn(medianCap, copy(p))
			local q = copy(p)
			q.rtr_placed = 1
			local after = median.updateFn(medianCap, q)
			local name = "entry " .. entry .. " tram " .. tram
			local lay = medianGeo.layout(medianGeo.spec(medianCap, q), q)
			local sides = 0
			for _, e in ipairs(before.edgeLists) do
				if e.params.type == lay.side.ref and #e.snapNodes == 0 then sides = sides + 1 end
			end
			assert(sides >= 2, name .. ": side streets before " .. sides)
			for _, e in ipairs(after.edgeLists) do
				assert(not isApproach(e), name .. ": approach left")
				assert(not (e.params.type == lay.side.ref and #e.snapNodes == 0), name .. ": side street left")
			end
			eq(#after.edgeLists, #before.edgeLists - sides - 1, name .. " edge lists")
			local ok, why = sameValue(after.subconstructions, before.subconstructions, name .. " terrain")
			assert(ok, why)
			local ok2, why2 = sameValue(after.models, before.models, name .. " models")
			assert(ok2, why2)
			eq(snapsAtStart(after), "0.000000", name .. " the descent snaps its start")
		end
	end
end)

------------------------------------------------------------------------
-- The median's centre after placement (median_geometry.spec): built when
-- its coping's outer edge stays within the one the side streets were laid
-- beside (rtr_placed_street, written by the mark), else the centre laid
-- beside stays. Coping outer edges (half the street + the wall's centre +
-- its coping): thin 5.5 (8m cars-only), 6 (9m highway), 8.5 (14m
-- country), 9.5 (16m town); thick 1.9m more each.
------------------------------------------------------------------------
local COPING_THIN = { [8] = 5.5, [1] = 6, [2] = 8.5, [3] = 9.5 }

test("median centre: the coping's outer edge per centre and wall, as compared", function()
	for c, want in pairs(COPING_THIN) do
		for wall, more in pairs({ [1] = 0, [2] = 1.9 }) do
			local s = medianGeo.spec(medianCap, { rtr_street = c, rtr_wall = wall })
			near(rampGeo.layout(s).copingOut, want + more, 1e-9, "centre " .. c .. " wall " .. wall)
		end
	end
end)

test("median centre: the record reads one of the centres only; nil, junk and others are none", function()
	eq(medianGeo.PLACED_CENTRE_KEY, "rtr_placed_street", "key")
	for _, c in ipairs({ 1, 2, 3, 8 }) do eq(medianGeo.placedCentreOf({ rtr_placed_street = c }), c, tostring(c)) end
	eq(medianGeo.placedCentreOf({ rtr_placed_street = "3" }), 3, "'3'")
	eq(medianGeo.placedCentreOf({ rtr_placed_street = 2.9 }), 3, "rounded")
	for _, v in ipairs({ 4, 0, 16, "x", true, 0 / 0 }) do
		eq(medianGeo.placedCentreOf({ rtr_placed_street = v }), nil, tostring(v))
	end
	eq(medianGeo.placedCentreOf({}), nil, "missing")
	eq(medianGeo.placedCentreOf(nil), nil, "nil")
end)

test("median centre: placed, a centre that stays off the side streets is built, one that reaches them keeps the laid one", function()
	local n = 0
	for _, wall in ipairs({ 1, 2 }) do
		for laid, laidOut in pairs(COPING_THIN) do
			for asked, askedOut in pairs(COPING_THIN) do
				local p = { rtr_placed = 1, rtr_placed_street = laid, rtr_street = asked, rtr_wall = wall }
				local s = medianGeo.spec(medianCap, p)
				local name = string.format("wall %d laid %d asked %d", wall, laid, asked)
				if askedOut <= laidOut then
					eq(s.centre, asked, name .. " built")
					eq(s.refused, nil, name .. " not refused")
					if asked == laid then eq(s.laid, nil, name .. " unchanged")
					else eq(s.laid.centre, laid, name .. " side streets from the laid centre") end
				else
					eq(s.centre, laid, name .. " kept")
					eq(s.refused, asked, name .. " refused")
					eq(s.laid, nil, name .. " sides from itself")
				end
				n = n + 1
			end
		end
	end
	eq(n, 32, "cases")
end)

test("median centre: nil or junk rtr_street reads as cars-only, compared as any; unplaced or no record builds as asked", function()
	for _, junk in ipairs({ false, "x", 0 / 0, 5 }) do
		local p = { rtr_placed = 1, rtr_placed_street = 3 }
		if junk ~= false then p.rtr_street = junk end
		local s = medianGeo.spec(medianCap, p)
		eq(s.centre, 8, tostring(junk) .. ": cars-only, narrower, built")
		eq(s.laid.centre, 3, tostring(junk) .. ": sides from town")
		local q = { rtr_placed = 1, rtr_placed_street = 8 }
		if junk ~= false then q.rtr_street = junk end
		eq(medianGeo.spec(medianCap, q).laid, nil, tostring(junk) .. ": same as laid")
	end
	-- the first build (not placed yet): the record, if any, is not read
	local s = medianGeo.spec(medianCap, { rtr_placed_street = 8, rtr_street = 3 })
	eq(s.centre, 3, "unplaced"); eq(s.refused, nil, "unplaced, nothing refused"); eq(s.laid, nil, "unplaced, no laid")
	-- marked by 1.3.0 (no record): as asked, unchecked, as before
	local old = medianGeo.spec(medianCap, { rtr_placed = 1, rtr_street = 3 })
	eq(old.centre, 3, "no record"); eq(old.laid, nil, "no record, no laid"); eq(old.refused, nil, "no record, nothing refused")
end)

-- the side streets' ground faces (the last terrain list, median_geometry
-- build), each as { side, xa, xb, za, zb, lo = min |y|, hi = max |y| }
local function sideFaces(r)
	local lists = r.subconstructions[1].terrainAlignmentLists
	local t = {}
	for _, f in ipairs(lists[#lists].faces) do
		local o = { side = f[1][2] < 0 and -1 or 1, lo = math.huge, hi = -math.huge, xa = math.huge, xb = -math.huge }
		for _, pt in ipairs(f) do
			local y = math.abs(pt[2])
			o.lo, o.hi = math.min(o.lo, y), math.max(o.hi, y)
			if pt[1] < o.xa then o.xa, o.za = pt[1], pt[3] end
			if pt[1] > o.xb then o.xb, o.zb = pt[1], pt[3] end
		end
		t[#t + 1] = o
	end
	return t
end

-- the height of the faces on one side at x (linear along each face)
local function sideZ(faces, side, x)
	for _, f in ipairs(faces) do
		if f.side == side and x >= f.xa - 1e-6 and x <= f.xb + 1e-6 then
			return f.za + (f.zb - f.za) * (x - f.xa) / (f.xb - f.xa), f
		end
	end
end

test("median centre: narrowed after placement, the ground under the side streets stays and the freed strip is held at their height", function()
	for _, ground in ipairs({ { 0, 0 }, { 5, 4 }, { -6, -3 }, { 2, 20 }, { 0, -20 } }) do
		for _, entry in ipairs({ 2, 6 }) do
			local base = { rtr_placed = 1, rtr_placed_street = 3, rtr_street = 3, rtr_median_entry = entry,
				rtr_ground_along = ground[1], rtr_ground_across = ground[2] }
			local laid = median.updateFn(medianCap, copy(base))
			local p = copy(base); p.rtr_street = 8
			local narrow = median.updateFn(medianCap, p)
			local name = string.format("entry %d ground %d/%d", entry, ground[1], ground[2])
			local body = rampGeo.layout(medianGeo.spec(medianCap, p))
			near(body.copingOut, 5.5, 1e-9, name .. " the new coping")
			local a, b = sideFaces(laid), sideFaces(narrow)
			-- the same stretch along x on each side
			for _, side in ipairs({ -1, 1 }) do
				local function span(t)
					local lo, hi = math.huge, -math.huge
					for _, f in ipairs(t) do if f.side == side then lo, hi = math.min(lo, f.xa), math.max(hi, f.xb) end end
					return lo, hi
				end
				local la, lb = span(a)
				local na, nb = span(b)
				near(na, la, 1e-9, name .. " start as laid"); near(nb, lb, 1e-9, name .. " end as laid")
			end
			-- each face of the narrowed build: under the street (outer edge
			-- as laid, its height as laid all across), or the freed strip
			-- (from the new coping or cover to the laid ones: the body's
			-- banks' height at its inner edge, the street's at its outer)
			local lays = rampGeo.layout(medianGeo.spec(medianCap, copy(base)))
			local lists = narrow.subconstructions[1].terrainAlignmentLists
			local count, strips = 0, 0
			for fi, g in ipairs(b) do
				local k = string.format("%s %d %.3f..%.3f", name, g.side, g.xa, g.xb)
				local xm = (g.xa + g.xb) * 0.5
				local _, f = sideZ(a, g.side, xm)
				assert(f, k .. ": no laid face")
				local laidIn = (xm > lays.coverA and xm < lays.coverB) and lays.lidEdge or lays.copingOut
				local newIn = (xm > body.coverA and xm < body.coverB) and body.lidEdge or body.copingOut
				if math.abs(g.hi - f.hi) < 1e-9 then
					near(g.lo, laidIn, 1e-9, k .. " street face from the laid edge")
					for _, pt in ipairs({ { g.xa, g.za }, { g.xb, g.zb } }) do
						near(pt[2], (sideZ(a, g.side, pt[1])), 1e-6, k .. " height as laid")
					end
					count = count + 1
				else
					near(g.hi, laidIn, 1e-9, k .. " strip to the laid edge")
					near(g.lo, newIn, 1e-9, k .. " strip from the new edge")
					assert(laidIn - newIn > 2.5, k .. " a strip " .. newIn .. ".." .. laidIn)
					for _, pt in ipairs(lists[#lists].faces[fi]) do
						local y = math.abs(pt[2])
						local want = y < (newIn + laidIn) * 0.5
							and medianGeo.bankZ(body, pt[1], g.side * newIn)
							or (sideZ(a, g.side, pt[1]))
						near(pt[3], want, 1e-6, k .. " strip height at y " .. y)
					end
					strips = strips + 1
				end
			end
			assert(strips > 0, name .. " no strip")
			assert(count > 0, name .. " no faces")
			-- the walls are the new centre's: its street in the edges
			local types = edgeTypes(narrow)
			assert(types:find("ramp_car_only", 1, true), name .. " cars-only centre: " .. types)
			assert(not types:find("town_new_small", 1, true), name .. " no town centre left: " .. types)
		end
	end
end)

test("median centre: narrowed on a slope, the flat approach's walls stay beside the approach street as laid; the descent's are the new centre's", function()
	for _, ground in ipairs({ { 5, 4 }, { -6, -3 }, { 0, 3 }, { 3, 20 } }) do
		for _, wall in ipairs({ 1, 2 }) do
			for _, side in ipairs({ 1, 2 }) do
				local base = { rtr_placed = 1, rtr_placed_street = 3, rtr_street = 3, rtr_median_entry = 6,
					rtr_wall = wall, rtr_side = side, rtr_ground_along = ground[1], rtr_ground_across = ground[2] }
				local name = string.format("ground %d/%d wall %d side %d", ground[1], ground[2], wall, side)
				local laid = median.updateFn(medianCap, copy(base))
				local p = copy(base); p.rtr_street = 8
				local narrow = median.updateFn(medianCap, p)
				-- the same centre built fresh (not placed): its walls are the new ones
				local fp = { rtr_street = 8, rtr_median_entry = 6, rtr_wall = wall,
					rtr_side = side, rtr_ground_along = ground[1], rtr_ground_across = ground[2] }
				for _, prefix in ipairs({ "approach_wall_", "approach_coping_", "approach_parapet_" }) do
					local a, b = modelsByTagPrefix(laid, prefix), modelsByTagPrefix(narrow, prefix)
					-- (the thick wall has no parapet)
					assert(#a > 0 or (prefix == "approach_parapet_" and wall == 2), name .. " " .. prefix .. " none")
					local ok, why = sameValue(b, a, name .. " " .. prefix)
					assert(ok, why)
				end
				-- and the ground they hold: every terrain face wholly in front
				-- of x = 0 (the approach's banks and floor) as laid
				local function front(r)
					local out = {}
					for li, l in ipairs(r.subconstructions[1].terrainAlignmentLists) do
						for _, f in ipairs(l.faces) do
							local inFront = true
							for _, pt in ipairs(f) do if pt[1] > 1e-9 then inFront = false end end
							if inFront then out[#out + 1] = { li = l.type, f = f } end
						end
					end
					return out
				end
				local fa, fb = front(laid), front(narrow)
				assert(#fa > 0, name .. " approach ground faces")
				local okF, whyF = sameValue(fb, fa, name .. " approach ground")
				assert(okF, whyF)
				-- (narrowed, the trench's own run starts at x = SEAM_X: the
				-- fresh one is built with the same gap to compare)
				local fs = medianGeo.spec(medianCap, copy(fp))
				fs.seamGap = true
				local fresh = medianGeo.build(fs, copy(fp))
				for _, prefix in ipairs({ "wall_", "coping_" }) do
					local b, f = modelsByTagPrefix(narrow, prefix), modelsByTagPrefix(fresh, prefix)
					assert(#b > 0, name .. " " .. prefix .. " none")
					local ok, why = sameValue(b, f, name .. " " .. prefix .. " as the new centre's")
					assert(ok, why)
					local ok2 = sameValue(b, modelsByTagPrefix(laid, prefix), "")
					assert(not ok2, name .. " " .. prefix .. " moved in")
				end
			end
		end
	end
end)

test("median centre: widened into the side streets, the build is the laid centre's, with one log line", function()
	local lines = {}
	local saved = print
	print = function(s) lines[#lines + 1] = s end
	local ok, err = pcall(function()
		for _, laid in ipairs({ 8, 1, 2 }) do
			local base = { rtr_placed = 1, rtr_placed_street = laid, rtr_street = laid, rtr_median_entry = 6, rtr_tram = 2 }
			local want = median.updateFn(medianCap, copy(base))
			eq(#lines, 0, "quiet when unchanged")
			local p = copy(base); p.rtr_street = 3
			local got = median.updateFn(medianCap, p)
			local same, why = sameValue(got, want, "laid " .. laid)
			assert(same, why)
			eq(#lines, 1, "one line")
			assert(lines[1]:find("[road_tunnel_ramp] median: centre street 3", 1, true), lines[1])
			assert(lines[1]:find("kept " .. laid, 1, true), lines[1])
			lines = {}
		end
		-- built (narrower or same): quiet
		median.updateFn(medianCap, { rtr_placed = 1, rtr_placed_street = 3, rtr_street = 8 })
		median.updateFn(medianCap, { rtr_placed = 1, rtr_placed_street = 3, rtr_street = 3 })
		eq(#lines, 0, "quiet when built")
	end)
	print = saved
	assert(ok, tostring(err))
end)

test("median centre: narrowed and then back to the laid centre builds as placed", function()
	local base = { rtr_placed = 1, rtr_placed_street = 3, rtr_street = 3, rtr_median_entry = 4, rtr_tram = 3 }
	local first = median.updateFn(medianCap, copy(base))
	local p = copy(base); p.rtr_street = 8
	local narrow = median.updateFn(medianCap, p)
	assert(edgeTypes(narrow) ~= edgeTypes(first), "narrowed")
	-- the settings window copies the params and overrides the key: the record stays
	p.rtr_street = 3
	local back = median.updateFn(medianCap, p)
	local ok, why = sameValue(back, first, "back")
	assert(ok, why)
	-- and the same as a placed build without the record (1.3.0's)
	local q = copy(base); q.rtr_placed_street = nil
	local ok2, why2 = sameValue(median.updateFn(medianCap, q), first, "no record")
	assert(ok2, why2)
end)

------------------------------------------------------------------------
-- The mouth's gap (spec.seamGap): a placed median whose centre was
-- narrowed after placement (its wall's inner face inside the laid one's)
-- builds no trench wall, coping or parapet before x = SEAM_X; the rest as
-- at bcd04df. Any other median, and the full-width ramp, build as at
-- bcd04df (tests/fixtures/*_before_seam_gap.lua), to the bit.
------------------------------------------------------------------------
local gapOldRamp = assert(loadfile(root .. "/tests/fixtures/ramp_geometry_before_seam_gap.lua"))()
local gapOldMedian = assert(loadfile(root .. "/tests/fixtures/median_geometry_before_seam_gap.lua"))(gapOldRamp)
local function gapOld(p)
	return gapOldMedian.build(gapOldMedian.spec(medianCap, oldKeys(p)), oldKeys(p))
end
local GAP_SLOPES = { {}, { rtr_ground_along = 6 }, { rtr_ground_across = -8, rtr_ground_along = -3 }, { rtr_ground_along = 5, rtr_ground_across = 4 } }
-- every case for both walls and each slope
local function gapCases(bases)
	local t = {}
	for _, wall in ipairs({ 1, 2 }) do
		for _, base in ipairs(bases) do
			for _, slope in ipairs(GAP_SLOPES) do
				local p = with(base, slope)
				p.rtr_wall = wall
				-- (side streets from the trench start, as at bcd04df; the
				-- extension in front has tests of its own)
				p.rtr_median_side_extend = 0
				t[#t + 1] = p
			end
		end
	end
	return t
end
-- narrowed: the measured 2 -> 8, 2 -> 1, and from 3 (a tram, an entry)
local NARROWED = gapCases({
	{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 8 },
	{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 1 },
	{ rtr_placed = 1, rtr_placed_street = 3, rtr_street = 1, rtr_tram = 3 },
	{ rtr_placed = 1, rtr_placed_street = 3, rtr_street = 8, rtr_median_entry = 6, rtr_side = 2 },
})
-- not narrowed: unchanged, widened (1 -> 8: the inner face goes out, the
-- outer edge in), the same inner face (3 -> 2), refused (2 -> 3, 8 -> 2,
-- 1 -> 3), unplaced, placed without the record (1.3.0's), a record
-- without the placed mark
local NOT_NARROWED = gapCases({
	{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 2 },
	{ rtr_placed = 1, rtr_placed_street = 1, rtr_street = 8 },
	{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 3 },
	{ rtr_placed = 1, rtr_placed_street = 3, rtr_street = 2 },
	{ rtr_placed = 1, rtr_placed_street = 8, rtr_street = 2 },
	{ rtr_placed = 1, rtr_placed_street = 1, rtr_street = 3 },
	{ rtr_street = 3, rtr_median_entry = 6 },
	{},
	{ rtr_placed = 1, rtr_street = 8 },
	{ rtr_placed_street = 2, rtr_street = 8 },
})

test("mouth's gap: a segment's pieces: whole without the gap or past x = 3; cut at 3 across it; none before it or a sliver past", function()
	local P = rampGeo.seamPieces
	local ok, why = sameValue(P(0, 4, nil), { { 0, 4 } }, "no gap"); assert(ok, why)
	ok, why = sameValue(P(0, 4, false), { { 0, 4 } }, "false"); assert(ok, why)
	ok, why = sameValue(P(3, 7, true), { { 3, 7 } }, "from 3"); assert(ok, why)
	ok, why = sameValue(P(4, 8, true), { { 4, 8 } }, "past 3"); assert(ok, why)
	ok, why = sameValue(P(0, 3.839, true), { { 3, 3.839 } }, "across"); assert(ok, why)
	ok, why = sameValue(P(0, 2, true), {}, "before"); assert(ok, why)
	ok, why = sameValue(P(0, 3, true), {}, "to 3"); assert(ok, why)
	ok, why = sameValue(P(0, 3 + rampGeo.SEAM_MIN / 2, true), {}, "a sliver past"); assert(ok, why)
	ok, why = sameValue(P(0, 3 + rampGeo.SEAM_MIN * 2, true), { { 3, 3 + rampGeo.SEAM_MIN * 2 } }, "just over the sliver"); assert(ok, why)
end)

test("mouth's gap: spec.seamGap only when a placed centre is narrowed (its wall's inner face comes in)", function()
	for _, p in ipairs(NARROWED) do
		local s = medianGeo.spec(medianCap, copy(p))
		eq(s.seamGap, true, "narrowed " .. p.rtr_placed_street .. " -> " .. p.rtr_street)
		assert(rampGeo.layout(s).wallInner < rampGeo.layout(s.laid).wallInner - 1, "inner face comes in")
	end
	local fits = 0
	for ci, p in ipairs(NOT_NARROWED) do
		local s = medianGeo.spec(medianCap, copy(p))
		eq(s.seamGap, nil, "not narrowed, case " .. ci)
		if s.laid then fits = fits + 1 end
	end
	-- (1 -> 8 and 3 -> 2 are built as the new centre, for both walls and
	-- each slope)
	eq(fits, 2 * 2 * #GAP_SLOPES, "changed and built, not narrowed")
	-- the full-width ramp never sets it, narrowed or not
	for _, p in ipairs(NARROWED) do
		eq(rampGeo.spec(defaultCap(), copy(p)).seamGap, nil, "ramp")
	end
end)

test("mouth's gap: not narrowed, the median builds as at bcd04df, to the bit; the full-width ramp always does (walls to portalX)", ringToPortal(function()
	for ci, p in ipairs(NOT_NARROWED) do
		local ok, why = sameValue(median.updateFn(medianCap, copy(p)), gapOld(p), "median case " .. ci)
		assert(ok, why)
	end
	local all = {}
	for _, p in ipairs(NOT_NARROWED) do all[#all + 1] = p end
	for _, p in ipairs(NARROWED) do all[#all + 1] = p end
	for ci, p in ipairs(all) do
		local old = gapOldRamp.build(gapOldRamp.spec(defaultCap(), oldKeys(p)))
		local ok, why = sameValue(script.updateFn(defaultCap(), copy(p)), old, "ramp case " .. ci)
		assert(ok, why)
	end
end))

-- the trench's own wall, coping and parapet models (not the flat
-- approach's): part, x from .. to, and side
local function trenchParts(r)
	local t = {}
	for _, m in ipairs(r.subconstructions[1].models) do
		local part = m.tag:match("^(%a+)_")
		if part == "wall" or part == "coping" or part == "parapet" then
			local x0, x1 = m.transf[13], m.transf[13] + m.transf[1]
			t[#t + 1] = { part = part, x0 = math.min(x0, x1), x1 = math.max(x0, x1),
				side = m.transf[14] < 0 and -1 or 1, m = m }
		end
	end
	return t
end
local function withoutModels(r)
	local q = copy(r)
	q.subconstructions[1].models = nil
	return q
end

test("mouth's gap: narrowed, no trench wall, coping or parapet before x = 3; each starts at x = 3; the rest as at bcd04df (walls to portalX)", ringToPortal(function()
	local X = rampGeo.SEAM_X
	eq(X, 3, "SEAM_X")
	for ci, p in ipairs(NARROWED) do
		local name = string.format("case %d (%d -> %d, wall %d)", ci, p.rtr_placed_street, p.rtr_street, p.rtr_wall)
		local r = median.updateFn(medianCap, copy(p))
		local old = gapOld(p)
		-- the bug's condition: at bcd04df the wall (and the thin wall's
		-- parapet) reach into x 0 .. 3
		local oldIn = {}
		for _, pc in ipairs(trenchParts(old)) do
			if pc.x0 < X - 1e-6 then oldIn[pc.part] = (oldIn[pc.part] or 0) + 1 end
		end
		assert((oldIn.wall or 0) >= 2 and (oldIn.coping or 0) == 2, name .. ": old in window")
		eq(oldIn.parapet, p.rtr_wall == 1 and 2 or nil, name .. ": old parapets in window")
		-- now: none before x = 3, and each part either side starts at 3
		local starts = {}
		for _, pc in ipairs(trenchParts(r)) do
			assert(pc.x0 >= X - 1e-9, name .. ": " .. pc.m.tag .. " from " .. pc.x0)
			if math.abs(pc.x0 - X) < 1e-9 then starts[pc.part .. pc.side] = true end
		end
		for _, part in ipairs({ "wall", "coping", "parapet" }) do
			for _, side in ipairs({ -1, 1 }) do
				eq(starts[part .. side], (part ~= "parapet" or p.rtr_wall == 1) or nil,
					name .. ": " .. part .. " " .. side .. " from x = 3")
			end
		end
		-- model by model against bcd04df: wholly past x = 3 (and every
		-- other model, the flat approach's walls among them) as built;
		-- wholly before it gone; across it there under its tag, from 3
		-- to its own end, at the same place across
		local got = {}
		for _, m in ipairs(r.subconstructions[1].models) do
			assert(not got[m.tag], name .. ": one model per tag " .. m.tag)
			got[m.tag] = m
		end
		local want, cut = 0, 0
		for _, m in ipairs(old.subconstructions[1].models) do
			local pc = trenchParts({ subconstructions = { { models = { m } } } })[1]
			local g = got[m.tag]
			if not pc or pc.x0 >= X - 1e-9 then
				local ok, why = sameValue(g, m, name .. " " .. m.tag)
				assert(ok, why)
				want = want + 1
			elseif pc.x1 <= X + 1e-9 then
				assert(g == nil, name .. ": " .. m.tag .. " before x = 3 left out")
			else
				assert(g, name .. ": " .. m.tag .. " across x = 3 kept past it")
				local gc = trenchParts({ subconstructions = { { models = { g } } } })[1]
				near(gc.x0, X, 1e-9, name .. " " .. m.tag .. " from 3")
				near(gc.x1, pc.x1, 1e-9, name .. " " .. m.tag .. " to its end")
				near(g.transf[14], m.transf[14], 1e-9, name .. " " .. m.tag .. " same place across")
				eq(g.id, m.id, name .. " " .. m.tag .. " same model")
				want = want + 1
				cut = cut + 1
			end
		end
		eq(#r.subconstructions[1].models, want, name .. ": no models added")
		assert(cut >= 4, name .. ": pieces cut " .. cut)
		-- the edges, the terrain and everything else as at bcd04df
		local ok, why = sameValue(withoutModels(r), withoutModels(old), name .. " rest")
		assert(ok, why)
	end
end))

test("mouth's gap: narrowed, the trench past x = 3 is the new centre's (as a fresh build of it, cut the same)", function()
	for _, p in ipairs({
		{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 8 },
		{ rtr_placed = 1, rtr_placed_street = 2, rtr_street = 1, rtr_wall = 2 },
	}) do
		local r = median.updateFn(medianCap, copy(p))
		local fp = copy(p); fp.rtr_placed, fp.rtr_placed_street = nil, nil
		local fs = medianGeo.spec(medianCap, copy(fp))
		fs.seamGap = true
		local fresh = medianGeo.build(fs, copy(fp))
		local now = rampGeo.layout(medianGeo.spec(medianCap, copy(p)))
		for _, prefix in ipairs({ "wall_", "coping_", "parapet_" }) do
			local a, b = modelsByTagPrefix(r, prefix), modelsByTagPrefix(fresh, prefix)
			assert(#a > 0 or (prefix == "parapet_" and p.rtr_wall == 2), prefix .. " none")
			local ok, why = sameValue(a, b, prefix .. " as the new centre's")
			assert(ok, why)
		end
		for _, pc in ipairs(trenchParts(r)) do
			if pc.part == "wall" then near(math.abs(pc.m.transf[14]), now.outer, 1e-9, pc.m.tag .. " at the new wall") end
		end
	end
end)

------------------------------------------------------------------------
-- 1.4: length and depth under the construction keys. The game steps a
-- param with O / P only when its key is constructOpt56, with the next two
-- keys only when it is constructOpt78 (40456 gui
-- construction_react_util.tl 3731-3745); ramps placed before keep
-- rtr_length / rtr_depth in their params.
------------------------------------------------------------------------
test("keys: each con has one constructOpt56 (length) and one constructOpt78 (depth), and no rtr_length / rtr_depth", function()
	for _, rel in ipairs({ "ramp.con.lua", "median.con.lua" }) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		local n = {}
		for _, prm in ipairs(spec.params) do n[prm.key] = (n[prm.key] or 0) + 1 end
		eq(n.constructOpt56, 1, rel .. " constructOpt56")
		eq(n.constructOpt78, 1, rel .. " constructOpt78")
		eq(n.rtr_length, nil, rel .. " rtr_length")
		eq(n.rtr_depth, nil, rel .. " rtr_depth")
		for _, prm in ipairs(spec.params) do
			-- the key hints show the param's name: still the length / depth one
			-- 1.5: O / P step the grade target; the length is rtr_ramp_length
			if prm.key == "constructOpt56" then eq(prm.name, "rtr_grade_target_name", rel .. " target name") end
			if prm.key == "rtr_ramp_length" then eq(prm.name, "rtr_length_name", rel .. " length name") end
			if prm.key == "constructOpt78" then eq(prm.name, "rtr_depth_name", rel .. " depth name") end
		end
	end
end)

test("keys: the new keys set length and depth; old keys alone build the same; old wins over new; neither is 100m / 16m", function()
	local cap = defaultCap()
	local function ramp(p) return script.updateFn(cap, p) end
	local function med(p) return median.updateFn(medianCap, p) end
	for _, build in ipairs({ ramp, med }) do
		local new = build({ constructOpt56 = 60, constructOpt78 = 20 })
		local default = build({})
		local ok = pcall(deepEq, new, default, "")
		assert(not ok, "60m / 20m must differ from the initial settings")
		deepEq(build({ rtr_length = 60, rtr_depth = 20 }), new, "old keys alone")
		-- an old ramp whose params came back with the new keys at their
		-- initial values keeps its own length and depth (review 1.4.0)
		deepEq(build({ constructOpt56 = 0, constructOpt78 = 16, rtr_length = 60, rtr_depth = 20 }), new, "old over new")
		deepEq(build({ constructOpt56 = 60, rtr_depth = 20 }), new, "one of each")
		deepEq(build({ constructOpt56 = 100, constructOpt78 = 16 }), default, "neither: 100m / 16m")
	end
	local s = rampGeo.spec(cap, { rtr_length = 72, rtr_depth = 14.5 })
	eq(s.L, 72, "old length in the spec")
	eq(s.D, 14.5, "old depth in the spec")
	s = rampGeo.spec(cap, {})
	eq(s.L, 100, "length missing")
	eq(s.D, 16, "depth missing")
end)

test("keys: grade line and ground samples read the new keys, the old ones first when present", function()
	local new = { constructOpt56 = 60, constructOpt78 = 20, rtr_curvature = 4 }
	local old = { rtr_length = 60, rtr_depth = 20, rtr_curvature = 4 }
	near(grade.maxGrade(new), 1.6875 * 20 / 60, 1e-12, "new keys")
	near(grade.maxGrade(old), grade.maxGrade(new), 1e-12, "old keys")
	near(grade.maxGrade({}), 1.5 * 16 / 100, 1e-12, "neither")
	near(grade.maxGrade(nil), 1.5 * 16 / 100, 1e-12, "no params")
	local last60 = grade.groundSamples({ constructOpt56 = 60 })[25][1]
	assert(last60 ~= grade.groundSamples({})[25][1], "samples: 60m must differ from 100m")
	eq(grade.groundSamples({ rtr_length = 60 })[25][1], last60, "samples, old length")
	eq(grade.groundSamples({ constructOpt56 = 40, rtr_length = 60 })[25][1], last60, "samples, old over new")
	local m = loadProposal()
	local line = m.getProposalStrings(rampProposal(nil, { constructOpt56 = 80, constructOpt78 = 16, rtr_curvature = 3 }), {})[2]
	eq(line, "最大勾配: 30.0%", "proposal, new keys")
	eq(m.getProposalStrings(rampProposal(nil, { rtr_length = 80, rtr_depth = 16, rtr_curvature = 3 }), {})[2], line, "proposal, old keys")
	eq(m.getProposalStrings(rampProposal(nil, { constructOpt56 = 40, constructOpt78 = 25, rtr_length = 80, rtr_depth = 16, rtr_curvature = 3 }), {})[2], line, "proposal, old over new")
end)

-- 1.4: length and depth in the bottom bar (location Toolbar: only there do
-- the construction keys reach them, 40456 construction.tl getNewParamIndices
-- bottomBar), stepped by param_step.script.lua over their own numbers (the
-- user, 2026-12-10, on moving them to the bottom bar: 「いえ、問題ないです」).
local STEP_REF = "road_tunnel_ramp::/road_tunnel_ramp/param_step.script@stepNumbersFn"
local stepScript = loadData("/content/road_tunnel_ramp/param_step.script.lua")

test("keys: length and depth sit in the bottom bar and step over their own numbers, in both cons", function()
	for _, rel in ipairs({ "ramp.con.lua", "median.con.lua" }) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		for _, prm in ipairs(spec.params) do
			if prm.key == "constructOpt56" or prm.key == "constructOpt78" then
				eq(prm.location, "Toolbar", rel .. " " .. prm.key .. " location")
				assert(prm.stepValueScript, rel .. " " .. prm.key .. " stepValueScript")
				eq(prm.stepValueScript.fileName, STEP_REF, rel .. " " .. prm.key .. " step script")
				-- the same list the slider shows, not a copy that could drift
				eq(prm.stepValueScript.params.numbers, prm.numbers, rel .. " " .. prm.key .. " step numbers")
			else
				-- no construction key steps the others, wherever they sit
				-- (the menu layout test below checks which window)
				eq(prm.stepValueScript, nil, rel .. " " .. prm.key .. " stepValueScript")
			end
		end
	end
	-- the reference points at a function the file exports
	local fn = STEP_REF:match("@(.+)$")
	eq(type(stepScript[fn]), "function", "exported " .. fn)
end)

-- The menu's layout (the user, 2026-12-13: the split tried in
-- ui-toolbar-trial, put on 1.5.0 for both ramps): the bottom bar holds
-- what is tried over and over while placing (grade target, depth, parallel
-- streets, traffic direction), the settings window the street and its
-- track first, then the fine adjustments, the median's side street
-- extension among them, right after the approach it runs beside.
local MENU_LAYOUT = {
	["ramp.con.lua"] = {
		toolbar = "constructOpt56 constructOpt78 rtr_count rtr_direction",
		window = "rtr_street rtr_tram rtr_tram_wire rtr_ground_along rtr_ground_across "
			.. "rtr_ramp_length rtr_approach rtr_runout rtr_cover_length rtr_wall rtr_side",
	},
	["median.con.lua"] = {
		toolbar = "constructOpt56 constructOpt78 rtr_direction",
		window = "rtr_median_entry rtr_street rtr_tram rtr_tram_wire rtr_ground_along rtr_ground_across "
			.. "rtr_ramp_length rtr_approach rtr_median_side_extend rtr_runout rtr_cover_length rtr_wall rtr_side",
	},
}

-- Drops the keys only one con has (the ramp's parallel streets, the
-- median's entry and side extension), so the two lists can be compared.
local function sharedKeys(list)
	local out = {}
	for k in list:gmatch("%S+") do
		if k ~= "rtr_count" and k ~= "rtr_median_entry" and k ~= "rtr_median_side_extend" then out[#out + 1] = k end
	end
	return table.concat(out, " ")
end

test("menu layout: each con's bottom bar and settings window hold their keys in order; only the direction is Vertical", function()
	for rel, want in pairs(MENU_LAYOUT) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		local toolbar, window, all = {}, {}, {}
		for _, prm in ipairs(spec.params) do
			assert(prm.location == nil or prm.location == "Toolbar", rel .. " " .. prm.key .. " location " .. tostring(prm.location))
			local list = prm.location == "Toolbar" and toolbar or window
			list[#list + 1] = prm.key
			all[#all + 1] = prm.key
			-- Vertical: the long direction name above its buttons in the
			-- 314 px bottom bar; the rest keep the game's own layout
			eq(prm.displayMode, prm.key == "rtr_direction" and "Vertical" or nil, rel .. " " .. prm.key .. " displayMode")
		end
		eq(table.concat(toolbar, " "), want.toolbar, rel .. " bottom bar")
		eq(table.concat(window, " "), want.window, rel .. " settings window")
		-- the bottom bar's params come first in the file too, so the file
		-- reads in the order the player meets them
		eq(table.concat(all, " "), want.toolbar .. " " .. want.window, rel .. " file order")
	end
end)

test("menu layout (MENU_LAYOUT table; checked against the cons below): the two ramps split the keys they share the same way, in the same order", function()
	local ramp, med = MENU_LAYOUT["ramp.con.lua"], MENU_LAYOUT["median.con.lua"]
	eq(sharedKeys(med.toolbar), sharedKeys(ramp.toolbar), "bottom bar")
	eq(sharedKeys(med.window), sharedKeys(ramp.window), "settings window")
	-- the median's side street extension: in the settings window, right
	-- after the approach it runs beside
	local ext = med.window:match("rtr_approach (%S+)")
	eq(ext, medianGeo.SIDE_EXTEND_KEY, "side extension after the approach")
	assert(not med.toolbar:find(medianGeo.SIDE_EXTEND_KEY, 1, true), "side extension not in the bottom bar")
end)

test("menu layout (MENU_LAYOUT table; checked against the cons below): the placed ramp's panel keys head the settings window, as in the panel, and stay fixed after placing", function()
	local panel = require "road_tunnel_ramp::/road_tunnel_ramp/settings_panel.lua"
	for rel, want in pairs(MENU_LAYOUT) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		local byKey = {}
		for _, prm in ipairs(spec.params) do byKey[prm.key] = prm end
		-- the panel's keys that are con params (the tunnel is not one: the
		-- panel builds it, settings_panel.lua), in the panel's order
		local keys = {}
		for _, k in ipairs(panel.KEYS) do
			if byKey[k] then
				keys[#keys + 1] = k
				eq(byKey[k].location, nil, rel .. " " .. k .. " in the settings window")
				-- the panel changes them, not the game's own window
				eq(byKey[k].postConstructionModifiable, nil, rel .. " " .. k .. " modifiable")
			end
		end
		assert(#keys >= 3, rel .. " panel keys " .. #keys)
		local head = want.window:gsub("^rtr_median_entry ", "")
		eq(head:sub(1, #table.concat(keys, " ")), table.concat(keys, " "), rel .. " settings window starts with the panel's keys")
	end
end)

test("menu layout: every param keeps 1.5.0's options, initial setting and modifiability, so saves read as before", function()
	-- per key: option count, defaultIndex, first and last number,
	-- postConstructionModifiable, as 1.5.0 (188126e) had them; a save holds
	-- values by key, so only these, not the order, decide how it reads.
	-- The cover's range follows ramp_geometry.lua (LID_*; test_cover_range.py
	-- moves LID_MIN), so it is read from there, as the cover test does.
	local lidPrint = { rampGeo.LID_MAX - rampGeo.LID_MIN + 1, rampGeo.LID_DEFAULT - rampGeo.LID_MIN + 1, rampGeo.LID_MIN, rampGeo.LID_MAX, false }
	local shared = {
		rtr_street = { 8, 3, 1, 8, false },
		constructOpt56 = { 5, 3, 1, 5, false },
		rtr_ramp_length = { 32, 32, 40, 0, false },
		rtr_runout = { 10, 3, 10, 100, false },
		constructOpt78 = { 13, 4, 13, 25, false },
		rtr_wall = { 2, 1, 1, 2, false },
		rtr_cover_length = lidPrint,
		rtr_direction = { 2, 1, 1, 2, false },
		rtr_side = { 2, 1, 1, 2, false },
		rtr_tram = { 4, 1, 1, 4, false },
		rtr_tram_wire = { 2, 1, 1, 2, false },
		rtr_ground_along = { 42, 42, -20, 1000, false },
		rtr_ground_across = { 42, 42, -20, 1000, false },
	}
	local function with(extra)
		local t = {}
		for k, v in pairs(shared) do t[k] = v end
		for k, v in pairs(extra) do t[k] = v end
		return t
	end
	local before = {
		["ramp.con.lua"] = with({
			rtr_approach = { 23, 8, 6, 50, false },
			rtr_count = { 3, 1, 1, 3, false },
		}),
		["median.con.lua"] = with({
			rtr_median_entry = { 3, 2, 2, 6, false },
			rtr_street = { 4, 4, 1, 8, false },
			rtr_approach = { 11, 1, 30, 50, false },
			rtr_median_side_extend = { 51, 4, 0, 50, false },
		}),
	}
	for rel, want in pairs(before) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		local seen = 0
		for _, prm in ipairs(spec.params) do
			local w = want[prm.key]
			assert(w, rel .. " new key " .. prm.key)
			seen = seen + 1
			eq(#prm.numbers, w[1], rel .. " " .. prm.key .. " options")
			eq(prm.defaultIndex, w[2], rel .. " " .. prm.key .. " initial index")
			eq(prm.numbers[1], w[3], rel .. " " .. prm.key .. " first number")
			eq(prm.numbers[#prm.numbers], w[4], rel .. " " .. prm.key .. " last number")
			eq(prm.postConstructionModifiable == true, w[5], rel .. " " .. prm.key .. " modifiable after placing")
			eq(#prm.values, #prm.numbers, rel .. " " .. prm.key .. " a label per number")
		end
		local n = 0
		for _ in pairs(want) do n = n + 1 end
		eq(seen, n, rel .. " no key dropped")
	end
end)

test("keys: the step goes one option either way and stops at the ends (no wrap)", function()
	local f = stepScript.stepNumbersFn
	local len = { numbers = { 40, 42, 44, 98, 100 } }
	eq(f(len, 42, 1, false), 44, "up")
	eq(f(len, 42, -1, false), 40, "down")
	eq(f(len, 100, 1, false), 100, "top stays")
	eq(f(len, 40, -1, false), 40, "bottom stays")
	eq(f(len, 100, -1, true), 98, "precise is the same step")
	eq(f(len, 44, 3, false), 98, "a larger direction is still one option")
	eq(f(len, 44, 0, false), 44, "no direction")
	-- off the grid (a 0.5m depth placed before 1.4; a 200m ramp placed
	-- before the 100m cap): to the option on the pressed side
	local dep = { numbers = { 13, 14, 15, 16, 17 } }
	eq(f(dep, 16.5, 1, false), 17, "16.5 up")
	eq(f(dep, 16.5, -1, false), 16, "16.5 down")
	eq(f(dep, 15.2, 1, false), 16, "15.2 up")
	eq(f(dep, 15.2, -1, false), 15, "15.2 down")
	eq(f(len, 200, -1, false), 100, "200m down lands on the top option")
	eq(f(len, 200, 1, false), 100, "200m up: the top option")
	eq(f(dep, 5, -1, false), 13, "below the list")
	-- odd input: the value back, or the first option for a non-number
	eq(f(nil, 42, 1, false), 42, "no capture params")
	eq(f({}, 42, 1, false), 42, "no numbers")
	eq(f({ numbers = {} }, 42, 1, false), 42, "empty numbers")
	eq(f(len, nil, 1, false), 40, "nil value")
	eq(f(len, 0 / 0, 1, false), 40, "NaN value")
	eq(f(len, "x", 1, false), 40, "string value")
	eq(f(len, 42, nil, false), 42, "nil direction")
	-- the cons' own lists, end to end
	for _, rel in ipairs({ "ramp.con.lua", "median.con.lua" }) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		for _, prm in ipairs(spec.params) do
			if prm.stepValueScript then
				local ns = prm.numbers
				local v = ns[1]
				for i = 2, #ns do
					v = f(prm.stepValueScript.params, v, 1, false)
					eq(v, ns[i], rel .. " " .. prm.key .. " up to option " .. i)
				end
				eq(f(prm.stepValueScript.params, v, 1, false), ns[#ns], rel .. " " .. prm.key .. " stays at the last")
				for i = #ns - 1, 1, -1 do
					v = f(prm.stepValueScript.params, v, -1, false)
					eq(v, ns[i], rel .. " " .. prm.key .. " down to option " .. i)
				end
			end
		end
	end
end)

test("keys: the step script loads in a state that raises on new globals and returns its table", function()
	local env = { rawset = rawset, math = math, type = type, tonumber = tonumber,
		ipairs = ipairs, pcall = pcall }
	env._G = env
	setmetatable(env, {
		__newindex = function(_, k) error("assignment to undeclared global " .. tostring(k)) end,
	})
	local chunk = assert(loadfile(root .. "/content/road_tunnel_ramp/param_step.script.lua"))
	setfenv(chunk, env)
	local m = chunk()
	eq(type(rawget(env, "data")), "function", "data() set")
	eq(env.data(), m, "data() returns the module")
	eq(m.stepNumbersFn({ numbers = { 1, 2 } }, 1, 1), 2, "works there")
end)

------------------------------------------------------------------------
-- 1.4: the length slider's Auto (the last option, number 0): the shortest
-- length the game took for the street, curvature and depth
-- (auto_length.lua, generated by tools/auto_length.py; the user,
-- 2026-12-10: 結局「ほしい深さに対して最短で引ける長さ」が欲しいだけ).
------------------------------------------------------------------------
local autoLen = require "road_tunnel_ramp::/road_tunnel_ramp/auto_length.lua"

test("auto: the length slider (settings window) ends on Auto and starts on Auto, in both cons", function()
	for _, rel in ipairs({ "ramp.con.lua", "median.con.lua" }) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		local len
		for _, prm in ipairs(spec.params) do if prm.key == rampGeo.RAMP_LENGTH_KEY then len = prm end end
		assert(len, rel .. " length param")
		eq(#len.numbers, 32, rel .. " 40..100 step 2, then Auto")
		for i = 1, 31 do eq(len.numbers[i], 38 + 2 * i, rel .. " option " .. i) end
		eq(len.numbers[32], rampGeo.AUTO_LENGTH, rel .. " after 100m is Auto")
		eq(len.numbers[32], 0, rel .. " Auto is 0")
		eq(len.values[32], "rtr_length_auto", rel .. " Auto label")
		eq(len.values[31], "100m", rel .. " 100m label")
		eq(len.defaultIndex, 32, rel .. " initial: Auto")
		-- 統括 2026-12-11 (the user: 長さは設定セクションでデフォルト自動):
		-- only in the settings window, not in the bottom bar
		eq(len.location, nil, rel .. " length not in the Toolbar")
		eq(len.stepValueScript, nil, rel .. " O / P do not step the length")
	end
end)

test("target: the grade target sits in the bottom bar and O / P step it, in both cons", function()
	for _, rel in ipairs({ "ramp.con.lua", "median.con.lua" }) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		local t, depth
		for _, prm in ipairs(spec.params) do
			if prm.key == "constructOpt56" then t = prm end
			if prm.key == "constructOpt78" then depth = prm end
		end
		assert(t, rel .. " target param")
		eq(t.location, "Toolbar", rel .. " target in the bottom bar")
		eq(depth.location, "Toolbar", rel .. " depth stays in the bottom bar")
		eq(table.concat(t.numbers, ","), "1,2,3,4,5", rel .. " five steps")
		eq(#t.values, 5, rel .. " five labels")
		for i = 1, 5 do eq(t.values[i], "rtr_grade_target_" .. i, rel .. " label " .. i) end
		eq(t.defaultIndex, 3, rel .. " initial: Normal")
		eq(t.tooltip, "rtr_grade_target_tooltip", rel .. " tooltip")
		local f = stepScript.stepNumbersFn
		local sp = t.stepValueScript.params
		eq(f(sp, 3, 1, false), 4, rel .. " P from Normal")
		eq(f(sp, 3, -1, false), 2, rel .. " O from Normal")
		eq(f(sp, 5, 1, false), 5, rel .. " P stays on Very steep")
		eq(f(sp, 1, -1, false), 1, rel .. " O stays on Very gentle")
		for _, prm in ipairs(spec.params) do
			assert(prm.key ~= "rtr_curvature", rel .. " no curvature param in 1.5")
		end
	end
end)

test("auto: the table covers every street, curvature and depth, never shorter with depth", function()
	for s = 1, autoLen.STREETS do
		for c = 1, autoLen.CURVATURES do
			local last = 0
			for d = autoLen.DEPTH_MIN, autoLen.DEPTH_MAX do
				local L = autoLen.lengthFor(s, c, d)
				assert(type(L) == "number", s .. "/" .. c .. "/" .. d .. " missing")
				eq(L % 2, 0, s .. "/" .. c .. "/" .. d .. " whole 2m")
				assert(L >= 40, s .. "/" .. c .. "/" .. d .. " under 40m")
				assert(L >= last, s .. "/" .. c .. "/" .. d .. " shorter than the shallower depth")
				-- under the street templates' maxSlope, as the game takes it
				-- (the grade the line shows uses the same profile peak)
				local D = math.max(d, 12.55)
				assert(grade.peakSlope[c] * D / L <= 0.40 + 1e-9, s .. "/" .. c .. "/" .. d .. " over 40%")
				last = L
			end
		end
	end
end)

-- 1.4.1: the table was measured at one heading; an edge at exactly 0.40
-- (the templates' maxSlope) was refused at 19 of 72 headings, 0.39975 was
-- taken at all [measured 2026-12-11, rta140s_e2e_20261211], so no Auto
-- length may build an edge at 0.3999 or over (tools/auto_length.py
-- EDGE_LIMIT), in the ramp or the median approach, on flat ground.
-- The steepest tangent grade of the edges a construction builds.
local function steepestEdge(r)
	local best = 0
	for _, list in ipairs(r.edgeLists or {}) do
		local e = list.edges
		for i = 1, #e, 2 do
			for _, t in ipairs({ e[i][2], e[i + 1][2] }) do
				best = math.max(best, math.abs(t[3]) / math.sqrt(t[1] * t[1] + t[2] * t[2]))
			end
		end
	end
	return best
end

test("auto: no Auto ramp or median builds an edge at the 0.40 limit", function()
	local steepest = steepestEdge
	local n, worst = 0, 0
	for s = 1, autoLen.STREETS do
		for c = 1, autoLen.CURVATURES do
			for d = autoLen.DEPTH_MIN, autoLen.DEPTH_MAX do
				local p = { constructOpt56 = 0, constructOpt78 = d, rtr_curvature = c, rtr_street = s }
				local g = steepest(script.updateFn(defaultCap(), defaultParams(p)))
				assert(g < 0.3999, string.format("ramp %d/%d/%d: %.6f", s, c, d, g))
				if medianGeo.CENTRES[s] then
					local gm = steepest(median.updateFn(medianCap, p))
					assert(gm < 0.3999, string.format("median %d/%d/%d: %.6f", s, c, d, gm))
					g = math.max(g, gm)
				end
				n, worst = n + 1, math.max(worst, g)
			end
		end
	end
	eq(n, 520, "cells")
	-- the steepest kept: 0.39975 (curvature 3, 24m, 90m), taken at every heading
	near(worst, 0.399749895757, 1e-9, "steepest Auto edge")
end)

-- The gentle Auto over the merged 1.4.1 table: its built edges stay at
-- GENTLE_GRADE or under (the label says "max 25%"), so they stay far off
-- the 0.40 limit too, at every depth spec clamps to (10-25 m; the slider
-- offers 13-25). 0.25 itself is no
-- limit of the game, so a length that builds exactly 25% is kept.
test("gentle: no gentle Auto ramp or median builds an edge over 25%", function()
	local n, worst = 0, 0
	for s = 1, autoLen.STREETS do
		for c = 1, autoLen.CURVATURES do
			for d = 10, 25 do
				local p = { constructOpt56 = -1, constructOpt78 = d, rtr_curvature = c, rtr_street = s }
				local g = steepestEdge(script.updateFn(defaultCap(), defaultParams(p)))
				if medianGeo.CENTRES[s] then
					g = math.max(g, steepestEdge(median.updateFn(medianCap, p)))
				end
				assert(g <= grade.GENTLE_GRADE + 1e-9, string.format("%d/%d/%d: %.6f", s, c, d, g))
				n, worst = n + 1, math.max(worst, g)
			end
		end
	end
	eq(n, 640, "cells")
	near(worst, grade.GENTLE_GRADE, 1e-9, "steepest gentle edge")
end)

test("auto: lookups round, clamp and refuse non-numbers", function()
	-- measured (tools/data): town_new_small, cubic, 16m -> 60m, lengthened
	-- to 62m in 1.4.1: 60m built an edge at exactly 0.40, refused at 19
	-- of 72 headings [measured 2026-12-11, rta140s_e2e_20261211]
	eq(autoLen.lengthFor(3, 3, 16), 62, "3/3/16")
	eq(autoLen.extrapolated(3, 3, 16), false, "measured")
	-- a 0.5m depth placed before 1.4 takes the deeper row (never steeper)
	eq(autoLen.lengthFor(3, 3, 16.5), autoLen.lengthFor(3, 3, 17), "16.5 -> 17")
	eq(autoLen.lengthFor(3, 3, 5), autoLen.lengthFor(3, 3, 13), "below the range -> 13")
	eq(autoLen.lengthFor(3, 3, 40), autoLen.lengthFor(3, 3, 25), "above the range -> 25")
	eq(autoLen.lengthFor(0, 3, 16), autoLen.lengthFor(1, 3, 16), "street 0 -> 1")
	eq(autoLen.lengthFor(9, 9, 16), autoLen.lengthFor(8, 5, 16), "street / curvature past the end")
	eq(autoLen.lengthFor("3", "3", "16"), 62, "strings")
	eq(autoLen.lengthFor(nil, 3, 16), nil, "nil street")
	eq(autoLen.lengthFor(3, nil, 16), nil, "nil curvature")
	eq(autoLen.lengthFor(3, 3, nil), nil, "nil depth")
	eq(autoLen.lengthFor(3, 3, 0 / 0), nil, "NaN depth")
	eq(autoLen.lengthFor(3, 3, "x"), nil, "junk depth")
	eq(autoLen.extrapolated(nil, 3, 16), false, "extrapolated: nil")
	-- extrapolated where the game refused even 100m
	eq(autoLen.extrapolated(8, 5, 22), true, "8/5/22 extrapolated")
	assert(autoLen.lengthFor(8, 5, 22) > 100, "8/5/22 past 100m")
	eq(autoLen.lengthFor(4, 1, 25), 112, "4/1/25")
	eq(autoLen.extrapolated(4, 1, 25), true, "4/1/25 extrapolated")
end)

test("auto: ramp_geometry resolves Auto before the clamp; numbers and old keys as before", function()
	eq(rampGeo.isAutoLength({ constructOpt56 = 0 }), true, "new key")
	eq(rampGeo.isAutoLength({ rtr_length = 0 }), true, "old key")
	eq(rampGeo.isAutoLength({ constructOpt56 = "0" }), true, "string 0")
	eq(rampGeo.isAutoLength({ constructOpt56 = 60 }), false, "a number")
	eq(rampGeo.isAutoLength({ constructOpt56 = 0, rtr_length = 60 }), false, "old key wins")
	eq(grade.isAuto({ constructOpt56 = 0, rtr_length = 60 }), false, "old key wins (grade)")
	eq(rampGeo.isAutoLength({}), false, "missing")
	eq(rampGeo.isAutoLength(nil), false, "nil params")
	eq(rampGeo.lengthOf({ constructOpt56 = 0, constructOpt78 = 16, rtr_curvature = 3 }, 3), 62, "Auto 3/3/16")
	eq(rampGeo.lengthOf({ constructOpt56 = 0 }, 3), 62, "Auto with the initial depth and curvature")
	-- no lookup (no street): the gentlest option, not 0 clamped to 40m
	eq(rampGeo.lengthOf({ constructOpt56 = 0 }, nil), 100, "Auto without a street: 100m")
	eq(rampGeo.lengthOf({ constructOpt56 = 72 }, 3), 72, "a number")
	eq(rampGeo.lengthOf({ rtr_length = 200 }, 3), 200, "old key, an old long ramp")
	eq(rampGeo.lengthOf({}, 3), 100, "missing: 100m")
	-- the spec builds it for its own street
	local cap = defaultCap()
	for _, st in ipairs({ 1, 3, 4, 8 }) do
		for _, c in ipairs({ 1, 3, 5 }) do
			local s = rampGeo.spec(cap, { constructOpt56 = 0, constructOpt78 = 20, rtr_curvature = c, rtr_street = st })
			eq(s.L, autoLen.lengthFor(st, c, 20), "spec L " .. st .. "/" .. c)
		end
	end
end)

test("auto: the ramp builds the Auto length (runout end at L + runout)", function()
	local r = script.updateFn(defaultCap(), defaultParams({ constructOpt56 = 0, constructOpt78 = 20, rtr_curvature = 4 }))
	local L = autoLen.lengthFor(3, 4, 20)
	near(r.edgeLists[#r.edgeLists].edges[2][1][1], L + 30, 1e-6, "runout end")
end)

test("auto: the median looks Auto up for its centre street", function()
	for _, centre in ipairs({ 3, 8 }) do
		for _, D in ipairs({ 13, 18, 25 }) do
			local s = medianGeo.spec(medianCap, { constructOpt56 = 0, constructOpt78 = D, rtr_curvature = 3, rtr_street = centre })
			eq(s.L, autoLen.lengthFor(centre, 3, D), "centre " .. centre .. " D " .. D)
		end
	end
	-- missing street: the cars-only centre, as built
	local s = medianGeo.spec(medianCap, { constructOpt56 = 0, constructOpt78 = 16 })
	eq(s.L, autoLen.lengthFor(8, 3, 16), "missing centre")
	-- a number stays a number
	eq(medianGeo.spec(medianCap, { constructOpt56 = 70, rtr_street = 3 }).L, 70, "a number")
end)

test("auto: the placed mark writes the length Auto built, so a later rebuild keeps it", function()
	local placed = require "road_tunnel_ramp::/road_tunnel_ramp/placed_mark.lua"
	local RAMP = "road_tunnel_ramp/ramp.con"
	local MEDIAN = "road_tunnel_ramp/median.con"
	local p = { constructOpt56 = 0, constructOpt78 = 20, rtr_curvature = 4, rtr_street = 3 }
	local out = placed.marked(p, RAMP)
	eq(out.constructOpt56, autoLen.lengthFor(3, 4, 20), "ramp: frozen")
	eq(p.constructOpt56, 0, "the construction's own params untouched")
	-- another street chosen afterwards: the same length
	out.rtr_street = 1
	eq(rampGeo.spec(defaultCap(), out).L, autoLen.lengthFor(3, 4, 20), "rebuild with another street")
	-- the old key
	eq(placed.marked({ rtr_length = 0, rtr_street = 3 }, RAMP).constructOpt56, autoLen.lengthFor(3, 3, 16), "old key")
	-- median: its centre
	local m = placed.marked({ constructOpt56 = 0, constructOpt78 = 18, rtr_street = 3 }, MEDIAN)
	eq(m.constructOpt56, autoLen.lengthFor(3, 3, 18), "median centre 3")
	eq(placed.marked({ constructOpt56 = 0 }, MEDIAN).constructOpt56, autoLen.lengthFor(8, 3, 16), "median missing centre")
	-- a number, nil params: as before
	eq(placed.marked({ constructOpt56 = 64 }, RAMP).constructOpt56, 64, "a number")
	eq(placed.marked(nil, RAMP).constructOpt56, nil, "nil params")
end)

test("auto: the grade line uses the Auto length and shows it", function()
	local p = { constructOpt56 = 0, constructOpt78 = 20, rtr_curvature = 4, rtr_street = 1 }
	eq(grade.isAuto(p), true, "auto")
	eq(grade.isAuto({ rtr_length = 0 }), true, "old key")
	eq(grade.isAuto({ constructOpt56 = 60 }), false, "a number")
	eq(grade.isAuto(nil), false, "nil")
	eq(grade.lengthOf(p), autoLen.lengthFor(1, 4, 20), "length")
	eq(grade.lengthOf({ constructOpt56 = 0 }), autoLen.lengthFor(3, 3, 16), "missing street: the ramp's initial 3")
	eq(grade.lengthOf({ constructOpt56 = 66 }), 66, "a number")
	near(grade.maxGrade(p), grade.peakSlope[4] * 20 / autoLen.lengthFor(1, 4, 20), 1e-9, "grade")
	eq(grade.formatAutoTail(" (Auto: {length}m)", 76), " (Auto: 76m)", "tail")
	eq(grade.formatAutoTail("（自動: {length}m）", 102), "（自動: 102m）", "ja tail")
	eq(grade.formatAutoTail("no slot", 76), "no slot", "a translation without the slot")
	eq(grade.formatLine("Grade", 0.25, " (Auto: 76m)"), "Grade: 25.0% (Auto: 76m)", "line")
	eq(grade.formatLine("Grade", 0.25), "Grade: 25.0%", "no tail")
	eq(grade.isMedian({ "road_tunnel_ramp::/road_tunnel_ramp/median.con" }), true, "median")
	eq(grade.isMedian({ "road_tunnel_ramp::/road_tunnel_ramp/ramp.con" }), false, "ramp")
	eq(grade.isMedian(nil), false, "nil")
	eq(grade.isMedian({}), false, "empty")
end)

test("auto: the median grade line looks Auto up for the centre it builds, not the raw street", function()
	local m = loadProposal()
	local MED = "road_tunnel_ramp/median.con"
	local function line(street)
		return m.getProposalStrings(rampProposal(MED, { constructOpt56 = 0, constructOpt78 = 16, rtr_curvature = 1, rtr_street = street }), {})[2]
	end
	local cars = line(8)
	assert(autoLen.lengthFor(3, 1, 16) ~= autoLen.lengthFor(8, 1, 16), "the table must tell centre 3 from 8 for this test")
	assert(cars:find(tostring(autoLen.lengthFor(8, 1, 16)) .. "m", 1, true), cars)
	-- outside the median's centres, or junk: the cars-only 8, as median_geometry builds
	eq(line(5), cars, "street 5 -> 8")
	eq(line(nil), cars, "missing -> 8")
	eq(line("x"), cars, "junk -> 8")
	eq(line(7.6), cars, "7.6 rounds to 8")
	-- a real centre is kept
	assert(line(3) ~= cars, "centre 3 has its own length")
	eq(line(3), m.getProposalStrings(rampProposal(MED, { constructOpt56 = 0, constructOpt78 = 16, rtr_curvature = 1, rtr_street = 2.6 }), {})[2], "2.6 rounds to 3")
	-- the ramp is not remapped: its street 5 is not the median's 8
	local ramp = m.getProposalStrings(rampProposal(nil, { constructOpt56 = 0, constructOpt78 = 16, rtr_curvature = 1, rtr_street = 3 }), {})[2]
	eq(ramp, line(3), "ramp street 3 = median centre 3")
end)

test("auto: without ramp_geometry the grade line falls back to the 40% formula", function()
	local savedRequire, savedUg = require, ug_require
	require = function() error("not here") end
	ug_require = nil
	local ok, g = pcall(function() return assert(loadfile(root .. "/content/road_tunnel_ramp/grade.lua"))() end)
	require, ug_require = savedRequire, savedUg
	assert(ok, tostring(g))
	-- cubic, 16m: 1.5 * 16 / 0.40 = 60
	eq(g.lengthOf({ constructOpt56 = 0 }), 60, "formula 3/16")
	-- shallow, 13m: 1.25 * 13 / 0.4 = 40.6 -> 42
	eq(g.lengthOf({ constructOpt56 = 0, constructOpt78 = 13, rtr_curvature = 1 }), 42, "formula 1/13")
	assert(g.maxGrade({ constructOpt56 = 0, constructOpt78 = 25, rtr_curvature = 5 }) <= 0.40 + 1e-9, "never over 40%")
	eq(g.lengthOf({ constructOpt56 = 0, rtr_curvature = "x" }), 60, "junk curvature: cubic")
end)

------------------------------------------------------------------------
-- 1.5: the length slider's Auto gentle (number -1, after Auto): the length
-- that keeps the steepest grade at 25% (grade.lua GENTLE_GRADE), never
-- shorter than Auto's (D-20261211-10, the user: 「景観上、かならずしも最短
-- （急角度）で作りたいわけではないので、自動設定にもう一つ中間的な設定が
-- ほしいです。」).
------------------------------------------------------------------------
local function gentleFormula(c, D)
	return 2 * math.ceil(grade.peakSlope[c] * math.max(D, 12.55) / grade.GENTLE_GRADE / 2 - 1e-9)
end

test("gentle: one 25% and one number, shared by grade.lua and ramp_geometry", function()
	eq(grade.GENTLE_GRADE, 0.25, "25%")
	eq(grade.AUTO_GENTLE, rampGeo.AUTO_GENTLE, "the same number in both files")
	eq(rampGeo.AUTO_GENTLE, -1, "-1")
	assert(rampGeo.AUTO_GENTLE ~= rampGeo.AUTO_LENGTH, "apart from Auto")
	-- 1.5 dropped Auto gentle from the menu (the grade target replaced it);
	-- ramps placed with it still read as gentle (below)
end)

test("gentle: ramp_geometry tells it apart, nil and junk params are no Auto", function()
	eq(rampGeo.isGentleAuto({ constructOpt56 = -1 }), true, "new key")
	eq(rampGeo.isGentleAuto({ constructOpt56 = "-1" }), true, "string")
	eq(rampGeo.isGentleAuto({ rtr_length = -1 }), true, "old key")
	eq(rampGeo.isGentleAuto({ constructOpt56 = -1, rtr_length = 60 }), false, "old key wins")
	eq(rampGeo.isGentleAuto({ constructOpt56 = 0 }), false, "Auto is not gentle")
	eq(rampGeo.isGentleAuto({}), false, "missing")
	eq(rampGeo.isGentleAuto(nil), false, "nil params")
	eq(rampGeo.isGentleAuto({ constructOpt56 = "x" }), false, "junk")
	eq(rampGeo.isAutoLength({ constructOpt56 = -1 }), true, "gentle is an Auto (the mark pins it)")
	eq(rampGeo.isAutoLength({ constructOpt56 = -2 }), false, "-2 is no Auto")
	eq(grade.isAuto({ constructOpt56 = -1 }), true, "grade: an Auto")
	eq(grade.isGentle({ constructOpt56 = -1 }), true, "grade: gentle")
	eq(grade.isGentle({ constructOpt56 = 0 }), false, "grade: Auto")
	eq(grade.isGentle(nil), false, "grade: nil")
	eq(grade.isGentle({ constructOpt56 = -1, rtr_length = 0 }), false, "grade: old key wins")
end)

test("gentle: the length keeps 25% at the curvature and depth ends, never shorter than Auto", function()
	-- the ends of curvature and depth, and a mid point
	eq(rampGeo.lengthOf({ constructOpt56 = -1, constructOpt78 = 25, rtr_curvature = 5 }, 1), 188, "5/25: 1.875*25/0.25 = 187.5 -> 188")
	eq(rampGeo.lengthOf({ constructOpt56 = -1, constructOpt78 = 16, rtr_curvature = 3 }, 3), 96, "3/16: 1.5*16/0.25 = 96")
	eq(rampGeo.lengthOf({ constructOpt56 = -1, constructOpt78 = 13, rtr_curvature = 1 }, 1), 66, "1/13: 65 -> 66")
	-- the initial depth and curvature, depth and curvature past their ends clamp
	eq(rampGeo.lengthOf({ constructOpt56 = -1 }, 3), 96, "initial 3/16")
	eq(rampGeo.lengthOf({ constructOpt56 = -1, constructOpt78 = 99, rtr_curvature = 9 }, 1), 188, "past the ends")
	-- no street (no table row): the formula alone, not 100m or 40m
	eq(rampGeo.lengthOf({ constructOpt56 = -1 }, nil), 96, "no street")
	-- where the table's shortest is longer than the formula (street 4,
	-- Shallow, 16m: 94 > 80), gentle takes the table's: never steeper
	eq(autoLen.lengthFor(4, 1, 16), 94, "the table for this case")
	eq(gentleFormula(1, 16), 80, "the formula for this case")
	eq(rampGeo.lengthOf({ constructOpt56 = -1, constructOpt78 = 16, rtr_curvature = 1 }, 4), 94, "4/1/16: the table's")
	eq(grade.gentleLength(94, 1, 16), 94, "gentleLength: shortest wins")
	eq(grade.gentleLength(60, 3, 16), 96, "gentleLength: formula wins")
	eq(grade.gentleLength(nil, 3, 16), 96, "gentleLength: no shortest")
	eq(grade.gentleLength(nil, nil, nil), 96, "gentleLength: nil curvature and depth, the initial 3/16")
	eq(grade.gentleLength(999, 3, 16), 400, "gentleLength: never past the script's 400m")
	-- every street, curvature and depth: a whole 2m, never shorter than
	-- Auto, at most 25% unless Auto's own is already longer
	for st = 1, autoLen.STREETS do
		for c = 1, 5 do
			for D = 13, 25 do
				local p = { constructOpt56 = -1, constructOpt78 = D, rtr_curvature = c, rtr_street = st }
				local L = rampGeo.lengthOf(p, st)
				local A = autoLen.lengthFor(st, c, D)
				local tag = st .. "/" .. c .. "/" .. D
				eq(L % 2, 0, tag .. " whole 2m")
				assert(L >= A, tag .. " shorter than Auto")
				eq(L, math.max(A, gentleFormula(c, D)), tag)
				assert(L == A or grade.maxGrade(p) <= grade.GENTLE_GRADE + 1e-9, tag .. " over 25%")
				eq(grade.lengthOf(p), L, tag .. " the cursor line's length is the built one")
			end
		end
	end
end)

test("gentle: the ramp and the median build it", function()
	local r = script.updateFn(defaultCap(), defaultParams({ constructOpt56 = -1, constructOpt78 = 20, rtr_curvature = 4 }))
	near(r.edgeLists[#r.edgeLists].edges[2][1][1], gentleFormula(4, 20) + 30, 1e-6, "runout end")
	eq(rampGeo.spec(defaultCap(), { constructOpt56 = -1, constructOpt78 = 16, rtr_curvature = 1, rtr_street = 4 }).L, 94, "spec: the table's when longer")
	local s = medianGeo.spec(medianCap, { constructOpt56 = -1, constructOpt78 = 20, rtr_curvature = 3, rtr_street = 3 })
	eq(s.L, math.max(autoLen.lengthFor(3, 3, 20), gentleFormula(3, 20)), "median centre 3")
	eq(medianGeo.spec(medianCap, { constructOpt56 = -1 }).L, math.max(autoLen.lengthFor(8, 3, 16), gentleFormula(3, 16)), "median missing centre")
end)

test("gentle: the placed mark writes the gentle length, so a later rebuild keeps it", function()
	local placed = require "road_tunnel_ramp::/road_tunnel_ramp/placed_mark.lua"
	local RAMP = "road_tunnel_ramp/ramp.con"
	local MEDIAN = "road_tunnel_ramp/median.con"
	local p = { constructOpt56 = -1, constructOpt78 = 20, rtr_curvature = 4, rtr_street = 3 }
	local out = placed.marked(p, RAMP)
	eq(out.constructOpt56, gentleFormula(4, 20), "ramp: frozen")
	eq(p.constructOpt56, -1, "the construction's own params untouched")
	out.rtr_curvature = 1
	eq(rampGeo.spec(defaultCap(), out).L, gentleFormula(4, 20), "rebuild with another curvature: the same length")
	eq(placed.marked({ constructOpt56 = -1, constructOpt78 = 16, rtr_curvature = 1, rtr_street = 4 }, RAMP).constructOpt56, 94, "the table's when longer")
	local m = placed.marked({ constructOpt56 = -1, constructOpt78 = 18, rtr_street = 3 }, MEDIAN)
	eq(m.constructOpt56, math.max(autoLen.lengthFor(3, 3, 18), gentleFormula(3, 18)), "median centre 3")
end)

test("gentle: the cursor line says Auto with its 25% and length, Auto keeps its words", function()
	local m = loadProposal()
	local gentle = m.getProposalStrings(rampProposal(nil, { constructOpt56 = -1, constructOpt78 = 16, rtr_curvature = 3, rtr_street = 3 }), {})[2]
	assert(gentle:find("(Auto, max 25%: 96m)", 1, true), gentle)
	assert(gentle:find("25.0%", 1, true), gentle)
	local auto = m.getProposalStrings(rampProposal(nil, { constructOpt56 = 0, constructOpt78 = 16, rtr_curvature = 3, rtr_street = 3 }), {})[2]
	-- the table's length (62m since 1.4.1 moved this cell off the exact 40%)
	assert(auto:find("(Auto: " .. autoLen.lengthFor(3, 3, 16) .. "m)", 1, true), auto)
	eq(autoLen.lengthFor(3, 3, 16), 62, "street 3, Normal, 16m: 1.4.1's length")
	assert(not auto:find("max", 1, true), auto)
	local num = m.getProposalStrings(rampProposal(nil, { constructOpt56 = 96, constructOpt78 = 16, rtr_curvature = 3, rtr_street = 3 }), {})[2]
	assert(not num:find("Auto", 1, true), num)
	-- the median looks it up for its centre
	local med = m.getProposalStrings(rampProposal("road_tunnel_ramp/median.con", { constructOpt56 = -1, constructOpt78 = 16, rtr_curvature = 1, rtr_street = 3 }), {})[2]
	assert(med:find("(Auto, max 25%: " .. math.max(autoLen.lengthFor(3, 1, 16), gentleFormula(1, 16)) .. "m)", 1, true), med)
end)

test("target: the five labels, the tooltip and the floor line are in all 13 languages; Auto gentle and the curvature shapes are gone", function()
	local f = assert(io.open(root .. "/strings.json")); local s = f:read("*a"); f:close()
	for _, lang in ipairs(LANGS) do
		local block = s:match('\n\t"' .. lang .. '": (%b{})')
		assert(block, lang)
		local function get(k) return block:match('"' .. k .. '"%s*:%s*"(.-)",?\n') end
		assert((get("rtr_grade_target_name") or "") ~= "", lang .. " target name")
		assert((get("rtr_grade_target_tooltip") or "") ~= "", lang .. " target tooltip")
		-- each step is its grade alone (the con's _() result is not edited,
		-- so the label writes it out). The bottom bar shortens the slider's
		-- track by the width of the value beside it, so labels of differing
		-- lengths ("Very gentle (10%)" .. "Normal (20%)") made the knob jump
		-- on every step; the words stay in the tooltip. Very steep is one
		-- short word for the shortest length.
		local tooltip = get("rtr_grade_target_tooltip") or ""
		for i = 1, 4 do
			local label = get("rtr_grade_target_" .. i)
			local pct = string.format("%d%%", math.floor(grade.TARGETS[i] * 100 + 0.5))
			eq(label, pct, lang .. " label " .. i .. " is the grade only")
			assert(tooltip:find(pct, 1, true), lang .. " tooltip names " .. pct)
		end
		local shortest = get("rtr_grade_target_5") or ""
		assert(shortest ~= "", lang .. " label 5")
		-- at most two words: es / fr / it / pt_BR say "shorter" with two, as
		-- one ("Mínima") would read as the least grade beside "Max grade"
		local _, spaces = shortest:gsub(" ", "")
		assert(spaces <= 1 and not shortest:find("[%(%d]") and not shortest:find("（", 1, true), lang .. " label 5 is short: " .. shortest)
		-- characters, not bytes: count the bytes that start one
		local _, chars = shortest:gsub("[^\128-\191]", "")
		assert(chars <= 12, lang .. " label 5 is short: " .. shortest)
		assert(tooltip:find(shortest, 1, true), lang .. " tooltip names " .. shortest)
		local floor = get("rtr_floor_line")
		assert(floor and floor:find("{elevation}", 1, true) and floor:find("{depth}", 1, true), lang .. " floor line slots")
		for _, gone in ipairs({ "rtr_length_auto_gentle", "rtr_grade_auto_gentle", "rtr_curvature_name", "rtr_curvature_tooltip",
			"rtr_curvature_shallow", "rtr_curvature_gentle", "rtr_curvature_normal", "rtr_curvature_steep", "rtr_curvature_very_steep" }) do
			assert(not block:find('"' .. gone .. '"', 1, true), lang .. " still has " .. gone)
		end
	end
	local ja = s:match('\n\t"ja": (%b{})')
	for _, w in ipairs({ "足す", "足し", "置く", "置き", "置い" }) do
		assert(not ja:find(w, 1, true), "ja: no colloquial " .. w)
	end
	eq(ja:match('"rtr_grade_target_3"%s*:%s*"([^"]*)"'), "20%", "ja Normal is the grade only")
	eq(ja:match('"rtr_grade_target_5"%s*:%s*"([^"]*)"'), "最短", "ja Very steep as asked")
	local jaTip = ja:match('"rtr_grade_target_tooltip"%s*:%s*"([^"]*)"')
	assert(jaTip:find("20%（ふつう、初期設定）", 1, true), "ja tooltip keeps the words")
	assert(jaTip:find("最短（非常に急）", 1, true), "ja tooltip names Very steep")
	eq(ja:match('"rtr_floor_line"%s*:%s*"([^"]*)"'), "トンネル底: 標高 {elevation} m（深さ {depth} m）", "ja floor as asked")
end)

test("gentle: without ramp_geometry the grade line takes the formulas (gentle over the 40% one)", function()
	local savedRequire, savedUg = require, ug_require
	require = function() error("not here") end
	ug_require = nil
	local ok, g = pcall(function() return assert(loadfile(root .. "/content/road_tunnel_ramp/grade.lua"))() end)
	require, ug_require = savedRequire, savedUg
	assert(ok, tostring(g))
	eq(g.lengthOf({ constructOpt56 = -1 }), 96, "3/16")
	eq(g.lengthOf({ constructOpt56 = -1, constructOpt78 = 25, rtr_curvature = 5 }), 188, "5/25")
	near(g.maxGrade({ constructOpt56 = -1, constructOpt78 = 16 }), 0.25, 1e-9, "25%")
end)

------------------------------------------------------------------------
-- rtr_runout (1.4): the tunnel stub past the descent's foot, 10-100m in
-- 10m steps, 30m initially and for a ramp placed before the key.
------------------------------------------------------------------------
local function runoutEnd(r) return r.edgeLists[#r.edgeLists].edges[2][1] end

test("runout: the slider runs 10..100 by 10, starts on 30m, menu only, in both cons", function()
	for _, rel in ipairs({ "ramp.con.lua", "median.con.lua" }) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		local prm
		for _, q in ipairs(spec.params) do if q.key == "rtr_runout" then prm = q end end
		assert(prm, rel .. " rtr_runout param")
		eq(rampGeo.RUNOUT_KEY, "rtr_runout", "key")
		eq(prm.uiType, "Slider", rel .. " slider")
		eq(#prm.numbers, 10, rel .. " ten options")
		eq(#prm.values, #prm.numbers, rel .. " a label per number")
		for k = 1, 10 do
			eq(prm.numbers[k], 10 * k, rel .. " option " .. k)
			eq(prm.values[k], (10 * k) .. "m", rel .. " label " .. k)
		end
		eq(prm.numbers[prm.defaultIndex], 30, rel .. " initial 30m")
		eq(prm.numbers[prm.defaultIndex], rampGeo.RUNOUT_DEFAULT, rel .. " initial = the script fallback")
		eq(prm.location, nil, rel .. " not in the bottom bar")
		assert(not prm.postConstructionModifiable, rel .. " not modifiable after placing")
		eq(prm.name, "rtr_runout_name", rel .. " name")
		eq(prm.tooltip, "rtr_runout_tooltip", rel .. " tooltip")
	end
end)

test("runout: spec reads it, clamps it, and keeps 30m without the key", function()
	local cap = defaultCap()
	eq(rampGeo.spec(cap, {}).runout, 30, "missing key (a ramp placed before 1.4)")
	eq(rampGeo.spec(cap, { rtr_runout = 70 }).runout, 70, "a number")
	eq(rampGeo.spec(cap, { rtr_runout = "50" }).runout, 50, "a string number")
	eq(rampGeo.spec(cap, { rtr_runout = 0 }).runout, 10, "below: 10m")
	eq(rampGeo.spec(cap, { rtr_runout = 500 }).runout, 100, "above: 100m")
	eq(rampGeo.spec(cap, { rtr_runout = "x" }).runout, 30, "junk: 30m")
	eq(rampGeo.spec(cap, { rtr_runout = 0 / 0 }).runout, 30, "NaN: 30m")
	-- a spec written without the field (scripts before 1.4) lays 30m
	local s = rampGeo.spec(cap, {})
	s.runout = nil
	eq(rampGeo.layout(s).runoutEnd, s.L + 30, "spec without runout: 30m")
	s.runout = -5
	assert(not pcall(rampGeo.layout, s), "a negative runout is refused")
end)

test("runout: the ramp's stub ends at L + runout at full depth, joined and snapped, for every option", function()
	for _, R in ipairs({ 10, 20, 30, 40, 50, 60, 70, 80, 90, 100 }) do
		for _, L in ipairs({ 40, 100 }) do
			for _, c in ipairs({ 1, 5 }) do
				local tag = string.format("R=%d L=%d c=%d", R, L, c)
				local r = oneBox(script.updateFn(defaultCap(), defaultParams({ constructOpt56 = L, constructOpt78 = 20, rtr_curvature = c, rtr_runout = R })))
				local es = r.edgeLists
				local e = runoutEnd(r)
				near(e[1], L + R, 1e-6, tag .. " end x")
				near(e[3], -20, 1e-6, tag .. " end z")
				local hasOne = false
				for _, sn in ipairs(es[#es].snapNodes) do if sn == 1 then hasOne = true end end
				assert(hasOne, tag .. " the stub's end snaps")
				local stub = 0
				for i = 2, #es do
					local prev, cur = es[i - 1].edges[2][1], es[i].edges[1][1]
					near(cur[1], prev[1], 1e-6, tag .. " edge " .. i .. " x continuity")
					near(cur[3], prev[3], 1e-6, tag .. " edge " .. i .. " z continuity")
					local len = es[i].edges[2][1][1] - cur[1]
					assert(len >= 2 - 1e-6, tag .. " edge " .. i .. " no sliver (" .. len .. ")")
					if cur[1] >= L - 1e-6 then
						assert(len <= 40 + 1e-6, tag .. " stub pieces at most 40m")
						stub = stub + len
					end
				end
				near(stub, R, 1e-6, tag .. " stub length")
			end
		end
	end
end)

test("runout: the cost counts the stub", function()
	local c30 = script.updateFn(defaultCap(), defaultParams({ rtr_runout = 30 })).cost
	local c100 = script.updateFn(defaultCap(), defaultParams({ rtr_runout = 100 })).cost
	local c10 = script.updateFn(defaultCap(), defaultParams({ rtr_runout = 10 })).cost
	eq(c100 - c30, 70 * 300, "70m more")
	eq(c30 - c10, 20 * 300, "20m more")
	eq(script.updateFn(defaultCap(), defaultParams()).cost, c30, "missing key = 30m")
end)

test("runout: the median's stub follows it too", function()
	local base = { constructOpt56 = 60, constructOpt78 = 18 }
	local function stubEnd(extra)
		local q = {}
		for k, v in pairs(base) do q[k] = v end
		for k, v in pairs(extra) do q[k] = v end
		return medianGeo.layout(medianGeo.spec(medianCap, q), q).g.runoutEnd
	end
	eq(stubEnd({}), 60 + 30, "missing key: 30m")
	eq(stubEnd({ rtr_runout = 10 }), 60 + 10, "10m")
	eq(stubEnd({ rtr_runout = 100 }), 60 + 100, "100m")
	-- the whole median builds at both ends of the range
	for _, R in ipairs({ 10, 100 }) do
		local q = { constructOpt56 = 60, constructOpt78 = 18, rtr_runout = R }
		local r = median.updateFn(medianCap, q)
		assert(r and r.edgeLists and #r.edgeLists > 0, "median builds with " .. R .. "m")
		local maxX = -math.huge
		for _, el in ipairs(r.edgeLists) do
			for _, e in ipairs(el.edges) do
				if el.edgeType == "TUNNEL" then maxX = math.max(maxX, e[1][1]) end
			end
		end
		near(maxX, 60 + R, 1e-6, "median tunnel reaches L + " .. R)
	end
end)

------------------------------------------------------------------------
-- 1.4.0: the build menu remembers its settings per save
-- (road_tunnel_ramp/menu_memory.lua, gui/rtr_grade.script.lua,
-- rtr_menu_memory.gs.lua). User: 「設定を保存、かな」「セーブごとに覚える」
------------------------------------------------------------------------
local memory = require "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua"

-- A menu window: defs = { key = { index, numbers, value } }; extra keys in
-- getCurrentParams stand for what the engine adds.
local function fakeWindow(defs, opts)
	opts = opts or {}
	local w = { calls = {} }
	w.getParamByKey = function(k)
		if opts.broken then error("window gone") end
		local d = defs[k]
		if not d then return nil end
		return { index = d.index, param = { numbers = d.numbers }, value = d.value }
	end
	w.changeParam = function(i, v)
		w.calls[#w.calls + 1] = { i, v }
		for _, d in pairs(defs) do if d.index == i then d.value = v end end
		if opts.onChange then opts.onChange() end
	end
	w.getCurrentParams = function()
		local o = { terrainMode = 1 }
		for k, d in pairs(defs) do o[k] = d.value end
		return o
	end
	w.defs = defs
	return w
end
local LENGTHS = { 20, 30, 40, 50, 60, 80, 100, 120, 999 }
-- kind: the construction the windows show, by its marker key ("ramp":
-- rtr_count, "median": rtr_median_entry, "both": the two, as halfway
-- through a switch, when neither kind is shown).
local function rampWindows(kind)
	kind = kind or "ramp"
	local defs = {
		rtr_street = { index = 1, numbers = { 1, 2, 3, 4, 5, 6, 7, 8 }, value = 3 },
		rtr_runout = { index = 2, numbers = { 10, 20, 30, 40, 50, 60, 70, 80, 90, 100 }, value = 30 },
	}
	if kind ~= "median" then defs.rtr_count = { index = 3, numbers = { 1, 2, 3 }, value = 1 } end
	if kind ~= "ramp" then defs.rtr_median_entry = { index = 4, numbers = { 2, 4, 6 }, value = 4 } end
	local side = fakeWindow(defs)
	local bottom = fakeWindow({
		constructOpt56 = { index = 1, numbers = LENGTHS, value = 999 },
		constructOpt78 = { index = 2, numbers = { 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25 }, value = 16 },
	})
	return side, bottom
end
-- The ramp's length and depth keys are constructOpt56 / 78: not rtr_. The
-- memory keeps every key the con declares, so these must be kept too.
local function memStore(initial)
	local st = { data = initial, sets = 0 }
	st.get = function() if st.getFails then error("restricted") end return st.data end
	st.set = function(t) if st.setFails then error("restricted") end st.sets = st.sets + 1; st.data = t end
	return st
end
local function reporter()
	local lines = {}
	return function(key, msg) lines[#lines + 1] = key .. ": " .. tostring(msg) end, lines
end

test("menu memory: with the cons' own layout the marker and saved values are found in the bottom bar too", function()
	-- windows built from the cons, split by location as the game splits them
	-- (40460 construction.tl getNewParamIndices): rtr_count, the ramp's
	-- marker, now sits in the bottom bar
	for rel, kind in pairs({ ["ramp.con.lua"] = "ramp", ["median.con.lua"] = "median" }) do
		local spec = loadData("/content/road_tunnel_ramp/" .. rel)
		local sideDefs, bottomDefs = {}, {}
		for _, prm in ipairs(spec.params) do
			local defs = prm.location == "Toolbar" and bottomDefs or sideDefs
			local n = 0
			for _ in pairs(defs) do n = n + 1 end
			defs[prm.key] = { index = n, numbers = prm.numbers, value = prm.numbers[prm.defaultIndex] }
		end
		local side, bottom = fakeWindow(sideDefs), fakeWindow(bottomDefs)
		assert(memory.showsKind({ side, bottom }, kind), rel .. " marker found")
		memory.reset()
		local saved = { constructOpt56 = 5, rtr_direction = 2, constructOpt78 = 20, rtr_wall = 2 }
		if kind == "ramp" then saved.rtr_count = 3 else saved.rtr_median_side_extend = 12 end
		local st = memStore({ token = "t-" .. kind, v = memory.VERSION, [kind] = saved })
		eq(memory.onAction(kind, { side, bottom }, st), "restored", rel)
		eq(bottom.defs.constructOpt56.value, 5, rel .. " grade target put back in the bottom bar")
		eq(bottom.defs.rtr_direction.value, 2, rel .. " direction put back in the bottom bar")
		eq(bottom.defs.constructOpt78.value, 20, rel .. " depth put back")
		eq(side.defs.rtr_wall.value, 2, rel .. " wall put back in the settings window")
		if kind == "ramp" then
			eq(bottom.defs.rtr_count.value, 3, rel .. " count put back in the bottom bar")
		else
			eq(side.defs.rtr_median_side_extend.value, 12, rel .. " side extension put back in the settings window")
		end
		-- each changeParam went to the window that holds the key, at its index there
		for _, w in ipairs({ side, bottom }) do
			for _, c in ipairs(w.calls) do
				local hit = false
				for _, d in pairs(w.defs) do if d.index == c[1] then hit = true end end
				assert(hit, rel .. " window index " .. tostring(c[1]))
			end
		end
	end
	memory.reset()
end)

test("menu memory: halfway through a switch (one window rebuilt, both markers there) neither kind is read or written", function()
	-- median -> ramp: the bottom bar already has the ramp's rtr_count, the
	-- settings window still the median's keys
	local side = fakeWindow({
		rtr_median_entry = { index = 0, numbers = { 2, 4, 6 }, value = 4 },
		rtr_street = { index = 1, numbers = { 1, 2, 3, 4, 5, 6, 7, 8 }, value = 7 },
	})
	local bottom = fakeWindow({
		constructOpt56 = { index = 0, numbers = { 1, 2, 3, 4, 5 }, value = 3 },
		rtr_count = { index = 1, numbers = { 1, 2, 3 }, value = 1 },
	})
	assert(not memory.showsKind({ side, bottom }, "ramp"), "ramp not yet")
	assert(not memory.showsKind({ side, bottom }, "median"), "median no longer")
	memory.reset()
	local st = memStore({ token = "t-switch", v = memory.VERSION, ramp = { rtr_street = 2 } })
	eq(memory.onAction("ramp", { side, bottom }, st), "waiting", "waits")
	eq(st.sets, 0, "nothing recorded")
	eq(side.defs.rtr_street.value, 7, "the median's street left alone")
	eq(#side.calls + #bottom.calls, 0, "nothing changed")
	-- once the settings window is rebuilt too, the ramp is shown
	side.defs.rtr_median_entry = nil
	assert(memory.showsKind({ side, bottom }, "ramp"), "ramp after the rebuild")
	memory.reset()
end)

test("menu memory: snap goes to the nearest number, the first on a tie; junk gives nil", function()
	eq(memory.snap({ 13, 14, 15 }, 14.4), 14)
	eq(memory.snap({ 13, 14, 15 }, 14.5), 14, "tie: the first")
	eq(memory.snap({ 13, 14, 15 }, 99), 15, "above the range: the last")
	eq(memory.snap({ 13, 14, 15 }, -5), 13, "below: the first")
	eq(memory.snap({ 13, 14, 15 }, "15"), 15, "a string number")
	eq(memory.snap({ 20, 30, 999 }, 998), 999, "Auto stays Auto")
	eq(memory.snap({}, 14), nil, "empty numbers")
	eq(memory.snap(nil, 14), nil, "nil numbers")
	eq(memory.snap({ 13 }, nil), nil, "nil value")
	eq(memory.snap({ 13 }, 0 / 0), nil, "NaN")
	eq(memory.snap({ 13 }, math.huge), nil, "inf")
	eq(memory.snap({ 13 }, "x"), nil, "not a number")
	eq(memory.snap({ "x", 14 }, 1), 14, "unreadable numbers skipped")
end)

test("menu memory: kept keys are the con's own (rtr_ and constructOpt56/78), numbers only", function()
	local p = memory.plainValues({ rtr_a = 1, rtr_b = "2", rtr_c = "x", constructOpt56 = 40, constructOpt78 = "16",
		constructOpt12 = 3, terrainMode = 3, [1] = 5, rtr_d = 0 / 0 })
	eq(p.rtr_a, 1); eq(p.rtr_b, 2); eq(p.rtr_c, nil); eq(p.rtr_d, nil)
	eq(p.constructOpt56, 40); eq(p.constructOpt78, 16)
	eq(p.constructOpt12, nil, "other bottom-bar keys are not ours")
	eq(p.terrainMode, nil); eq(p[1], nil)
	eq(next(memory.plainValues(nil)), nil, "nil")
	eq(next(memory.plainValues("x")), nil, "not a table")
	-- both cons declare only keys the memory keeps
	for _, file in ipairs({ "ramp.con.lua", "median.con.lua" }) do
		local f = assert(io.open(root .. "/content/road_tunnel_ramp/" .. file)); local src = f:read("*a"); f:close()
		for key in src:gmatch('key = "([^"]+)"') do
			eq(memory.isOwnKey(key), true, file .. ": " .. key .. " kept")
		end
	end
	eq(memory.isOwnKey(rampGeo.LENGTH_KEY), true, "length key kept")
	eq(memory.isOwnKey(rampGeo.DEPTH_KEY), true, "depth key kept")
	eq(memory.isOwnKey(rampGeo.RUNOUT_KEY), true, "runout key kept")
end)

test("menu memory: a new game records the menu and writes once; nothing changed, nothing written", function()
	memory.reset()
	local side, bottom = rampWindows()
	local st = memStore(nil)
	local rep, lines = reporter()
	eq(memory.onAction("ramp", { side, bottom }, st, rep), "recorded")
	eq(st.sets, 1)
	eq(st.data.ramp.constructOpt56, 999, "Auto recorded")
	eq(st.data.ramp.constructOpt78, 16); eq(st.data.ramp.rtr_runout, 30); eq(st.data.ramp.rtr_street, 3)
	eq(st.data.ramp.terrainMode, nil, "engine keys left out")
	eq(st.data.median, nil, "the median is apart")
	eq(type(st.data.token), "string"); eq(st.data.v, memory.VERSION)
	eq(memory.onAction("ramp", { side, bottom }, st, rep), "same")
	eq(st.sets, 1, "no write without a change")
	side.defs.rtr_runout.value = 80
	eq(memory.onAction("ramp", { side, bottom }, st, rep), "recorded")
	eq(st.sets, 2); eq(st.data.ramp.rtr_runout, 80)
	eq(#side.calls + #bottom.calls, 0, "nothing put back in a new game")
	eq(#lines, 0, tostring(lines[1]))
end)

test("menu memory: a loaded save puts its values back once, snapped, in the window that has the key", function()
	memory.reset()
	local side, bottom = rampWindows()
	local st = memStore({ token = "older-session", v = memory.VERSION,
		ramp = { constructOpt56 = 47, constructOpt78 = 25, rtr_runout = "60", rtr_count = 2, rtr_street = 3, rtr_gone = 4, rtr_bad = "x" },
		median = { rtr_runout = 100 } })
	local rep, lines = reporter()
	eq(memory.onAction("ramp", { side, bottom }, st, rep), "restored")
	eq(bottom.defs.constructOpt56.value, 50, "47 snaps to 50")
	eq(bottom.defs.constructOpt78.value, 25)
	eq(side.defs.rtr_runout.value, 60, "a string from the save data")
	eq(side.defs.rtr_count.value, 2)
	eq(#side.calls, 2, "rtr_street already 3: not changed")
	eq(#bottom.calls, 2)
	eq(bottom.calls[1][1], 1); eq(bottom.calls[1][2], 50, "changeParam gets the index and the number")
	eq(st.data.ramp.constructOpt56, 50, "recorded after the restore")
	eq(st.data.ramp.rtr_gone, nil, "a key no window has is dropped")
	eq(st.data.median.rtr_runout, 100, "the median's values stay")
	eq(st.data.diag.ramp, "restored 5 of 6, changed 4", "rtr_gone: in no window")
	assert(st.data.token ~= "older-session", "this state's token")
	-- the same save, later: not put back again
	side.defs.rtr_runout.value = 10
	eq(memory.onAction("ramp", { side, bottom }, st, rep), "recorded")
	eq(side.defs.rtr_runout.value, 10, "the player's change stays")
	eq(#lines, 0, tostring(lines[1]))
end)

test("menu memory: ramp and median are kept apart; each is put back the first time it is chosen", function()
	memory.reset()
	local st = memStore({ token = "t0", ramp = { rtr_runout = 70 }, median = { rtr_runout = 20 } })
	local side, bottom = rampWindows()
	eq(memory.onAction("ramp", { side, bottom }, st), "restored")
	eq(side.defs.rtr_runout.value, 70)
	local mside, mbottom = rampWindows("median")
	eq(memory.onAction("median", { mside, mbottom }, st), "restored", "median after the token changed")
	eq(mside.defs.rtr_runout.value, 20)
	eq(st.data.ramp.rtr_runout, 70); eq(st.data.median.rtr_runout, 20)
	eq(memory.onAction("median", { mside, mbottom }, st), "same")
end)

test("menu memory: waits while the windows still show another construction, then gives up", function()
	memory.reset()
	local st = memStore({ token = "t0", ramp = { rtr_runout = 70 } })
	local empty = fakeWindow({})
	for i = 1, memory.RESTORE_TRIES - 1 do
		eq(memory.onAction("ramp", { empty }, st), "waiting", "try " .. i)
	end
	eq(st.sets, 0, "nothing written while waiting")
	-- the windows catch up: put back
	local side, bottom = rampWindows()
	eq(memory.onAction("ramp", { side, bottom }, st), "restored")
	eq(side.defs.rtr_runout.value, 70)
	-- never catching up: gives up, records, one line
	memory.reset()
	local st2 = memStore({ token = "t0", ramp = { rtr_runout = 70 } })
	local rep, lines = reporter()
	local res
	for _ = 1, memory.RESTORE_TRIES do res = memory.onAction("ramp", { fakeWindow({ rtr_count = { index = 2, numbers = { 1 }, value = 1 }, rtr_x = { index = 1, numbers = { 1 }, value = 1 } }) }, st2, rep) end
	eq(res, "gaveup")
	eq(st2.data.ramp.rtr_x, 1, "the menu as it is")
	eq(#lines, 1, "one line")
end)

test("menu memory: windows still showing the other construction are neither put back nor recorded", function()
	-- a loaded save: the median chosen while the windows still show the ramp
	memory.reset()
	local st = memStore({ token = "t0", v = memory.VERSION, ramp = { rtr_runout = 70 }, median = { rtr_runout = 20, constructOpt56 = 40 } })
	local side, bottom = rampWindows("ramp")
	local rep, lines = reporter()
	eq(memory.onAction("median", { side, bottom }, st, rep), "waiting")
	eq(#side.calls + #bottom.calls, 0, "the ramp's windows get none of the median's values")
	eq(st.sets, 0, "the ramp's menu is not written as the median's")
	-- the windows catch up: the median's values go back
	local mside, mbottom = rampWindows("median")
	eq(memory.onAction("median", { mside, mbottom }, st, rep), "restored")
	eq(mside.defs.rtr_runout.value, 20); eq(mbottom.defs.constructOpt56.value, 40)
	-- back to the ramp while the windows still show the median: nothing
	-- recorded under ramp (it would take the median's values)
	eq(memory.onAction("ramp", { mside, mbottom }, st, rep), "waiting")
	eq(st.data.ramp.rtr_runout, 70, "the ramp's values stay")
	eq(#lines, 0, tostring(lines[1]))
	-- a new game: no record either while the other one shows
	memory.reset()
	local fresh = memStore(nil)
	eq(memory.onAction("ramp", { rampWindows("median") }, fresh, rep), "waiting")
	eq(fresh.sets, 0)
	-- the marker never showing: one line at RESTORE_TRIES, still nothing written
	memory.reset()
	local rep2, lines2 = reporter()
	for _ = 1, memory.RESTORE_TRIES + 5 do memory.onAction("median", { fakeWindow({ rtr_runout = { index = 1, numbers = { 30 }, value = 30 } }) }, fresh, rep2) end
	eq(#lines2, 1, "one line")
	assert(lines2[1]:find("rtr_median_entry", 1, true), lines2[1])
	eq(fresh.sets, 0)
	-- the markers are declared by their own con only
	for kind, marker in pairs(memory.MARKERS) do
		for _, other in ipairs({ "ramp", "median" }) do
			local f = assert(io.open(root .. "/content/road_tunnel_ramp/" .. other .. ".con.lua")); local src = f:read("*a"); f:close()
			eq(src:find('key = "' .. marker .. '"', 1, true) ~= nil, other == kind, other .. ".con declares " .. marker)
		end
	end
end)

test("menu memory: a menu remembered before 1.5 puts its length under rtr_ramp_length; the target starts on its initial step", function()
	-- v 1 (1.4): constructOpt56 was the length; 1.5 made it the grade target
	local d = memory.plainData({ token = "old", v = 1,
		ramp = { constructOpt56 = 60, constructOpt78 = 20, rtr_curvature = 2 },
		median = { constructOpt56 = -1 } })
	eq(d.ramp.rtr_ramp_length, 60, "the length moves")
	eq(d.ramp.constructOpt56, nil, "not snapped onto a target")
	eq(d.ramp.constructOpt78, 20, "depth stays")
	eq(d.median.rtr_ramp_length, -1, "Auto gentle moves too (snaps to Auto on the slider)")
	eq(memory.snap({ 40, 42, 100, 0 }, -1), 0, "-1 is nearest Auto")
	-- no version at all reads as before 1.5
	eq(memory.plainData({ ramp = { constructOpt56 = 0 } }).ramp.rtr_ramp_length, 0, "Auto, no v")
	-- a length already under the new key wins
	eq(memory.plainData({ v = 1, ramp = { constructOpt56 = 60, rtr_ramp_length = 44 } }).ramp.rtr_ramp_length, 44, "new key kept")
	-- 1.5's own data is read as it is
	local now = memory.plainData({ v = memory.VERSION, ramp = { constructOpt56 = 4, rtr_ramp_length = 0 } })
	eq(now.ramp.constructOpt56, 4, "target kept"); eq(now.ramp.rtr_ramp_length, 0, "Auto kept")
	-- empty, nil and junk
	eq(next(memory.plainData({ v = 1, ramp = {} }).ramp), nil, "empty")
	eq(next(memory.plainData(nil)), nil, "nil")
	eq(memory.plainData({ v = "x", ramp = { constructOpt56 = "y" } }).ramp.rtr_ramp_length, nil, "junk dropped")
	-- end to end: the old save's length goes into the length slider, the
	-- target slider keeps its initial step, and the save is rewritten as v 2
	memory.reset()
	local side = fakeWindow({
		rtr_count = { index = 1, numbers = { 1, 2, 3 }, value = 1 },
		rtr_ramp_length = { index = 2, numbers = { 40, 60, 100, 0 }, value = 0 },
	})
	local bottom = fakeWindow({
		constructOpt56 = { index = 1, numbers = { 1, 2, 3, 4, 5 }, value = 3 },
		constructOpt78 = { index = 2, numbers = { 13, 16, 20, 25 }, value = 16 },
	})
	local st = memStore({ token = "old", v = 1, ramp = { constructOpt56 = 60, constructOpt78 = 20 } })
	eq(memory.onAction("ramp", { side, bottom }, st), "restored")
	eq(side.defs.rtr_ramp_length.value, 60, "length restored")
	eq(bottom.defs.constructOpt56.value, 3, "target on its initial step")
	eq(bottom.defs.constructOpt78.value, 20, "depth restored")
	eq(st.data.v, memory.VERSION, "rewritten in 1.5's layout")
	eq(st.data.ramp.constructOpt56, 3); eq(st.data.ramp.rtr_ramp_length, 60)
end)

test("menu memory: another save loaded later puts its values back; back to the first save too", function()
	memory.reset()
	local side, bottom = rampWindows()
	local saveA = memStore({ token = "a", ramp = { rtr_runout = 70 } })
	eq(memory.onAction("ramp", { side, bottom }, saveA), "restored")
	local tokenA = saveA.data.token
	local saveB = memStore({ token = "b", ramp = { rtr_runout = 20 } })
	eq(memory.onAction("ramp", { side, bottom }, saveB), "restored")
	eq(side.defs.rtr_runout.value, 20)
	-- save A as saved after its restore (it carries this state's old token)
	local saveA2 = memStore({ token = tokenA, ramp = { rtr_runout = 70 } })
	eq(memory.onAction("ramp", { side, bottom }, saveA2), "restored")
	eq(side.defs.rtr_runout.value, 70)
	-- a new game after a save: the menu stays as it is and is recorded
	eq(memory.onAction("ramp", { side, bottom }, memStore({})), "recorded")
	eq(side.defs.rtr_runout.value, 70)
end)

test("menu memory: failures are pcall'd, logged once each, and never throw", function()
	memory.reset()
	local side, bottom = rampWindows()
	local st = memStore(nil)
	st.getFails = true
	local rep, lines = reporter()
	eq(memory.onAction("ramp", { side, bottom }, st, rep), "fail:get")
	st.getFails, st.setFails = false, true
	eq(memory.onAction("ramp", { side, bottom }, st, rep), "fail:set")
	eq(#lines, 2, "one line each")
	-- a broken window: nothing put back, no throw
	memory.reset()
	local st2 = memStore({ token = "t", ramp = { rtr_runout = 70 } })
	local broken = fakeWindow({}, { broken = true })
	eq(memory.onAction("ramp", { broken }, st2), "waiting")
	-- unknown kind, no windows, no store
	eq(memory.onAction("bridge", { side }, st2), "skip")
	eq(memory.onAction("ramp", {}, st2), "skip")
	eq(memory.onAction("ramp", nil, st2), "skip")
	eq(memory.onAction("ramp", { side }, nil), "skip")
	-- save data of another shape
	memory.reset()
	local st3 = memStore({ token = 5, ramp = "x", diag = "y" })
	eq(memory.onAction("ramp", { side, bottom }, st3), "recorded")
	eq(st3.data.ramp.rtr_runout, side.defs.rtr_runout.value)
end)

test("menu memory: changeParam that makes the action again inside the restore does not re-enter", function()
	memory.reset()
	local st = memStore({ token = "t", ramp = { rtr_runout = 70, rtr_count = 3 } })
	local inner = {}
	local side
	side = fakeWindow({
		rtr_runout = { index = 1, numbers = { 10, 70 }, value = 10 },
		-- rtr_count is both the ramp's marker and a saved key
		rtr_count = { index = 2, numbers = { 1, 2, 3 }, value = 1 },
	}, { onChange = function() inner[#inner + 1] = memory.onAction("ramp", { side }, st) end })
	eq(memory.onAction("ramp", { side }, st), "restored")
	eq(#inner, 2); eq(inner[1], "busy"); eq(inner[2], "busy")
	eq(side.defs.rtr_runout.value, 70); eq(side.defs.rtr_count.value, 3)
	eq(memory.state.busy, false, "busy cleared")
end)

test("menu memory: the GUI hook passes getActionParams' 5th and 8th arguments as the two windows", function()
	local holder = {}
	local logs = {}
	local cru = { getActionParams = function() return { constructionActionParams = holder.action } end }
	local saved = { ["road_tunnel_ramp.menu"] = { token = "old", median = { rtr_runout = 90, constructOpt78 = 20 } } }
	local api = fakeApi(function() return 100 end)
	api.gui = { game = {
		getGuiSaveData = function(k) return saved[k] end,
		setGuiSaveData = function(k, t) saved[k] = t end,
	} }
	local env
	env = setmetatable({
		ug_require = function(name)
			if name == REACT_NAME then return env.fakeReact end
			return cru
		end,
		fakeReact = newFakeReact(),
		require = function(name)
			if name == "road_tunnel_ramp::/gui/rtr_proposal.script.lua" then
				local c = assert(loadfile(PROPOSAL_FILE))
				setfenv(c, env)
				return c()
			end
			if name == "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua" then
				local c = assert(loadfile(root .. "/content/road_tunnel_ramp/menu_memory.lua"))
				setfenv(c, env)
				return c()
			end
			if name == GROUND_AUTO_NAME then
				-- kept where a test can read it (rawset: some envs refuse globals)
				rawset(env, "groundAutoLoaded", freshGroundAuto(env))
				return rawget(env, "groundAutoLoaded")
			end
			assert(name == "road_tunnel_ramp::/road_tunnel_ramp/grade.lua", "unexpected require " .. name)
			return grade
		end,
		debugPrint = function(m) keepNonDiag(logs, m) end,
		_ = function(k) return k end,
		api = api,
	}, { __index = function(_, k) if k ~= "data" then return _G[k] end end, __newindex = function(t, k, v)
		if k ~= "data" then error("global assignment: " .. tostring(k), 2) end
		rawset(t, k, v)
	end })
	rawset(env, "_G", env)
	local chunk = assert(loadfile(root .. "/content/gui/rtr_grade.script.lua"))
	setfenv(chunk, env)
	chunk()
	env.data().prepare({})
	local side, bottom = rampWindows("median")
	-- as construction.tl hands them: refParams:get() (a wrap with getApi)
	-- and the ref refBottomParams (get():getApi())
	local sideWrap = { getApi = function() return side end }
	local bottomRef = { get = function() return { getApi = function() return bottom end } end }
	local function action(con)
		return { getProposalStringsFn = function() return {} end,
			constructionBuilder = { constructions = { con }, params = RAMP_PARAMS } }
	end
	holder.action = action("road_tunnel_ramp/median.con")
	cru.getActionParams("def", {}, "repo", false, sideWrap, nil, nil, bottomRef, false)
	eq(side.defs.rtr_runout.value, 90, "side window put back")
	eq(bottom.defs.constructOpt78.value, 20, "bottom bar put back")
	eq(saved["road_tunnel_ramp.menu"].median.rtr_runout, 90)
	eq(saved["road_tunnel_ramp.menu"].median.constructOpt56, 999, "the bottom bar recorded")
	eq(saved["road_tunnel_ramp.menu"].ramp, nil, "the ramp left alone")
	-- another construction: the memory is not touched
	holder.action = action("station/rail/modular.con")
	side.defs.rtr_runout.value = 10
	cru.getActionParams("def", {}, "repo", false, sideWrap, nil, nil, bottomRef, false)
	eq(saved["road_tunnel_ramp.menu"].median.rtr_runout, 90, "other constructions do not touch the memory")
	-- the ramp: the windows now show it (its marker in, the median's out),
	-- and it is recorded on its own key
	side.defs.rtr_median_entry = nil
	side.defs.rtr_count = { index = 3, numbers = { 1, 2, 3 }, value = 1 }
	holder.action = action("road_tunnel_ramp/ramp.con")
	cru.getActionParams("def", {}, "repo", false, sideWrap, nil, nil, bottomRef, false)
	eq(saved["road_tunnel_ramp.menu"].ramp.rtr_runout, 10)
	eq(saved["road_tunnel_ramp.menu"].median.rtr_runout, 90)
	eq(#logs, 0, tostring(logs[1]))
	-- no api.gui (a restricted state): one line, the action still comes back
	api.gui = nil
	side.defs.rtr_runout.value = 40
	for _ = 1, 3 do
		local res = cru.getActionParams("def", {}, "repo", false, sideWrap, nil, nil, bottomRef, false)
		eq(res.constructionActionParams, holder.action, "action returned")
	end
	eq(#logs, 1, "one memory line")
	assert(logs[1]:find("menu memory", 1, true), logs[1])
end)

test("menu memory: the guiUpdate read port copies the save data every 30 frames", function()
	local gs = assert(loadfile(root .. "/content/rtr_menu_memory.gs.lua"))
	local genv = setmetatable({}, { __index = _G })
	setfenv(gs, genv); gs()
	eq(genv.data().guiUpdateScript.fileName, "rtr_menu_memory.script@guiUpdate")
	assert(io.open(root .. "/content/rtr_menu_memory.script.lua"), "the named script exists")
	local saved = { token = "t", ramp = { rtr_runout = 40, junk = 1 } }
	local mod
	local env
	env = setmetatable({
		require = function(name)
			-- the ground Auto's read port has a test of its own
			if name == GROUND_AUTO_NAME then return freshGroundAuto(env) end
			eq(name, "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua")
			if not mod then
				local c = assert(loadfile(root .. "/content/road_tunnel_ramp/menu_memory.lua"))
				setfenv(c, env)
				mod = c()
			end
			return mod
		end,
		api = { gui = { game = { getGuiSaveData = function(k)
			if k == groundAuto.SAVE_KEY then return nil end
			eq(k, "road_tunnel_ramp.menu"); return saved
		end } } },
	}, { __index = _G })
	local c = assert(loadfile(root .. "/content/rtr_menu_memory.script.lua"))
	setfenv(c, env); c()
	local script = env.data()
	for _ = 1, 29 do script.guiUpdate() end
	eq(mod and mod.mirror, nil, "not yet")
	script.guiUpdate()
	eq(mod.mirror.ramp.rtr_runout, 40)
	eq(mod.mirror.ramp.junk, nil)
	eq(mod.mirrorReads, 1)
	saved = nil
	for _ = 1, 30 do script.guiUpdate() end
	eq(next(mod.mirror), nil, "no save data: an empty mirror")
end)

------------------------------------------------------------------------
-- The ground slopes' Auto (road_tunnel_ramp/ground_auto.lua): the
-- encoding, the GUI step, the read port, and where they meet the rest
------------------------------------------------------------------------
do
	local ga = groundAuto
	-- a plane in world coordinates: z = 50 + ax * x + ay * y
	local function plane(ax, ay) return function(x, y) return 50 + ax * x + ay * y end end
	-- along / across (%) a ramp turned by angle reads on that plane
	local function planeSlopes(ax, ay, angle)
		local c, s = math.cos(angle), math.sin(angle)
		return (ax * c + ay * s) * 100, -(-ax * s + ay * c) * 100
	end
	-- A menu window holding the ground keys (and more), as getParamByKey
	-- gives them; opts.keep false: changeParam does not keep the value (the
	-- menu snapping it back), opts.fails: changeParam throws.
	local function groundWindow(along, across, opts)
		opts = opts or {}
		local defs = {
			rtr_ground_along = { index = 7, value = along },
			rtr_ground_across = { index = 8, value = across },
		}
		local w = { calls = {}, defs = defs }
		w.getParamByKey = function(k)
			local d = defs[k]
			if not d then return nil end
			return { index = d.index, value = d.value }
		end
		w.changeParam = function(i, v)
			if opts.fails then error("menu gone") end
			w.calls[#w.calls + 1] = { i, v }
			if opts.keep == false then return end
			for _, d in pairs(defs) do if d.index == i then d.value = v end end
		end
		return w
	end
	-- What the GUI hands the step: the proposal measured by
	-- rtr_proposal.script.lua's measureGround (the same code as the ground
	-- line), in the shape ground_auto.observe keeps. over: params, the
	-- proposal's origin (x, y) and angle, heightAt, or a whole proposal.
	local function measured(over)
		local o = {
			params = { constructOpt56 = 60, constructOpt78 = 16 },
			x = 100, y = 200, angle = 0,
			heightAt = plane(0.05, -0.03),
		}
		for k, v in pairs(over or {}) do o[k] = v end
		local m = loadProposal({ api = fakeApi(o.heightAt), silent = true })
		local prop = o.proposal or fakeProposal(o.x, o.y, o.angle)
		local along, b, where = m.measureGround({ constructions = { "road_tunnel_ramp/ramp.con" }, params = o.params }, prop)
		local w = where or {}
		return {
			along = along, across = along and b or nil,
			reason = (along == nil) and tostring(b) or nil,
			x = w.x, y = w.y, angle = w.angle,
		}
	end
	local function emptyProposal()
		return { toAdd_native = { size = function() return 0 end, at = function() error("empty") end } }
	end
	-- over.ground: the measurement as given (false: none yet); otherwise
	-- measured(over)
	local function ctx(apis, over)
		local g
		if over and over.ground ~= nil then
			g = over.ground or nil
		else
			g = measured(over)
		end
		return { apis = apis, ground = g }
	end

	test("ground auto: encode, decode and slopeOf at the edges", function()
		eq(ga.encode(3.7), 1003.7, "a slope")
		eq(ga.encode(-4), 996, "a negative slope")
		eq(ga.encode(3.74), 1003.7, "0.1 steps")
		eq(ga.encode(3.76), 1003.8, "rounded")
		eq(ga.encode(-0.04), 1000, "near level is level")
		eq(ga.encode(55), 1020, "clamped up")
		eq(ga.encode(-1e9), 980, "clamped down")
		for _, bad in ipairs({ nil, "x", 0 / 0, math.huge, -math.huge, {} }) do
			eq(ga.encode(bad), ga.AUTO, "not a slope: " .. tostring(bad))
		end
		eq(ga.decode(1003.7), 3.7, "decoded to the same number as a typed 3.7")
		eq(ga.decode(1000), 0, "unmeasured Auto = level")
		eq(ga.decode(1030), 20, "past +20 clamped")
		eq(ga.decode(510), -20, "the band's low end clamped")
		eq(ga.decode("1002"), 2, "a number as a string")
		for _, notAuto in ipairs({ nil, 0, 20, 300, 499.9, -1000, "x", 0 / 0, math.huge, {} }) do
			eq(ga.decode(notAuto), nil, "not Auto: " .. tostring(notAuto))
			eq(ga.isAuto(notAuto), false, "isAuto " .. tostring(notAuto))
		end
		-- slopeOf: what updateFn builds with
		eq(ga.slopeOf({ rtr_ground_along = 300 }, "rtr_ground_along"), 20, "a manual 300 stays +20")
		eq(ga.slopeOf({ rtr_ground_along = -7 }, "rtr_ground_along"), -7, "manual")
		eq(ga.slopeOf({}, "rtr_ground_along"), 0, "missing")
		eq(ga.slopeOf(nil, "rtr_ground_along"), 0, "no params")
		eq(ga.slopeOf({ rtr_ground_along = 0 / 0 }, "rtr_ground_along"), 0, "NaN")
		eq(ga.slopeOf({ rtr_ground_along = math.huge }, "rtr_ground_along"), 0, "inf")
		eq(ga.anyAuto({ rtr_ground_across = 1000 }), true, "one key on Auto")
		eq(ga.anyAuto({ rtr_ground_along = 3, rtr_ground_across = -3 }), false, "both manual")
		eq(ga.anyAuto(nil), false, "nil")
		eq(ga.anyAuto({}), false, "empty")
	end)

	test("ground auto: the ramp and the median build a measured Auto as the same slope entered by hand", function()
		local cap = defaultCap()
		local cases = {
			{ { rtr_ground_along = 1003.7, rtr_ground_across = 996 }, { rtr_ground_along = 3.7, rtr_ground_across = -4 } },
			{ { rtr_ground_along = 1000, rtr_ground_across = 1000 }, { rtr_ground_along = 0, rtr_ground_across = 0 } },
			{ { rtr_ground_along = 1040, rtr_ground_across = 970 }, { rtr_ground_along = 20, rtr_ground_across = -20 } },
		}
		for i, case in ipairs(cases) do
			deepEq(script.updateFn(cap, defaultParams(case[1])), script.updateFn(cap, defaultParams(case[2])), "ramp case " .. i)
			local ok, why = sameValue(median.updateFn(medianCap, case[1]), median.updateFn(medianCap, case[2]), "median case " .. i)
			assert(ok, why)
		end
		-- and a measured slope does change the build (not read as level)
		local level = script.updateFn(cap, defaultParams({ rtr_ground_along = 1000 }))
		local sloped = script.updateFn(cap, defaultParams({ rtr_ground_along = 1006 }))
		assert(not sameValue(level, sloped), "a measured slope is built")
	end)

	test("ground auto: step sends the slopes measured from the proposal's transf as AUTO + slope", function()
		ga.reset()
		for _, angle in ipairs({ 0, 0.7, -2.1, math.pi }) do
			ga.reset()
			local w = groundWindow(1000, 1000)
			local rec = ga.step(ctx({ w }, { angle = angle }))
			local wantAlong, wantAcross = planeSlopes(0.05, -0.03, angle)
			near(rec.along, wantAlong, 1e-6, "along at " .. angle)
			near(rec.across, wantAcross, 1e-6, "across at " .. angle)
			eq(rec.x, 100); eq(rec.y, 200); eq(rec.auto, 2)
			near(rec.angle, math.atan2(math.sin(angle), math.cos(angle)), 1e-9, "the proposal's heading")
			eq(rec.src, "proposal")
			eq(rec.sent, 2, "both keys sent at " .. angle)
			eq(w.defs.rtr_ground_along.value, ga.encode(wantAlong), "along written")
			eq(w.defs.rtr_ground_across.value, ga.encode(wantAcross), "across written")
			eq(rec.reason, nil)
			-- the same ground again: nothing sent
			local again = ga.step(ctx({ w }, { angle = angle }))
			eq(again.sent, 0, "no resend for the same value")
			eq(#w.calls, 2)
		end
	end)

	test("ground auto: step agrees with the ground line the proposal shows at the same spot", function()
		ga.reset()
		local h = plane(0.04, 0.02)
		local api = fakeApi(h)
		for _, angle in ipairs({ 0, 1.1, -0.6 }) do
			ga.reset()
			local params = { constructOpt56 = 40, constructOpt78 = 16, rtr_curvature = 3 }
			local w = groundWindow(1000, 1000)
			local rec = ga.step(ctx({ w }, { params = params, angle = angle, heightAt = h, x = 30, y = -40 }))
			local cru = loadGradeHook({ "road_tunnel_ramp/ramp.con" }, params, api)
			local lines = cru.getActionParams().constructionActionParams.getProposalStringsFn(fakeProposal(30, -40, angle), {})
			eq(lines[3], grade.formatGroundLine("地面の勾配: 縦断 {along}、横断 {across}", rec.along, rec.across), "angle " .. angle)
		end
	end)

	test("ground auto: step sends nothing and says why (not auto, none yet, no proposal, bad transf, no height)", function()
		ga.reset()
		-- both keys manual
		local w = groundWindow(3, -2)
		local rec = ga.step(ctx({ w }))
		eq(rec.reason, "not auto"); eq(#w.calls, 0)
		-- no windows at all / empty / nil
		eq(ga.step(ctx({})).reason, "not auto", "empty apis")
		eq(ga.step(ctx(nil)).reason, "not auto", "nil apis")
		-- a window that throws
		eq(ga.step(ctx({ { getParamByKey = function() error("gone") end } })).reason, "not auto", "broken window")
		w = groundWindow(1000, 1000)
		-- no proposal measured yet (the tool just opened)
		rec = ga.step(ctx({ w }, { ground = false }))
		eq(rec.reason, "no measurement: none yet"); eq(rec.src, nil)
		-- nothing to place (the cursor off the map): an empty proposal
		eq(ga.step(ctx({ w }, { proposal = emptyProposal() })).reason, "no measurement: no proposal")
		-- a transf that is missing, nil or not a number
		local noTransf = { toAdd_native = { size = function() return 1 end, at = function() return {} end } }
		eq(ga.step(ctx({ w }, { proposal = noTransf })).reason, "no measurement: notransf", "nil transf")
		local throws = { toAdd_native = { size = function() return 1 end, at = function() error("restricted") end } }
		eq(ga.step(ctx({ w }, { proposal = throws })).reason, "no measurement: notransf", "at throws")
		for _, i in ipairs({ 1, 2, 5, 6, 13, 14 }) do
			for _, bad in ipairs({ 0 / 0, "1", false }) do
				local p = fakeProposal(100, 200, 0)
				local t = p.toAdd_native.at(nil, 1).transf
				t[i] = bad
				eq(ga.step(ctx({ w }, { proposal = p })).reason, "no measurement: badtransf: " .. i,
					"transf[" .. i .. "] = " .. tostring(bad))
			end
		end
		-- heights
		eq(ga.step(ctx({ w }, { heightAt = function() return nil end })).reason, "no measurement: no fit", "nil height")
		eq(ga.step(ctx({ w }, { heightAt = function() return 0 / 0 end })).reason, "no measurement: no fit", "NaN height")
		rec = ga.step(ctx({ w }, { heightAt = function() error("terrain") end }))
		assert(rec.reason:find("^no measurement: height failed: "), rec.reason)
		eq(rec.x, 100, "where the failed measurement was"); eq(rec.src, "proposal")
		-- a measurement that is not finite
		eq(ga.step(ctx({ w }, { ground = { along = 0 / 0, across = 1 } })).reason, "height unreadable")
		eq(ga.step(ctx({ w }, { ground = { along = 1, across = math.huge } })).reason, "height unreadable")
		eq(#w.calls, 0, "nothing sent in any of these")
		eq(w.defs.rtr_ground_along.value, 1000, "Auto stays unmeasured: level")
	end)

	test("ground auto: only the key on Auto is sent; extreme ground is clamped to +-20%", function()
		ga.reset()
		local w = groundWindow(5, 1000)
		local rec = ga.step(ctx({ w }, { heightAt = plane(0.9, -0.6) }))
		eq(rec.auto, 1)
		eq(#w.calls, 1, "only across")
		eq(w.calls[1][1], 8)
		eq(w.defs.rtr_ground_along.value, 5, "the manual key untouched")
		eq(w.defs.rtr_ground_across.value, 1020, "60% ground is sent as +20%")
		eq(rec.sentAcross, 1020); eq(rec.sentAlong, nil)
		-- the second window holds the keys when the first does not
		ga.reset()
		local empty = { getParamByKey = function() return nil end }
		local w2 = groundWindow(1000, 1000)
		eq(ga.step(ctx({ empty, w2 })).sent, 2, "found in the second window")
	end)

	test("ground auto: a menu that does not keep the value is sent to 3 times, then left", function()
		ga.reset()
		local w = groundWindow(1000, 1000, { keep = false })
		local last
		for _ = 1, 6 do last = ga.step(ctx({ w })) end
		eq(#w.calls, 2 * ga.MAX_RESENDS, "3 sends a key")
		assert(last.reason:find("^not kept: "), tostring(last.reason))
		-- a hand-picked slope resets it: back on Auto, sent again
		w.defs.rtr_ground_along.value = 4
		w.defs.rtr_ground_across.value = 4
		ga.step(ctx({ w }))
		w.defs.rtr_ground_along.value = 1000
		w.defs.rtr_ground_across.value = 1000
		ga.step(ctx({ w }))
		eq(#w.calls, 2 * ga.MAX_RESENDS + 2, "sent again after a manual pick")
		-- given up, new ground does not start it again (only a manual pick does)
		ga.reset()
		local w2 = groundWindow(1000, 1000, { keep = false })
		for _ = 1, 4 do ga.step(ctx({ w2 })) end
		eq(#w2.calls, 6)
		local r2 = ga.step(ctx({ w2 }, { heightAt = plane(0.01, 0.01) }))
		eq(#w2.calls, 6, "another slope after giving up: still left")
		assert(r2.reason:find("^not kept: rtr_ground_%a+ read back 1000 after 3 sends of 10"), tostring(r2.reason))
		-- level ground (the target is what the menu holds) does not reset it either
		r2 = ga.step(ctx({ w2 }, { heightAt = plane(0, 0) }))
		eq(#w2.calls, 6, "level ground after giving up: still left")
	end)

	test("ground auto: a moving cursor (a new target each step) still ends in not kept", function()
		-- the review's case: the misses were counted only while the target
		-- stayed the same, so a cursor that never rests sent forever
		ga.reset()
		local w = groundWindow(1000, 1000, { keep = false })
		local last
		for i = 1, 8 do last = ga.step(ctx({ w }, { heightAt = plane(0.01 * i, -0.005 * i) })) end
		eq(#w.calls, 2 * ga.MAX_RESENDS, "3 sends a key, whatever the targets")
		assert(last.reason:find("^not kept: "), tostring(last.reason))
		eq(last.sent, 0)
		-- a menu that keeps the values: a moving cursor sends every step, never gives up
		ga.reset()
		local k = groundWindow(1000, 1000)
		for i = 1, 8 do
			last = ga.step(ctx({ k }, { heightAt = plane(0.01 * i, -0.005 * i) }))
			eq(last.reason, nil, "kept, step " .. i)
			eq(last.sent, 2, "sent at step " .. i)
		end
		eq(k.defs.rtr_ground_along.value, ga.encode(planeSlopes(0.08, -0.04, 0)), "the last ground")
		-- kept for a while, then the menu stops keeping: counted from there
		ga.reset()
		local opts = {}
		local m = groundWindow(1000, 1000, opts)
		ga.step(ctx({ m }, { heightAt = plane(0.01, 0) }))
		ga.step(ctx({ m }, { heightAt = plane(0.02, 0) }))
		opts.keep = false
		for i = 3, 8 do last = ga.step(ctx({ m }, { heightAt = plane(0.01 * i, 0) })) end
		eq(#m.calls, 2 + ga.MAX_RESENDS, "2 kept sends, then 3 not kept")
		assert(last.reason:find("^not kept: rtr_ground_along"), tostring(last.reason))
		-- changeParam throwing: a reason, nothing raised
		ga.reset()
		local r = ga.step(ctx({ groundWindow(1000, 1000, { fails = true }) }))
		assert(r.reason:find("^changeParam failed: "), tostring(r.reason))
		eq(r.sent, 0)
	end)

	test("ground auto: record writes the save data only on a change and the mirror reads it back", function()
		local g = freshGroundAuto()
		local st = memStore(nil)
		local rep, lines = reporter()
		eq(g.record({ auto = 2, x = 1, y = 2, along = 3, across = 4, sent = 2, sentAlong = 1003, sentAcross = 1004 }, st, rep), true)
		eq(st.sets, 1)
		eq(st.data.sends, 2); eq(st.data.steps, 1); eq(st.data.sent, nil)
		-- the same again (only steps moves): no write
		eq(g.record({ auto = 2, x = 1, y = 2, along = 3, across = 4, sent = 0 }, st, rep), false)
		eq(st.sets, 1)
		eq(g.last.sentAlong, 1003, "the last sent values stay in the record")
		eq(g.last.steps, 2)
		-- the cursor moves, the sent values stay: no write, the last record
		-- (and the next write) has the new point
		eq(g.record({ auto = 2, x = 5, y = 6, angle = 0.5, along = 3.01, across = 4.02, sent = 0 }, st, rep), false)
		eq(st.sets, 1)
		eq(g.last.x, 5); eq(g.last.angle, 0.5); eq(g.last.along, 3.01); eq(g.last.steps, 3)
		eq(st.data.x, 1, "the save data keeps the point of the last write")
		-- a reason, junk fields dropped
		eq(g.record({ auto = 2, reason = "no terrain position", junk = {}, x = 0 / 0 }, st, rep), true)
		eq(st.data.reason, "no terrain position"); eq(st.data.junk, nil); eq(st.data.x, nil)
		-- the mirror
		g.refreshMirror(st)
		eq(g.mirror.reason, "no terrain position"); eq(g.mirror.sentAcross, 1004)
		st.data = nil
		g.refreshMirror(st)
		eq(next(g.mirror), nil, "no save data: empty")
		st.getFails = true
		eq(g.refreshMirror(st), false)
		assert(g.mirror.error:find("restricted"), g.mirror.error)
		-- writing fails: one report line, no error
		st.setFails = true
		eq(g.record({ auto = 1 }, st, rep), false)
		eq(#lines, 1); assert(lines[1]:find("^groundset: "), lines[1])
		-- no store at all
		eq(g.record({ auto = 0, reason = "not auto" }, nil, rep), false)
		g.resetRecord()
		eq(next(g.last), nil)
		eq(next(g.plainRecord(nil)), nil)
	end)

	test("ground auto: a moving cursor writes the save data only when the sent values change", function()
		-- the review's case: x, y, angle and sends were compared, so a moving
		-- cursor wrote the save data on every step (four times a second)
		local g = freshGroundAuto()
		local st = memStore(nil)
		local rep, lines = reporter()
		-- 20 steps over ground that rounds to the same 0.1%: one write
		for i = 1, 20 do
			g.record({ auto = 2, x = 100 + i, y = 200 - i, angle = 0.01 * i, along = 3.71 + i * 0.001, across = -4.0,
				sent = (i == 1) and 2 or 0, sentAlong = (i == 1) and 1003.7 or nil, sentAcross = (i == 1) and 996 or nil }, st, rep)
		end
		eq(st.sets, 1, "one write for 20 steps")
		eq(g.last.x, 120, "the last record is the newest step"); eq(g.last.y, 180)
		eq(g.last.steps, 20); eq(g.last.sends, 2)
		-- a new value sent: written, with the newest point and counters
		eq(g.record({ auto = 2, x = 300, y = 400, angle = 1, along = 5, across = -4, sent = 1, sentAlong = 1005 }, st, rep), true)
		eq(st.sets, 2)
		eq(st.data.x, 300); eq(st.data.y, 400); eq(st.data.angle, 1)
		eq(st.data.sentAlong, 1005); eq(st.data.sentAcross, 996, "the other key's last value carried")
		eq(st.data.steps, 21); eq(st.data.sends, 3)
		g.refreshMirror(st)
		eq(g.mirror.x, 300, "the mirror reads the newest write"); eq(g.mirror.sends, 3)
		-- the reason comes and goes: each is a write
		eq(g.record({ auto = 2, reason = "no terrain position" }, st, rep), true)
		eq(g.record({ auto = 2, x = 1, y = 1, along = 5, across = -4, sent = 0 }, st, rep), true, "the reason went")
		eq(st.data.reason, nil)
		-- auto changes (one key picked by hand): a write
		eq(g.record({ auto = 1, x = 1, y = 1, along = 5, across = -4, sent = 0 }, st, rep), true)
		eq(st.sets, 5)
		-- a failed write is tried again on the next step, one report line
		st.setFails = true
		eq(g.record({ auto = 0, reason = "not auto" }, st, rep), false)
		eq(g.record({ auto = 0, reason = "not auto" }, st, rep), false)
		st.setFails = false
		eq(g.record({ auto = 0, reason = "not auto" }, st, rep), true, "written once the store works")
		eq(st.data.reason, "not auto")
		eq(#lines, 2, "the reporter is called per failure; proposal.report keeps one line per key")
	end)

	test("ground auto: the menu memory keeps a measured Auto as plain Auto, and its numbers are ground_auto's", function()
		eq(memory.GROUND_AUTO, ga.AUTO); eq(memory.GROUND_BAND, ga.BAND)
		for _, k in ipairs(ga.KEYS) do eq(memory.GROUND_KEYS[k], true, k) end
		local n = 0
		for _ in pairs(memory.GROUND_KEYS) do n = n + 1 end
		eq(n, #ga.KEYS)
		local v = memory.plainValues({ rtr_ground_along = 1003.7, rtr_ground_across = 996, rtr_runout = 1003 })
		eq(v.rtr_ground_along, 1000); eq(v.rtr_ground_across, 1000)
		eq(v.rtr_runout, 1003, "other keys as they are")
		v = memory.plainValues({ rtr_ground_along = -5, rtr_ground_across = 20 })
		eq(v.rtr_ground_along, -5, "manual slopes kept"); eq(v.rtr_ground_across, 20)
	end)

	test("ground auto: the proposal's ground line gets the Auto tail only when a key is on Auto", function()
		local function lines(params)
			local m = loadProposal()
			return m.getProposalStrings(rampProposal(nil, params), {})
		end
		local base = { constructOpt56 = 40, constructOpt78 = 16, rtr_curvature = 3 }
		local function with(t)
			local p = {}
			for k, v in pairs(base) do p[k] = v end
			for k, v in pairs(t) do p[k] = v end
			return p
		end
		local out = lines(with({ rtr_ground_along = 1003.7, rtr_ground_across = 1000 }))
		eq(out[3], "地面の勾配: 縦断 0.0%、横断 0.0% (Auto: along +3.7%, across 0.0%)", "fallback tail with the params' slopes")
		out = lines(with({ rtr_ground_along = 2, rtr_ground_across = 996 }))
		eq(out[3], "地面の勾配: 縦断 0.0%、横断 0.0% (Auto: along +2.0%, across -4.0%)", "one key on Auto")
		out = lines(with({ rtr_ground_along = 2, rtr_ground_across = -1 }))
		eq(out[3], "地面の勾配: 縦断 0.0%、横断 0.0%", "manual: no tail")
		out = lines(base)
		eq(out[3], "地面の勾配: 縦断 0.0%、横断 0.0%", "keys missing: no tail")
	end)

	-- The log lines that are not ground_auto's diagnostic lines (M.diag).
	local function nonDiag(logs)
		local out = {}
		for _, m in ipairs(logs) do
			if not tostring(m):find(groundAuto.DIAG_PREFIX, 1, true) then out[#out + 1] = m end
		end
		return out
	end

	-- The diagnostic lines (M.diag): what a hover needs to tell (a)
	-- changeParam throwing, (b) the menu not keeping the value, (c) the step
	-- not seeing Auto, (d) a call refused as restricted, printed only when
	-- the state changes and stopped at DIAG_MAX.
	test("ground auto diag: a line on a state change only, the cursor's moves alone make none", function()
		local g = freshGroundAuto()
		local lines = {}
		local out = function(l) lines[#lines + 1] = l end
		local w = groundWindow(1000, 1000)
		local line = g.diag(g.step(ctx({ w })), nil, out)
		eq(#lines, 1); eq(lines[1], line)
		assert(line:find("^%[road_tunnel_ramp%] ground auto diag: #1 auto=2 reason=%- write=ok "), line)
		-- the measurement, the send, its return, the read-back right after
		local wantAlong, wantAcross = planeSlopes(0.05, -0.03, 0)
		assert(line:find("ground along=" .. string.format("%.6g", wantAlong), 1, true), line)
		assert(line:find("across=" .. string.format("%.6g", wantAcross), 1, true), line)
		assert(line:find("along: kind=tracking win=1 of=1 findErr=- descErr=- idx=7 isAuto=y", 1, true), line)
		assert(line:find("values sent=2 calloutErr=- | along: send=y ret=nil curIsTarget=n backIsTarget=y resends=0 value=1000 cp=- cur=1000 back="
			.. string.format("%.6g", g.encode(wantAlong)), 1, true), line)
		assert(line:find("write=ok restricted= ", 1, true), line)
		-- the same ground (nothing sent), the cursor moving over ground that
		-- rounds the same, and over ground with a new target each step: the
		-- key is tracking all along, no line
		eq(g.diag(g.step(ctx({ w })), nil, out), nil)
		for i = 1, 20 do
			eq(g.diag(g.step(ctx({ w }, { x = 100 + i * 1e-4 })), nil, out), nil)
		end
		for i = 1, 30 do
			eq(g.diag(g.step(ctx({ w }, { heightAt = plane(0.01 + 0.002 * i, -0.01 - 0.001 * i) })), nil, out), nil)
		end
		eq(#lines, 1, "a moving cursor alone makes no lines")
		-- off the map (nothing to place): a line
		g.diag(g.step(ctx({ w }, { proposal = emptyProposal() })), nil, out)
		eq(#lines, 2); assert(lines[2]:find("reason=no measurement: no proposal", 1, true), lines[2])
	end)

	test("ground auto diag: a slow cursor over rolling ground (sends on some steps, per key) makes no lines", function()
		local g = freshGroundAuto()
		local lines = {}
		local out = function(l) lines[#lines + 1] = l end
		local w = groundWindow(1000, 1000)
		local rolling = function(x, y) return 20 * math.sin(x / 40) + 15 * math.cos(y / 50) end
		local sends = 0
		for t = 1, 120 do
			local rec = g.step(ctx({ w }, { heightAt = rolling, x = 100 + t * 0.5, y = 200 + t * 0.3 }))
			sends = sends + (rec.sent or 0)
			g.diag(rec, nil, out)
		end
		assert(sends > 10 and sends < 240, "some steps send, some do not: " .. sends)
		eq(#lines, 1, tostring(lines[2]))
	end)

	test("ground auto diag: at most DIAG_MAX lines, then one stop line and silence", function()
		local g = freshGroundAuto()
		local lines = {}
		local out = function(l) lines[#lines + 1] = l end
		local w = groundWindow(1000, 1000)
		-- on and off the map in turn: every step is a change
		for i = 1, 100 do
			local prop = i % 2 == 0 and emptyProposal() or nil
			g.diag(g.step(ctx({ w }, { proposal = prop })), nil, out)
		end
		eq(#lines, g.DIAG_MAX + 1)
		eq(lines[#lines], g.DIAG_PREFIX .. "stopped after " .. g.DIAG_MAX .. " lines")
		assert(lines[g.DIAG_MAX]:find("#" .. g.DIAG_MAX .. " ", 1, true), lines[g.DIAG_MAX])
		eq(g.diag({ auto = 0, reason = "something new" }, "x", out), nil, "stopped")
		eq(#lines, g.DIAG_MAX + 1)
		g.resetDiag()
		g.diag({ auto = 0 }, nil, out)
		eq(#lines, g.DIAG_MAX + 2, "a reset starts again")
		-- no out, no rec: nothing, no error
		eq(g.diag(nil, nil, out), nil); eq(g.diag({}, nil, nil), nil)
		-- an out that throws does not throw out
		g.resetDiag()
		eq(type(g.diag({ auto = 1 }, nil, function() error("no print") end)), "string")
	end)

	test("ground auto diag: the lines tell (a) changeParam failing, (b) not kept, (c) not Auto, (d) restricted calls", function()
		local g = freshGroundAuto()
		local lines = {}
		local out = function(l) lines[#lines + 1] = l end
		-- (a) changeParam throws "API is currently restricted"
		local wa = groundWindow(1000, 1000)
		wa.changeParam = function() error("API is currently restricted") end
		local l = g.diag(g.step(ctx({ wa })), nil, out)
		assert(l:find("reason=changeParam failed: ", 1, true), l)
		assert(l:find("restricted=rtr_ground_along.changeParam,rtr_ground_across.changeParam ", 1, true), l)
		assert(l:find("along: kind=callFailed ", 1, true) and l:find("callErr=", 1, true), l)
		assert(l:find("send=y ret=- curIsTarget=n backIsTarget=n ", 1, true) and l:find("back=1000 ", 1, true), l)
		-- (b) the menu does not keep it, as the engine would show it:
		-- changeParam writes the field getParamByKey reads, so the read-back
		-- right after equals the target; the value is gone by the next step
		-- (cur back at 1000, resends counting), then given up
		g.reset(); g.resetDiag(); lines = {}
		local wb = groundWindow(1000, 1000)
		for _ = 1, 6 do
			g.diag(g.step(ctx({ wb })), nil, out)
			wb.defs.rtr_ground_along.value, wb.defs.rtr_ground_across.value = 1000, 1000
		end
		assert(lines[1]:find("along: kind=tracking ", 1, true), lines[1])
		assert(lines[1]:find("along: send=y ret=nil curIsTarget=n backIsTarget=y resends=0 ", 1, true), lines[1])
		assert(lines[2]:find("along: kind=missed ", 1, true), lines[2])
		assert(lines[2]:find("along: send=y ret=nil curIsTarget=n backIsTarget=y resends=1 value=1000 cp=- cur=1000 ", 1, true), lines[2])
		assert(lines[#lines]:find("reason=not kept: ", 1, true) and lines[#lines]:find("along: kind=gaveUp ", 1, true), lines[#lines])
		eq(#lines, 3, "tracking, missed, given up")
		-- changeParam returning early (no params, index past the end): the
		-- read-back right after is still 1000
		g.reset(); g.resetDiag(); lines = {}
		local wb2 = groundWindow(1000, 1000, { keep = false })
		g.diag(g.step(ctx({ wb2 })), nil, out)
		assert(lines[1]:find("along: kind=backOff ", 1, true) and lines[1]:find("send=y ret=nil curIsTarget=n backIsTarget=n ", 1, true), lines[1])
		-- (c) not Auto: the value the menu gives, and the option list
		g.reset(); g.resetDiag(); lines = {}
		local wc = groundWindow(41, 41)
		local get = wc.getParamByKey
		wc.getParamByKey = function(k)
			local i = get(k)
			if i then i.param = { key = k, numbers = { -20, 0, 20, 1000 }, uiType = "SLIDER" } end
			return i
		end
		wc.getCurrentParams = function() return { rtr_ground_along = 1000, rtr_ground_across = 1000 } end
		l = g.diag(g.step(ctx({ wc })), nil, out)
		assert(l:find("auto=0 reason=not auto ", 1, true), l)
		assert(l:find("along: kind=hand win=1 of=1 findErr=- descErr=- idx=7 isAuto=n n=4 last=1000 ui=SLIDER cpAuto=y ", 1, true), l)
		assert(l:find("value=41 cp=1000 ", 1, true), l)
		-- (c) no window has the key, one threw
		g.resetDiag()
		l = g.diag(g.step(ctx({ { getParamByKey = function() error("API is currently restricted") end } })), nil, out)
		assert(l:find("along: kind=none win=- of=1 findErr=", 1, true), l)
		assert(l:find("restricted=rtr_ground_along.getParamByKey,", 1, true), l)
		-- (d) the height and the save data write refused
		g.resetDiag()
		local wd = groundWindow(1000, 1000)
		l = g.diag(g.step(ctx({ wd }, { heightAt = function() error("API is currently restricted") end })), nil, out)
		assert(l:find("restricted=terrain height ", 1, true), l)
		local st = memStore(nil); st.setFails = true
		local rec = g.step(ctx({ wd }))
		local ok, err = g.record(rec, st, nil)
		eq(ok, false); assert(err:find("restricted"), err)
		l = g.diag(rec, err, out)
		assert(l:find("write=failed: ", 1, true) and l:find("restricted=setGuiSaveData ", 1, true), l)
		-- the read-back after the send failing is named too
		g.reset(); g.resetDiag()
		local we = groundWindow(1000, 1000)
		local n = 0
		local get2 = we.getParamByKey
		we.getParamByKey = function(k)
			n = n + 1
			if n > 2 then error("API is currently restricted") end
			return get2(k)
		end
		l = g.diag(g.step(ctx({ we })), nil, out)
		assert(l:find("rtr_ground_along.getParamByKey(after send)", 1, true), l)
		-- the callout suppress failing (set by the GUI side)
		g.resetDiag()
		l = g.diag({ auto = 2, calloutErr = "API is currently restricted" }, nil, out)
		assert(l:find("restricted= ", 1, true), l)
		-- the suppress runs on a sending step only: shown, not compared
		assert(l:find("values sent=- calloutErr=API is currently restricted ", 1, true), l)
		eq(g.diag({ auto = 2 }, nil, out), nil)
	end)

	test("ground auto diag: notes from the GUI side share the cap; the timer's note has its own last line", function()
		local g = freshGroundAuto()
		local lines = {}
		local out = function(l) lines[#lines + 1] = l end
		eq(g.diagNote("step skipped: action=n grade=y", out), g.DIAG_PREFIX .. "#1 note step skipped: action=n grade=y")
		eq(g.diagNote("step skipped: action=n grade=y", out), nil, "the same again: no line")
		-- the timer set again and again between steps: one line, and the
		-- step's line is not printed again either
		g.diagNote("timer set: windows=2", out, "timer")
		g.diag({ auto = 2, sent = 0 }, nil, out)
		for _ = 1, 10 do
			g.diagNote("timer set: windows=2", out, "timer")
			g.diag({ auto = 2, sent = 0 }, nil, out)
		end
		eq(#lines, 3)
		eq(g.diagNote("timer set: windows=1", out, "timer"), g.DIAG_PREFIX .. "#4 note timer set: windows=1")
		eq(g.diagNote(nil, nil), nil)
		-- the cap counts the notes too
		for i = 1, 100 do g.diagNote("n" .. i, out) end
		eq(#lines, g.DIAG_MAX + 1)
		eq(lines[#lines], g.DIAG_PREFIX .. "stopped after " .. g.DIAG_MAX .. " lines")
	end)

	test("ground auto diag: once stopped, the step skips the read-only describe", function()
		local g = freshGroundAuto()
		local w = groundWindow(1000, 1000)
		local cpCalls = 0
		w.getCurrentParams = function() cpCalls = cpCalls + 1; return {} end
		g.step(ctx({ w }))
		eq(cpCalls, 2)
		g.diagState.stopped = true
		local rec = g.step(ctx({ w }))
		eq(cpCalls, 2, "no getCurrentParams once stopped")
		eq(rec.sent, 0); eq(rec.auto, 2)
		g.resetDiag()
	end)

	test("ground auto diag: the step sends the same values, as many times, with or without the lines", function()
		local function run(withDiag)
			local g = freshGroundAuto()
			local w = groundWindow(1000, 1000, { keep = false })
			local reasons = {}
			for i = 1, 8 do
				local r = g.step(ctx({ w }, { heightAt = plane(0.01 * i, 0.002 * i) }))
				if withDiag then g.diag(r, nil, function() end) end
				reasons[#reasons + 1] = tostring(r.reason) .. "/" .. tostring(r.sent)
			end
			return w.calls, reasons
		end
		local c1, r1 = run(false)
		local c2, r2 = run(true)
		deepEq(c1, c2, "calls"); deepEq(r1, r2, "reasons")
	end)

	-- rtr_grade.script.lua in an env with a menu and terrain; the action the
	-- test hands in is the one getActionParams gives. The mouse API throws
	-- and counts: Auto must not read the cursor (the user, 2026-12-11: the
	-- cursor is not where the ramp snaps, and the step timer's worker may
	-- not call it).
	local function groundHook(h, opts)
		opts = opts or {}
		local holder, logs, saved = {}, {}, {}
		local mouseCalls = { n = 0 }
		local cru = { getActionParams = function() return { constructionActionParams = holder.action } end }
		local api = fakeApi(h)
		local function mouse() mouseCalls.n = mouseCalls.n + 1; error("API is currently restricted") end
		api.gui = {
			game = { getGuiSaveData = function(k) return saved[k] end, setGuiSaveData = function(k, t) saved[k] = t end },
			mouse = { hasTerrainPosition = mouse, getTerrainPosition = mouse },
		}
		local env
		env = setmetatable({
			ug_require = function(name)
				if name == REACT_NAME then return env.fakeReact end
				return cru
			end,
			fakeReact = newFakeReact(),
			require = function(name)
				if name == "road_tunnel_ramp::/gui/rtr_proposal.script.lua" then
					local c = assert(loadfile(PROPOSAL_FILE)); setfenv(c, env); return c()
				end
				if name == "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua" then
					local c = assert(loadfile(root .. "/content/road_tunnel_ramp/menu_memory.lua")); setfenv(c, env); return c()
				end
				if name == GROUND_AUTO_NAME then
					if not rawget(env, "groundAutoLoaded") then rawset(env, "groundAutoLoaded", freshGroundAuto(env)) end
					return rawget(env, "groundAutoLoaded")
				end
				assert(name == "road_tunnel_ramp::/road_tunnel_ramp/grade.lua", "unexpected require " .. name)
				return grade
			end,
			debugPrint = function(m) logs[#logs + 1] = m end,
			_ = function(k) return k end,
			api = api,
		}, { __index = function(_, k) if k ~= "data" then return _G[k] end end, __newindex = function(t, k, v)
			if k ~= "data" then error("global assignment: " .. tostring(k), 2) end
			rawset(t, k, v)
		end })
		rawset(env, "_G", env)
		local chunk = assert(loadfile(root .. "/content/gui/rtr_grade.script.lua"))
		setfenv(chunk, env)
		chunk()
		env.data().prepare({})
		local side = groundWindow(opts.along or ga.AUTO, opts.across or ga.AUTO)
		local sideWrap = { getApi = function() return side end }
		local bottom = fakeWindow({ constructOpt56 = { index = 1, numbers = LENGTHS, value = 60 } })
		local bottomRef = { get = function() return { getApi = function() return bottom end } end }
		local hk = { env = env, side = side, logs = logs, saved = saved, mouseCalls = mouseCalls, originalCalls = {} }
		function hk.run(con, original)
			if original == nil then
				original = function(...)
					hk.originalCalls[#hk.originalCalls + 1] = { n = select("#", ...), ... }
					return { "base line" }
				end
			end
			-- 40459+: the script port is there (the Fn's lines are added
			-- to the script's)
			holder.action = { getProposalStringsFn = original or nil, getProposalStringsScript = VANILLA,
				-- a builder rotation that disagrees with the proposal: the
				-- measurement must follow the proposal's transf, not this
				constructionBuilder = { constructions = { con }, params = { constructOpt56 = 60, constructOpt78 = 16 },
					rotation = 2.5 } }
			cru.getActionParams("def", {}, "repo", false, sideWrap, nil, nil, bottomRef, false)
			return holder.action
		end
		-- the engine asks the action for the lines of a proposal at (x, y, angle)
		function hk.show(x, y, angle)
			local p = type(x) == "table" and x or fakeProposal(x, y, angle)
			return holder.action.getProposalStringsFn(p, { data = 1 }, { input = 1 }, { "script line" }, { override = false })
		end
		-- one timer tick (the step timer's worker), then the main thread's joins
		function hk.tick(i)
			env.fakeReact.timers[i or 1].fn()
			return env.fakeReact.drain()
		end
		function hk.ga() return rawget(env, "groundAutoLoaded") end
		return hk
	end
	-- the log lines that are neither the diagnostic lines nor the one
	-- first-measurement line (each tested on its own)
	local function plainLogs(logs)
		local out = {}
		for _, m in ipairs(nonDiag(logs)) do
			if not m:find("ground auto: first measurement from the proposal", 1, true) then out[#out + 1] = m end
		end
		return out
	end

	test("ground auto: the GUI hook measures the proposal it is shown and writes the menu from a main-thread join", function()
		local hk = groundHook(plane(0.05, -0.03))
		hk.run("road_tunnel_ramp/ramp.con")
		local react = hk.env.fakeReact
		eq(#react.timers, 1, "one timer a render")
		eq(react.timers[1].interval, 0.25)
		-- no proposal shown yet: nothing to send, said so
		eq(hk.tick(), 1)
		eq(hk.saved[groundAuto.SAVE_KEY].reason, "no measurement: none yet")
		eq(#hk.side.calls, 0)
		-- the engine asks for the proposal's lines: the original's lines come
		-- back as they are (nothing of ours is added), with every argument
		local lines = hk.show(100, 200, 0.5)
		deepEq(lines, { "base line" }, "the original Fn's lines only")
		eq(#hk.originalCalls, 1)
		eq(hk.originalCalls[1].n, 5, "all five arguments passed on (40459+)")
		eq(hk.originalCalls[1][4][1], "script line", "strings passed on")
		eq(hk.originalCalls[1][5].override, false, "params passed on")
		-- the timer only queues: the menu is written in the join, and two
		-- ticks before the join runs queue one join
		react.timers[1].fn(); react.timers[1].fn()
		eq(#react.joins, 1, "one join queued at a time")
		eq(react.joins[1].scope, "rtr ground auto")
		eq(#hk.side.calls, 0, "nothing written on the timer's worker")
		react.drain()
		local wantAlong, wantAcross = planeSlopes(0.05, -0.03, 0.5)
		eq(hk.side.defs.rtr_ground_along.value, groundAuto.encode(wantAlong))
		eq(hk.side.defs.rtr_ground_across.value, groundAuto.encode(wantAcross))
		local rec = hk.saved[groundAuto.SAVE_KEY]
		eq(rec.sends, 2); eq(rec.x, 100); eq(rec.y, 200); near(rec.angle, 0.5, 1e-9)
		eq(rec.src, "proposal"); eq(rec.measures, 1)
		-- the send's info callout is suppressed (changeParam opens it for these sliders)
		local fired = react.fired
		eq(#fired, 1); eq(fired[1].name, "constructionSetSuppressCallout"); eq(fired[1].value, true)
		-- the same proposal again: nothing sent, nothing fired
		hk.show(100, 200, 0.5)
		hk.tick()
		eq(#hk.side.calls, 2, "no resend of the same value")
		eq(#fired, 1, "no send, no event")
		-- the ramp snapped elsewhere and turned: the new transf is measured
		hk.show(-300, 50, -1.2)
		hk.tick()
		wantAlong, wantAcross = planeSlopes(0.05, -0.03, -1.2)
		eq(hk.side.defs.rtr_ground_along.value, groundAuto.encode(wantAlong), "follows the transf")
		eq(hk.side.defs.rtr_ground_across.value, groundAuto.encode(wantAcross))
		eq(hk.saved[groundAuto.SAVE_KEY].x, -300)
		-- nothing to place (off the map): said, the menu keeps the last value
		hk.show({ toAdd_native = { size = function() return 0 end, at = function() error("empty") end } })
		hk.tick()
		eq(hk.saved[groundAuto.SAVE_KEY].reason, "no measurement: no proposal")
		eq(hk.side.defs.rtr_ground_along.value, groundAuto.encode(wantAlong))
		-- the read port's numbers
		local g = hk.ga()
		eq(hk.saved[groundAuto.SAVE_KEY].measures, 4, "one measurement a proposal shown")
		eq(hk.saved[groundAuto.SAVE_KEY].src, "proposal")
		-- the median approach too: a new ramp action drops the last
		-- action's measurement (nothing sent until its own proposal)
		hk.run("road_tunnel_ramp/median.con")
		eq(#react.timers, 2)
		eq(g.observed(), nil, "the ramp's measurement dropped for the median")
		-- the same kind rendered anew (changeParam re-renders the action,
		-- the step's own send among them): the measurement stays
		hk.show(100, 200, 0.5)
		hk.run("road_tunnel_ramp/median.con")
		assert(g.observed() ~= nil, "kept over a re-render of the same kind")
		hk.tick(3)
		eq(hk.saved[groundAuto.SAVE_KEY].reason, nil, "no 'none yet' after a re-render")
		-- another tool: no timer, the ramp's measurement dropped, and a
		-- running timer no longer writes
		hk.show(100, 200, 0.5)
		hk.side.defs.rtr_ground_along.value = 1000
		hk.run("station/rail/modular.con")
		eq(#react.timers, 3, "no timer for other constructions")
		eq(g.observed(), nil, "the observation cleared")
		local calls = #hk.side.calls
		hk.tick(1); hk.tick(2); hk.tick(3)
		eq(#hk.side.calls, calls, "nothing written after the tool changed")
		eq(hk.mouseCalls.n, 0, "the mouse is never read")
		local other = plainLogs(hk.logs)
		eq(#other, 0, tostring(other[1]))
		local firsts = 0
		for _, m in ipairs(hk.logs) do
			if m:find("ground auto: first measurement from the proposal: along=", 1, true) then firsts = firsts + 1 end
		end
		eq(firsts, 1, "the first measurement logged once")
		assert(#hk.logs > 0 and #hk.logs < 30, "the diagnostic lines: some, on a change only")
	end)

	test("ground auto: the wrapped Fn with no original returns no lines and still measures", function()
		local hk = groundHook(plane(0.02, 0.01))
		hk.run("road_tunnel_ramp/ramp.con", false)
		local lines = hk.show(10, 20, 0)
		eq(type(lines), "table"); eq(#lines, 0, "no lines")
		hk.tick()
		eq(hk.side.defs.rtr_ground_along.value, groundAuto.encode(planeSlopes(0.02, 0.01, 0)))
		eq(#plainLogs(hk.logs), 0)
	end)

	test("ground auto: a transf that is missing or not a number sends nothing and is logged once per kind", function()
		local hk = groundHook(plane(0.05, -0.03))
		hk.run("road_tunnel_ramp/ramp.con")
		local noTransf = { toAdd_native = { size = function() return 1 end, at = function() return {} end } }
		local nan = fakeProposal(1, 2, 0)
		nan.toAdd_native.at(nil, 1).transf[13] = 0 / 0
		for _ = 1, 3 do
			hk.show(noTransf); hk.tick()
			eq(hk.saved[groundAuto.SAVE_KEY].reason, "no measurement: notransf")
			hk.show(nan); hk.tick()
			eq(hk.saved[groundAuto.SAVE_KEY].reason, "no measurement: badtransf: 13")
		end
		eq(#hk.side.calls, 0, "nothing sent")
		eq(hk.side.defs.rtr_ground_along.value, groundAuto.AUTO, "unmeasured Auto stays level")
		local other = plainLogs(hk.logs)
		eq(#other, 2, "one line a kind")
		assert(other[1]:find("ground auto: no measurement from the proposal: notransf", 1, true), other[1])
		assert(other[2]:find("ground auto: no measurement from the proposal: badtransf: 13", 1, true), other[2])
	end)

	-- The sliders' initial Auto (the user, 2026-12-11: 「はい」 to Auto as the
	-- initial setting): a fresh menu measures the first proposal and writes
	-- it; picking 0% by hand stops the sends. Both constructions.
	test("ground auto: from the initial Auto the first proposal is measured and sent; a hand-picked 0% stops it", function()
		for _, con in ipairs({ "road_tunnel_ramp/ramp.con", "road_tunnel_ramp/median.con" }) do
			local initial = {}
			for _, file in ipairs({ "ramp.con.lua", "median.con.lua" }) do
				if con:find(file:gsub("%.lua$", ""), 1, true) then
					local spec = loadData("/content/road_tunnel_ramp/" .. file)
					for _, prm in ipairs(spec.params) do initial[prm.key] = prm.numbers[prm.defaultIndex] end
				end
			end
			eq(initial.rtr_ground_along, groundAuto.AUTO, con .. " along initially Auto")
			eq(initial.rtr_ground_across, groundAuto.AUTO, con .. " across initially Auto")
			local hk = groundHook(plane(0.05, -0.03), { along = initial.rtr_ground_along, across = initial.rtr_ground_across })
			hk.run(con)
			hk.show(100, 200, 0.5)
			hk.tick()
			local wantAlong, wantAcross = planeSlopes(0.05, -0.03, 0.5)
			eq(hk.side.defs.rtr_ground_along.value, groundAuto.encode(wantAlong), con .. " along measured")
			eq(hk.side.defs.rtr_ground_across.value, groundAuto.encode(wantAcross), con .. " across measured")
			eq(hk.saved[groundAuto.SAVE_KEY].auto, 2)
			-- the player picks 0% on both: nothing more is sent
			hk.side.defs.rtr_ground_along.value, hk.side.defs.rtr_ground_across.value = 0, 0
			local calls = #hk.side.calls
			hk.show(-50, 80, 1.0)
			hk.tick(); hk.tick()
			eq(#hk.side.calls, calls, con .. ": nothing sent on 0%")
			eq(hk.side.defs.rtr_ground_along.value, 0); eq(hk.side.defs.rtr_ground_across.value, 0)
			eq(hk.saved[groundAuto.SAVE_KEY].reason, "not auto", con .. " reason")
			eq(hk.saved[groundAuto.SAVE_KEY].auto, 0)
			eq(#plainLogs(hk.logs), 0, tostring(plainLogs(hk.logs)[1]))
		end
	end)

	test("ground auto diag: the GUI side says the timer was set and why a timer's step did not run", function()
		local hk = groundHook(plane(0.05, -0.03))
		hk.run("road_tunnel_ramp/ramp.con")
		assert(hk.logs[1]:find("note timer set: windows=", 1, true), tostring(hk.logs[1]))
		-- another tool: the ramp's timer fires with no action
		hk.run("street/other.con")
		hk.tick()
		local last = hk.logs[#hk.logs]
		assert(last:find("note step skipped: no ramp action", 1, true), last)
		local n = #hk.logs
		hk.tick()
		eq(#hk.logs, n, "the same skip again: no line")
	end)

	test("ground auto: the initial Auto builds level ground until measured, and the ground line shows the Auto tail", function()
		local function initialOf(file)
			local p = {}
			for _, prm in ipairs(loadData("/content/road_tunnel_ramp/" .. file).params) do p[prm.key] = prm.numbers[prm.defaultIndex] end
			return p
		end
		local rp, mp = initialOf("ramp.con.lua"), initialOf("median.con.lua")
		eq(groundAuto.anyAuto(rp), true, "ramp: on Auto"); eq(groundAuto.anyAuto(mp), true, "median: on Auto")
		-- the initial menu (unmeasured Auto) builds what explicit 0% builds
		local ok, why = sameValue(script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = rp.rtr_ground_along, rtr_ground_across = rp.rtr_ground_across })),
			script.updateFn(defaultCap(), defaultParams({ rtr_ground_along = 0, rtr_ground_across = 0 })), "ramp")
		assert(ok, why)
		ok, why = sameValue(median.updateFn(medianCap, { rtr_ground_along = mp.rtr_ground_along, rtr_ground_across = mp.rtr_ground_across }),
			median.updateFn(medianCap, { rtr_ground_along = 0, rtr_ground_across = 0 }), "median")
		assert(ok, why)
		-- the ground line on the initial menu carries the Auto tail
		local m = loadProposal()
		local base = { constructOpt56 = 40, constructOpt78 = 16, rtr_curvature = 3,
			rtr_ground_along = rp.rtr_ground_along, rtr_ground_across = rp.rtr_ground_across }
		local out = m.getProposalStrings(rampProposal(nil, base), {})
		eq(out[3], "地面の勾配: 縦断 0.0%、横断 0.0% (Auto: along 0.0%, across 0.0%)", "initial: Auto tail")
	end)

	-- The build menu's memory with the initial Auto: one who keeps Auto gets
	-- Auto back (not a slope measured somewhere else), a picked 0% stays 0%
	-- and a hand-picked slope stays as picked.
	test("ground auto: the menu memory keeps the initial Auto, 0% and a hand-picked slope apart", function()
		local v = memory.plainValues({ rtr_ground_along = 0, rtr_ground_across = 0 })
		eq(v.rtr_ground_along, 0, "0% kept"); eq(v.rtr_ground_across, 0)
		v = memory.plainValues({ rtr_ground_along = 1000, rtr_ground_across = 0 })
		eq(v.rtr_ground_along, 1000, "Auto kept as Auto"); eq(v.rtr_ground_across, 0, "the other stays 0%")
		v = memory.plainValues({ rtr_ground_along = 1004.2, rtr_ground_across = 7 })
		eq(v.rtr_ground_along, 1000, "measured Auto kept as plain Auto"); eq(v.rtr_ground_across, 7, "hand-picked")
		-- put back onto the real slider: each lands on its own option
		for _, file in ipairs({ "ramp.con.lua", "median.con.lua" }) do
			for _, prm in ipairs(loadData("/content/road_tunnel_ramp/" .. file).params) do
				if memory.GROUND_KEYS[prm.key] then
					eq(memory.snap(prm.numbers, 0), 0, file .. " " .. prm.key .. " 0% back to 0%")
					eq(memory.snap(prm.numbers, prm.numbers[prm.defaultIndex]), groundAuto.AUTO, file .. " initial back to Auto")
					eq(memory.snap(prm.numbers, 1000), groundAuto.AUTO, file .. " Auto back to Auto")
					eq(memory.snap(prm.numbers, 7), 7, file .. " 7% back to 7%")
				end
			end
		end
	end)

	test("ground auto: a failing react, join or height is reported once and does not break getActionParams", function()
		local hk = groundHook(function() error("terrain") end)
		rawset(hk.env, "fakeReact", { onStepTimer = function() error("not in a recipe") end })
		hk.run("road_tunnel_ramp/ramp.con")
		hk.run("road_tunnel_ramp/ramp.con")
		local n = 0
		for _, m in ipairs(hk.logs) do if m:find("ground auto", 1, true) then n = n + 1 end end
		eq(n, 1, "one line")
		-- no enqueueJoin (an older react): one line, nothing raised, tried on
		local hj = groundHook(plane(0.05, -0.03))
		hj.env.fakeReact.enqueueJoin = nil
		hj.run("road_tunnel_ramp/ramp.con")
		hj.show(100, 200, 0)
		for _ = 1, 3 do hj.env.fakeReact.timers[1].fn() end
		local other = plainLogs(hj.logs)
		eq(#other, 1, tostring(other[2]))
		assert(other[1]:find("ground auto: enqueueJoin failed: ", 1, true), other[1])
		eq(#hj.side.calls, 0)
		-- a height that throws: a reason in the record and one log line
		local hk2 = groundHook(function() error("terrain") end)
		hk2.run("road_tunnel_ramp/ramp.con")
		for _ = 1, 3 do hk2.show(1, 2, 0); hk2.tick() end
		local reason = hk2.saved[groundAuto.SAVE_KEY].reason
		assert(reason:find("^no measurement: height failed: "), reason)
		other = plainLogs(hk2.logs)
		eq(#other, 1, tostring(other[2]))
		assert(other[1]:find("ground auto: no measurement from the proposal: height failed: ", 1, true), other[1])
		-- and in the diagnostic lines: the timer set, then the step's
		local diags = {}
		for _, m in ipairs(hk2.logs) do if m:find(groundAuto.DIAG_PREFIX, 1, true) then diags[#diags + 1] = m end end
		eq(#diags, 2)
		assert(diags[1]:find("note timer set: windows=", 1, true), diags[1])
		assert(diags[2]:find("reason=no measurement: height failed: ", 1, true), diags[2])
		-- a step that throws on the main thread: one line, the next join runs
		local hs = groundHook(plane(0.05, -0.03))
		hs.run("road_tunnel_ramp/ramp.con")
		hs.show(1, 2, 0)
		local g = hs.ga()
		local step = g.step
		g.step = function() error("boom") end
		hs.tick(); hs.tick()
		other = plainLogs(hs.logs)
		eq(#other, 1, tostring(other[2]))
		assert(other[1]:find("ground auto: step failed: ", 1, true), other[1])
		g.step = step
		eq(hs.tick(), 1, "queued again after a failed step")
		eq(#hs.side.calls, 2, "and it sends")
		-- a join react drops without running it (a batch cut by another
		-- join's error): queued again after 8 ticks, said once, sends again
		local hd = groundHook(plane(0.05, -0.03))
		hd.run("road_tunnel_ramp/ramp.con")
		hd.show(1, 2, 0)
		local rd = hd.env.fakeReact
		rd.timers[1].fn()
		eq(#rd.joins, 1)
		rd.joins = {}  -- dropped
		for _ = 1, 8 do rd.timers[1].fn() end
		eq(#rd.joins, 0, "still waiting within 8 ticks")
		rd.timers[1].fn()
		eq(#rd.joins, 1, "queued again after the 9th tick")
		rd.drain()
		eq(#hd.side.calls, 2, "and it sends")
		for _ = 1, 20 do rd.joins = {}; for _ = 1, 9 do rd.timers[1].fn() end end
		other = plainLogs(hd.logs)
		eq(#other, 1, tostring(other[2]))
		eq(other[1], "[road_tunnel_ramp] ground auto: a queued step did not run, queued again")
	end)

	test("ground auto: the guiUpdate script mirrors the ground record next to the menu memory", function()
		local saved = { [groundAuto.SAVE_KEY] = { reason = "not auto", auto = 0, steps = 4 } }
		local mods = {}
		local printed = {}
		local env
		env = setmetatable({
			require = function(name)
				if not mods[name] then
					local file = name == GROUND_AUTO_NAME and "/content/road_tunnel_ramp/ground_auto.lua"
						or name == "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua" and "/content/road_tunnel_ramp/menu_memory.lua"
						or name == "road_tunnel_ramp::/road_tunnel_ramp/settings_panel.lua" and "/content/road_tunnel_ramp/settings_panel.lua"
					if file then
						local c = assert(loadfile(root .. file))
						setfenv(c, env)
						mods[name] = c()
					else
						-- the settings panel's geometry: the harness's own
						mods[name] = require(name)
					end
				end
				return mods[name]
			end,
			print = function(m) printed[#printed + 1] = m end,
			api = { gui = { game = { getGuiSaveData = function(k) return saved[k] end } } },
		}, { __index = _G })
		local c = assert(loadfile(root .. "/content/rtr_menu_memory.script.lua"))
		setfenv(c, env); c()
		local s = env.data()
		for _ = 1, 30 do s.guiUpdate() end
		local g = mods[GROUND_AUTO_NAME]
		eq(g.mirror.reason, "not auto"); eq(g.mirror.steps, 4)
		saved[groundAuto.SAVE_KEY].reason = "no terrain position"
		for _ = 1, 30 do s.guiUpdate() end
		eq(g.mirror.reason, "no terrain position")
		eq(#printed, 0)
	end)

	test("settings panel: the guiUpdate script mirrors the panel's record next to the other two", function()
		local panel = require "road_tunnel_ramp::/road_tunnel_ramp/settings_panel.lua"
		local saved = { [panel.SAVE_KEY] = { entity = 42, kind = "ramp", draft = { rtr_tunnel = 2 }, writes = 3,
			last = { ok = false, reason = "collision", booked = 0, expected = 1200 } } }
		local mods, printed = {}, {}
		local env
		env = setmetatable({
			require = function(name)
				if not mods[name] then
					if name == "road_tunnel_ramp::/road_tunnel_ramp/settings_panel.lua" then
						local c = assert(loadfile(root .. "/content/road_tunnel_ramp/settings_panel.lua"))
						setfenv(c, env)
						mods[name] = c()
					else
						mods[name] = require(name)
					end
				end
				return mods[name]
			end,
			print = function(m) printed[#printed + 1] = m end,
			api = { gui = { game = { getGuiSaveData = function(k) return saved[k] end } } },
		}, { __index = _G })
		local c = assert(loadfile(root .. "/content/rtr_menu_memory.script.lua"))
		setfenv(c, env); c()
		local s = env.data()
		for _ = 1, 30 do s.guiUpdate() end
		local m = mods["road_tunnel_ramp::/road_tunnel_ramp/settings_panel.lua"].mirror
		eq(m.entity, 42); eq(m.kind, "ramp"); eq(m.draft.rtr_tunnel, 2); eq(m.writes, 3)
		eq(m.last.ok, false); eq(m.last.reason, "collision"); eq(m.last.expected, 1200)
		eq(#printed, 0)
	end)

	test("ground auto: the ground read port runs when the menu memory's cannot load", function()
		local saved = { [groundAuto.SAVE_KEY] = { reason = "not auto" } }
		local mods, printed = {}, {}
		local env
		env = setmetatable({
			require = function(name)
				if name ~= GROUND_AUTO_NAME then error("no such module " .. name) end
				if not mods[name] then
					local c = assert(loadfile(root .. "/content/road_tunnel_ramp/ground_auto.lua"))
					setfenv(c, env)
					mods[name] = c()
				end
				return mods[name]
			end,
			print = function(m) printed[#printed + 1] = m end,
			api = { gui = { game = { getGuiSaveData = function(k) return saved[k] end } } },
		}, { __index = _G })
		local c = assert(loadfile(root .. "/content/rtr_menu_memory.script.lua"))
		setfenv(c, env); c()
		local s = env.data()
		for _ = 1, 60 do s.guiUpdate() end
		eq(mods[GROUND_AUTO_NAME].mirror.reason, "not auto")
		eq(#printed, 2, "the menu memory's and the settings panel's failures, once each")
		assert(printed[1]:find("menu memory: read port could not start", 1, true), printed[1])
		assert(printed[2]:find("settings: read port could not start", 1, true), printed[2])
	end)
end

------------------------------------------------------------------------
-- The panel under the cover (ramp_geometry PORTAL_PANEL, 2026-12-12; the
-- user: 「トンネルの上部と断面、謎の地面が少し見えていて見栄えが悪いです。
-- ここに天板と同素材のコンクリートで覆う」): wall-model pieces from one
-- wall's inner face to the other's, behind the frame's front, standing on
-- the frame's top and reaching into the cover, for both car tunnels, in the
-- ramp and the median.
------------------------------------------------------------------------
do
	local PANEL_CASES = {
		{},
		{ rtr_wall = 2 },
		{ constructOpt56 = 400, constructOpt78 = 25 },
		{ constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5, rtr_count = 3 },
		{ rtr_ground_along = 8, rtr_ground_across = 5 },
		{ rtr_ground_along = -20, rtr_ground_across = -20, rtr_wall = 2 },
		{ rtr_ground_along = 20, rtr_ground_across = 20, constructOpt56 = 40, rtr_approach = 50 },
		{ rtr_ground_along = -8, rtr_ground_across = 3, rtr_direction = 2, rtr_side = 2 },
		{ rtr_street = 7, rtr_count = 3, rtr_wall = 1, rtr_ground_along = -20, rtr_ground_across = -20, constructOpt78 = 13 },
		{ rtr_ground_across = 20 },
		{ rtr_ground_across = -20, rtr_street = 7, rtr_count = 3 },
	}
	local TUNNELS = {
		{ "rock", nil, "tunnel_a_car" },
		{ "concrete", 2, "tunnel_b_car" },
	}
	-- the build and the spec the geometry built it from (ramp.script and
	-- median_geometry both call rampGeo.build)
	local function buildWithSpec(kind, p)
		local build, spec = rampGeo.build, nil
		rampGeo.build = function(s, ...)
			spec = spec or s
			return build(s, ...)
		end
		local ok, r = pcall(function()
			if kind == "ramp" then return script.updateFn(defaultCap(), p) end
			return median.updateFn(medianCap, p)
		end)
		rampGeo.build = build
		if not ok then error(r, 0) end
		return r, spec
	end
	local function panels(r) return modelsByTagPrefix(r, "portal_under_panel_") end
	local function paramsOf(base, tunnel, lid)
		local p = {}
		for k, v in pairs(base) do p[k] = v end
		p.rtr_tunnel, p.rtr_cover_length = tunnel, lid
		return p
	end

	test("portal panel: the table has both car tunnels; portalPanel reads the file name, nil for none, junk and other types", function()
		near(rampGeo.PORTAL_PANEL.tunnel_a_car.top, 9.596, 1e-9, "rock: the frame's top")
		near(rampGeo.PORTAL_PANEL.tunnel_b_car.top, 9.028, 1e-9, "concrete: the frame's top")
		eq(rampGeo.portalPanel("::/infrastructure/tunnel/tunnel_a_car.tunnel"), rampGeo.PORTAL_PANEL.tunnel_a_car)
		eq(rampGeo.portalPanel("::/infrastructure/tunnel/tunnel_b_car.tunnel"), rampGeo.PORTAL_PANEL.tunnel_b_car)
		eq(rampGeo.portalPanel(nil), nil)
		eq(rampGeo.portalPanel(""), nil)
		eq(rampGeo.portalPanel(42), nil)
		eq(rampGeo.portalPanel({}), nil)
		eq(rampGeo.portalPanel("::/infrastructure/tunnel/tunnel_a_car"), nil, "no .tunnel")
		eq(rampGeo.portalPanel("::/infrastructure/tunnel/tunnel_a_rail.tunnel"), nil, "a rail tunnel")
		for name, t in pairs(rampGeo.PORTAL_PANEL) do
			assert(t.under < t.top - rampGeo.PANEL_SINK, name .. ": room for the foot to dip")
		end
	end)

	test("portal panel: panelAcross is ceil(width / 4), more when the cross slope would dip the foot past maxDip; never 0", function()
		eq(rampGeo.panelAcross(12, 0, 2), 3)
		eq(rampGeo.panelAcross(12.0000000001, 0, 2), 3, "a hair over: no sliver")
		eq(rampGeo.panelAcross(12.1, 0, 2), 4)
		eq(rampGeo.panelAcross(0, 0, 2), 1, "empty: one piece")
		eq(rampGeo.panelAcross(1, 0.5, 2), 1)
		eq(rampGeo.panelAcross(40, 0.2, 1), 10, "40 * 0.2 / 1 = 8 under 10")
		eq(rampGeo.panelAcross(40, -0.5, 1), 20, "20 by the dip, either sign")
		eq(rampGeo.panelAcross(40, 0.5, 0), 10, "no room to dip: by width only")
		eq(rampGeo.panelAcross(40, 0.5, -1), 10)
	end)

	test("portal panel: ramp and median, rock and concrete, cover 12 and 24: across wall face to wall face, behind the frame's front, the foot in the frame's top, the top in the cover, stacked like the walls, no collider", function()
		local checked = 0
		for ci, base in ipairs(PANEL_CASES) do
			for _, tn in ipairs(TUNNELS) do
				for _, lid in ipairs({ 12, 24 }) do
					for _, kind in ipairs({ "ramp", "median" }) do
						local tag0 = string.format("%s %s cover %d case %d", kind, tn[1], lid, ci)
						local r, spec = buildWithSpec(kind, paramsOf(base, tn[2], lid))
						assert(spec.tunnelRef:find(tn[3] .. ".tunnel", 1, true), tag0 .. ": " .. tostring(spec.tunnelRef))
						local g = rampGeo.layout(spec)
						local P = rampGeo.PORTAL_PANEL[tn[3]]
						local ps = panels(r)
						assert(#ps > 0, tag0 .. ": a panel")
						eq(r.subconstructions[1].colliders and #r.subconstructions[1].colliders or 0, 0, tag0 .. ": no colliders")
						local half = g.outer - g.wall.half + rampGeo.PANEL_EXTRA
						local front = g.portalX - P.face + rampGeo.PANEL_SETBACK
						local foot = math.min(g.roadZ(front), g.roadZ(g.portalX)) + P.top - rampGeo.PANEL_SINK
						-- group the stacks by piece
						local pieces, n = {}, 0
						for _, m in ipairs(ps) do
							local j, k = m.tag:match("^portal_under_panel_(%d+)_(%d+)$")
							j, k = tonumber(j), tonumber(k)
							assert(j and k, tag0 .. ": tag " .. m.tag)
							eq(m.id, rampGeo.WALL_MODELS.wall, tag0 .. ": the wall's model")
							pieces[j] = pieces[j] or {}
							pieces[j][k] = m.transf
							n = math.max(n, j)
						end
						eq(n, rampGeo.panelAcross(half * 2, g.gy, P.top - rampGeo.PANEL_SINK - P.under), tag0 .. ": pieces across")
						local y = -half
						for j = 1, n do
							local st = pieces[j]
							assert(st and st[1], tag0 .. ": piece " .. j)
							local t1 = st[1]
							local tag = tag0 .. " piece " .. j
							-- lies across: model x along y, model y along x
							eq(t1[1], 0, tag); eq(t1[6], 0, tag); eq(t1[7], 0, tag)
							near(-t1[5] * 0.45, rampGeo.PANEL_THICK, 1e-9, tag .. ": its thickness")
							local xc, ya, len, rise = t1[13], t1[14], t1[2], t1[3]
							near(ya, y, 1e-9, tag .. ": from the last one's end")
							y = ya + len
							-- the front behind the frame's, the back short of the portal
							assert(xc - rampGeo.PANEL_THICK * 0.5 >= g.portalX - P.face + 0.2 - 1e-9, tag .. ": behind the frame's front")
							assert(xc + rampGeo.PANEL_THICK * 0.5 < g.portalX, tag .. ": short of the portal")
							assert(xc - rampGeo.PANEL_THICK * 0.5 > g.lidA, tag .. ": under the cover")
							-- the foot: its higher end on the frame's top - SINK, the
							-- lower no deeper than under
							local za, zb = t1[15], t1[15] + rise
							near(math.max(za, zb), foot, 1e-9, tag .. ": the foot's high end")
							assert(math.min(za, zb) >= foot - P.top + rampGeo.PANEL_SINK + P.under - 1e-9, tag .. ": the foot in the frame")
							-- the stack: equal boxes, k = stackCount(H), on top of each other
							local K = #st
							local hgt = t1[11] * K
							eq(K, rampGeo.stackCount(hgt), tag .. ": stacked like the walls")
							for k = 1, K do
								local t = st[k]
								near(t[11], t1[11], 1e-9, tag .. ": equal boxes")
								near(t[15], t1[15] + t1[11] * (k - 1), 1e-9, tag .. ": box " .. k)
								eq(t[13], xc); eq(t[14], ya); eq(t[2], len); eq(t[3], rise)
							end
							-- the top: on lidZ at both ends, so 0.3 into the cover (its
							-- underside lidZ - 0.3, its top lidZ + 0.5), over the thickness too
							near(t1[15] + hgt, g.lidZ(xc, ya), 1e-9, tag .. ": the top at its start")
							near(t1[15] + hgt + rise, g.lidZ(xc, ya + len), 1e-9, tag .. ": the top at its end")
							for _, dx in ipairs({ -rampGeo.PANEL_THICK * 0.5, rampGeo.PANEL_THICK * 0.5 }) do
								for _, yy in ipairs({ ya, ya + len }) do
									local top = g.lidZ(xc, yy)
									assert(top > g.lidZ(xc + dx, yy) - 0.3 + 0.05, tag .. ": the top in the cover's underside")
									assert(top < g.lidZ(xc + dx, yy) + 0.5, tag .. ": the top under the cover's top")
								end
							end
							assert(hgt > 0, tag .. ": a height")
						end
						near(y, half, 1e-9, tag0 .. ": to the other wall")
						checked = checked + 1
					end
				end
			end
		end
		eq(checked, #PANEL_CASES * 2 * 2 * 2)
	end)

	test("portal panel: the rock tunnel's stands 1.95m before portalX, the concrete's 2.065m; their feet 9.296 and 8.728 over the road on level ground", function()
		for _, kind in ipairs({ "ramp", "median" }) do
			for _, tn in ipairs(TUNNELS) do
				local r, spec = buildWithSpec(kind, paramsOf({}, tn[2], 18))
				local g = rampGeo.layout(spec)
				local front = ({ tunnel_a_car = 1.95, tunnel_b_car = 2.065 })[tn[3]]
				local over = ({ tunnel_a_car = 9.296, tunnel_b_car = 8.728 })[tn[3]]
				for _, m in ipairs(panels(r)) do
					near(g.portalX - (m.transf[13] - 0.15), front, 1e-9, kind .. " " .. tn[1] .. ": front")
					if m.tag:match("_1$") then
						near(m.transf[15] - g.roadZ(g.portalX), over, 1e-9, kind .. " " .. tn[1] .. ": foot")
					end
				end
			end
		end
	end)

	test("portal panel: a tunnel type the table does not have, or none, gets no panel (the con's own type gets one)", function()
		local s = rampGeo.spec(defaultCap(), defaultParams({}))
		assert(#panels(rampGeo.build(s)) > 0, "the con's tunnel_a_car")
		for _, ref in ipairs({ "::/infrastructure/tunnel/tunnel_a_rail.tunnel", "junk", false }) do
			s.tunnelRef = ref or nil
			eq(#panels(rampGeo.build(s)), 0, tostring(ref))
		end
	end)

	test("portal panel: the panel is the only change (ramp and median, rock and concrete): without it every model is as with the table empty", function()
		for ci, base in ipairs(PANEL_CASES) do
			for _, tn in ipairs(TUNNELS) do
				for _, kind in ipairs({ "ramp", "median" }) do
					local p = paramsOf(base, tn[2], nil)
					local r = buildWithSpec(kind, p)
					local saved = rampGeo.PORTAL_PANEL
					rampGeo.PORTAL_PANEL = {}
					local ok, b = pcall(buildWithSpec, kind, p)
					rampGeo.PORTAL_PANEL = saved
					if not ok then error(b, 0) end
					local keep = {}
					for _, m in ipairs(r.subconstructions[1].models) do
						if not m.tag:find("^portal_under_panel_") then keep[#keep + 1] = m end
					end
					r.subconstructions[1].models = keep
					deepEq(r, b, kind .. " " .. tn[1] .. " case " .. ci)
				end
			end
		end
	end)
end

------------------------------------------------------------------------
-- The walls end at the portal ring's face (ramp_geometry PORTAL_RING,
-- 2026-12-12; the user: 「トンネルがはじまる枠の部分に擁壁がめりこんでるのが
-- 気になる」): each side's last wall piece ends at portalX - overhang, a cap
-- stands on the ring's top from there to portalX, the wall's part past the
-- ring's side (2.4m from the tunnel street's edge in the mesh, stretched
-- across with the portal pieces) runs on to portalX whole,
-- and nothing else moves.
------------------------------------------------------------------------
do
	local A_CAR = "::/infrastructure/tunnel/tunnel_a_car.tunnel"
	local RING_CASES = {
		{},
		{ rtr_wall = 2 },
		{ constructOpt56 = 400, constructOpt78 = 25 },
		{ constructOpt56 = 40, constructOpt78 = 25, rtr_curvature = 5, rtr_count = 3 },
		{ rtr_ground_along = 8, rtr_ground_across = 5 },
		{ rtr_ground_along = -20, rtr_ground_across = -20, rtr_wall = 2 },
		{ rtr_ground_along = 20, rtr_ground_across = 20, constructOpt56 = 40, rtr_approach = 50 },
		{ rtr_ground_along = -8, rtr_ground_across = 3, rtr_direction = 2, rtr_side = 2 },
		{ rtr_street = 7, rtr_count = 3, rtr_wall = 1, rtr_ground_along = -20, rtr_ground_across = -20, constructOpt78 = 13 },
	}
	local function ringBuilds(p)
		return { { "ramp", function() return script.updateFn(defaultCap(), p) end },
			{ "median", function() return median.updateFn(medianCap, p) end } }
	end
	-- r without the trench walls' pieces the cut changes (anchored: the
	-- flat approach's approach_wall_ stay in the comparison)
	local CUT = { "^wall_", "^portal_cap_wall_", "^portal_side_wall_", "^portal_under_panel_" }
	local function without(r)
		local out = copyTable(r)
		local keep = {}
		for _, m in ipairs(out.subconstructions[1].models) do
			local cut = false
			for _, pattern in ipairs(CUT) do
				if type(m.tag) == "string" and m.tag:find(pattern) then cut = true end
			end
			if not cut then keep[#keep + 1] = m end
		end
		out.subconstructions[1].models = keep
		return out
	end
	-- each side's wall, cap and side pieces, stacks merged (oneBox)
	local function sideParts(r, side)
		local b = oneBox(r)
		return modelsByTagPrefix(b, "wall_" .. side .. "_"), modelsByTagPrefix(b, "portal_cap_wall_" .. side .. "_"),
			modelsByTagPrefix(b, "portal_side_wall_" .. side .. "_")
	end
	-- a piece's width across (the box model is 0.45 across) and its
	-- centreline's offset from the line through p along d (both 2D)
	local function across(t)
		return math.sqrt(t[5] * t[5] + t[6] * t[6]) * 0.45
	end
	local function offset(t, p, d)
		local len = math.sqrt(d[1] * d[1] + d[2] * d[2])
		return ((t[13] - p[1]) * -d[2] + (t[14] - p[2]) * d[1]) / len
	end
	-- t's top at its portal end, and the uncut wall u's top plane (sheared
	-- across by its own tilt, u[7] per u's across axis) at the same point:
	-- equal when t's top lies in the wall's top as before
	local function topsAtEnd(t, u)
		local px, py = t[13] + t[1], t[14] + t[2]
		local ux, uy = u[13] + u[1], u[14] + u[2]
		local s = math.sqrt(u[5] * u[5] + u[6] * u[6])
		local acrossBy = ((px - ux) * u[5] + (py - uy) * u[6]) / s
		return t[15] + t[3] + t[11], u[15] + u[3] + u[11] + u[7] / s * acrossBy
	end

	test("portal ring: tunnel_a_car's frame is 2.15m deep and 9.596m high; b_car, unknown and junk refs have none", function()
		local a = rampGeo.portalRing(A_CAR)
		eq(a.overhang, 2.15, "a_car overhang")
		eq(a.top, 9.596, "a_car top")
		eq(a.side, 2.4, "a_car side")
		deepEq(a.pieces, { 2.0, 5.0, 2.0 }, "a_car rgt / rep / lft widths")
		-- the alternate path the script falls back to (tunnelTypeRep)
		eq(rampGeo.portalRing("::/infrastructure/tunnel/tunnel/tunnel_a_car.tunnel"), a, "alternate path")
		eq(rampGeo.portalRing("::/infrastructure/tunnel/tunnel_b_car.tunnel"), nil, "b_car (wing walls, not cut)")
		for _, junk in ipairs({ "", "tunnel_a_car", "::/infrastructure/tunnel/tunnel_a_car_x.tunnel",
			"::/infrastructure/tunnel/tunnel_c_car.tunnel" }) do
			eq(rampGeo.portalRing(junk), nil, "ref " .. junk)
		end
		for _, junk in ipairs({ false, 1, {}, function() end }) do
			eq(rampGeo.portalRing(junk), nil, "a " .. type(junk))
		end
		eq(rampGeo.portalRing(nil), nil, "nil")
	end)

	test("portal ring: the side stretches with the portal pieces as the game's getSteps scales them", function()
		local a = rampGeo.portalRing(A_CAR)
		-- width: rgt 2 + lft 2 + n x rep 5, n = floor((w - 4) / 5 + 0.5),
		-- scaled to w across (bridgeutil2.lua getSteps, build 40460)
		local want = {
			[19] = 2.4,                 -- 2 + 3 x 5 + 2: as in the mesh
			[4] = 2.4,                  -- no middle piece
			[6] = 2.4 * 6 / 4,          -- n 0 (0.4 rounds down)
			[11] = 2.4 * 11 / 9,        -- n 1
			[8] = 2.4 * 8 / 9,          -- n 1 (0.8 rounds up)
			[27] = 2.4 * 27 / 29,       -- n 5 (4.6 rounds up)
			[2] = 2.4 * 2 / 4,          -- narrower than rgt + lft: n 0
		}
		for w, side in pairs(want) do near(rampGeo.portalRingSide(a, w), side, 1e-12, "width " .. w) end
		eq(rampGeo.portalRingSide({ side = 3 }, 11), 3, "no pieces: side as it is")
	end)

	test("portal ring: every street and wall, the cap reaches out to the stretched ring's side and the wall past it runs on to portalX", function()
		local cap = defaultCap()
		local both, capOnly = 0, 0
		for st = 1, #cap.streets do
			for _, wl in ipairs({ 1, 2 }) do
				local spec = rampGeo.spec(cap, defaultParams({ rtr_street = st, rtr_wall = wl }))
				local r, g = rampGeo.build(spec)
				local edgeHalf = g.halfWidth - g.extra
				local ringSide = edgeHalf + rampGeo.portalRingSide(rampGeo.portalRing(A_CAR), edgeHalf * 2)
				local inFace, outFace = g.outer - g.wall.half, g.outer + g.wall.half
				for _, side in ipairs({ -1, 1 }) do
					local tag = "street " .. st .. " wall " .. wl .. " side " .. side
					local _, caps, outs = sideParts(r, side)
					eq(#caps, 1, tag .. ": one cap")
					local c = caps[1].transf
					-- straight on level ground: y across is the model's own y
					local cIn, cOut = math.abs(c[14]) - across(c) * 0.5, math.abs(c[14]) + across(c) * 0.5
					-- (1e-3: the thick wall's box is scaled 2.667, 1.20015m
					-- across against its half 0.6, M.WALLS)
					near(cIn, inFace, 1e-3, tag .. ": the cap from the wall's inner face")
					if outFace > ringSide + rampGeo.SEAM_MIN then
						both = both + 1
						near(cOut, ringSide, 1e-9, tag .. ": the cap to the ring's side")
						eq(#outs, 1, tag .. ": the part past it")
						local o = outs[1].transf
						near(math.abs(o[14]) - across(o) * 0.5, ringSide, 1e-9, tag .. ": the part past it from the ring's side")
						near(math.abs(o[14]) + across(o) * 0.5, outFace, 1e-9, tag .. ": out to the wall's outer face")
					else
						capOnly = capOnly + 1
						near(cOut, outFace, 1e-3, tag .. ": within the ring, the cap the whole wall")
						eq(#outs, 0, tag .. ": nothing past it")
					end
				end
			end
		end
		assert(both > 0 and capOnly > 0, both .. " with a part past the ring, " .. capOnly .. " without")
	end)

	test("portal ring: both cons lay tunnel_a_car, the type the table has", function()
		for _, f in ipairs({ "ramp.con.lua", "median.con.lua" }) do
			local src = assert(io.open(root .. "/content/road_tunnel_ramp/" .. f)):read("*a")
			assert(src:find('"' .. A_CAR .. '"', 1, true), f .. " lays " .. A_CAR)
		end
	end)

	test("portal ring: ramp and median, each side's last wall ends at portalX - 2.15, the cap runs on to portalX over the ring's top, the part past the ring's side runs on whole, their tops the wall's as before", function()
		local sides, none = 0, 0
		for ci, p in ipairs(RING_CASES) do
			for _, b in ipairs(ringBuilds(p)) do
				local tag0 = b[1] .. " case " .. ci
				local r = b[2]()
				local before
				ringToPortal(function() before = b[2]() end)()
				local px = portalXOf(r)
				eq(portalXOf(before), px, tag0 .. ": the portal stays")
				for _, side in ipairs({ -1, 1 }) do
					local tag = tag0 .. " side " .. side
					local ws, caps, outs = sideParts(r, side)
					local wsB = sideParts(before, side)
					local last = ws[#ws].transf
					near(last[13] + last[1], px - 2.15, 1e-9, tag .. ": last wall ends at the ring's face")
					for _, w in ipairs(ws) do
						assert(w.transf[13] + w.transf[1] <= px - 2.15 + 1e-9, tag .. ": no wall past the face")
					end
					eq(ws[1].transf[13], wsB[1].transf[13], tag .. ": the walls start where they did")
					eq(#caps, 1, tag .. ": one cap")
					local c = caps[1].transf
					near(c[13], px - 2.15, 1e-9, tag .. ": the cap starts at the face")
					near(c[13] + c[1], px, 1e-9, tag .. ": the cap ends at the portal")
					-- across: the cap and the part past the ring's side (if
					-- any) split the wall's thickness, side by side, the cap
					-- inward (toward the streets), the other one out to the
					-- wall's outer face
					local e = { last[13] + last[1], last[14] + last[2] }
					local d = { last[1], last[2] }
					local W = across(last)
					local mid = { last[13] + last[1] * 0.5, last[14] + last[2] * 0.5 }
					-- which way is out: away from the other side's wall
					local other = select(1, sideParts(r, -side))
					local ot = other[#other].transf
					local outward = offset(ot, mid, d) < 0 and 1 or -1
					local co = outward * offset(c, e, d)
					local cw = across(c)
					near(co - cw * 0.5, -W * 0.5, 1e-9, tag .. ": the cap from the wall's inner face")
					if #outs == 0 then
						none = none + 1
						near(cw, W, 1e-9, tag .. ": no part past the ring's side, the cap as thick as the wall")
					else
						sides = sides + 1
						eq(#outs, 1, tag .. ": one part past the ring's side")
						local o = outs[1].transf
						local oo, ow = outward * offset(o, e, d), across(o)
						near(co + cw * 0.5, oo - ow * 0.5, 1e-9, tag .. ": the two meet")
						near(oo + ow * 0.5, W * 0.5, 1e-9, tag .. ": out to the wall's outer face")
						assert(ow > 0.05, tag .. ": the outer part has width")
						near(o[13], px - 2.15, 1e-9, tag .. ": the outer part from the face")
						near(o[13] + o[1], px, 1e-9, tag .. ": the outer part to the portal")
						-- whole height: from as low as the wall to its top
						local lb = wsB[#wsB].transf
						local got, want = topsAtEnd(o, lb)
						near(got, want, 1e-9, tag .. ": the outer part's top at the portal in the wall's top as before")
					end
					-- its top at the portal is the uncut wall's there (no gap
					-- under the lid)
					local lb = wsB[#wsB].transf
					local got, want = topsAtEnd(c, lb)
					near(got, want, 1e-9, tag .. ": top at the portal in the wall's top as before")
					-- its base sits on the ring, 0.3m into it at both ends at
					-- most (the shear can only take it lower)
					local roadAtPortal
					for _, e in ipairs(r.edgeLists) do
						if e.edgeType == "TUNNEL" then
							for _, n in ipairs(e.edges) do
								if math.abs(n[1][1] - px) < 1e-9 then roadAtPortal = n[1][3] end
							end
						end
					end
					assert(roadAtPortal, tag .. ": the portal node")
					-- the outer part reaches down like the wall: 1.5m under the
					-- road (lower at the portal end, the trench going down)
					for _, o in ipairs(outs) do
						assert(o.transf[15] <= roadAtPortal - 1.5 + 1e-9, tag .. string.format(": the outer part's base %.3f under the road", o.transf[15] - roadAtPortal))
					end
					local baseEnd = c[15] + c[3]
					assert(baseEnd <= roadAtPortal + 9.596 - 0.3 + 1e-9, tag .. string.format(": cap base %.3f over the ring top %.3f", baseEnd - roadAtPortal, 9.596))
					assert(baseEnd >= roadAtPortal + 9.596 - 1.5, tag .. string.format(": cap base %.3f within the ring", baseEnd - roadAtPortal))
					assert(c[11] > 0, tag .. ": the cap has height")
				end
				-- nothing but the walls and the cap moves
				deepEq(without(r), without(before), tag0 .. ": the rest as before")
			end
		end
		-- the cases have both: walls reaching past the ring's side (the
		-- descent's thickened wall) and walls within it (the cars-only street)
		assert(sides > 0 and none > 0, sides .. " sides with an outer part, " .. none .. " without")
	end)

	test("portal ring: each tunnel type its own frame; a type with none keeps the walls to portalX and no cap", function()
		local ring = rampGeo.PORTAL_RING
		local ok, err = pcall(function()
			for _, b in ipairs(ringBuilds({ rtr_ground_along = 8, rtr_ground_across = 5 })) do
				-- another depth and height for the same type
				rampGeo.PORTAL_RING = { tunnel_a_car = { overhang = 3.5, top = 8, side = 2.4 } }
				local r = b[2]()
				local px = portalXOf(r)
				for _, side in ipairs({ -1, 1 }) do
					local ws, caps = sideParts(r, side)
					near(ws[#ws].transf[13] + ws[#ws].transf[1], px - 3.5, 1e-9, b[1] .. ": wall ends at px - 3.5")
					near(caps[1].transf[13], px - 3.5, 1e-9, b[1] .. ": cap from px - 3.5")
				end
				-- only another type listed: a_car's walls run on to portalX
				rampGeo.PORTAL_RING = { tunnel_b_car = { overhang = 4, top = 7, side = 2.4 } }
				r = b[2]()
				for _, side in ipairs({ -1, 1 }) do
					local ws, caps = sideParts(r, side)
					near(ws[#ws].transf[13] + ws[#ws].transf[1], px, 1e-9, b[1] .. ": no a_car entry: wall to px")
					eq(#caps, 0, b[1] .. ": no a_car entry: no cap")
				end
			end
			-- a spec laying another type
			rampGeo.PORTAL_RING = ring
			local spec = rampGeo.spec(defaultCap(), defaultParams())
			spec.tunnelRef = "::/infrastructure/tunnel/tunnel_b_car.tunnel"
			local r, g = rampGeo.build(spec)
			for _, side in ipairs({ -1, 1 }) do
				local ws, caps = sideParts(r, side)
				near(ws[#ws].transf[13] + ws[#ws].transf[1], g.portalX, 1e-9, "b_car: wall to portalX")
				eq(#caps, 0, "b_car: no cap")
			end
		end)
		rampGeo.PORTAL_RING = ring
		assert(ok, err)
	end)

	test("portal ring: a frame deeper than the trench keeps no wall, only the cap from x = 0; one with its top over the wall's leaves no cap", function()
		local ring = rampGeo.PORTAL_RING
		local ok, err = pcall(function()
			local spec = rampGeo.spec(defaultCap(), defaultParams())
			local _, g0 = rampGeo.build(spec)
			rampGeo.PORTAL_RING = { tunnel_a_car = { overhang = g0.portalX + 5, top = 9.596, side = 2.4 } }
			local r, g = rampGeo.build(spec)
			for _, side in ipairs({ -1, 1 }) do
				local ws, caps = sideParts(r, side)
				eq(#ws, 0, "no wall left")
				eq(#caps, 1, "the cap")
				near(caps[1].transf[13], 0, 1e-9, "the cap from x = 0")
				near(caps[1].transf[13] + caps[1].transf[1], g.portalX, 1e-9, "to the portal")
			end
			rampGeo.PORTAL_RING = { tunnel_a_car = { overhang = 2.15, top = 100, side = 2.4 } }
			r = rampGeo.build(spec)
			for _, side in ipairs({ -1, 1 }) do
				local _, caps = sideParts(r, side)
				eq(#caps, 0, "a cap with no height is left out")
			end
		end)
		rampGeo.PORTAL_RING = ring
		assert(ok, err)
	end)
end

------------------------------------------------------------------------
-- The flat approach's tram track Right / Left: laid again after the build
-- with the other side's track off (tests/approach_tram_tests.lua)
------------------------------------------------------------------------
assert(loadfile(root .. "/tests/approach_tram_tests.lua"))(test, eq, root, rampGeo)

------------------------------------------------------------------------
-- 1.5: the grade target and rtr_ramp_length; the tunnel floor line
-- (tests/target_tests.lua)
------------------------------------------------------------------------
assert(loadfile(root .. "/tests/target_tests.lua"))(test, eq, near, root, {
	rampGeo = rampGeo, medianGeo = medianGeo, medianCap = medianCap, autoLen = autoLen, grade = grade,
	script = script, defaultCap = defaultCap, defaultParams = defaultParams,
})

------------------------------------------------------------------------
-- The settings panel and the tunnel type (tests/settings_tests.lua)
------------------------------------------------------------------------
assert(loadfile(root .. "/tests/settings_tests.lua"))(test, eq, near, root, {
	rampGeo = rampGeo, medianGeo = medianGeo, medianCap = medianCap,
	script = script, medianScript = median, defaultCap = defaultCap, defaultParams = defaultParams,
})

print(string.format("\n%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
