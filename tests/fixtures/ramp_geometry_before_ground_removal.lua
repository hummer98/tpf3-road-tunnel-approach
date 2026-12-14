-- ramp_geometry.lua as it stood at 90c8a94, before the ground slopes were removed (tests/run.lua)
-- The full-width tunnel ramp's shape (moved out of ramp.script.lua), so the
-- median approach can build the same descent, walls, coping, lid, terrain,
-- tunnel and underground runout as its centre and lay its own side streets
-- beside it. The user built that form by hand from the full-width ramp
-- and two side streets (one place at each end, 4 <-> (1)+2+(1)), and asked
-- for the median to be rebuilt that way: 「1. 作り直してください」.
--
-- No engine access here (the caller resolves the tunnel resource), so the
-- module holds no state and the tests can run it offline. Loaded with
-- require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua" [source:
-- the construction script tunnel_junction_template's tjt.script.lua requires
-- "tunnel_junction_template::/..." this way, and it was placed in game
-- without errors, 2026-11-23 e2e; vanilla's depot scripts require
-- "::/scripts/construction/constructionutil.lua"]. require keeps the module
-- loaded, so a changed copy may need a game restart to be picked up [guess].
--
-- M.spec(cap, p)  reads the full-width ramp's menu into a spec
-- M.layout(spec)  the dimensions (and the height functions) of the body
-- M.build(spec)   the construction result, and the layout it used
-- A spec: street = { ref, width, oneWay, descent }, count, L, D, curvature,
-- direction, side, approach, gx, gy, wall (one of M.WALLS), lidLength (the
-- portal cover's whole length; nil counts as M.LID_DEFAULT), tunnelRef,
-- tunnelHeight, tramLanes / tramPower (M.tramRef; nil lanes: no track),
-- handOver (nil counts as true), approachDepotStyle (read
-- only when handOver is false; nil counts as false). A construction building on
-- this module starts from M.spec(cap, p) and replaces street and count,
-- so the other fields keep the menu's defaults and clamps (the median
-- approach does so: median_geometry.lua);
-- M.layout refuses a spec with a number missing rather than lay the body
-- out from nil.

local M = {}

-- The Auto lengths (tools/auto_length.py writes it from the measured table).
local auto = require "road_tunnel_ramp::/road_tunnel_ramp/auto_length.lua"
-- The ground slope sliders' Auto (its value carries the measured slope).
-- (frozen copy: ground_auto.lua, removed with it, is passed in frozen
-- beside it, tests/run.lua)
local groundAuto = ...
local tunnelType = require "road_tunnel_ramp::/road_tunnel_ramp/tunnel_type.lua"

