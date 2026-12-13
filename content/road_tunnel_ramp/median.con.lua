-- Median tunnel approach: a two-lane centre goes down into a tunnel with the
-- full-width ramp's body, and a one-way side street either side stays on the
-- surface, handed over to the player as ordinary streets so the town builds
-- along them (median_geometry.lua). The fork at the near end and the merge
-- at the far end are the player's to lay, with ordinary streets: no script
-- joins them (the user, 2026-11-24: 「中央導入路パターンは、側道接続は離散/
-- 合流共にユーザーにやってもらうことにします。プリセット設置が不可能なら
-- スクリプト接続は無し。」, after the scripted S and 2+2 forks both failed).

-- The Portal cover length slider's range and initial value come from
-- ramp_geometry.lua (LID_MIN, LID_MAX, LID_DEFAULT), so the menu and the
-- script that reads the value cannot drift apart [source: a mod.io mod's
-- .con.lua requires its own module the same way, grimes_unterfuehrung
-- unterfuehrung_simple.con.lua].
local geometry = require "road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"
-- (the side streets' extension slider's range and initial value, as above)
local MEDIAN = require "road_tunnel_ramp::/road_tunnel_ramp/median_geometry.lua"

-- The bottom bar (location Toolbar) holds what is tried over and over while
-- the cursor is moved: the slope's shape (grade target, depth) and the
-- traffic direction (no parallel streets here). The settings window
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

