-- 1.5: the grade target (the bottom bar's constructOpt56, 1 .. 5) and the
-- length under rtr_ramp_length (the settings window, Auto initially).
-- The user, 2026-12-11: 「おおざっぱな角度（急/ふつう/ゆるい)と深さの2つの
-- パラメータから適切な長さを自動で計算する」「最大勾配は5段階にしましょうか」
-- 「勾配は左下セクションに。長さは設定セクションでデフォルト自動」.
-- Loaded by tests/run.lua with its helpers.
local test, eq, near, root, h = ...
local rampGeo, medianGeo, medianCap, autoLen, grade = h.rampGeo, h.medianGeo, h.medianCap, h.autoLen, h.grade
local script, defaultCap = h.script, h.defaultCap

local PEAK = grade.peakSlope[3]
local function newP(t, d, s, extra)
	local p = { constructOpt56 = t, rtr_ramp_length = 0, constructOpt78 = d, rtr_street = s }
	for k, v in pairs(extra or {}) do p[k] = v end
	return p
end

test("target: five steps, the standard shape, 400m at most", function()
	eq(table.concat(grade.TARGETS, ","), "0.1,0.15,0.2,0.28", "10 / 15 / 20 / 28%")
	eq(grade.TARGET_COUNT, 5); eq(grade.TARGET_DEFAULT, 3); eq(grade.FORM_CURVATURE, 3)
	eq(grade.AUTO_MAX, 400)
	eq(grade.RAMP_LENGTH_KEY, rampGeo.RAMP_LENGTH_KEY, "one key in both files")
	eq(grade.TARGET_KEY, rampGeo.LENGTH_KEY, "the target sits where O / P step")
	-- the deepest, gentlest case fits under the cap (why 400)
	assert(PEAK * 25 / 0.10 <= grade.AUTO_MAX, "25m at 10% fits")
end)

test("target: every street, depth 13..25 and step 1..4: the shortest 2m length that keeps the target, never under the table", function()
	for s = 1, autoLen.STREETS do
		for d = autoLen.DEPTH_MIN, autoLen.DEPTH_MAX do
			local row = autoLen.lengthFor(s, 3, d)
			local D = math.max(d, 12.55)
			local last = 0
			for t = 1, 4 do
				local tag = s .. "/" .. d .. "/" .. t
				local L = grade.lengthOf(newP(t, d, s))
				eq(L % 2, 0, tag .. " whole 2m")
				assert(L >= row, tag .. " under the table's " .. row)
				assert(L <= grade.AUTO_MAX, tag .. " over 400")
				assert(PEAK * D / L <= grade.TARGETS[t] + 1e-9, tag .. " over the target: " .. L)
				assert(L == row or PEAK * D / (L - 2) > grade.TARGETS[t] + 1e-9, tag .. " 2m shorter still keeps it: " .. L)
				-- what the line shows is what is built
				eq(rampGeo.lengthOf(newP(t, d, s), s), L, tag .. " ramp_geometry agrees")
				eq(grade.maxGrade(newP(t, d, s)) <= grade.TARGETS[t] + 1e-9, true, tag .. " the line's grade")
				if t > 1 then assert(L <= last, tag .. " a steeper step is never longer") end
				last = L
			end
			-- very steep: the table itself
			eq(grade.lengthOf(newP(5, d, s)), row, s .. "/" .. d .. " very steep is the table")
			eq(rampGeo.lengthOf(newP(5, d, s), s), row, s .. "/" .. d .. " very steep built")
		end
	end
end)

test("target: representative lengths (street 3)", function()
	-- 1.5 * D / g rounded up to 2m, never under the table
	eq(grade.lengthOf(newP(1, 18, 3)), 270, "18m at 10%")
	eq(grade.lengthOf(newP(2, 18, 3)), 180, "18m at 15%")
	eq(grade.lengthOf(newP(3, 18, 3)), 136, "18m at 20%: 135 -> 136")
	eq(grade.lengthOf(newP(4, 18, 3)), 98, "18m at 28%: 96.4 -> 98")
	eq(grade.lengthOf(newP(1, 25, 3)), 376, "25m at 10%: 375 -> 376")
	eq(grade.lengthOf(newP(3, 13, 3)), 98, "13m at 20%: 97.5 -> 98")
end)

