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

-- Either Auto (the shortest or the gentle one): the length comes from the
-- curvature and depth, not from the slider.
function M.isAuto(p)
	local n = lengthNumber(p)
	return n == M.AUTO or n == M.AUTO_GENTLE
end

function M.isGentle(p)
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
	local c = math.floor(value(p, "rtr_curvature", 3, 1, 5) + 0.5)
	return (M.peakSlope[c] or M.peakSlope[3]) * D / L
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

-- The ground slope (along, across; as fitGround) for a ramp of params p
-- placed with its origin at (ox, oy) and turned by angle (radians: local
-- +x = (cos, sin), +y = (-sin, cos), as the proposal's transf maps them).
-- heightAt(x, y) gives the terrain height at a world point. The ground
-- slopes' Auto (ground_auto.lua) measures with it in the GUI, where no
-- proposal transf is at hand: the same samples and fit as the line under
-- the cursor, so both read the same ground. nil when a height is not a
-- number.
function M.groundAt(p, ox, oy, angle, heightAt)
	local c, s = math.cos(angle), math.sin(angle)
	local pts = M.groundSamples(p)
	local zs = {}
	for i, pt in ipairs(pts) do
		local x, y = pt[1], pt[2]
		zs[i] = heightAt(ox + x * c - y * s, oy + x * s + y * c)
	end
	return M.fitGround(pts, zs)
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
