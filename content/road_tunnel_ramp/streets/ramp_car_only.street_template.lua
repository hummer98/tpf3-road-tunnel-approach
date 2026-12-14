-- Cars-only street of the full-width ramp (rtr_street 8) and the median
-- approach's centre: one 3.5m lane each way, a 0.5m shoulder each side that
-- carries nothing, no sidewalk, 8m in all, so that with the 1.5m thin wall
-- and the 6.5m side streets the median from a four-lane street is that
-- street's 24m across (the user, 2026-11-24: 「24mを目指したいですね。そう
-- すると、4車線の幅におさまるのでアップグレードツールが可能になるのでは」;
-- Bus and Truck Bay, mod.io 6437728, keeps the base widths with 3.5-4m
-- lanes the same way [source: its town_new_large_bus_bay]).
-- History: the car lanes were town_new_small's (5m, offset -0.5/+0.5,
-- centres -3/+3) so a snapped Small Street met them lane to lane, with 2m
-- shoulders for PERSON and CARGO and pedestrianWalkPenalty, as
-- country_new_small's, because with bare shoulders no car got from a
-- snapped town_new_small into the ramp while its approach was kept
-- [measured 2026-11-23 PW]. With the approach handed over as an ordinary
-- street cars pass between street types at its start [measured PC, PJ]
-- [guess: lanes off the Small Street's centres pass there too; e2e reach],
-- and in game the wide centre read as a sidewalk (the user: 「中央の道の幅が
-- ずいぶん太いイメージです。歩道がはっきりとレンダリングされている感じ」).
function data()
return {
		-- no year limit (yearFrom 0 = from the start, yearTo 0 = never ends)
		availability = { yearFrom = 0, yearTo = 0, },
		-- No initiallyLocked (it had it while hidden, 2026-12-12): no base
		-- street with it is in the build menu from the start (the highways
		-- have it with yearFrom 1940 and a notificationGroup, the
		-- constructions' entrances are not in the menu) [source: street.zip],
		-- so a menu entry with it might stay locked [guess]; the side street,
		-- in the menu without it, is the tried way. Its tram copies get it
		-- back from tools/make_tram_templates.py, as the descents have it.
		borderGroundTex = "::/infrastructure/street/shared/town_street_border.gtex",
		cost = 180,
		-- country = true as the base country roads and highways it meets have
		-- [source: street.zip 40461], and as the country-look side streets
		-- beside it: the user, 2026-12-14/15, 「ランプと側道のフラグを合わせるのが
		-- 正しいのでしょう。」 (a street with the flag meeting one without
		-- shifts the edge line at the joint [guess, the user's]).
		country = true,
		description = {
			description = _("rtr_ramp_car_only_desc"),
			icon = "::/infrastructure/street/country/country_new_small.tga",
			name = _("rtr_ramp_car_only_name"),
			previewIcon = "::/infrastructure/street/country/country_new_small_preview.tga",
		},
		emissions = { noise = 0, pollution = 0, pollutionRadius = 0, radius = 0, },
		fillGroundTex = "::/infrastructure/street/shared/town_street_fill.gtex",
		laneConfigs = {
			{ forward = false, height = 0, offset = 0, speed = 13.89, transportModes = { }, width = 0.5, },
			{ forward = false, height = 0, offset = 0, speed = 13.89, transportModes = { "CAR", "BUS", "TRUCK", }, width = 3.5, },
			{ forward = true, height = 0, offset = 0, speed = 13.89, transportModes = { "CAR", "BUS", "TRUCK", }, width = 3.5, },
			{ forward = true, height = 0, offset = 0, speed = 13.89, transportModes = { }, width = 0.5, },
		},
		maintenanceCost = 30,
		-- In the build menu as the street the player lays on from the
		-- approach's centre (the user, 2026-12-12: 「中央のランプ部分の道路の
		-- 話です」, asked whether to put it in the menu: 「はい」). Since 1.5.0
		-- with the country roads, as a country road with the country icon,
		-- after the base small country road (440), before the country-look
		-- side street (446) and the small ones with barriers (450, 460)
		-- (the user, 2026-12-14/15: 「自作の自動車専用道路のアイコンが街路なの
		-- は違和感があるので田舎道にしてください(そもそも片側一車線のタブから移動
		-- すべき？）」). Its tram copies, bare and town_style stay hidden.
		menuCategory = {
			categories = {
				{ category = "roads_country", filterCategories = { }, order = 445, },
			},
		},
		modifiers = { maxSpeedModifier = 0, noiseModifier = 0, pollutionModifier = 0, },
		priority = 400,
		roadType = "STREET",
		sidewalkFillGroundTex = "::/infrastructure/street/shared/highway_safety_lane.gtex",
		-- Every base town style (town_new, town_old, their large and xsmall)
		-- draws sidewalk paving and curbs on the outer lanes, which would put
		-- back the look of a sidewalk; this one draws none, and paves and
		-- marks the lanes with town_new's materials (its borders and stripes
		-- are the new country road's).
		streetStyle = "::/infrastructure/street/country/country_new_small.street",
		builderAudioRes = "::/gui/construction/sound/buildoze_street.builder_audio",
	}
end