test("target: a chosen length builds as chosen with the standard shape", function()
	local p = newP(1, 25, 3, { rtr_ramp_length = 60 })
	eq(grade.lengthOf(p), 60, "60m kept at 10%")
	eq(rampGeo.lengthOf(p, 3), 60, "built 60m")
	eq(grade.isAuto(p), false, "not Auto")
	near(grade.maxGrade(p), PEAK * 25 / 60, 1e-9, "the line shows the steeper grade it gets")
	eq(rampGeo.spec(defaultCap(), p).curvature, 3, "standard shape")
	eq(rampGeo.spec(defaultCap(), newP(5, 16, 3, { rtr_ramp_length = 40 })).L, 40, "40m")
	eq(grade.lengthOf(newP(3, 16, 3, { rtr_ramp_length = 9999 })), 400, "clamped to 400")
	eq(grade.lengthOf(newP(3, 16, 3, { rtr_ramp_length = 5 })), 40, "clamped to 40")
	-- junk and NaN read as Auto
	eq(grade.isAuto(newP(3, 16, 3, { rtr_ramp_length = "x" })), true, "junk: Auto")
	eq(grade.isAuto(newP(3, 16, 3, { rtr_ramp_length = 0 / 0 })), true, "NaN: Auto")
	eq(rampGeo.isAutoLength(newP(3, 16, 3)), true, "ramp_geometry: Auto")
	eq(rampGeo.isGentleAuto(newP(3, 16, 3)), false, "never the old gentle Auto")
end)

