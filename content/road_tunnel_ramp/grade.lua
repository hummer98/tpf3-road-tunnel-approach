-- Pure helpers for the build-cursor grade line (no engine access, so the
-- tests can check them against the edges ramp.script.lua emits).
local M = {}

-- The approach's range from ramp_geometry.lua (APPROACH_MIN ..), so the
-- samples start where the built approach does. Loaded under pcall: this
-- file also runs in build 40456's proposal script state, where a mod's
-- require is untried. Same order as rtr_proposal.script.lua getGrade:
-- require, then ug_require when require is missing or fails. Without
-- either the samples keep 1.2.2's reading, 2..50m (only the slope line's
-- sampling moves).
local GEOMETRY = "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
local okGeometry, geometry = false, nil
if type(require) == "function" then okGeometry, geometry = pcall(require, GEOMETRY) end
if not (okGeometry and type(geometry) == "table") and type(ug_require) == "function" then
	okGeometry, geometry = pcall(ug_require, GEOMETRY)
end
if not (okGeometry and type(geometry) == "table" and geometry.APPROACH_MIN) then geometry = nil end

-- Peak slope of each curvature profile in units of D / L (the profile
-- blends in ramp_geometry.lua: Shallow .. Very steep).
M.peakSlope = { 1.25, 1.375, 1.5, 1.6875, 1.875 }

-- Same fallbacks and clamps as ramp_geometry.spec, so the line
-- matches what is actually built when a param is missing or odd.
-- Keys as in ramp_geometry.lua (LENGTH_KEY, DEPTH_KEY, OLD_KEYS), written
-- out here because that file may not load in the proposal script state.
local LENGTH_KEY, DEPTH_KEY = "constructOpt56", "constructOpt78"
local OLD_KEYS = { [LENGTH_KEY] = "rtr_length", [DEPTH_KEY] = "rtr_depth" }
M.LENGTH_KEY, M.DEPTH_KEY, M.OLD_KEYS = LENGTH_KEY, DEPTH_KEY, OLD_KEYS

local function value(p, key, default, lo, hi)
	-- the old key wins, as in ramp_geometry.value
	local v = p and OLD_KEYS[key] and p[OLD_KEYS[key]]
	if v == nil and p then v = p[key] end
	local n = tonumber(v)
	if not n or n ~= n then n = default end
	return math.max(lo, math.min(hi, n))
end

-- The length slider's Auto (ramp_geometry.lua AUTO_LENGTH, written out
-- as the keys are).
M.AUTO = 0
M.LIMIT = 0.40  -- the street templates' maxSlope (tools/auto_length.py)
-- The gentle Auto (ramp_geometry.lua AUTO_GENTLE, why its number there)
-- and the steepest grade it builds. One place for the 25%: the user asked
-- for a setting between the shortest Auto and a hand-picked length
-- (2026-12-11, D-20261211-10: 「景観上、かならずしも最短（急角度）で作りたい
-- わけではないので、自動設定にもう一つ中間的な設定がほしいです。」).
M.AUTO_GENTLE = -1
M.GENTLE_GRADE = 0.25

local function lengthNumber(p)
	if type(p) ~= "table" then return nil end
	local v = p[OLD_KEYS[LENGTH_KEY]]
	if v == nil then v = p[LENGTH_KEY] end
	return tonumber(v)
end

