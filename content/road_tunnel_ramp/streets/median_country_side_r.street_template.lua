-- Country-look side street of the median ramp: median_side_r's lanes (an
-- empty 1.5m band on the wall side, one one-way lane of 3.5m, a 1.5m
-- sidewalk on the right of travel, 6.5m in all) on the base game's country
-- street. median_geometry.lua lays it when the median's centre street is
-- a highway, a country road or the cars-only street (COUNTRY_CENTRES).
-- Why a second side street: the user, 2026-12-14/15: 「中央ランプの道路が
-- 街路ならば側道は縁石あり - 中央ランプの道路が田舎道(or自作の自動車専用道路)
-- の場合は白線の側道」「たぶんcountryがtrue/falseの道をつなぐと、路側側の線が
-- ズレるだけな気がしますね」「なので、ランプと側道のフラグを合わせるのが
-- 正しいのでしょう。」; so it carries country = true as the ramp's country
-- streets and the base country roads do. Its look (the style, the edge
-- lines, no crosswalks) is country_new_small.street_template's (build
-- 40461), so the side street and the roads it meets agree; the cost,
-- upkeep, priority and speed stay median_side_r's, as a side street's.
-- In the build menu too, under Country roads, as the street the player
-- joins these side streets with (median_side_r says why only the
-- right-hand one).
function data()
return {
		-- no year limit (yearFrom 0 = from the start, yearTo 0 = never ends)
		availability = { yearFrom = 0, yearTo = 0, },
		cost = 90,
		country = true,
		-- as the base country roads (crosswalks are a town street's)
		defaultWithCrosswalk = false,
		-- No house plots on the wall side (the left of travel here), as
		-- median_side_r (the flag: true = left).
		defaultEdgeDecorations = {
			{ "road_tunnel_ramp::/road_tunnel_ramp/streets/median_inner.edge", true, },
		},
		description = {
			description = _("rtr_median_side_country_desc"),
			icon = "::/infrastructure/street/highway/highway_new_small.tga",
			name = _("rtr_median_side_country_name"),
			previewIcon = "::/infrastructure/street/highway/highway_new_small_preview.tga",
		},
		emissions = { noise = 0, pollution = 0, pollutionRadius = 0, radius = 0, },
		fillGroundTex = "::/infrastructure/street/shared/street_fill.gtex",
		-- Band 1.5 | lane 3.5 | sidewalk 1.5, the same width either side of
		-- the middle (median_side_r says why). The sidewalk is flat (height
		-- 0) as on the base country roads: their style has no curb to face a
		-- raised one with. Offset 0 (the base road's is 1) keeps the lanes
		-- where median_side_r has them, so the side streets lie as before.
		laneConfigs = {
			{ forward = true, height = 0, offset = 0, speed = 13.89, transportModes = { }, width = 1.5, },
			{ forward = true, height = 0, offset = 0, speed = 13.89, transportModes = { "CAR", "BUS", "TRUCK", }, width = 3.5, },
			{ forward = true, height = 0, offset = 0, speed = 13.89, transportModes = { "PERSON", "CARGO", }, width = 1.5, },
		},
		maintenanceCost = 15,
		-- after the base small country road (440) and the cars-only street
		-- (445), before the small ones with barriers (450, 460)
		menuCategory = {
			categories = {
				{ category = "roads_country", filterCategories = { }, order = 446, },
			},
		},
		modifiers = { maxSpeedModifier = 0, noiseModifier = 0, pollutionModifier = 0, },
		pedestrianWalkPenalty = true,
		priority = 400,
		roadType = "STREET",
		sidewalkFillGroundTex = "::/infrastructure/shared/none.gtex",
		-- the base country road's new look as it is (no white lines, no
		-- lights or props), as ramp_car_only
		streetStyle = "::/infrastructure/street/country/country_new_small.street",
		builderAudioRes = "::/gui/construction/sound/buildoze_street.builder_audio",
	}
end
