-- The Portal cover length slider's range and initial value come from
-- ramp_geometry.lua (LID_MIN, LID_MAX, LID_DEFAULT), so the menu and the
-- script that reads the value cannot drift apart [source: a mod.io mod's
-- .con.lua requires its own module the same way, grimes_unterfuehrung
-- unterfuehrung_simple.con.lua].
local geometry = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"

-- The bottom bar (location Toolbar) holds what is tried over and over while
-- the cursor is moved: the slope's shape (grade target, depth) and the
-- street layout (parallel streets, traffic direction). The settings window
-- keeps what is set once: the street and its track first (in the order of
-- the placed ramp's panel, settings_panel.lua KEYS), then the fine
-- adjustments. Only the grade target and depth have construction keys
-- (ramp_geometry.lua LENGTH_KEY); the step script walks their numbers one
-- option at a time (why there). The scripts find every param by key, in
-- either window (menu_memory.lua, ground_auto.lua), and a save keeps values
-- by key, so the order is the menu's alone.
local STEP_SCRIPT = "road_tunnel_ramp::/road_tunnel_ramp/param_step.script@stepNumbersFn"

-- Evenly stepped slider options: labels "<n>m" and matching numbers.
-- A step under 1m would label the halves "13.5m" and the whole metres
-- "13m"; each number is lo + k * step, counted in whole steps,
-- so no rounding builds up along the slider.
local function metres(lo, hi, step)
	local values, numbers = {}, {}
	for k = 0, math.floor((hi - lo) / step + 0.5) do
		local n = lo + k * step
		values[#values + 1] = n == math.floor(n) and string.format("%dm", n) or string.format("%.1fm", n)
		numbers[#numbers + 1] = n
	end
	return values, numbers
end

-- Ground grade options in whole percent, signed ("-3%", "0%", "+3%").
local function percents(lo, hi)
	local values, numbers = {}, {}
	for n = lo, hi do
		values[#values + 1] = n == 0 and "0%" or string.format("%+d%%", n)
		numbers[#numbers + 1] = n
	end
	return values, numbers
end

function data()
-- The steepest grade's target, very gentle .. very steep (grade.lua
-- TARGETS, why there): in the bottom bar on constructOpt56, which O / P
-- step. The labels are the grades alone ("Shortest" for very steep; the
-- words are in the tooltip): the bottom bar shortens the slider by the
-- width of its value, so labels of differing lengths made the knob jump
-- at each step. A test ties them to TARGETS.
local targetValues, targetNumbers = {}, {}
for i = 1, 5 do
	targetValues[i] = _("rtr_grade_target_" .. i)
	targetNumbers[i] = i
end
-- The length, in the settings window only (the user, 2026-12-11: 「長さは
-- 設定セクションでデフォルト自動」), under ramp_geometry.lua
-- RAMP_LENGTH_KEY: 2m steps, and Auto after the metres, its initial
-- setting (the shortest length that keeps the target). Its number 0 lies
-- off the metres, but the slider finds an option by the nearest number
-- [source: 40456 gui script_param_util.tl findNumberIndex1], and 0 is
-- exactly its own.
local lengthValues, lengthNumbers = metres(40, 100, 2)
lengthValues[#lengthValues + 1] = _("rtr_length_auto")
lengthNumbers[#lengthNumbers + 1] = geometry.AUTO_LENGTH
local autoIndex = #lengthNumbers
-- From ramp_geometry.lua APPROACH_MIN (why there), in 2m steps.
local approachValues, approachNumbers = metres(geometry.APPROACH_MIN, geometry.APPROACH_MAX, 2)
-- 1m steps (the user, 2026-12-10: 「あと深度は1m刻みにしてください」; 0.5m
-- since 2026-11-26 before that). A ramp placed with a half (16.5m) keeps
-- it: its params hold the number itself, which updateFn reads as it is.
local depthValues, depthNumbers = metres(13, 25, 1)
local gradeValues, gradeNumbers = percents(-20, 20)
-- Auto last (ground_auto.lua, why its number there). The GUI writes the
-- slope it measures where the ramp is placed into the param while Auto is
-- chosen; the slider still shows Auto, the nearest
-- option to AUTO + slope. When nothing is measured (or the menu does
-- not keep the value) Auto builds level ground.
-- Initial setting Auto (the user, 2026-12-11): the GUI measures where the
-- proposal places the ramp (its transf), so a ramp snapped to a street end
-- gets the slope of the ground it is built on, not of the ground under the
-- cursor.
gradeValues[#gradeValues + 1] = _("rtr_ground_auto")
gradeNumbers[#gradeNumbers + 1] = geometry.GROUND_AUTO
local groundAutoIndex = #gradeNumbers
local coverValues, coverNumbers = metres(geometry.LID_MIN, geometry.LID_MAX, 1)
local runoutValues, runoutNumbers = metres(geometry.RUNOUT_MIN, geometry.RUNOUT_MAX, 10)
return {
	autoRemovable = false,
	availability = { yearFrom = 0, yearTo = 0 },
	buildMode = "SINGLE",
	description = {
		description = _("rtr_description"),
		icon = "ramp.tga",
		name = _("rtr_name"),
		previewIcon = "ramp_preview.tga",
	},
	heightAdjustable = true,
	heightModView = true,
	keepBuildingsAndFields = false,
	menuCategory = {
		categories = {
			{
				category = "street_constructions",
				order = 100,
			},
		},
	},
	params = {
		{
			-- The steepest grade's target (grade.lua TARGET_KEY): Auto
			-- builds the shortest length that keeps it, with the standard
			-- slope shape (the user, 2026-12-11: 「おおざっぱな角度（急/
			-- ふつう/ゆるい)と深さの2つのパラメータから適切な長さを自動で
			-- 計算する」「最大勾配は5段階にしましょうか」).
			key = geometry.LENGTH_KEY,  -- constructOpt5 / 6 step it (ramp_geometry.lua)
			name = _("rtr_grade_target_name"),
			tooltip = _("rtr_grade_target_tooltip"),
			uiType = "Slider",
			values = targetValues,
			numbers = targetNumbers,
			location = "Toolbar",
			stepValueScript = { fileName = STEP_SCRIPT, params = { numbers = targetNumbers } },
			defaultIndex = 3,  -- normal, 20% (grade.lua TARGET_DEFAULT)
		},
		{
			-- The script enforces a minimum of (tunnelHeight + 2) = 12.55m so
			-- there is always clearance above the tunnel ceiling; the UI
			-- starts at 13m so no option is silently raised.
			key = geometry.DEPTH_KEY,  -- constructOpt7 / 8 step it (ramp_geometry.lua)
			name = _("rtr_depth_name"),
			tooltip = _("rtr_depth_tooltip"),
			uiType = "Slider",
			values = depthValues,
			numbers = depthNumbers,
			location = "Toolbar",
			stepValueScript = { fileName = STEP_SCRIPT, params = { numbers = depthNumbers } },
			defaultIndex = 4,  -- 16m (13, 14, ... 1-based)
		},
		{
			-- Number of parallel streets laid side-by-side. Count > 1
			-- widens the trench, walls and portal cover automatically;
			-- only the first street gets a snap point, so the other
			-- streets stay as free endpoints the player can hand-connect.
			key = "rtr_count",
			name = _("rtr_count_name"),
			tooltip = _("rtr_count_tooltip"),
			uiType = "Button",
			values = { _("rtr_count_1"), _("rtr_count_2"), _("rtr_count_3") },
			numbers = { 1, 2, 3 },
			defaultIndex = 1,
			location = "Toolbar",
		},
		{
			-- Only one-way (highway) templates care: which way traffic
			-- flows on the snapped street. With parallel streets it picks
			-- which carriageway snaps; the layout follows rtr_side.
			key = "rtr_direction",
			name = _("rtr_direction_name"),
			tooltip = _("rtr_direction_tooltip"),
			uiType = "Button",
			values = { _("rtr_direction_down"), _("rtr_direction_up") },
			numbers = { 1, 2 },
			defaultIndex = 1,
			location = "Toolbar",
			-- Name above the buttons (Vertical): the bottom bar is 314 px wide and
			-- its default row puts the name beside the buttons, where this long
			-- name would push them off (construction.css.lua, build 40460).
			displayMode = "Vertical",
		},
		{
			-- The street templates are listed in width order so the slider
			-- feel reads as "wider = further right". Highway entries are
			-- one-way and labelled as such (see rtr_direction). The car-only
			-- entry (8) comes last, not in width order, so the seven older
			-- numbers, and the ramps built with them, keep their street.
			key = "rtr_street",
			name = _("rtr_street_name"),
			tooltip = _("rtr_street_tooltip"),
			uiType = "ComboBox",
			values = {
				_("rtr_street_highway_small"),
				_("rtr_street_country_small"),
				_("rtr_street_town_small"),
				_("rtr_street_highway_medium"),
				_("rtr_street_country_medium"),
				_("rtr_street_town_medium"),
				_("rtr_street_town_large"),
				_("rtr_street_car_only"),
			},
			numbers = { 1, 2, 3, 4, 5, 6, 7, 8 },
			defaultIndex = 3,
			-- Changeable after placement in the MOD's settings panel
			-- (content/gui/rtr_settings.script.lua, rebuilt on its confirm
			-- button; not postConstructionModifiable, so the vanilla settings
			-- list has no second copy without a confirm or a price):
			-- the ramp's own edges are part of the construction, so the street
			-- upgrade tool cannot reach them (the user: 「道路改修ツールでは
			-- どうしょうもない」). Only the ramp is rebuilt: the handed-over
			-- approach is an ordinary street by then, left out of every
			-- rebuild once the game script has marked the ramp placed
			-- (ramp_geometry.lua PLACED_KEY; built again it collided with
			-- itself, rtr130 2026-12-08), so it keeps its old type.
		},
		{
			-- Tram track on the flat approach, the descent and the tunnel stub,
			-- on one lane (ramp_geometry.lua M.tramLanes): none (initial), the
			-- outer lane of both directions, or only the right or left one,
			-- facing the way the edges run. Short labels (the user's own list:
			-- 「高架線 あり・なし／トラム 両方・右・左・なし」).
			key = "rtr_tram",
			name = _("rtr_tram_name"),
			tooltip = _("rtr_tram_tooltip"),
			uiType = "Button",
			values = { _("rtr_tram_none"), _("rtr_tram_both"), _("rtr_tram_right"), _("rtr_tram_left") },
			numbers = { 1, 2, 3, 4 },
			defaultIndex = 1,
			-- Changeable after placement in the settings panel, for the same
			-- reason as rtr_street.
		},
		{
			-- The track's catenary: with it the base game's electric trams,
			-- without it trams that need none (M.TRAM_POWER). Read only
			-- with a track.
			key = "rtr_tram_wire",
			name = _("rtr_tram_wire_name"),
			tooltip = _("rtr_tram_wire_tooltip"),
			uiType = "Button",
			values = { _("rtr_tram_wire_yes"), _("rtr_tram_wire_no") },
			numbers = { 1, 2 },
			defaultIndex = 1,
			-- Changeable after placement in the settings panel, for the same
			-- reason as rtr_street.
		},
		{
			-- Slope of the ground the ramp is built on, so the walls, coping,
			-- lid and the banks beside them follow it instead of staying level
			-- with the road end (they floated on the downhill side). The
			-- measured slope is shown under the build cursor. 1% steps keep
			-- the plane within 0.5m of a 100m ramp's ends; +-20% covers the
			-- hills a 13-25m deep ramp can still get under.
			key = "rtr_ground_along",
			name = _("rtr_ground_along_name"),
			tooltip = _("rtr_ground_along_tooltip"),
			uiType = "Slider",
			values = gradeValues,
			numbers = gradeNumbers,
			defaultIndex = groundAutoIndex,
		},
		{
			key = "rtr_ground_across",
			name = _("rtr_ground_across_name"),
			tooltip = _("rtr_ground_across_tooltip"),
			uiType = "Slider",
			values = gradeValues,
			numbers = gradeNumbers,
			defaultIndex = groundAutoIndex,
		},
		{
			-- A chosen length is built as it is, with the standard shape,
			-- so short + deep combos are steep (see the tooltip and the grade
			-- line under the build cursor).
			key = geometry.RAMP_LENGTH_KEY,
			name = _("rtr_length_name"),
			tooltip = _("rtr_length_tooltip"),
			uiType = "Slider",
			values = lengthValues,
			numbers = lengthNumbers,
			defaultIndex = autoIndex,  -- Auto
		},
		{
			-- Flat street before the descent: lets the walls start some
			-- distance from the junction the ramp snaps to.
			key = "rtr_approach",
			name = _("rtr_approach_name"),
			tooltip = _("rtr_approach_tooltip"),
			uiType = "Slider",
			values = approachValues,
			numbers = approachNumbers,
			defaultIndex = (geometry.APPROACH_DEFAULT - geometry.APPROACH_MIN) / 2 + 1,  -- 20m, the length used before this option (1-based)
		},
		{
			-- The tunnel stub past the descent's foot (ramp_geometry.lua
			-- RUNOUT_*, why there). In this window only, not the bottom bar:
			-- it is set once, where the grade target and depth are tried over
			-- and over.
			key = geometry.RUNOUT_KEY,
			name = _("rtr_runout_name"),
			tooltip = _("rtr_runout_tooltip"),
			uiType = "Slider",
			values = runoutValues,
			numbers = runoutNumbers,
			defaultIndex = (geometry.RUNOUT_DEFAULT - geometry.RUNOUT_MIN) / 10 + 1,  -- 30m, the length before this option (1-based)
		},
		{
			-- The portal cover's whole length, LID_MIN-24m in 1m steps, from 6m
			-- in front of the portal (ramp_geometry.lua LID_*). It was 36m
			-- in 1.0.0 (a mod.io comment: why so huge a slab for a road);
			-- some lid stays, as the ground just past the portal is shallow
			-- and town buildings may meet the tunnel there (the user,
			-- 2026-11-26: 「全体の長さにしてください」).
			key = "rtr_cover_length",
			name = _("rtr_cover_length_name"),
			tooltip = _("rtr_cover_length_tooltip"),
			uiType = "Slider",
			values = coverValues,
			numbers = coverNumbers,
			defaultIndex = geometry.LID_DEFAULT - geometry.LID_MIN + 1,  -- 18m (1-based)
		},
		{
			-- Retaining wall per side, from the street's edge to the outer
			-- edge of its top (ramp_geometry.lua M.WALLS). The user asked
			-- for a choice: 「擁壁幅を選べるようにするのは面倒？」, then agreed
			-- to two buttons, thin (after real open road cuttings; 1.5m since
			-- 2026-11-24, its 0.5m clearance dropped: 「擁壁側の路肩はなくして」)
			-- and thick (3.4m, the earlier body), short labels, thin first.
			key = "rtr_wall",
			name = _("rtr_wall_name"),
			tooltip = _("rtr_wall_tooltip"),
			uiType = "Button",
			values = { _("rtr_wall_thin"), _("rtr_wall_thick") },
			numbers = { 1, 2 },
			defaultIndex = 1,
		},
		{
			-- Which side traffic drives on; fixes where each direction's
			-- carriageway sits when one-way streets are laid in parallel.
			key = "rtr_side",
			name = _("rtr_side_name"),
			tooltip = _("rtr_side_tooltip"),
			uiType = "Button",
			values = { _("rtr_side_right"), _("rtr_side_left") },
			numbers = { 1, 2 },
			defaultIndex = 1,
		},
	},
	snapping = { rail = false, road = true, water = false },
	type = "ASSET_DEFAULT",
	updateScript = {
		fileName = "road_tunnel_ramp::/road_tunnel_ramp/ramp.script@updateFn",
		params = {
			-- Ordered to match the rtr_street picker labels; the UI value
			-- is the array index. Widths are the sums of each template's
			-- laneConfigs widths; tests re-check them against street.zip
			-- when the game is installed.
			-- oneWay marks templates whose car lanes are all forward.
			-- descent: the street the descent (x = 0 to the portal and on to
			-- the tunnel's foot) is laid with, the same car lanes with 0.5m
			-- shoulders and no sidewalk (streets/ramp_descent_*); the width
			-- it takes off goes to the walls, whose outer edge stays put
			-- (ramp_geometry.lua M.descentWall). The flat approach and the
			-- 30m stub keep ref. None on the cars-only entry: it has no
			-- sidewalk to take off. sidewalks: ref has footways (PERSON
			-- lanes), read for the tram track (ramp_geometry M.tramEdgeTypes).
			streets = {
				{ ref = "::/infrastructure/street/highway/highway_new_small.street_template",  width = 9, oneWay = true,
				  descent = { ref = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_highway_small.street_template", width = 6 } },
				{ ref = "::/infrastructure/street/country/country_new_small.street_template",  width = 14, sidewalks = true,
				  descent = { ref = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_country_small.street_template", width = 11 } },
				{ ref = "::/infrastructure/street/town/town_new_small.street_template",       width = 16, sidewalks = true,
				  descent = { ref = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_town_small.street_template", width = 11 } },
				{ ref = "::/infrastructure/street/highway/highway_new_medium.street_template", width = 18, oneWay = true,
				  descent = { ref = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_highway_medium.street_template", width = 11 } },
				{ ref = "::/infrastructure/street/country/country_new_medium.street_template", width = 22, sidewalks = true,
				  descent = { ref = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_country_medium.street_template", width = 19 } },
				{ ref = "::/infrastructure/street/town/town_new_medium.street_template",      width = 24, sidewalks = true,
				  descent = { ref = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_town_medium.street_template", width = 19 } },
				{ ref = "::/infrastructure/street/town/town_new_large.street_template",       width = 32, sidewalks = true,
				  descent = { ref = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_town_large.street_template", width = 27 } },
				-- Two lanes (one each way), no sidewalk, offered as a cars-only
				-- ramp (user: 「一旦歩道ありはそのまま置いておいて、「歩道無し」版の
				-- パーツを作る感じですかね」, 「車専用でいいです」). Its own template,
				-- not the median's 8m centre: with the near end snapped to
				-- town_new_small, country_new_small, town_new_medium or
				-- highway_new_small, that one let no car through either way, while
				-- the same template on both sides did [measured 2026-11-23, reach
				-- drive]. This one has two 3.5m car lanes and 0.5m shoulders that
				-- carry nothing, 8m in all (see the template: it had
				-- town_new_small's 5m lanes and 2m pedestrian shoulders until the
				-- approach was handed over, 2026-11-24).
				-- variants: the e2e's stand-ins, picked by rtr_car_only_variant
				-- 2, 3 (not in the menu; 1 or none is ref): the same lanes, and
				-- the same under the town style.
				{ ref = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_car_only.street_template", width = 8,
				  variants = {
					"road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_car_only_bare.street_template",
					"road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_car_only_town_style.street_template",
				  } },
			},
			tunnelRef = "::/infrastructure/tunnel/tunnel_a_car.tunnel",
			tunnelHeight = 10.55,
		},
	},
}
end