-- 1.5's menu (the user, 2026-12-11: 「おおざっぱな角度（急/ふつう/ゆるい)と
-- 深さの2つのパラメータから適切な長さを自動で計算する」「最大勾配は5段階に
-- しましょうか」「勾配は左下セクションに。長さは設定セクションでデフォルト
-- 自動」): the bottom bar's constructOpt56, which O / P step, holds a
-- target for the steepest grade (1 .. 5, TARGETS), the descent always has
-- the standard shape (FORM_CURVATURE), and the length moved to the settings
-- window under RAMP_LENGTH_KEY (AUTO there: the shortest length that keeps
-- the target). The keys stay where the engine's step keys find them.
M.TARGET_KEY = LENGTH_KEY
M.RAMP_LENGTH_KEY = "rtr_ramp_length"
-- Target grades, very gentle .. steep; the fifth, very steep, is the
-- shortest length the game takes (auto_length.lua's row), no grade of its
-- own. The labels in strings.json write these out.
M.TARGETS = { 0.10, 0.15, 0.20, 0.28 }
M.TARGET_COUNT, M.TARGET_DEFAULT = 5, 3
M.FORM_CURVATURE = 3
-- The longest Auto length: ramps up to 400m were built before 1.4 and are
-- still read (ramp_geometry.lengthOf's clamp); the menu's deepest, gentlest
-- case asks for 1.5 * 25 / 0.10 = 375m, 376m in 2m steps.
M.AUTO_MAX = 400

-- Which menu placed p. Ramps placed before 1.5 hold rtr_curvature (every
-- menu since the first had it) or the pre-1.4 rtr_length, and their
-- constructOpt56 is a length: 40 .. 400, or Auto's 0 / -1, never 1 .. 5.
-- Their settings window could not change it (never postConstructionModifiable),
-- so a value of 1 .. 5 there is 1.5's target; with no constructOpt56 at all,
-- 1.5's own length key tells. Anything else (nil, {}, junk) reads as before.
function M.isNewForm(p)
	if type(p) ~= "table" then return false end
	if p.rtr_curvature ~= nil or p[OLD_KEYS[LENGTH_KEY]] ~= nil then return false end
	local t = p[LENGTH_KEY]
	if t == nil then return p[M.RAMP_LENGTH_KEY] ~= nil end
	t = tonumber(t)
	return t ~= nil and t >= 1 and t <= M.TARGET_COUNT
end

-- The target's number 1 .. 5 (whole; the initial 3 when missing or junk).
function M.targetOf(p)
	return math.floor(value(p, LENGTH_KEY, M.TARGET_DEFAULT, 1, M.TARGET_COUNT) + 0.5)
end

-- The slope shape's number: the standard one in 1.5's form.
function M.curvatureOf(p)
	if M.isNewForm(p) then return M.FORM_CURVATURE end
	return math.floor(value(p, "rtr_curvature", 3, 1, 5) + 0.5)
end

-- 1.5's length number: nil for Auto (missing, junk, AUTO), else a length.
local function rampLengthNumber(p)
	local n = tonumber(p and p[M.RAMP_LENGTH_KEY])
	if n == nil or n ~= n or n == M.AUTO then return nil end
	return n
end

-- The shortest length (m) whose steepest grade (maxGrade's formula, the
-- standard shape) keeps target t (1 .. 4), in 2m steps from shortest, the
-- shortest the game takes for the street and depth (the table's row; the
-- formula at LIMIT when nil). Target 5 is shortest itself. Never past
-- AUTO_MAX.
function M.targetLength(shortest, t, D)
	D = math.max(tonumber(D) or 16, 12.55)
	local peak = M.peakSlope[M.FORM_CURVATURE]
	local L = tonumber(shortest)
	if not L or L ~= L then L = 2 * math.ceil(peak * D / M.LIMIT / 2 - 1e-9) end
	t = math.floor((tonumber(t) or M.TARGET_DEFAULT) + 0.5)
	local g = M.TARGETS[t]
	if g == nil and t < 1 then g = M.TARGETS[1] end
	if g ~= nil then
		while L < M.AUTO_MAX and peak * D / L > g + 1e-9 do L = L + 2 end
	end
	return math.min(L, M.AUTO_MAX)
end

-- Either Auto (the shortest or the gentle one, or 1.5's): the length comes
-- from the curvature (target) and depth, not from the slider.
function M.isAuto(p)
	if M.isNewForm(p) then return rampLengthNumber(p) == nil end
	local n = lengthNumber(p)
	return n == M.AUTO or n == M.AUTO_GENTLE
end

function M.isGentle(p)
	if M.isNewForm(p) then return false end
	return lengthNumber(p) == M.AUTO_GENTLE
end

-- The gentle Auto's length for curvature c and depth D: the grade formula
-- (as maxGrade: peak * D / L, D at least the tunnel's 12.55) at
-- GENTLE_GRADE, up to a whole 2m. Never shorter than shortest, the
-- shortest Auto's length for the same ramp: on a street whose measured
-- shortest is longer (the table goes past the formula where the street
-- template bends less), gentle must not build a steeper ramp than Auto.
function M.gentleLength(shortest, c, D)
	c = tonumber(c) or 3
	D = tonumber(D) or 16
	local peak = M.peakSlope[math.floor(c + 0.5)] or M.peakSlope[3]
	local L = 2 * math.ceil(peak * math.max(D, 12.55) / M.GENTLE_GRADE / 2 - 1e-9)
	shortest = tonumber(shortest)
	if shortest and shortest > L then L = shortest end
	return math.min(L, 400)
end

-- The descent's length (m) built from p, as ramp_geometry.lengthOf: Auto
-- (the gentle one: gentleLength over it) is looked up for p.rtr_street
-- (the median's numbers are the ramp's), the ramp's initial 3 when
-- missing. Without ramp_geometry (not loadable in this state) Auto
-- takes the grade formula at LIMIT, up to a whole 2m: the measured
-- lengths' floor, so the line shows no grade over 40%.
function M.lengthOf(p)
	if M.isNewForm(p) then
		local n = rampLengthNumber(p)
		if n then return math.max(40, math.min(400, n)) end
		local D = value(p, DEPTH_KEY, 16, 10, 25)
		local shortest = geometry and geometry.autoLengthFor
			and geometry.autoLengthFor(value(p, "rtr_street", 3, 1, 8), M.FORM_CURVATURE, D)
		return M.targetLength(shortest, M.targetOf(p), D)
	end
	if M.isAuto(p) then
		local c = value(p, "rtr_curvature", 3, 1, 5)
		local D = value(p, DEPTH_KEY, 16, 10, 25)
		local L = geometry and geometry.autoLengthFor and geometry.autoLengthFor(value(p, "rtr_street", 3, 1, 8), c, D)
		if not L then
			local peak = M.peakSlope[math.floor(c + 0.5)] or M.peakSlope[3]
			L = 2 * math.ceil(peak * math.max(D, 12.55) / M.LIMIT / 2 - 1e-9)
		end
		if M.isGentle(p) then return M.gentleLength(L, c, D) end
		return L
	end
	return value(p, LENGTH_KEY, 100, 40, 400)
end

-- Steepest grade (fraction, 0.24 = 24%) of the ramp built from params p.
function M.maxGrade(p, tunnelHeight)
	local L = M.lengthOf(p)
	local D = value(p, DEPTH_KEY, 16, 10, 25)
	D = math.max(D, (tunnelHeight or 10.55) + 2)
	local c = M.curvatureOf(p)
	return (M.peakSlope[c] or M.peakSlope[3]) * D / L
end

-- The tunnel floor where the ramp's tunnel ends: the elevation (m) of the
-- road there, and the depth it is built at. The descent's road is laid at
-- the construction's origin height minus the profile (ramp_geometry.lua:
-- node() adds nothing to z, the approach's edges run at z 0, the runout's
-- at z -D with D at least tunnelHeight + 2; the ground slope options move
-- the walls and the terrain, not the road), so the tunnel's end lies
-- D below the origin. transf: the construction's Mat4f as numbers by
-- index (column-major, 1-based: 3 / 7 / 11 the z of local x / y / z, 15
-- the origin's z); only 15 is needed, the rest tilt the point when given.
-- nil when the origin's z is not a number.
function M.tunnelFloor(p, transf, tunnelHeight, runout)
	local function num(i)
		local v = type(transf) == "table" and tonumber(transf[i]) or nil
		if v ~= nil and v == v and v ~= math.huge and v ~= -math.huge then return v end
		return nil
	end
	local z0 = num(15)
	if z0 == nil then return nil end
	local D = math.max(value(p, DEPTH_KEY, 16, 10, 25), (tunnelHeight or 10.55) + 2)
	local x = M.lengthOf(p) + (tonumber(runout) or 0)
	local zx, zz = num(3) or 0, num(11) or 1
	return z0 + x * zx - D * zz, D
end

-- Whole metres as "18", others with one decimal: the menu's depths are whole.
local function metres1(v)
	if math.abs(v - math.floor(v + 0.5)) < 0.05 then return string.format("%d", math.floor(v + 0.5)) end
	return string.format("%.1f", v)
end

-- template holds {elevation} and {depth}, e.g. "Tunnel floor: elevation
-- {elevation} m (depth {depth} m)". The elevation always has one decimal
-- (no "-0.0"); a non-string template (a missing translation) comes back
-- as it is.
function M.formatFloorLine(template, elevation, depth)
	if type(template) ~= "string" then return template end
	if math.abs(elevation) < 0.05 then elevation = 0 end
	local e = string.format("%.1f", elevation):gsub("%%", "%%%%")
	local d = metres1(depth):gsub("%%", "%%%%")
	return (template:gsub("{elevation}", e):gsub("{depth}", d))
end

-- autoTail (Auto only): the length it builds, e.g. " (Auto: 76m)",
-- appended as given.
function M.formatLine(label, grade, autoTail)
	return string.format("%s: %.1f%%", label, grade * 100) .. (autoTail or "")
end

-- tail holds {length}, e.g. " (Auto: {length}m)".
function M.formatAutoTail(tail, length)
	return (tail:gsub("{length}", (string.format("%d", length):gsub("%%", "%%%%"))))
end

-- The gentle Auto's line under the cursor names the grade it keeps
-- ({grade}, GENTLE_GRADE in whole percent) rather than a word like
-- "gentle", which the slope curvature already uses for one of its
-- shapes; the number stays here.
-- A non-string (a missing translation) comes back as it is.
function M.formatGentle(template)
	if type(template) ~= "string" then return template end
	return (template:gsub("{grade}", string.format("%d", math.floor(M.GENTLE_GRADE * 100 + 0.5))))
end

-- Points (x along the ramp from its trench start, y to its left; the
-- construction's own frame) where the ground is sampled for the slope
-- line: the approach and the descent, the centre line and 10m each side.
-- The median approach places its centre as the full-width ramp places its
-- street (the same snap point and approach), so both sample alike.
function M.groundSamples(p)
	local L = M.lengthOf(p)
	local approach = geometry
		and value(p, "rtr_approach", geometry.APPROACH_DEFAULT, geometry.APPROACH_MIN, geometry.APPROACH_MAX)
		or value(p, "rtr_approach", 20, 2, 50)
	local pts = {}
	for i = 0, 8 do
		local x = -approach + (L + approach) * i / 8
		for _, y in ipairs({ -10, 0, 10 }) do pts[#pts + 1] = { x, y } end
	end
	return pts
end

-- Least-squares plane z = c + bx*x + by*y through the samples, returned
-- in the build menu's convention: along = % rise toward the tunnel (+x),
-- across = % rise to the right facing the tunnel (-y). nil when the
-- points don't span a plane.
function M.fitGround(pts, zs)
	local n, sx, sy, sxx, syy, sxy, sz, sxz, syz = 0, 0, 0, 0, 0, 0, 0, 0, 0
	for i, pt in ipairs(pts) do
		local x, y, z = pt[1], pt[2], zs[i]
		if type(z) ~= "number" or z ~= z then return nil end
		n = n + 1
		sx, sy, sz = sx + x, sy + y, sz + z
		sxx, syy, sxy = sxx + x * x, syy + y * y, sxy + x * y
		sxz, syz = sxz + x * z, syz + y * z
	end
	-- Cramer's rule on the normal equations [n sx sy; sx sxx sxy; sy sxy syy].
	local function det(a, b, c, d, e, f, g, h, k)
		return a * (e * k - f * h) - b * (d * k - f * g) + c * (d * h - e * g)
	end
	local d = det(n, sx, sy, sx, sxx, sxy, sy, sxy, syy)
	if math.abs(d) < 1e-9 then return nil end
	local bx = det(n, sz, sy, sx, sxz, sxy, sy, syz, syy) / d
	local by = det(n, sx, sz, sx, sxx, sxz, sy, sxy, syz) / d
	return bx * 100, -by * 100
end

local function signedPercent(v)
	-- No "-0.0%" for a level ground.
	if math.abs(v) < 0.05 then return "0.0%" end
	return string.format("%+.1f%%", v)
end

-- template holds {along} and {across}, e.g. "Ground: along {along}, ...".
function M.formatGroundLine(template, along, across)
	local a = signedPercent(along):gsub("%%", "%%%%")
	local c = signedPercent(across):gsub("%%", "%%%%")
	return (template:gsub("{along}", a):gsub("{across}", c))
end

-- This mod's constructions that take the ground slope options and so get
-- the cursor lines: the full-width ramp and the median approach (same
-- length / depth / curvature / approach params and clamps up to 100m).
local OWN = { "road_tunnel_ramp/ramp.con", "road_tunnel_ramp/median.con" }

-- True when any of the construction files is the median approach (its
-- rtr_street starts on the cars-only 8, the ramp's on 3).
function M.isMedian(constructions)
	for i = 1, #(constructions or {}) do
		local f = constructions[i]
		if type(f) == "string" and f:find(OWN[2], 1, true) then return true end
	end
	return false
end

-- True when any of the builder's construction files is one of them.
function M.isRamp(constructions)
	for i = 1, #(constructions or {}) do
		local f = constructions[i]
		if type(f) == "string" then
			for _, own in ipairs(OWN) do
				if f:find(own, 1, true) then return true end
			end
		end
	end
	return false
end

return M