-- The retaining wall's cross-section, per side, measured from the street
-- template's outer edge (rtr_wall). Every number is the distance out from
-- the wall centreline (outer = street edge + centre), written out so the
-- thick one gives bit-for-bit the body built before the option.
-- The wall and coping are the mod's part models (M.WALL_MODELS), each a
-- 1 x 0.45 x 1 box (boundingInfo y -0.225..0.225) stretched by each
-- model's transf, so both widths are the same models at another scale
-- [source: walls/*.mdl, tools/wall_models.py].
--   thin  (1.5m): the wall's inner face on the street edge, a 1.0m wall,
--         a 0.5m top band and no coping overhang; a 0.25m wall-type parapet
--         stands on the wall's inner edge, 1.1m over the ground (the Ken-O
--         Expressway's U-wall cut, Nishimatsu technical report vol. 37;
--         research notes: median_ramp_widths/retaining_wall_research.md).
--         It was 2.0m with 0.5m clear (the shoulder of a type-4 road, Road
--         Structure Ordinance art. 8); the street template's own margin
--         outside its lanes (the cars-only street's 0.5m shoulder, the
--         others' sidewalks or shoulders) now takes that place (the user,
--         2026-11-24: 「擁壁側の路肩はなくして」).
--   thick (3.4m): the earlier body, 0.4m clear, a 1.2m wall, the coping
--         1.8m past it.
-- half: half the wall's thickness, scale its model's y scale (2.667 for
-- the thick wall as before, not 1.2 / 0.45), copingIn / copingOut the
-- coping's edges, shoulderIn / shoulderOut the banks' terrain faces,
-- floor the trench floor faces' edge (under the wall).
M.WALLS = {
	{ key = "thin", centre = 0.5, half = 0.5, scale = 1.0 / 0.45,
	  copingIn = 0.55, copingOut = 1.0, shoulderIn = 0.55, shoulderOut = 5.6, floor = 0.4,
	  parapet = { thickness = 0.25, top = 1.1 } },
	{ key = "thick", centre = 1.0, half = 0.6, scale = 2.667,
	  copingIn = 0.65, copingOut = 2.4, shoulderIn = 0.65, shoulderOut = 7, floor = 0.4 },
}
M.WALL_THICK = 2

-- The game keeps the terrain's height on a grid of points 1m apart and
-- draws it as triangles between them; seen across a wall that runs at an
-- angle to the grid, one triangle spans up to sqrt(2) = 1.41m [measured
-- 2026-11-26 TC4: the 1m points; guess: the triangles' diagonal]. So where
-- the trench floor's faces end (F) and the ground's faces begin, the slope
-- between the two heights can reach up to GRID_REACH either way. With the
-- thin wall the floor ended 0.9m past the wall's inner face (I) and the top
-- 0.6m further out (C), and that slope showed outside the top as a narrow
-- groove, deeper toward the portal (TC4: 0.85m against the ground's 5.0m,
-- 9.5-10m from the centre line; the user: 「擁壁に沿って、だんだん深くなる
-- ような細い溝がみえます。」). Hidden, it needs I + GRID_REACH <= F and
-- F + GRID_REACH <= C: the slope then lies under the wall and its top.
M.GRID_REACH = 1.42

-- The wall beside the descent, where the street is laid without its
-- sidewalks (or the highways' wide shoulders): extra is the width taken off
-- each side (street.width - descent.width) / 2, and it goes to the wall
-- (the user: 「要望として全体の幅を増やすのはしたくない」, so the outer edge
-- of the top, C, stays where it was). The wall is extra thicker inward, its
-- inner face on the descent's edge (plus the thick wall's 0.4m clearance),
-- the top band reaches in over it as before (0.05m past its inner face),
-- and the banks end where they did. The floor and the banks then meet
-- halfway between I and C (floor = shoulderIn), so both slopes of
-- GRID_REACH stay inside the band when it is 2 * GRID_REACH or wider. Every
-- number stays relative to the wall's centreline (outer), as in M.WALLS.
-- extra 0 (the cars-only street, the flat approach) is w itself, so those
-- keep the body as it was to the bit.
function M.descentWall(w, extra)
	if not extra or extra <= 0 then return w end
	local d = {}
	for k, v in pairs(w) do d[k] = v end
	local h = extra * 0.5
	d.extra = extra
	d.centre = w.centre + h
	d.half = w.half + h
	-- the wall model is 0.45 across (M.WALLS scale)
	d.scale = (w.half + h) * 2 / 0.45
	d.copingIn = w.copingIn + h
	d.copingOut = w.copingOut + h
	d.shoulderOut = w.shoulderOut + h
	-- halfway between the inner face (-half) and the top's outer edge
	local mid = (d.copingOut - d.half) * 0.5
	d.floor = mid
	d.shoulderIn = mid
	return d
end

-- The part models: wall the retaining wall, slab the portal cover, strip
-- the coping and parapet. Each part has its own mesh with texture
-- coordinates baked for its own base size (one box mesh for all three
-- stretched the cover's top about 18 times across, 2026-11-24), and all
-- have the base game's light concrete. The .mdl files are written by
-- tools/wall_models.py (the mesh paths are set there once); the names
-- match its list. Dark concrete, brick and stone were tried as a colour
-- setting and dropped before release (the user, 2026-11-24: 「白以外は
-- 微妙ですね」「白だけ採用」).
local WALL_DIR = "road_tunnel_ramp::/road_tunnel_ramp/walls/"
M.WALL_MODELS = {
	wall = WALL_DIR .. "wall.mdl",
	slab = WALL_DIR .. "slab.mdl",
	strip = WALL_DIR .. "strip.mdl",
}

-- The wall box (walls/aom_wall_box.msh, the mod's own) has its texture
-- coordinates baked for a 4m piece of a 6m high wall: one repeat per 2m
-- along and up. A wall stretched to its full height stretched its texture
-- with it (5.3 times from a 3m to a 16m wall), so a wall piece of height H is a stack of stackCount(H) boxes of
-- H / n each, n = max(1, round(H / WALL_STACK)): a box of a wall 4.5m or
-- higher is 4.5..9m high, 0.75..1.5 times the 6m it was baked for (the
-- mesh's maker, 2026-11-24). The portal cover, LID_MIN-24m long (lidLength), is
-- laid in pieces of at most COVER_PIECE for the same reason (as one piece
-- its top was stretched about 9 times along x), and across its width
-- (19-59m, up to about 107m for three Large Streets) in coverAcross(W)
-- pieces of W / n, n = max(1, round(W / COVER_PIECE)), the way the wall
-- is stacked: as one piece its top was
-- stretched about 18 times across (in game, 2026-11-24). The coping and
-- parapet are drawn with the strip model and the cover with the slab
-- model (M.WALL_MODELS), each baked for its own base size.
M.WALL_STACK = 6
M.COVER_PIECE = 4

function M.stackCount(height)
	return math.max(1, math.floor(height / M.WALL_STACK + 0.5))
end

function M.coverAcross(width)
	return math.max(1, math.floor(width / M.COVER_PIECE + 0.5))
end

-- The ends of n equal pieces from x0 to x1, n = ceil((x1 - x0) / len) (at
-- least 1); the last end is x1 itself, so the pieces end where the whole did.
function M.pieces(x0, x1, len)
	local n = math.max(1, math.ceil((x1 - x0) / len - 1e-9))
	local xs = {}
	for i = 0, n - 1 do xs[i] = x0 + (x1 - x0) * i / n end
	xs[n] = x1
	return xs, n
end

-- The portal cover's whole length (rtr_cover_length). It starts
-- LID_BEHIND (6m) in front of the portal as before (lidA) and ends
-- lidLength after that (lidB), so a 6m lid would end on the portal. In 1.0.0 it
-- was 36m (30m past the portal), and a player asked on mod.io why a road
-- needs that huge slab. The user kept a lid, since the ground just past
-- the portal may be shallow enough to meet buildings, and found 36m too
-- long: 「地下に入った直後のエリアは道路の傾斜によりますが、地上の建物と干渉
-- する可能性があるので、ある程度の蓋、というかガード部が必要だと思われます。
-- しかし、現在は確かに長過ぎる気がします」, then 「30とかそもそもいらないので、
-- 6-18ぐらいをスライダーにするとかは？」 and 「全体の長さにしてください」.
-- So a 1m slider of the whole length, LID_MIN to 24, 18 initially. M.layout
-- takes any length from LID_BEHIND on (36 gives 1.0.0's body); only the
-- menu is held to the slider's range.
-- LID_MIN was 6 in 1.1.0: a 6m lid covers nothing past the portal, and the
-- top of the game's tunnel portal piece (tunnel_a_car) showed beyond the
-- slab's end [in game, picture, 2026-11-26]. The user: 「6mはなんかおかしい
-- ですよね」「下限を上げて隠す、ということですね」. 12, from e2e
-- [measured 2026-11-26, pictures]: at 6-10m the portal piece's top still
-- showed past the slab, at 11 and 12m it did not; 12 (6m past the portal)
-- leaves a margin over that edge. Everything else follows this one
-- value: both .con sliders (their values, numbers and defaultIndex), the
-- mod setting's positions (mod.script.lua's module), lidLengthOf below,
-- and, through
-- tools/cover_range.py (tests/test_cover_range.py fails until it is run),
-- mod.json's setting and the ranges in README, the mod.io texts and the
-- CHANGELOG's Unreleased section.
M.LID_MIN, M.LID_MAX, M.LID_DEFAULT = 12, 24, 18
M.LID_BEHIND = 6
-- The flat approach's (rtr_approach) shortest length, the lower end of
-- ramp.con.lua's slider and of the clamp in M.spec and grade.lua, so the
-- menu and the scripts cannot drift apart. 1.2.2 went down to 2m. A ramp
-- 60m long with a 2m approach, placed with the game's build tool on the
-- side of a 100m street with both ends free, where it would join the
-- street as a T some ten-odd metres from one end, crashed the game every
-- time [measured 2026-12-05, 3 of 3, build 40456: the base game's assert
-- transition_util.cpp:116 (angle)>=0 on the ConstructionBuilder thread,
-- angle -nan]. At the same spot 4m did not crash (3 times, the game said
-- it cannot be built); 10m and 20m snapped to the street's end and only
-- lacked money. A 2m approach elsewhere (open ground, the middle or near
-- the end of a long street, once each) and through tf3ctl's proposal did
-- not crash. The cause is in the base game; 1.2.3 started the menu at 4,
-- the shortest length measured not to crash there. But 4 was only "does
-- not crash", not "can be built": the user found that a 4m approach
-- could not be placed with any grade or curve (2026-12-12), and so did
-- tf3ctl build --dry-run --engine-check on flat open ground at
-- (2400,2400), angle 0, every other setting initial [measured 2026-12-12,
-- build 40460]: 4m and 5m were refused whole (no colliding object, no Lua
-- error in the log, toAddData empty, errorState.critical, "cannot be
-- built"), 6m, 10m and 20m were buildable. Why the game refuses them is
-- not known (that it refuses a street that short is a guess). So the
-- menu starts at 6, the shortest length measured to build; a slider
-- option that can never be placed only misleads. Keep it even and at
-- most 20, so the 2m slider still has the initial 20m. A value below it
-- (a ramp placed with 1.2.2, or the menu's remembered setting: a slider
-- with numbers keeps the raw value, not its position [source: gui
-- construction.tl clampParamValue, getNewValidIndices]) is built at this
-- length.
M.APPROACH_MIN, M.APPROACH_MAX, M.APPROACH_DEFAULT = 6, 50, 20
-- The tunnel stub past the descent's foot (rtr_runout, x = L .. L + runout
-- at z = -D), where the player joins their own tunnel. It was a fixed 30m
-- up to 1.3.2; the user asked for it to be set too (2026-12-10: 「地下トンネル
-- の長さも調整可能に」). The menu's slider (both .con files) runs MIN-MAX in
-- 10m steps from DEFAULT; a ramp placed before the key existed has none
-- and keeps 30m. Not modifiable after placing, as the length is not.
M.RUNOUT_KEY = "rtr_runout"
M.RUNOUT_MIN, M.RUNOUT_MAX, M.RUNOUT_DEFAULT = 10, 100, 30
-- The ground over the tunnel's first HOLD_AHEAD past the portal is held
-- over the tunnel roof whatever the lid's length: 1.0.0's lid reached that
-- far, and on downhill ground too steep for the ramp (the portal at the
-- descent's foot) it was all that kept the stub, from the portal on, under
-- ground. With a shorter lid the lift is found over the same run and the
-- ground past the lid is filled to the lifted plane (holdFace in M.build):
-- without it the stub came out of the ground by 0.55m (16m deep, 4% down)
-- to 24m (20% down) [review 2026-11-26, offline layout].
M.HOLD_AHEAD = 30

-- Tram track (rtr_tram, rtr_tram_wire; both constructions). The user:
-- 「今は設置時にトラム路線を指定できますか？」「高架線 あり・なし／トラム
-- 両方・右・左・なし／みたいな選択ですかね」, and earlier 「トラムの前提が
-- 間違ってます。デフォルトは外側ですが任意の車線につけれます」. The track is
-- laid on the flat approach, the descent and the tunnel stub alike, on one
-- lane: the outer car lane of a direction, as the base game's tram streets
-- have it. It comes with the street: each street is laid as its copy with
-- TRAM (and ELECTRIC_TRAM with the catenary) on those lanes
-- (streets/tram_*, written by tools/make_tram_templates.py), as the base
-- game's tram streets carry it; tramTrackType on the edges put it on both
-- directions' outer lanes and on no tunnel edge [measured 2026-11-23 PT
-- E1] and cannot pick a side [source: the edge's params, NO / YES /
-- ELECTRIC; busAndTramRight is one flag per template].
-- M.TRAM: rtr_tram 1 none, 2 both, 3 right, 4 left. lanes of a copy:
-- b both outer car lanes, f the last car lane, k the first (the copies'
-- lane sets, independent of the traffic side). Right and left are seen
-- facing the way the street's edges run (into the tunnel for a two-way
-- street, the way traffic runs on a one-way one): with right-hand traffic
-- the forward lanes lie on the right, so right is f; with left-hand
-- traffic the game lays them on the left [guess: as the layout of the
-- one-way carriageways below assumes; e2e], so right is k.
local TRAM_DIR = "road_tunnel_ramp::/road_tunnel_ramp/streets/tram_"
M.TRAM_POWER = { "etram", "tram" }  -- rtr_tram_wire 1 with catenary (initial), 2 without

-- The copy of a street resource with the track on lanes (b / f / k) and
-- power (tram / etram): the base streets' and this mod's by their file
-- stem. nil lanes is the street itself.
function M.tramRef(ref, lanes, power)
	if not lanes then return ref end
	local stem = ref:match("([%w_]+)%.street_template$")
	assert(stem, "ramp_geometry: no street template stem in " .. tostring(ref))
	return TRAM_DIR .. stem .. "_" .. lanes .. "_" .. (power or "etram") .. ".street_template"
end

-- The edges' tramTrackType and the runout's street with a track, by
-- part. In game [measured 2026-11-26 TC5, tf3ctl lanes] the descent's
-- copies (ramp_descent_*: 0.5m shoulders that carry nothing) kept their
-- TRAM lanes as written with no tramTrackType, while the copies of the
-- base streets with sidewalks on the approach and the runout kept none:
-- tramLanes [] on edges of the copy's type. A guess that fits both: the
-- game lays a street's tramTrackType track on the outermost lane that is
-- not a footway [source: PYT pack, mod.io 6441212, its note P500, seen in
-- its game] and sets those lanes by tramTrackType, NO taking the track off:
-- with sidewalks those are the outer car lanes (the copy's track goes),
-- with bare shoulders the shoulders (the copy's track stays). The edges'
-- tramTrackType put the track on the outer lane of both directions and on
-- no tunnel edge [measured 2026-11-23 PT E1].
-- So, initially: the runout is laid as the descent's copy (no sidewalks,
-- as the descent that kept its track, the tunnel part too [guess: TC5
-- read one descent edge]; with a track it was a copy of the mod anyway,
-- so the tunnel laid on from it is another type either way), the approach
-- of a street with sidewalks gets tramTrackType [guess: Both then holds;
-- Right / Left may come out on both directions there, PT E1], the others
-- none. rtr_tram_edge (not in the menu) lets the e2e compare at one
-- sitting:
--   0 none, the runout the street's copy (the TC5 build)
--   1 initial, as above
--   2 on every edge, the runout the descent's copy
--   3 on the approach and the runout, the runout the street's copy (5e64abf)
-- YES without catenary, ELECTRIC with it. sidewalks: the chosen street has
-- footways (cap.streets[].sidewalks). runoutDescent: lay the runout as the
-- descent's copy.
function M.tramEdgeTypes(mode, power, sidewalks)
	local t = power == "tram" and "YES" or "ELECTRIC"
	if mode == 0 then return {} end
	if mode == 2 then return { approach = t, descent = t, runout = t, runoutDescent = true } end
	if mode == 3 then return { approach = t, runout = t } end
	return { approach = sidewalks and t or nil, runoutDescent = true }
end

-- The copies' lanes for rtr_tram (1-4), the traffic side (1 right-hand, 2
-- left) and whether the street is one-way. A one-way street has one
-- direction, so Both is its outer lane, as on the base game's one-way tram
-- streets (town_new_one_way_medium_tram_electrified: the outermost lane
-- only) [source; review 2026-11-26]: the right one with right-hand traffic.
-- The one-way streets have no b copies.
function M.tramLanes(tram, side, oneWay)
	if tram == 2 then
		if oneWay then return side == 2 and "k" or "f" end
		return "b"
	end
	if tram == 3 then return side == 2 and "k" or "f" end
	if tram == 4 then return side == 2 and "f" or "k" end
	return nil
end

-- The length and depth sliders step with the construction keys (O / P and
-- the two keys after them) only when their keys are literally constructOpt56
-- / constructOpt78 [source: 40456 gui construction_react_util.tl 3731-3745].
-- Ramps placed before 1.4 hold them under their old keys. The old key wins
-- when present: a new placement never writes it, while an old ramp's params
-- may come back with the new key at its initial value (filled in by the
-- engine on a rebuild, which is not measured), and that would move its
-- portal. LENGTH_KEY is the 1.4 form's length key: from 1.5 the O / P pair
-- steps the max-grade target and the length is rtr_ramp_length (see below).
M.LENGTH_KEY = "constructOpt56"
M.DEPTH_KEY = "constructOpt78"
M.OLD_KEYS = { [M.LENGTH_KEY] = "rtr_length", [M.DEPTH_KEY] = "rtr_depth" }

function M.value(p, key, default, lo, hi)
	local v = M.OLD_KEYS[key] and p[M.OLD_KEYS[key]]
	if v == nil then v = p[key] end
	local n = tonumber(v)
	if not n or n ~= n then n = default end
	return math.max(lo, math.min(hi, n))
end
local value = M.value

-- The Ramp length slider's last option, Auto (the user, 2026-12-10:
-- 「結局「ほしい深さに対して最短で引ける長さ」が欲しいだけ」): its number is
-- AUTO_LENGTH (0, no length the slider offers), and the length built is
-- the shortest the game took for the street, curvature and depth
-- (auto_length.lua). Read before value()'s clamp, which would make it 40m.
M.AUTO_LENGTH = auto.AUTO
M.autoLengthFor = auto.lengthFor

-- The option after it, Auto gentle (D-20261211-10, the user: 「景観上、
-- かならずしも最短（急角度）で作りたいわけではないので、自動設定にもう一つ
-- 中間的な設定がほしいです。」): the length that keeps the steepest grade
-- at grade.lua GENTLE_GRADE, never shorter than Auto's. Its number -1 is
-- no length either, and the nearest-number lookup keeps it apart from
-- Auto's 0 and the metres. Last on the slider, past Auto: it builds the
-- longer ramp, so P (longer) reaches it, and Auto stays where it was.
M.AUTO_GENTLE = -1

-- The ground slope sliders' Auto (ground_auto.lua, why its number there).
M.GROUND_AUTO = groundAuto.AUTO

local function lengthNumber(p)
	if type(p) ~= "table" then return nil end
	local v = p[M.OLD_KEYS[M.LENGTH_KEY]]
	if v == nil then v = p[M.LENGTH_KEY] end
	return tonumber(v)
end

-- grade.lua, required when first used: it requires this file at its top.
-- It holds the numbers the cursor line and the built ramp both read (the
-- gentle Auto's 25%, 1.5's grade targets).
local function gradeModule()
	return require "road_tunnel_ramp::/road_tunnel_ramp/grade.lua"
end

-- 1.5's menu (grade.lua TARGET_KEY, why there): constructOpt56 holds the
-- grade target, the length sits under RAMP_LENGTH_KEY in the settings
-- window, and the shape is the standard one. isNewForm tells a ramp
-- placed with it from one placed before (grade.lua isNewForm, why that
-- works); an old ramp is read and rebuilt as before.
M.RAMP_LENGTH_KEY = "rtr_ramp_length"
function M.isNewForm(p)
	return gradeModule().isNewForm(p)
end

-- The key p's length is held under: where the placed mark pins Auto.
function M.lengthKeyOf(p)
	if M.isNewForm(p) then return M.RAMP_LENGTH_KEY end
	return M.LENGTH_KEY
end

-- The slope shape's number (1 .. 5): the standard 3 in 1.5's form.
function M.curvatureOf(p)
	return gradeModule().curvatureOf(p)
end

-- Either Auto: the length comes from the street, curvature (target) and
-- depth, and the placed mark pins it (placed_mark.lua) like Auto's.
function M.isAutoLength(p)
	if M.isNewForm(p) then return gradeModule().isAuto(p) end
	local n = lengthNumber(p)
	return n == M.AUTO_LENGTH or n == M.AUTO_GENTLE
end

function M.isGentleAuto(p)
	if M.isNewForm(p) then return false end
	return lengthNumber(p) == M.AUTO_GENTLE
end

-- The descent's length (m) built from p; streetNo: the rtr_street number
-- Auto is looked up for (the ramp's own, the median's centre).
function M.lengthOf(p, streetNo)
	if M.isNewForm(p) then
		local grade = gradeModule()
		if not grade.isAuto(p) then
			-- A chosen length: as the old slider's, up to 400m.
			return value(p, M.RAMP_LENGTH_KEY, 100, 40, 400)
		end
		local D = value(p, M.DEPTH_KEY, 16, 10, 25)
		return grade.targetLength(auto.lengthFor(streetNo, grade.FORM_CURVATURE, D), grade.targetOf(p), D)
	end
	if M.isAutoLength(p) then
		local c, D = value(p, "rtr_curvature", 3, 1, 5), value(p, M.DEPTH_KEY, 16, 10, 25)
		local L = auto.lengthFor(streetNo, c, D)
		if M.isGentleAuto(p) then
			-- Required here, not at the top: grade.lua requires this file
			-- at its top. grade.lua holds the 25% so the cursor line and
			-- the built ramp read one number. No row: the formula alone.
			return gradeModule().gentleLength(L, c, D)
		end
		-- No row (no street number): the gentlest option; value() below
		-- would clamp the 0 up to the steepest, 40m.
		return L or 100
	end
	-- The UI stops at 100m, but ramps placed before that kept up to
	-- 400m; clamping them would shorten them on rebuild.
	return value(p, M.LENGTH_KEY, 100, 40, 400)
end

-- rtr_cover_length, read for the spec: a whole metre in the slider's range.
-- Below it, LID_MIN: a ramp placed with 1.1.0's 6-11m keeps that value in
-- its params, and is rebuilt with it when its settings window changes it
-- (or the game rebuilds it); the window's slider shows the nearest of its
-- numbers for a value it lacks [source: gui script_param_util.tl
-- findNumberIndex1; construction.tl clampParamValue keeps a value when the
-- param has numbers], so that rebuild matches what it shows, and the
-- portal piece is hidden there too. Missing, junk or above the range (a
-- value no menu gave) is the initial 18m, not the nearest end, so nothing
-- quietly keeps 1.0.0's 36m.
function M.lidLengthOf(p)
	local n = tonumber(p and p.rtr_cover_length)
	if not n or n ~= n or n > M.LID_MAX then
		return M.LID_DEFAULT
	end
	if n < M.LID_MIN then return M.LID_MIN end
	return math.floor(n + 0.5)
end

-- The mark the game script (rtr_approach_tram.script.lua, placed_mark.lua)
-- writes into a placed ramp's params with one replacement of its own. Not
-- in the menu: the settings window copies the construction's params and
-- overrides only what it changes [source: gui/gui/construction/
-- construction.tl 1281-1296, build 40456], so the mark goes along with
-- every later replacement [guess: e2e pending].
M.PLACED_KEY = "rtr_placed"

function M.placed(p)
	return type(p) == "table" and tonumber(p[M.PLACED_KEY]) == 1
end

-- The mouth's gap: with spec.seamGap (median_geometry.spec, a placed
-- median's centre narrowed after placement) the trench's walls, coping and
-- parapet start at x = SEAM_X instead of 0. Narrowed, they come in over
-- the node where the mouth meets the approach street, the world's since
-- the first build (its lot x -3 .. 2.994), and the replacement was refused
-- as a collision with it: the wall and the parapet within x 0 .. 3.95
-- [measured 2026-12-08 rtr131s, REPORT.md]. Leaving all three out up to
-- x = 3 cleared it, and the same cut on an unchanged centre added none
-- [measured, the same]. The coping and parapet stand on the wall, so they
-- go with it rather than float over the gap. The flat approach's walls
-- (x < 0, stated slope only) keep theirs: they stay beside the approach
-- street as laid (spec.approachAs), where they stood beside that node
-- before [guess: the e2e placed on level ground, without them].
M.SEAM_X = 3
-- Under this a piece cut at SEAM_X is left out with the rest: a segment
-- ending just past it (portalX or lidA a hair over a multiple of the
-- segment length) would leave a sliver of a box.
M.SEAM_MIN = 0.01

-- The x pieces a segment xa .. xb is built as: itself, or with gap (the
-- trench's own run, spec.seamGap) the part past SEAM_X, none when it ends
-- before (or a sliver past). The trench starts at x = 0, so xa >= 0.
function M.seamPieces(xa, xb, gap)
	local seamX = M.SEAM_X
	if not gap or xa >= seamX then return { { xa, xb } } end
	if xb <= seamX + M.SEAM_MIN then return {} end
	return { { seamX, xb } }
end

-- The game's portal frame in front of the first tunnel node (portalX), per
-- tunnel type: overhang, how far it reaches out of the tunnel toward the
-- trench, top, its height over the road, and side (below). The walls ran
-- to portalX, so their ends stood 2.2m inside the stone arch ring (the
-- user: 「トンネルがはじまる枠の部分に擁壁がめりこんでるのが気になる」);
-- they now end at portalX - overhang and a cap (walls' above) fills the
-- wall over the ring's top, where the wall (road + ~11-12m at the portal,
-- cover) is higher than the ring and the lid starts only at portalX -
-- LID_BEHIND. side, how far it reaches out sideways past the tunnel
-- street's edge in the mesh: the wall's part beyond it does not touch the
-- ring and still runs to portalX. The game stretches the portal pieces
-- across to the street's width, so side is scaled with them
-- (M.portalRingSide, by pieces).
-- tunnel_a_car [source: build 40460, base/content/infrastructure/tunnel.zip
-- tunnel/a_car/msh/tunnel_a_car_startportal_rgt.001_lod0.msh, its triangles
-- cut at z 0-9 in the side pillar (y -2.4..0, outside the street's edge): the
-- ring's face at x -2.15 .. -2.18 (-2.06 .. -2.22 at z 7-9), the mesh's
-- x -2.226 .. 0.043, y -2.403 .. 2.0, z top 9.596; tunnel.script.lua places
-- the piece at centreY - railingWidth / 2, so y 0 is the edge; guess: that
-- railingWidth is the width of the street the tunnel is laid with, here the
-- descent's]. 2.15 leaves the wall's end 0-3cm into the
-- face instead of a slit in front of it. tunnel_b_car is left out: its
-- portal is no ring but a concrete wing sloping out to x -10.73 at its foot
-- (tunnel_b_car_startportal_rgt.mdl bbMin), so a vertical cut cannot take
-- off only the overlap; and the ramp lays tunnel_a_car only (ramp.con.lua,
-- median.con.lua). A type not listed keeps its walls to portalX.
M.PORTAL_RING = {
	tunnel_a_car = { overhang = 2.15, top = 9.596, side = 2.4,
		-- the rgt / rep / lft pieces' widths across (the refSizesY
		-- tunnel.script.lua takes: rgt and rep bounding max y, lft -min y;
		-- tunnel_a_car.tunnel.lua portalsConfig, build 40460)
		pieces = { 2.0, 5.0, 2.0 } },
}
-- How far the cap above the ring goes down into its top, so no slit opens
-- where the ring's top or the road's slope differ from the cut by a hair
-- (the ring is solid there: at z 9 it spans x -2.15 .. -0.01).
M.PORTAL_CAP_SINK = 0.3

-- How far a ring reaches out past the edge of a street railingWidth wide
-- [source: build 40460, tunnel.script.lua lays the portal with
-- bridgeutil.repeat1D, sizeY = railingWidth; bridgeutil2.lua getSteps takes
-- n = floor((width - rgt - lft) / rep + 0.5) middle pieces and scales them
-- all across, y only, by width / (rgt + lft + n * rep)]. An entry without
-- pieces keeps side as it is.
function M.portalRingSide(ring, railingWidth)
	local p = ring.pieces
	if not p then return ring.side end
	local n = math.floor(math.max(railingWidth - p[1] - p[3], 0) / p[2] + 0.5)
	return ring.side * railingWidth / (p[1] + p[3] + n * p[2])
end

-- The PORTAL_RING entry of the tunnel type a tunnelRef names (its file name
-- without .tunnel), nil for none or an unknown one.
function M.portalRing(tunnelRef)
	if type(tunnelRef) ~= "string" then return nil end
	local name = tunnelRef:match("([^/]+)%.tunnel$")
	return name and M.PORTAL_RING[name] or nil
end

-- The panel under the cover (portal_under_panel_): the lid's underside is
-- 10-11m over the road at the portal (cover, lift in M.layout) and the
-- frame's top lower, so the earth face behind the frame showed in a band
-- between them (the user: 「トンネルの上部と断面、謎の地面が少し見えていて
-- 見栄えが悪いです。ここに天板と同素材のコンクリートで覆う」). A wall-model
-- panel stands on the frame's top, from wall face to wall face, up into
-- the cover. Per tunnel type: face, how far the frame's front at its top
-- stands before portalX; top, its top over the road; under, the lowest z
-- at which the frame is still solid at the panel's front, all across (the
-- panel's foot dips below the top on a cross slope and must stay in the
-- frame).
-- tunnel_a_car [source: build 40460, tunnel.zip tunnel/a_car/msh
-- tunnel_a_car_startportal_{rgt,rep}.001_lod0.msh: the front at x -2.15 ..
-- -2.226, top 9.596; rep (over the road) solid at the front from 7.02 (the
-- lintel's flat underside) up, the side pieces' arch reaches 7.16].
-- tunnel_b_car [source: the same zip, b_car/msh
-- tunnel_b_car_startportal_{rep,rgt}_lod0.msh: a concrete header, its top
-- 9.028 flat from x -2.265 to 0, its front sloping from (-2.04, 5.59) out to
-- (-3.12, 8.16) and back to (-2.27, 9.03), its underside 5.5 from x -1.9
-- to 0; the side pieces' top 9.028 from -2.47]. under is 7.3 and 5.8 to
-- keep 0.1-0.3m off those edges. A type not listed gets no panel.
M.PORTAL_PANEL = {
	tunnel_a_car = { face = 2.15, top = 9.596, under = 7.3 },
	tunnel_b_car = { face = 2.265, top = 9.028, under = 5.8 },
}
-- The panel's front stands SETBACK behind the frame's front (so it never
-- shows before it, the wall caps' 0-3cm cut included), THICK deep; its
-- foot SINK into the frame's top (as PORTAL_CAP_SINK), its ends EXTRA into
-- the walls beside it, its top up to lidZ (0.3m into the 0.8m cover).
M.PANEL_SETBACK, M.PANEL_THICK, M.PANEL_SINK, M.PANEL_EXTRA = 0.2, 0.3, 0.3, 0.1

function M.portalPanel(tunnelRef)
	if type(tunnelRef) ~= "string" then return nil end
	local name = tunnelRef:match("([^/]+)%.tunnel$")
	return name and M.PORTAL_PANEL[name] or nil
end

-- The panel's pieces across a span of width: at most 4m long, as the walls'
-- segments (wallSegLen) and the cover's pieces (COVER_PIECE), so its
-- concrete shows at their scale, and short enough that the foot's
-- dip on the cross slope, |gy| per metre along a piece, stays within
-- maxDip. (A safeguard: the menu's cross slopes, 20% at most, dip a 4m
-- piece 0.8m, under either frame's maxDip of 2m and more.)
function M.panelAcross(width, gy, maxDip)
	local n = math.max(1, math.ceil(width / 4 - 1e-9))
	if maxDip > 0 then n = math.max(n, math.ceil(math.abs(gy) * width / maxDip - 1e-9)) end
	return n
end

function M.spec(cap, p)
	-- rtr_street picks one of the street templates captured by
	-- con.lua; each entry carries both the resource reference and
	-- the measured width so wall / coping / terrain spacing stays
	-- in step with the template without probing the engine.
	local streetIdx = math.floor(value(p, "rtr_street", 3, 1, #cap.streets) + 0.5)
	local street = cap.streets[streetIdx] or cap.streets[3]
	-- An entry with variants (the cars-only one) swaps its template for one
	-- of them under rtr_car_only_variant 2.. (not in the menu: the e2e's
	-- stand-ins). The other fields stay, so only the edges' type changes.
	if street.variants then
		local k = math.floor(value(p, "rtr_car_only_variant", 1, 1, #street.variants + 1) + 0.5)
		if k > 1 then
			street = { ref = street.variants[k - 1], width = street.width, oneWay = street.oneWay, variant = true }
		end
	end
	local side = math.floor(value(p, "rtr_side", 1, 1, 2) + 0.5)
	-- (the e2e's stand-ins have no tram copies: no track on them)
	local tramLanes = not street.variant and M.tramLanes(math.floor(value(p, "rtr_tram", 1, 1, 4) + 0.5), side, street.oneWay) or nil
	local tramPower = M.TRAM_POWER[math.floor(value(p, "rtr_tram_wire", 1, 1, 2) + 0.5)]
	local tramEdge = math.floor(value(p, "rtr_tram_edge", 1, 0, 3) + 0.5)
	-- 0.5 and up rounds to 1, the threshold the 0 / 1 switch had.
	local approachMode = math.floor(value(p, "rtr_approach_hand_over", 1, 0, 2) + 0.5)
	return {
		street = street,
		L = M.lengthOf(p, streetIdx),
		D = value(p, M.DEPTH_KEY, 16, 10, 25),
		curvature = M.curvatureOf(p),  -- the standard shape in 1.5's form
		count = math.floor(value(p, "rtr_count", 1, 1, 3) + 0.5),
		-- 1 = traffic descends into the tunnel, 2 = climbs out of it.
		direction = math.floor(value(p, "rtr_direction", 1, 1, 2) + 0.5),
		-- 1 = right-hand traffic (game default), 2 = left-hand.
		side = side,
		-- tram track: the copies' lanes (nil: none) and power (M.tramRef)
		tramLanes = tramLanes,
		tramPower = tramPower,
		tramEdge = tramEdge,
		approach = value(p, "rtr_approach", M.APPROACH_DEFAULT, M.APPROACH_MIN, M.APPROACH_MAX),
		runout = value(p, M.RUNOUT_KEY, M.RUNOUT_DEFAULT, M.RUNOUT_MIN, M.RUNOUT_MAX),
		-- The menu starts on thin (rtr_wall defaultIndex); a spec read
		-- without the key (the tests written before it) keeps the thick
		-- wall the body was built with. A script placing the ramp must
		-- pass rtr_wall = 1 to get the thin one (median_geometry.spec
		-- does, when its own menu's value is missing).
		wall = M.WALLS[math.floor(value(p, "rtr_wall", M.WALL_THICK, 1, #M.WALLS) + 0.5)],
		lidLength = M.lidLengthOf(p),
		-- Ground plane (see ground in M.layout): along = % rise toward
		-- the tunnel, across = % rise to the right when facing it, so
		-- gy (rise toward local +Y, the left) takes the opposite sign.
		-- Auto (ground_auto.lua) carries the slope measured while placing;
		-- the slopeOf clamp is value()'s (+-20, not a number: 0).
		gx = groundAuto.slopeOf(p, "rtr_ground_along") / 100,
		gy = -groundAuto.slopeOf(p, "rtr_ground_across") / 100,
		-- rtr_tunnel (tunnel_type.lua, the settings panel): the con's when missing
		tunnelRef = tunnelType.refOf(p, cap.tunnelRef),
		tunnelHeight = cap.tunnelHeight or 10.55,
		-- The flat approach handed over as an ordinary street (see the
		-- approach edge in M.build). rtr_approach_hand_over (not in the
		-- menu) picks the others for the e2e to compare at one sitting:
		-- 0 keeps it in the construction as before, 2 keeps it but
		-- frees its outer end, as the base game's depots do.
		handOver = approachMode == 1,
		approachDepotStyle = approachMode == 2,
		-- Placed (M.PLACED_KEY): the handed-over approach is an ordinary
		-- street of the world by now, so a replacement leaves it out
		-- (see the approach edge in M.build).
		placed = M.placed(p),
	}
end

-- The construction's price (r.cost in M.build): length by count, and the
-- depth. D is the layout's (at least tunnelHeight + 2).
function M.costOf(L, D, count, approach, runout)
	return math.floor((L + approach + runout) * 300 * count + D * 2000)
end

-- The price M.build gives the spec, without laying it out (the settings
-- panel compares the built params' with the draft's).
function M.specCost(s)
	local runout = s.runout
	if runout == nil then runout = M.RUNOUT_DEFAULT end
	local D = math.max(s.D, (s.tunnelHeight or 10.55) + 2)
	return M.costOf(s.L, D, s.count, s.approach, runout)
end

-- Everything the edges, models and terrain are laid out from. Side streets
-- beside the body need: outer (wall centreline), copingOut (outer edge of
-- the coping and of the lid), portalX (the portal), lidA / lidB (the lid's
-- run along x, lidB = lidA + lidLength), coverA / coverB (the lid's
-- terrain faces' run, 0.25m past each end), runoutEnd (x of the
-- underground runout's end, at z = -D),
-- and the height functions (ground, roadZ, lidZ, surface).
function M.layout(s)
	for _, k in ipairs({ "L", "D", "count", "approach", "gx", "gy", "curvature", "direction", "side", "tunnelHeight" }) do
		assert(type(s[k]) == "number", "ramp_geometry: spec." .. k .. " must be a number")
	end
	assert(type(s.street) == "table" and type(s.street.width) == "number", "ramp_geometry: spec.street.width must be a number")
	assert(type(s.wall) == "table", "ramp_geometry: spec.wall must be one of M.WALLS")
	for _, k in ipairs({ "centre", "half", "scale", "copingIn", "copingOut", "shoulderIn", "shoulderOut", "floor" }) do
		assert(type(s.wall[k]) == "number", "ramp_geometry: spec.wall." .. k .. " must be a number")
	end
	local street = s.street
	-- The descent's street and wall (M.descentWall); the flat approach keeps
	-- the chosen street and s.wall (approachWall below).
	local descent = street.descent
	if descent then
		assert(type(descent.width) == "number" and descent.width <= street.width and type(descent.ref) == "string",
			"ramp_geometry: spec.street.descent must be { ref, width } no wider than the street")
	end
	local extra = descent and (street.width - descent.width) * 0.5 or 0
	local w = M.descentWall(s.wall, extra)
	local g = {}
	local L, D, count, approach = s.L, s.D, s.count, s.approach
	local gx, gy = s.gx, s.gy
	local tunnelHeight = s.tunnelHeight
	local lidLength = s.lidLength
	if lidLength == nil then lidLength = M.LID_DEFAULT end
	-- (from LID_BEHIND on: a shorter lid would end before the portal, and
	-- the lid support from the portal on would turn inside out)
	assert(type(lidLength) == "number" and lidLength >= M.LID_BEHIND,
		"ramp_geometry: spec.lidLength must be a number of at least " .. M.LID_BEHIND)
	-- The tunnel stub past the descent's foot (x = L .. L + runout), not
	-- the lid: it is the same whatever lidLength is. A spec without it
	-- (written before rtr_runout) keeps the old 30m.
	local runout = s.runout
	if runout == nil then runout = M.RUNOUT_DEFAULT end
	assert(type(runout) == "number" and runout > 0,
		"ramp_geometry: spec.runout must be a positive number")
	local halfWidth = street.width * 0.5
	-- Parallel streets: centre-to-centre pitch is the template
	-- width plus a 2m gap; ys holds each street's lateral offset,
	-- centred on y = 0 (so count=1 stays at y=0 like before).
	local gap = 2
	local pitch = street.width + gap
	local ys = {}
	for i = 1, count do ys[i] = (i - (count + 1) * 0.5) * pitch end
	local halfSpread = math.abs(ys[count])  -- 0 when count == 1
	-- Wall geometry: outer = wall centreline offset from the group
	-- centre. halfSpread is the offset of the farthest street (0
	-- for a single street); halfWidth + w.centre keeps the wall
	-- (half thick w.half) just outside the outermost sidewalk edge.
	-- The descent's street is narrower by extra each side, the wall's
	-- centreline in by extra / 2, so its outer face and everything past it
	-- (the coping's outer edge, the cover, the banks) stay where they were.
	local outer = halfSpread + (halfWidth - extra) + w.centre
	-- The flat approach's walls (on a stated slope only) stand beside the
	-- chosen street, sidewalks and all: s.wall as before. s.approachAs (a
	-- spec: its street and wall) puts them beside another street instead:
	-- median_geometry's placed centre changed after placement, whose
	-- approach street is the world's and stays as wide as it was laid.
	local aSpec = s.approachAs or s
	local aWall = aSpec.wall
	local outerA = halfSpread + aSpec.street.width * 0.5 + aWall.centre
	-- Outer edge of the coping, and of the portal cover with it.
	-- The cover used to reach outer + 4, 1.6m past the coping, and
	-- the ground showed in the notch between the two bands in front
	-- of the cover (seen in game, 2026-11-23). Both now end on one
	-- line, the narrower one, so the models' footprint is 1.6m
	-- narrower each side [guess: roads laid beside the ramp can
	-- then come closer; the shoulders' terrain faces still reach
	-- outer + 7]. The cover still reaches past the base portal's
	-- side pieces, out to 2.4m past their origin [source:
	-- tunnel_a_car.tunnel.lua bounding boxes; guess: that the origin
	-- is the street's edge, so the street edge + 2.4: outer + 1.4
	-- with the thick wall], but not past the
	-- terrain the tunnel's padding (2m, source: the same file) may
	-- open beyond them [guess: the dark patches the median's e2e
	-- picture showed beside its lid; here the strip in front of the
	-- cover, uncovered before as well, showed ground in game, not a
	-- void. The median's aprons are not copied: they would lie in
	-- the strip freed for roads beside the ramp; the e2e pictures
	-- decide].
	-- (The thin wall's coping, and so the cover, ends at outer + 1.0,
	-- the street edge + 1.5 since its clearance went (2026-11-24), short
	-- of the street edge + 2.4 where those side pieces may end, by 0.9m
	-- (0.4m before) [guess, as above]: whether they then show beside the
	-- cover, under the median's side streets too, is for the e2e
	-- pictures.)
	local copingOut = outer + w.copingOut

	-- The pit must cover the full tunnel clearance plus a thin layer.
	D = math.max(D, tunnelHeight + 2)

	-- Travel direction (+1 = toward +X) of each street. One-way
	-- carriageways are laid out by traffic side: facing +X, the +X
	-- group sits on the driving side (right-hand: -Y = ys[1..],
	-- left-hand: +Y), the -X group opposite, so Double is always a
	-- proper divided road and Triple is 2+1. The direction option
	-- then only picks which carriageway snaps to the external road.
	-- A single one-way street simply follows the direction.
	local want = (s.direction == 1) and 1 or -1
	local flows, snapIdx = {}, 1
	if street.oneWay and count > 1 then
		local plus = math.ceil(count / 2)
		for k = 1, count do
			-- (not `side == 1 and x or y`: a false x would fall through)
			local onPlus
			if s.side == 1 then onPlus = k <= plus else onPlus = k > count - plus end
			flows[k] = onPlus and 1 or -1
		end
		for k = 1, count do
			if flows[k] == want then snapIdx = k; break end
		end
	else
		for k = 1, count do flows[k] = street.oneWay and want or 1 end
	end

	-- Ground plane. The body is placed at the height of the road end
	-- it snaps to (Z), and everything used to be level with it, so on
	-- sloped ground the walls, coping and lid floated on the downhill
	-- side. The player states the slope instead (the build cursor
	-- shows the measured one): along = % rise toward the tunnel,
	-- across = % rise to the right when facing the tunnel (local +X
	-- is the ramp direction, local +Y its left side). The plane
	-- passes through the snap point, the one place where the ground
	-- is known to be at Z. 0/0 reproduces the old level layout.
	local ySnap = ys[snapIdx]
	local function ground(x, y)
		return gx * (x + approach) + gy * (y - ySnap)
	end
	local sloped = gx ~= 0 or gy ~= 0

	-- Vertical profile f(t) ∈ [0,1], with f(0)=0 and f(1)=1. Five
	-- shapes blend the straight line, cubic smoothstep, and quintic
	-- smootherstep in pairs so idx 3 reproduces the legacy cubic
	-- easing exactly (end slope 0, mid slope 1.5*D/L).
	--   idx 1 Shallow:    0.5 * t + 0.5 * cubic   (end 0.5, mid 1.25)
	--   idx 2 Gentle:     0.25 * t + 0.75 * cubic (end 0.25, mid 1.375)
	--   idx 3 Normal:     cubic                   (end 0, mid 1.5)
	--   idx 4 Steep:      0.5 * cubic + 0.5 * quintic (end 0, mid 1.6875)
	--   idx 5 Very steep: quintic                 (end 0, mid 1.875)
	local blend = { { 0.5, 0.5, 0 }, { 0.25, 0.75, 0 }, { 0, 1, 0 }, { 0, 0.5, 0.5 }, { 0, 0, 1 } }
	local b = blend[s.curvature] or blend[3]
	local function profile(t)
		local cubic = 3 * t * t - 2 * t * t * t
		local dcubic = 6 * t - 6 * t * t
		local quintic = t * t * t * (10 + t * (-15 + 6 * t))
		local dquintic = 30 * t * t * (1 + t * (-2 + t))
		local f  = b[1] * t    + b[2] * cubic  + b[3] * quintic
		local df = b[1] * 1    + b[2] * dcubic + b[3] * dquintic
		return -D * f, -D * df / L
	end

	-- Portal t: the first point where the earth cover above the roof
	-- exceeds one tunnel height (same heuristic the rail mod uses).
	-- The cover is measured from the ground plane on the lower edge
	-- of the portal cover slab (copingOut + 0.25 out), so a downhill or
	-- cross slope pushes the portal on until the whole slab has it.
	local roof = math.max(7, tunnelHeight + 1)
	local cover = math.min(D * 0.85, roof)
	local lidEdge = copingOut + 0.25  -- = roofHalf + 0.25 below
	local function coverAt(t)
		local z = profile(t)
		local x = L * t
		return math.min(ground(x, -lidEdge), ground(x, lidEdge)) - z
	end
	local lo, hi = 0, 1
	if gx < 0 then
		-- Downhill the cover can peak and shrink again, so bisection
		-- alone could land on a later crossing: bracket the first one.
		-- If it never gets deep enough the portal sits at the foot.
		local steps, found = 200, false
		for k = 1, steps do
			if coverAt(k / steps) >= cover then
				lo, hi, found = (k - 1) / steps, k / steps, true
				break
			end
		end
		if not found then lo, hi = 1, 1 end
	end
	for _ = 1, 40 do
		local m = (lo + hi) * 0.5
		if coverAt(m) < cover then lo = m else hi = m end
	end
	-- Steep uphill ground can give the cover at once; keep 8m of open
	-- trench so the walls and the lid (from portalX - 6) stay on the
	-- ramp side of x = 0.
	local portal = math.max((lo + hi) * 0.5, 8 / L)
	local portalX = L * portal

	-- Height the walls, coping and shoulders follow: the ground plane,
	-- but never below the road. Near the mouth on a downhill slope
	-- the road is still above the ground, and walls cut to the plane
	-- there would sit below the trench floor fill.
	local function roadZ(x)
		return (profile(math.max(0, math.min(1, x / L))))
	end
	-- The portal cover lies on the ground plane, but must never sink
	-- into the tunnel: on downhill ground steeper than the ramp can
	-- get under, the plane runs through it. Then the plane is lifted
	-- as a whole (lift) until the ground under the cover is 0.6m over
	-- the tunnel roof (just under the cover at the portal, so level
	-- ground, where the cover is met exactly, never trips it),
	-- checked from the portal to the cover's end or HOLD_AHEAD past the
	-- portal, whichever is further (with the faces' 0.25m margin), so a
	-- shorter cover is lifted as 1.0.0's 36m one was. The walls, coping and banks
	-- ramp up to it from the trench start, an embankment instead of
	-- a lid floating over the walls.
	local roofHalf = copingOut
	-- lidB = lidA + lidLength, written from the portal as 1.0.0's
	-- portalX + 30 and portalX + 30.25 were, so 36 gives them to the bit
	local ahead = lidLength - M.LID_BEHIND
	local lidA, lidB = portalX - M.LID_BEHIND, portalX + ahead
	local coverA, coverB = portalX - 6.25, portalX + (ahead + 0.25)
	local lidClear = math.min(cover, tunnelHeight + 0.6) - 0.01
	local lift = 0
	-- (holdB is lidB for 1.0.0's 36m lid, so its lift stays to the bit)
	local holdB = math.max(lidB, portalX + M.HOLD_AHEAD)
	for k = 0, 10 do
		local x = portalX + (holdB + 0.25 - portalX) * k / 10
		for _, y in ipairs({ -roofHalf - 0.25, roofHalf + 0.25 }) do
			lift = math.max(lift, roadZ(x) + lidClear - ground(x, y))
		end
	end
	-- Lifted as a whole: the lid and the faces under it stay one flat
	-- slab parallel to the ground.
	local function lidZ(x, y)
		return ground(x, y) + lift
	end
	-- 0 at the trench start (no step to the approach), full from
	-- the front of the cover's margin on.
	local function lifted(x, y)
		return ground(x, y) + lift * math.max(0, math.min(1, x / (portalX - 6.25)))
	end
	local function surface(x, y)
		return math.max(lifted(x, y), roadZ(x))
	end
	-- The trench floor's faces reach floorOuter, the shoulders' banks
	-- shoulderOut: side streets laid beside the walls meet that terrain.
	local floorOuter = outer + w.floor
	local shoulderOut = outer + w.shoulderOut

	g.L, g.D, g.count, g.approach, g.runout = L, D, count, approach, runout
	g.runoutEnd = L + runout
	g.gx, g.gy, g.sloped = gx, gy, sloped
	g.tunnelHeight = tunnelHeight
	g.halfWidth, g.pitch, g.ys, g.halfSpread = halfWidth, pitch, ys, halfSpread
	g.flows, g.snapIdx = flows, snapIdx
	g.outer, g.copingOut, g.roofHalf, g.lidEdge = outer, copingOut, roofHalf, lidEdge
	g.cover, g.portal, g.portalX = cover, portal, portalX
	g.lidA, g.lidB, g.lift = lidA, lidB, lift
	g.lidLength, g.coverA, g.coverB = lidLength, coverA, coverB
	g.holdB = holdB
	g.floorOuter, g.shoulderOut = floorOuter, shoulderOut
	g.wall, g.shoulderIn = w, outer + w.shoulderIn
	g.extra = extra
	g.descentRef = descent and descent.ref or street.ref
	-- the wall's inner face (I) beside the descent
	g.wallInner = outer - w.half
	g.approachWall = {
		wall = aWall, outer = outerA, floorOuter = outerA + aWall.floor,
		shoulderIn = outerA + aWall.shoulderIn, copingOut = outerA + aWall.copingOut,
		-- (the banks beside the approach end where the descent's do, or,
		-- beside another street, where that street's ramp's did)
		shoulderOut = s.approachAs and M.layout(s.approachAs).shoulderOut or shoulderOut,
	}
	g.ground, g.profile, g.roadZ = ground, profile, roadZ
	g.lidZ, g.lifted, g.surface = lidZ, lifted, surface
	return g
end

local function newResult()
	-- One subconstruction holds every piece that isn't an edge: walls,
	-- coping slabs, portal cover, and the terrain alignment faces that
	-- carve the open trench. A non-empty models list is what lets the
	-- engine accept this subcon (Phase 1 crashed on "Empty Subconstruction"
	-- here; see commit aa749c6).
	return {
		cost = 0,
		bulldozeCost = 0,
		maintenanceCost = 0,
		edgeLists = {},
		edgeObjects = {},
		subconstructions = {
			{ tag = 1, models = {}, groundFaces = {}, terrainAlignmentLists = {}, colliders = {} },
		},
	}
end

function M.build(s)
	local g = M.layout(s)
	local r = newResult()
	local sub = r.subconstructions[1]
	-- The flat approach and the underground runout are the chosen street;
	-- the descent between them (x = 0 to L) its sidewalk-less descent
	-- (g.descentRef, the same street when it has none). The runout stays the
	-- chosen street so a tunnel of that type, laid on from its end, meets
	-- its own type there, as before: at a construction's kept node a street
	-- of another type let no car through [measured 2026-11-23 PC, PD].
	-- With a tram track the runout is the descent's copy instead (initially,
	-- M.tramEdgeTypes runoutDescent): a copy of this mod either way.
	local streetRef = M.tramRef(s.street.ref, s.tramLanes, s.tramPower)
	local descentRef = M.tramRef(g.descentRef, s.tramLanes, s.tramPower)
	local edgeRef = streetRef
	-- The edges' tramTrackType with a track (M.tramEdgeTypes): nil leaves
	-- it out, as every edge had it out before.
	local tramTT = { approach = nil, descent = nil, runout = nil }
	if s.tramLanes then tramTT = M.tramEdgeTypes(s.tramEdge, s.tramPower, s.street.sidewalks) end
	local runoutRef = tramTT.runoutDescent and descentRef or streetRef
	local edgeTT = nil
	local tunnelRef = s.tunnelRef
	local L, D, count, approach, runout = g.L, g.D, g.count, g.approach, g.runout
	local gy, sloped = g.gy, g.sloped
	local ys, flows, snapIdx = g.ys, g.flows, g.snapIdx
	local outer, copingOut, roofHalf, lidEdge = g.outer, g.copingOut, g.roofHalf, g.lidEdge
	local wall = g.wall
	local portal, portalX, lidA, lidB = g.portal, g.portalX, g.lidA, g.lidB
	local profile, roadZ, lidZ, surface = g.profile, g.roadZ, g.lidZ, g.surface
	local Z = 0

	local function node(x, y, z, dx, dy, dz)
		return { { x, y, Z + z }, { dx, dy, dz } }
	end

	-- One-way templates carry traffic in edge direction, so a
	-- reversed street is emitted b→a with negated tangents (and
	-- its snap/free node indices swapped to stay on the same end).
	local reverse = false
	local function edge(a, b, isTunnel, snapA, snapB, freeA, freeB)
		if reverse then
			a, b = { b[1], { -b[2][1], -b[2][2], -b[2][3] } },
			       { a[1], { -a[2][1], -a[2][2], -a[2][3] } }
			snapA, snapB = snapB, snapA
			freeA, freeB = freeB, freeA
		end
		local snaps, frees = {}, {}
		if snapA then snaps[#snaps + 1] = 0 end
		if snapB then snaps[#snaps + 1] = 1 end
		-- Mark a node 'free' when it is not snapped and would
		-- otherwise be a bare dangling endpoint: the engine then
		-- treats it as an explicitly open end of construction
		-- rather than a floating node.
		if freeA then frees[#frees + 1] = 0 end
		if freeB then frees[#frees + 1] = 1 end
		-- Terrain is shaped centrally via terrainAlignmentLists on
		-- the subconstruction, so no per-edge alignment is wanted
		-- either side of the portal.
		local e = {
			type = "STREET",
			params = { type = edgeRef, tramTrackType = edgeTT },
			edges = { a, b },
			snapNodes = snaps,
			freeNodes = frees,
			alignTerrain = false,
		}
		if isTunnel then
			e.edgeType = "TUNNEL"
			e.edgeTypeName = tunnelRef
		end
		r.edgeLists[#r.edgeLists + 1] = e
	end

	-- Ramp proper: a mix of surface and tunnel segments, split at the
	-- portal so that curvature stays smooth at the transition.
	local segments = math.max(8, math.ceil(L / 40))
	local ts = { 0, portal, 1 }
	-- Skip regular splits that land within 2m of the portal: they
	-- would leave a sliver edge (down to ~0.07m on 40m ramps), which
	-- TF placement handles poorly.
	for i = 1, segments - 1 do
		if math.abs(i / segments - portal) * L >= 2 then ts[#ts + 1] = i / segments end
	end
	table.sort(ts)
	local uniq = {}
	for _, t in ipairs(ts) do
		if #uniq == 0 or t - uniq[#uniq] > 1e-7 then
			uniq[#uniq + 1] = t
		end
	end

	-- Build each parallel street. Only ys[snapIdx] exposes a
	-- snap node at its approach start so the external edge-end snap
	-- binds to exactly one lane; the others stay free so the player
	-- can hand-connect them after placement.
	local segN = math.max(1, math.ceil(runout / 40))
	local handOver = s.handOver ~= false
	local depotStyle = not handOver and s.approachDepotStyle == true
	for idx, yOffset in ipairs(ys) do
		reverse = flows[idx] == -1
		local snapApproach = (idx == snapIdx)
		edgeRef, edgeTT = streetRef, tramTT.approach
		-- Flat approach segment (external connection at x = -approach).
		-- ys[snapIdx] snaps to the external road.
		-- Handed over (both nodes free, as the base game's interchanges
		-- hand over all their streets, street_constructions.script.lua
		-- freeAllNodes), so the road joined at its start meets an
		-- ordinary street's node, and the kept descent starts at a free
		-- node, as the median's kept ramp does after its handed-over
		-- first piece (median.script.lua rampHandOver, layout 11).
		-- Why: with the approach kept, a road of another type joined at
		-- its start let pedestrians in but no car, whatever the ramp's
		-- type (country_new_small too), while the same type passed
		-- [measured 2026-11-23 PS, PW, PC, tf3ctl road + reach]; the
		-- median's handed-over joints pass cars between types [measured
		-- C5, C6]. tf3ctl road leaves a construction's node set-up as it
		-- is and writes no lane connections for the new piece there
		-- [source: remote_build.lua planJoin, NOTE_KEEP], so at a kept
		-- node the cars' connections were left to the engine [guess:
		-- which joins only the same type's lanes there; e2e pending].
		-- Kept (rtr_approach_hand_over 0): the others expose their
		-- approach start as a free node so the engine treats the
		-- dangling endpoint as an open end rather than a floating
		-- node (unsnapped + non-free can trigger placement refusal).
		-- Depot style (rtr_approach_hand_over 2): kept, but every
		-- street's outer end is free, the snapping one's too, as the
		-- base game's road_depot and tram_depot leave their entrance
		-- edge (snapNodes {0}, freeNodes {0}) [source: depots/road.zip
		-- road_depot.script.lua, tram_depot.script.lua]; on a reversed
		-- one-way street the same end is index 1. The approach
		-- then goes with the ramp when bulldozed and nothing builds
		-- beside it, while the road joined there meets a free node
		-- [guess: that this lets cars of another street type through
		-- as the handed-over approach does; e2e pending]. x = 0 and
		-- the descent stay kept.
		-- Placed and handed over: the approach left out, the descent's
		-- first node snaps to the street's node that stays at x = 0.
		-- Why: the handed-over approach is no longer the construction's,
		-- so every replacement (the settings window's) built it again on
		-- top of the one in the world and was refused as a collision
		-- [measured 2026-12-08 rtr130, REPORT.md]. The base game's
		-- industry upgrade leaves its handed-over streets the same way,
		-- snapNodes {0} and freeNodes {0} at the end that meets them
		-- [source: industryutil.lua addStreets 58-66, build 40456].
		local leaveOut = handOver and s.placed == true
		if not leaveOut then
			edge(
				node(-approach, yOffset, 0, approach, 0, 0),
				node(0, yOffset, 0, approach, 0, 0),
				false, snapApproach, false,
				handOver or depotStyle or not snapApproach, handOver
			)
		end
		edgeRef, edgeTT = descentRef, tramTT.descent
		for i = 1, #uniq - 1 do
			local ta, tb = uniq[i], uniq[i + 1]
			local za, ga = profile(ta)
			local zb, gb = profile(tb)
			local dx = L * (tb - ta)
			local isTunnel = (ta + tb) * 0.5 >= portal
			edge(
				node(L * ta, yOffset, za, dx, 0, ga * dx),
				node(L * tb, yOffset, zb, dx, 0, gb * dx),
				isTunnel, leaveOut and i == 1, false,
				handOver and i == 1, false
			)
		end
		-- Underground runout, so the player's own tunnel can snap to the end.
		edgeRef, edgeTT = runoutRef, tramTT.runout
		for i = 0, segN - 1 do
			local a, b = L + runout * i / segN, L + runout * (i + 1) / segN
			edge(
				node(a, yOffset, -D, b - a, 0, 0),
				node(b, yOffset, -D, b - a, 0, 0),
				true, false, i == segN - 1
			)
		end
	end

	local wallSegLen = 4
	local wallSegments = math.max(1, math.ceil(portalX / wallSegLen))
	-- the part models: the wall pieces are the wall model, the coping and
	-- parapet the strip, the cover the slab
	local wallModel, slabModel, stripModel = M.WALL_MODELS.wall, M.WALL_MODELS.slab, M.WALL_MODELS.strip

	local pieces = M.seamPieces
	local seamGap = s.seamGap and true or false

	-- Walls along both sides of the surface trench.
	-- transf columns: local x along the segment (its z component
	-- shears the segment so the top follows the surface), local y
	-- perpendicular (scaled wall.scale: 2.667 for the thick ~1.2m
	-- wall, 2.222 for the thin 1.0m one), local z
	-- up (scaled by height, so the top sits 30cm above the surface).
	-- On a stated slope the approach street gets walls too: the
	-- plane meets the road at the snap point but not at x = 0, so
	-- without them the trench walls would start with a bare end face
	-- over a cut (uphill) or a fill (downhill).
	-- side: { outer, wall }, the descent's (g) or the flat approach's
	-- (g.approachWall), whose wall is the thinner one beside the sidewalk.
	-- above: the base at the road + above instead (the cap over the portal
	-- ring), lower by the same shear as the full wall's so it stays in it.
	local function walls(x0, x1, segments, prefix, side, gap, above)
		local outer, wall = side.outer, side.wall
		-- The box's top is level across, 0.3m over the surface at its
		-- centreline, 0.02m into the coping, which is tilted with the
		-- ground. A wall thickened for the descent (wall.extra) is up to
		-- 3.5m across, and on a steep cross slope a level top came out over
		-- the coping on the uphill side (0.12m at 20%, review 2026-11-26).
		-- Such a wall's top follows the coping's underside instead: 0.02m
		-- into it at the wall's centreline, and sheared across by the
		-- coping's own tilt (copingAt, the formula copings() lays it with),
		-- so it stays inside the coping all across, also where the surface
		-- bends from the plane to the road's level. Its base starts lower by
		-- the drop over half the wall, so the downhill face still reaches
		-- 1.5m under the road. The others keep their level top, to the bit.
		local function copingAt(x, wallSide)
			local inside, outside = outer - wall.copingIn, side.copingOut
			local mid = wallSide * (inside + outside) * 0.5
			local width = outside - inside
			local tilt = (surface(x, mid + width * 0.5) - surface(x, mid - width * 0.5)) / width
			return surface(x, mid) + 0.28 + tilt * (wallSide * outer - mid), tilt
		end
		local function topAt(x, wallSide)
			if not wall.extra then return surface(x, wallSide * outer) + 0.3, 0 end
			local z, tilt = copingAt(x, wallSide)
			return z + 0.02, tilt
		end
		for _, wallSide in ipairs({ -1, 1 }) do
			for i = 0, segments - 1 do
				for _, piece in ipairs(pieces(x0 + (x1 - x0) * i / segments, x0 + (x1 - x0) * (i + 1) / segments, gap)) do
					local xa, xb = piece[1], piece[2]
					local a = node(xa, wallSide * outer, 0, 1, 0, 0)[1]
					local b = node(xb, wallSide * outer, 0, 1, 0, 0)[1]
					local dx, dy = b[1] - a[1], b[2] - a[2]
					local len = math.sqrt(dx * dx + dy * dy)
					local za = roadZ(xa)
					local zb = roadZ(xb)
					local topA = topAt(xa, wallSide)
					local rise = topAt(xb, wallSide) - topA
					local _, tilt = topAt((xa + xb) * 0.5, wallSide)
					-- The shear also tilts the base; start it lower when the
					-- top rises so both ends stay 1.5m under the road.
					local bottom = math.min(za, zb) + (above or -1.5) - math.max(0, rise) - math.abs(tilt) * wall.half
					local height = topA - bottom
					-- stacked in n boxes of one height (M.stackCount); all take
					-- the same shear, so each box's top runs along the next one's
					-- base over the whole piece
					-- (a cap left with no height over the ring is left out)
					local n = height > 0 and M.stackCount(height) or 0
					local h = height / math.max(1, n)
					for k = 1, n do
						sub.models[#sub.models + 1] = {
							id = wallModel,
							transf = {
								dx, dy, rise, 0,
								-wall.scale * dy / len, wall.scale * dx / len, tilt * wall.scale, 0,
								0, 0, h, 0,
								a[1], a[2], Z + bottom + h * (k - 1), 1,
							},
							tag = string.format("%s%d_%d_%d", prefix, wallSide, i, k),
						}
					end
				end
			end
		end
	end
	local approachSegments = math.max(1, math.ceil(approach / wallSegLen))
	local approachSide = g.approachWall
	-- The walls end at the portal ring's face (M.PORTAL_RING), the cap
	-- over the ring runs on to portalX as one piece (2.15m).
	local ring = M.portalRing(tunnelRef)
	local wallEnd = ring and math.max(0, portalX - ring.overhang) or portalX
	if wallEnd > 0 then
		walls(0, wallEnd, math.max(1, math.ceil(wallEnd / wallSegLen)), "wall_", g, seamGap)
	end
	if wallEnd < portalX then
		-- Across, the wall from its inner face to the ring's side (the tunnel
		-- street's edge + the ring's side as the game stretches it,
		-- M.portalRingSide) ends at the ring and only its cap goes on;
		-- the part beyond (the descent's thickened wall, which reaches out to
		-- the street's full width) does not touch the ring and runs to portalX
		-- as before, so only the overlap is cut.
		local function strip(yIn, yOut)
			local o = (yIn + yOut) * 0.5
			local w = {}
			for k, v in pairs(wall) do w[k] = v end
			w.half = (yOut - yIn) * 0.5
			-- the wall model is 0.45 across (M.WALLS scale)
			w.scale = (yOut - yIn) / 0.45
			-- the coping's inner edge where it was (walls' copingAt)
			w.copingIn = wall.copingIn - (outer - o)
			return { outer = o, wall = w, copingOut = g.copingOut }
		end
		local inFace, outFace = outer - wall.half, outer + wall.half
		-- (an entry without side: the ring is taken to reach past the wall)
		local edgeHalf = g.halfWidth - g.extra
		local ringSide = ring.side and g.halfSpread + edgeHalf + M.portalRingSide(ring, edgeHalf * 2) or outFace
		if outFace - ringSide > M.SEAM_MIN then
			walls(wallEnd, portalX, 1, "portal_cap_wall_", strip(inFace, ringSide), seamGap, ring.top - M.PORTAL_CAP_SINK)
			walls(wallEnd, portalX, 1, "portal_side_wall_", strip(ringSide, outFace), seamGap)
		else
			walls(wallEnd, portalX, 1, "portal_cap_wall_", g, seamGap, ring.top - M.PORTAL_CAP_SINK)
		end
	end
	if sloped then walls(-approach, 0, approachSegments, "approach_wall_", approachSide) end

	-- Concrete coping on top of the wall, hiding the seam where the
	-- descending terrain meets the wall face. rise (z over the
	-- segment) and tilt (z per metre toward the segment's left)
	-- shear the slab onto a sloped surface.
	local function slab(a, b, width, bottom, thickness, tag, rise, tilt, model)
		local dx, dy = b[1] - a[1], b[2] - a[2]
		local len = math.sqrt(dx * dx + dy * dy)
		sub.models[#sub.models + 1] = {
			id = model,
			transf = {
				dx, dy, rise or 0, 0,
				-dy / len * width / 0.45, dx / len * width / 0.45, (tilt or 0) * width / 0.45, 0,
				0, 0, thickness, 0,
				a[1], a[2], Z + bottom, 1,
			},
			tag = tag,
		}
	end
	local function copings(x0, x1, segments, prefix, side, gap)
		local outer, wall = side.outer, side.wall
		for _, sign in ipairs({ -1, 1 }) do
			local inside = outer - wall.copingIn
			local outside = side.copingOut
			local mid = sign * (inside + outside) * 0.5
			local width = outside - inside
			for i = 0, segments - 1 do
				for _, piece in ipairs(pieces(x0 + (x1 - x0) * i / segments, x0 + (x1 - x0) * (i + 1) / segments, gap)) do
					local xa, xb = piece[1], piece[2]
					local sa = surface(xa, mid)
					local xm = (xa + xb) * 0.5
					slab(
						node(xa, mid, 0, 1, 0, 0)[1],
						node(xb, mid, 0, 1, 0, 0)[1],
						width, sa + 0.28, 0.25,
						string.format("%s%d_%d", prefix, sign, i),
						surface(xb, mid) - sa,
						(surface(xm, mid + width * 0.5) - surface(xm, mid - width * 0.5)) / width,
						stripModel
					)
				end
			end
		end
	end
	-- The trench coping stops where the cover starts: past it the two
	-- would share their outer side faces (z-fighting), and the
	-- coping's top, 3cm over the cover's, would show as a strip on it.
	copings(0, lidA, math.max(1, math.ceil(lidA / wallSegLen)), "coping_", g, seamGap)
	if sloped then copings(-approach, 0, approachSegments, "approach_coping_", approachSide) end

	-- The thin wall's parapet: a wall-type barrier on the coping, its
	-- inner face over the wall's, its top wall.parapet.top over the
	-- ground, along the same run as the coping (the cover takes over
	-- from lidA on).
	local function parapets(x0, x1, segments, prefix, side, gap)
		local outer, wall = side.outer, side.wall
		local pp = wall.parapet
		local copingTop = 0.28 + 0.25
		for _, sign in ipairs({ -1, 1 }) do
			local mid = sign * (outer - wall.half + pp.thickness * 0.5)
			for i = 0, segments - 1 do
				for _, piece in ipairs(pieces(x0 + (x1 - x0) * i / segments, x0 + (x1 - x0) * (i + 1) / segments, gap)) do
					local xa, xb = piece[1], piece[2]
					local sa = surface(xa, mid)
					local xm = (xa + xb) * 0.5
					slab(
						node(xa, mid, 0, 1, 0, 0)[1],
						node(xb, mid, 0, 1, 0, 0)[1],
						pp.thickness, sa + copingTop, pp.top - copingTop,
						string.format("%s%d_%d", prefix, sign, i),
						surface(xb, mid) - sa,
						(surface(xm, mid + pp.thickness * 0.5) - surface(xm, mid - pp.thickness * 0.5)) / pp.thickness,
						stripModel
					)
				end
			end
		end
	end
	if wall.parapet then
		parapets(0, lidA, math.max(1, math.ceil(lidA / wallSegLen)), "parapet_", g, seamGap)
		if sloped then parapets(-approach, 0, approachSegments, "approach_parapet_", approachSide) end
	end

	-- Portal top cover: a rigid slab across the portal tangent so
	-- the heightmap below the cover can be driven down (LESS face
	-- below) and the surface seam at the portal is hidden. It lies
	-- on the (lifted, see lift in M.layout) ground plane like the coping.
	-- Laid in pieces of at most M.COVER_PIECE along and coverAcross(W)
	-- across (portal_top_cover_<i>_<j>, i along from lidA, j across from
	-- -roofHalf): lidZ is a plane, so the pieces lie in the one slab's
	-- plane and meet edge to edge. The end edges are the slab's own (lidA,
	-- lidB, -roofHalf, roofHalf), and one piece across is the slab as it
	-- was (centred on y 0, width roofHalf * 2).
	local coverXs, coverN = M.pieces(lidA, lidB, M.COVER_PIECE)
	local coverW = roofHalf * 2
	local acrossN = M.coverAcross(coverW)
	local coverYs = {}
	-- (2j - n) / n: the edges are symmetric about y 0 to the last bit
	for j = 0, acrossN do coverYs[j] = roofHalf * (2 * j - acrossN) / acrossN end
	for i = 1, coverN do
		local xa, xb = coverXs[i - 1], coverXs[i]
		for j = 1, acrossN do
			local ya, yb = coverYs[j - 1], coverYs[j]
			local yc = (ya + yb) * 0.5
			slab(
				node(xa, yc, -D, 1, 0, 0)[1],
				node(xb, yc, -D, 1, 0, 0)[1],
				yb - ya, lidZ(xa, yc) - 0.3, 0.8,
				string.format("portal_top_cover_%d_%d", i, j),
				lidZ(xb, yc) - lidZ(xa, yc), gy, slabModel
			)
		end
	end

	-- The panel under the cover (M.PORTAL_PANEL): wall-model pieces across
	-- from one wall's inner face to the other's (PANEL_EXTRA into each), a
	-- PANEL_THICK slab of them PANEL_SETBACK behind the frame's front. The
	-- top follows lidZ (the cover's underside + 0.3), sheared across by the
	-- cover's own tilt; the foot takes the same shear, so it starts lower
	-- by the piece's rise and its high end meets the frame's top - SINK,
	-- its low end at most maxDip under that (M.panelAcross), still in the
	-- frame. Stacked in boxes like the walls (M.stackCount).
	local panel = M.portalPanel(tunnelRef)
	if panel then
		local xc = portalX - panel.face + M.PANEL_SETBACK + M.PANEL_THICK * 0.5
		-- The frame stands at the road's height at the portal; whether it
		-- pitches with the grade is not known (【推測】), so the lower of
		-- the road there and under the panel keeps the foot in the frame.
		local base = math.min(roadZ(xc), roadZ(portalX)) + panel.top - M.PANEL_SINK
		local maxDip = panel.top - M.PANEL_SINK - panel.under
		local half = outer - wall.half + M.PANEL_EXTRA
		local n = M.panelAcross(half * 2, gy, maxDip)
		local scale = M.PANEL_THICK / 0.45
		for j = 1, n do
			local ya = half * (2 * (j - 1) - n) / n
			local yb = half * (2 * j - n) / n
			local len = yb - ya
			local rise = lidZ(xc, yb) - lidZ(xc, ya)
			local bottom = base - math.max(0, rise)
			local height = lidZ(xc, ya) - bottom
			local k = height > 0 and M.stackCount(height) or 0
			local h = height / math.max(1, k)
			for m = 1, k do
				sub.models[#sub.models + 1] = {
					id = wallModel,
					transf = {
						0, len, rise, 0,
						-scale, 0, 0, 0,
						0, 0, h, 0,
						xc, ya, Z + bottom + h * (m - 1), 1,
					},
					tag = string.format("portal_under_panel_%d_%d", j, m),
				}
			end
		end
	end

	-- Terrain alignment: floor (EQUAL) carves the trench bottom
	-- below the ramp; shoulders (EQUAL on the surface) keep the
	-- ground at the coping outside the walls and beside / past the
	-- lid; portal cover (LESS) lowers the heightmap under the big
	-- top slab so dirt doesn't poke through, and lid support
	-- (GREATER, same height) fills it up where the ground is lower
	-- so the slab never floats.
	local floorOuter = g.floorOuter
	local floorFaces = {}
	for i = 0, wallSegments - 1 do
		local xa = portalX * i / wallSegments
		local xb = portalX * (i + 1) / wallSegments
		local za = profile(xa / L)
		local zb = profile(xb / L)
		floorFaces[#floorFaces + 1] = {
			{ xa, -floorOuter, Z + za - 0.25 },
			{ xb, -floorOuter, Z + zb - 0.25 },
			{ xb,  floorOuter, Z + zb - 0.25 },
			{ xa,  floorOuter, Z + za - 0.25 },
		}
	end
	-- Faces are counter-clockwise seen from above. A face on the
	-- surface is level in old saves' 0/0 case and tilted otherwise.
	local function face(height, x0, x1, y0, y1, dz)
		return {
			{ x0, y0, Z + height(x0, y0) + dz },
			{ x1, y0, Z + height(x1, y0) + dz },
			{ x1, y1, Z + height(x1, y1) + dz },
			{ x0, y1, Z + height(x0, y1) + dz },
		}
	end
	-- Beside and past the lid the shoulders rise with it.
	local function lidSurface(x, y)
		return math.max(surface(x, y), lidZ(x, y))
	end
	-- Shoulders run from the coping to well past it (the old 2.35m
	-- strip gave a 1:1 bank right at the wall), along the trench and
	-- on beside and beyond the lid, which used to have nothing
	-- holding the ground up to it.
	local inner = g.shoulderIn
	local outside = g.shoulderOut
	-- (from M.layout, written out there, not lidA - 0.25: keeps the 0/0
	-- faces bit-identical)
	local coverA, coverB = g.coverA, g.coverB
	local shoulders = {}
	local trenchSegments = math.max(1, math.ceil(coverA / wallSegLen))
	for _, sign in ipairs({ -1, 1 }) do
		local function strip(height, x0, x1, y0, y1)
			if sign == 1 then
				shoulders[#shoulders + 1] = face(height, x0, x1, y0, y1, 0)
			else
				shoulders[#shoulders + 1] = face(height, x0, x1, -y1, -y0, 0)
			end
		end
		-- Along the approach walls (stated slope only), so the
		-- banks run on to the snap point.
		if sloped then
			for i = 0, approachSegments - 1 do
				strip(surface, -approach + approach * i / approachSegments,
					-approach + approach * (i + 1) / approachSegments, approachSide.shoulderIn, approachSide.shoulderOut)
			end
		end
		for i = 0, trenchSegments - 1 do
			strip(surface, coverA * i / trenchSegments, coverA * (i + 1) / trenchSegments, inner, outside)
		end
		strip(lidSurface, coverA, coverB, lidEdge, outside)
	end
	shoulders[#shoulders + 1] = face(lidSurface, coverB, coverB + (outside - lidEdge), -outside, outside, 0)
	local coverFace = face(lidZ, coverA, coverB, -lidEdge, lidEdge, -0.55)
	-- Lid support leaves out the open trench mouth under the lid's
	-- front 6m, which the floor faces cut down.
	local lidSupport = {
		face(lidZ, portalX, coverB, -lidEdge, lidEdge, -0.55),
		face(lidZ, coverA, portalX, inner, lidEdge, -0.55),
		face(lidZ, coverA, portalX, -lidEdge, -inner, -0.55),
	}
	-- Gentle banks: slopeLow is the fill side (embankment from below),
	-- slopeHigh the cut side, as for the street types' embankments.
	sub.terrainAlignmentLists = {
		{ type = "EQUAL",   faces = floorFaces,   slopeLow = 100,  slopeHigh = 100, optional = true },
		{ type = "EQUAL",   faces = shoulders,    slopeLow = 0.45, slopeHigh = 1,   optional = true },
		{ type = "LESS",    faces = { coverFace }, slopeLow = 100, slopeHigh = 100, optional = true },
		{ type = "GREATER", faces = lidSupport,   slopeLow = 100,  slopeHigh = 100, optional = true },
	}
	-- Past a lid shorter than HOLD_AHEAD, the ground over the tunnel up to
	-- holdB is filled to the lifted plane itself (lidZ: there is no slab to
	-- make room for, unlike the lid support's - 0.55), so it meets the end
	-- bank's height and keeps lidClear (about 0.6m) over the roof, with
	-- gentle banks as an embankment (review, 2026-11-26). Only when lifted: unlifted, the plane is over
	-- the roof by lidClear on that run already. Last of the body's lists
	-- (after the sloped approach's face), so their numbers stay; the 36m
	-- lid has none.
	local holdB = g.holdB + 0.25
	-- The approach street stays level at Z (it has to meet the road
	-- it snaps to), so on a stated slope its ground between the
	-- approach walls is cut or filled to the trench floor level.
	if sloped then
		table.insert(sub.terrainAlignmentLists, {
			type = "EQUAL",
			faces = { { { -approach, -approachSide.floorOuter, Z - 0.25 }, { 0, -approachSide.floorOuter, Z - 0.25 },
			            { 0, approachSide.floorOuter, Z - 0.25 }, { -approach, approachSide.floorOuter, Z - 0.25 } } },
			slopeLow = 0.45, slopeHigh = 1, optional = true,
		})
	end

	if g.lift > 0 and holdB > coverB + 1e-9 then
		sub.terrainAlignmentLists[#sub.terrainAlignmentLists + 1] = {
			type = "GREATER", faces = { face(lidZ, coverB, holdB, -lidEdge, lidEdge, 0) },
			slopeLow = 0.45, slopeHigh = 1, optional = true,
		}
	end

	r.cost = M.costOf(L, D, count, approach, runout)
	r.bulldozeCost = math.floor(r.cost * 0.1)
	r.maintenanceCost = math.floor(r.cost * 0.001)

	-- External connection point at the snapping street's approach
	-- start. With count > 1, only ys[snapIdx] exposes a snap node, so
	-- the snap point is placed on that lane.
	--
	-- TPF3 interprets a snap point's local +Y axis (not +X as the
	-- landmark examples might suggest) as the direction of the edge
	-- it should snap to. Our approach edge runs along world +X, so
	-- we rotate the frame CW 90° about Z to point local +Y along
	-- +X. Writing a unit matrix here places the ramp sideways
	-- (90° right-rotated) against the target road.
	r.snapPoint = {
		transf = {
			0, -1, 0, 0,
			1,  0, 0, 0,
			0,  0, 1, 0,
			-approach, ys[snapIdx], Z, 1,
		},
		transportModes = { "CAR", "BUS", "TRUCK" },
		snapToBaseEdgeTypes = { "STREET" },
		allowSnapToBaseEdgeEnds = true,
		placeAtTerrainHeight = true,
		allowSnapToMesh = false,
	}

	return r, g
end

return M