test("target: the ramp and the median build it", function()
	local cap = defaultCap()
	local r = script.updateFn(cap, h.defaultParams({ constructOpt56 = 1, rtr_ramp_length = 0, constructOpt78 = 18 }))
	-- the runout's far end: the length, then the 30m runout
	near(r.edgeLists[#r.edgeLists].edges[2][1][1], 270 + 30, 1e-6, "built 270m at 10%")
	near(r.edgeLists[#r.edgeLists].edges[2][1][3], -18, 1e-6, "the tunnel end's road at -D (the floor line's z)")
	eq(rampGeo.spec(cap, newP(1, 18, 3)).L, 270, "ramp spec 270m at 10%")
	eq(rampGeo.spec(cap, newP(1, 18, 3)).curvature, 3, "standard shape")
	-- the median's centre street picks its table row
	local s = medianGeo.spec(medianCap, newP(5, 20, 3))
	eq(s.L, autoLen.lengthFor(3, 3, 20), "median very steep: the table")
	eq(medianGeo.spec(medianCap, newP(3, 20, 3)).L, grade.targetLength(autoLen.lengthFor(3, 3, 20), 3, 20), "median Normal")
	eq(medianGeo.spec(medianCap, newP(2, 16, 3, { rtr_ramp_length = 70 })).L, 70, "median chosen length")
end)

test("target: the placed mark pins the Auto length under rtr_ramp_length; the target stays", function()
	local placed = require "road_tunnel_ramp::/road_tunnel_ramp/placed_mark.lua"
	local p = newP(2, 20, 3)
	local out = placed.marked(p, "road_tunnel_ramp/ramp.con")
	eq(out.rtr_ramp_length, grade.lengthOf(p), "pinned")
	eq(out.constructOpt56, 2, "target untouched (not a length)")
	eq(p.rtr_ramp_length, 0, "the construction's own params untouched")
	eq(rampGeo.isNewForm(out), true, "still the new form")
	eq(rampGeo.spec(defaultCap(), out).L, grade.lengthOf(p), "a rebuild keeps the length")
	local m = placed.marked(newP(4, 18, 3), "road_tunnel_ramp/median.con")
	eq(m.rtr_ramp_length, grade.targetLength(autoLen.lengthFor(3, 3, 18), 4, 18), "median pinned")
	eq(m.constructOpt56, 4, "median target untouched")
end)

test("target: ramps placed before 1.5 keep their shape and length", function()
	local cap = defaultCap()
	-- a chosen length with a curvature
	eq(rampGeo.spec(cap, { constructOpt56 = 60, constructOpt78 = 20, rtr_curvature = 5 }).L, 60, "60m")
	eq(rampGeo.spec(cap, { constructOpt56 = 60, constructOpt78 = 20, rtr_curvature = 5 }).curvature, 5, "very steep shape")
	eq(rampGeo.spec(cap, { constructOpt56 = 400, rtr_curvature = 1 }).L, 400, "400m, not a target")
	-- Auto 0 and Auto gentle -1 with their curvature
	eq(rampGeo.spec(cap, { constructOpt56 = 0, constructOpt78 = 20, rtr_curvature = 4, rtr_street = 3 }).L,
		autoLen.lengthFor(3, 4, 20), "Auto")
	local gentle = 2 * math.ceil(grade.peakSlope[4] * 20 / grade.GENTLE_GRADE / 2 - 1e-9)
	eq(rampGeo.spec(cap, { constructOpt56 = -1, constructOpt78 = 20, rtr_curvature = 4, rtr_street = 3 }).L,
		math.max(autoLen.lengthFor(3, 4, 20), gentle), "Auto gentle")
	eq(grade.isGentle({ constructOpt56 = -1, rtr_curvature = 4 }), true, "gentle read")
	-- before 1.4: rtr_length
	eq(rampGeo.spec(cap, { rtr_length = 300, rtr_curvature = 2 }).L, 300, "rtr_length")
	eq(rampGeo.spec(cap, { rtr_length = 3 }).L, 40, "rtr_length 3 is a length (clamped), not a target")
	eq(rampGeo.curvatureOf({ rtr_length = 3 }), 3, "and keeps its curvature reading")
	-- even 3 under constructOpt56 is a length when rtr_curvature is there
	eq(grade.lengthOf({ constructOpt56 = 3, rtr_curvature = 2 }), 40, "old form: 3m clamped to 40")
	eq(rampGeo.curvatureOf({ constructOpt56 = 3, rtr_curvature = 2 }), 2, "old curvature")
	-- the engine filling 1.5's new key with its initial value into an old ramp
	eq(rampGeo.spec(cap, { constructOpt56 = 60, rtr_curvature = 2, rtr_ramp_length = 0 }).L, 60, "new key ignored")
	-- the placed mark pins the old key for old ramps, as 1.4 did
	local placed = require "road_tunnel_ramp::/road_tunnel_ramp/placed_mark.lua"
	local out = placed.marked({ constructOpt56 = 0, constructOpt78 = 20, rtr_curvature = 4, rtr_street = 3 }, "road_tunnel_ramp/ramp.con")
	eq(out.constructOpt56, autoLen.lengthFor(3, 4, 20), "old Auto pinned in constructOpt56")
	eq(out.rtr_ramp_length, nil, "no new key")
end)

test("target: isNewForm, targetOf and targetLength on nil, empty, junk and out-of-range values", function()
	eq(grade.isNewForm(nil), false, "nil")
	eq(grade.isNewForm({}), false, "empty")
	eq(grade.isNewForm("x"), false, "a string")
	eq(grade.isNewForm({ constructOpt56 = 0 }), false, "0: old Auto")
	eq(grade.isNewForm({ constructOpt56 = -1 }), false, "-1: old gentle")
	eq(grade.isNewForm({ constructOpt56 = 6 }), false, "6")
	eq(grade.isNewForm({ constructOpt56 = 40 }), false, "40")
	eq(grade.isNewForm({ constructOpt56 = "x" }), false, "junk")
	eq(grade.isNewForm({ constructOpt56 = 0 / 0 }), false, "NaN")
	eq(grade.isNewForm({ constructOpt56 = 3 }), true, "3")
	eq(grade.isNewForm({ constructOpt56 = "3" }), true, "\"3\"")
	eq(grade.isNewForm({ constructOpt56 = 1 }), true, "1"); eq(grade.isNewForm({ constructOpt56 = 5 }), true, "5")
	eq(grade.isNewForm({ constructOpt56 = 3, rtr_curvature = 3 }), false, "rtr_curvature: old")
	eq(grade.isNewForm({ constructOpt56 = 3, rtr_length = 60 }), false, "rtr_length: old")
	eq(grade.isNewForm({ rtr_ramp_length = 0 }), true, "the length key alone")
	eq(rampGeo.isNewForm({ constructOpt56 = 2 }), true, "ramp_geometry delegates")
	eq(rampGeo.lengthKeyOf({ constructOpt56 = 2 }), "rtr_ramp_length")
	eq(rampGeo.lengthKeyOf({ constructOpt56 = 60 }), "constructOpt56")
	eq(rampGeo.lengthKeyOf(nil), "constructOpt56")
	eq(grade.targetOf({}), 3, "missing: Normal")
	eq(grade.targetOf(nil), 3, "nil: Normal")
	eq(grade.targetOf({ constructOpt56 = "x" }), 3, "junk: Normal")
	eq(grade.targetOf({ constructOpt56 = 9 }), 5, "clamped up")
	eq(grade.targetOf({ constructOpt56 = 1.4 }), 1, "rounded")
	-- targetLength's own edges
	eq(grade.targetLength(nil, 3, 16), 120, "no table: the 40% floor (60), then 20%: 1.5*16/0.2 = 120")
	eq(grade.targetLength(56, nil, 13), 98, "no target: Normal")
	eq(grade.targetLength(56, 5, 13), 56, "very steep: the table")
	eq(grade.targetLength(56, 0, 13), grade.targetLength(56, 1, 13), "under 1: the gentlest")
	eq(grade.targetLength(56, 7, 13), 56, "over 5: the table")
	eq(grade.targetLength(500, 1, 25), 400, "never past 400")
	eq(grade.targetLength(56, 3, nil), 120, "no depth: 16m")
	eq(grade.targetLength(0 / 0, 3, 16), 120, "NaN table: the formula")
	eq(grade.lengthOf({ constructOpt56 = 3, rtr_ramp_length = 0, constructOpt78 = 99 }),
		grade.lengthOf(newP(3, 25, 3)), "depth clamped to 25")
end)

------------------------------------------------------------------------
-- The tunnel floor line under the build cursor (統括 2026-12-11, the user
-- 「はい」): 「トンネル底: 標高 −14.7 m（深さ 18 m）」.
------------------------------------------------------------------------
local function identity(z)
	return { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, z, 1 }
end

test("floor: the tunnel end's road lies the depth below the origin", function()
	local e, D = grade.tunnelFloor(newP(3, 18, 3), identity(3.3))
	near(e, 3.3 - 18, 1e-9, "18m"); eq(D, 18)
	e, D = grade.tunnelFloor(newP(3, 13, 3), identity(100))
	near(e, 87, 1e-9, "13m"); eq(D, 13)
	e, D = grade.tunnelFloor(newP(3, 25, 3), identity(0))
	near(e, -25, 1e-9, "25m"); eq(D, 25)
	-- under the roof cover's minimum: built at 12.55
	e, D = grade.tunnelFloor({ constructOpt56 = 3, constructOpt78 = 10 }, identity(0))
	near(e, -12.55, 1e-9, "10m -> 12.55"); near(D, 12.55, 1e-9)
	e, D = grade.tunnelFloor({ constructOpt56 = 3, constructOpt78 = 18 }, identity(0), 20)
	near(D, 22, 1e-9, "a taller tunnel: + 2")
	-- an old ramp reads the same way
	near(grade.tunnelFloor({ constructOpt56 = 60, rtr_curvature = 2, constructOpt78 = 16 }, identity(5)), -11, 1e-9, "old ramp")
	-- a tilted construction: the end lies along local x (length + runout)
	local m = identity(10); m[3] = 0.01
	local L = grade.lengthOf(newP(3, 18, 3))
	near(grade.tunnelFloor(newP(3, 18, 3), m, nil, 30), 10 + (L + 30) * 0.01 - 18, 1e-9, "tilted")
	-- nil, empty, junk
	eq(grade.tunnelFloor(newP(3, 18, 3), nil), nil, "nil transf")
	eq(grade.tunnelFloor(newP(3, 18, 3), {}), nil, "empty transf")
	eq(grade.tunnelFloor(newP(3, 18, 3), identity(0 / 0)), nil, "NaN")
	eq(grade.tunnelFloor(newP(3, 18, 3), identity(math.huge)), nil, "inf")
	eq(grade.tunnelFloor(newP(3, 18, 3), "x"), nil, "a string")
	near(grade.tunnelFloor(nil, identity(0)), -16, 1e-9, "nil params: 16m")
	near(grade.tunnelFloor({}, identity(0)), -16, 1e-9, "empty params: 16m")
end)

test("floor: the line's format", function()
	local en = "Tunnel floor: elevation {elevation} m (depth {depth} m)"
	local ja = "トンネル底: 標高 {elevation} m（深さ {depth} m）"
	eq(grade.formatFloorLine(ja, -14.7, 18), "トンネル底: 標高 -14.7 m（深さ 18 m）", "ja as asked")
	eq(grade.formatFloorLine(en, -14.7, 18), "Tunnel floor: elevation -14.7 m (depth 18 m)", "en as asked")
	eq(grade.formatFloorLine(en, 87, 13), "Tunnel floor: elevation 87.0 m (depth 13 m)", "13m, one decimal")
	eq(grade.formatFloorLine(en, -25.04, 25), "Tunnel floor: elevation -25.0 m (depth 25 m)", "25m")
	eq(grade.formatFloorLine(en, -0.01, 12.55), "Tunnel floor: elevation 0.0 m (depth 12.6 m)", "no -0.0; 12.55")
	eq(grade.formatFloorLine(en, 123.456, 16), "Tunnel floor: elevation 123.5 m (depth 16 m)", "rounded")
	eq(grade.formatFloorLine(nil, 1, 2), nil, "nil template")
	eq(grade.formatFloorLine("no slots", 1, 2), "no slots", "a translation without the slots")
end)