-- Ground grade options in whole percent, signed ("-3%", "0%", "+3%"), as
-- on the full-width ramp.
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
local approachValues, approachNumbers = metres(30, 50, 2)
local sideExtendValues, sideExtendNumbers = metres(MEDIAN.SIDE_EXTEND_MIN, MEDIAN.SIDE_EXTEND_MAX, 1)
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
		description = _("rtr_median_description"),
		icon = "median.tga",
		name = _("rtr_median_name"),
		previewIcon = "median_preview.tga",
	},
	heightAdjustable = true,
	heightModView = true,
	keepBuildingsAndFields = false,
	menuCategory = {
		categories = {
			{
				category = "street_constructions",
				order = 101,  -- right after the full-width ramp (100)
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
			-- Same floor as the full-width ramp: tunnelHeight + 2 = 12.55m.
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
			-- Only the one-way centre (the highway) reads it, as on the
			-- full-width ramp; own tooltip, as there are no parallel streets.
			key = "rtr_direction",
			name = _("rtr_direction_name"),
			tooltip = _("rtr_median_direction_tooltip"),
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
			-- The town street the approach is placed on, by its lanes
			-- (median_geometry.lua ENTRIES): 2 and 4 keep one lane each
			-- way beside the centre, 6 two.
			key = "rtr_median_entry",
			name = _("rtr_median_entry_name"),
			tooltip = _("rtr_median_entry_tooltip"),
			uiType = "Button",
			values = { _("rtr_median_entry_2"), _("rtr_median_entry_4"), _("rtr_median_entry_6") },
			numbers = { 2, 4, 6 },
			defaultIndex = 2,
		},
		{
			-- The centre's street: the full-width ramp's two-lane entries,
			-- by the same numbers and labels (median_geometry.lua CENTRES),
			-- the cars-only one initially.
			key = "rtr_street",
			name = _("rtr_median_street_name"),
			tooltip = _("rtr_median_street_tooltip"),
			uiType = "ComboBox",
			values = {
				_("rtr_street_highway_small"),
				_("rtr_street_country_small"),
				_("rtr_street_town_small"),
				_("rtr_street_car_only"),
			},
			numbers = { 1, 2, 3, 8 },
			defaultIndex = 4,
			-- Changeable after placement in the MOD's settings panel
			-- (content/gui/rtr_settings.script.lua; not
			-- postConstructionModifiable), as on the full-width ramp, as long
			-- as the new centre stays off the side streets, which stay where
			-- they were laid: one that would reach them is not built, the
			-- centre laid beside them stays (median_geometry.spec, the coping's
			-- outer edge compared). The user: 「側道付きの場合、幅が広がる
			-- 建て替えはできない、で良い気がするんですが。やりたきことは
			-- トラム線路を引きたいだけなので。」「幅が広がらない、というか側道と
			-- 干渉しない変更なら、可能という意味ですが」「「側道と干渉しない」が
			-- 唯一の条件だと思ってるんですが。道幅は基準の話でしかないです。
			-- あと置き換えられるなら擁壁ごとおきかわるのではない？」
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
			-- Changeable after placement in the MOD's settings panel
			-- (content/gui/rtr_settings.script.lua, rebuilt on its confirm
			-- button; not postConstructionModifiable, so the vanilla settings
			-- list has no second copy without a confirm or a price):
			-- the ramp's own edges are part of the construction, so the street
			-- upgrade tool cannot reach them (the user: 「道路改修ツールでは
			-- どうしょうもない」). The handed-over approach and side streets
			-- are left out of the rebuild (median_geometry.lua build).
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
			-- reason as rtr_tram.
		},
		{
			-- Own tooltip: here the side streets follow the slope too.
			key = "rtr_ground_along",
			name = _("rtr_ground_along_name"),
			tooltip = _("rtr_median_ground_along_tooltip"),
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
			key = "rtr_approach",
			name = _("rtr_approach_name"),
			tooltip = _("rtr_approach_tooltip"),
			uiType = "Slider",
			values = approachValues,
			numbers = approachNumbers,
			-- From 30m (median_geometry.lua APPROACH_MIN): room in front
			-- of the side streets' near ends (at the trench start) for a
			-- fork the player lays from the snap point.
			defaultIndex = 1,  -- 30m
		},
		{
			-- How far the side streets reach in front of the trench start,
			-- beside the approach (median_geometry.lua SIDE_EXTEND_*, why
			-- there); never past the approach's own length.
			key = MEDIAN.SIDE_EXTEND_KEY,
			name = _("rtr_median_side_extend_name"),
			tooltip = _("rtr_median_side_extend_tooltip"),
			uiType = "Slider",
			values = sideExtendValues,
			numbers = sideExtendNumbers,
			defaultIndex = MEDIAN.SIDE_EXTEND_DEFAULT - MEDIAN.SIDE_EXTEND_MIN + 1,  -- 3m (1-based)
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
			-- As on the full-width ramp (ramp_geometry.lua LID_*);
			-- the side streets end with the cover.
			key = "rtr_cover_length",
			name = _("rtr_cover_length_name"),
			tooltip = _("rtr_cover_length_tooltip"),
			uiType = "Slider",
			values = coverValues,
			numbers = coverNumbers,
			defaultIndex = geometry.LID_DEFAULT - geometry.LID_MIN + 1,  -- 18m (1-based)
		},
		{
			-- As on the full-width ramp (ramp_geometry.lua M.WALLS).
			key = "rtr_wall",
			name = _("rtr_wall_name"),
			tooltip = _("rtr_wall_tooltip"),
			uiType = "Button",
			values = { _("rtr_wall_thin"), _("rtr_wall_thick") },
			numbers = { 1, 2 },
			defaultIndex = 1,
		},
		{
			-- Fixes which way each side street runs and so which of the
			-- two side templates puts its sidewalk on the outside.
			key = "rtr_side",
			name = _("rtr_side_name"),
			tooltip = _("rtr_median_side_tooltip"),
			uiType = "Button",
			values = { _("rtr_side_right"), _("rtr_side_left") },
			numbers = { 1, 2 },
			defaultIndex = 1,
		},
	},
	snapping = { rail = false, road = true, water = false },
	type = "ASSET_DEFAULT",
	updateScript = {
		fileName = "road_tunnel_ramp::/road_tunnel_ramp/median.script@updateFn",
		params = {
			-- The street types and the layout are in median_geometry.lua,
			-- where the game script can read them too.
			tunnelRef = "::/infrastructure/tunnel/tunnel_a_car.tunnel",
			tunnelHeight = 10.55,
		},
	},
}
end
