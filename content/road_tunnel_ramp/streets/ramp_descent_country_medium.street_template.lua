-- The descent of the full-width ramp and the median's centre on
-- country_new_medium (rtr_street, ramp.con.lua streets[].descent): its car lanes as
-- they are (order, widths, offsets, speed), its 2m sidewalks replaced by
-- 0.5m shoulders that carry nothing, 19m in all. The width taken off goes
-- to the retaining walls, so the walls' outer edge stays where it was and
-- the terrain's step from the trench floor up to the ground lies under the
-- wall and its top (the groove along the thin wall, 2026-11-26; the user:
-- 「まず「地下傾斜路に歩道」はいらないと思います。そもそも歩行者が通る理由が
-- ないのでは？」「要望として全体の幅を増やすのはしたくない」). Laid out as
-- ramp_car_only is: the same lane count as the base template, so lane k
-- here is lane k there. Written by hand from street.zip; tests check the
-- lanes against it.
function data()
return {
		-- Hidden (no menuCategory): only the ramp and the median build it.
		availability = { yearFrom = 0, yearTo = 0, },
		-- As ramp_car_only had it while hidden (meant to keep it out of road
		-- lists; not checked; it does not hide a street by itself, the base
		-- highways have it and are in the build menu [source: street.zip]).
		initiallyLocked = true,
		borderGroundTex = "::/infrastructure/street/shared/town_street_border.gtex",
		cost = 360,
		-- country = true as the base country roads and highways it meets have
		-- [source: street.zip 40461], and as the country-look side streets
		-- beside it: the user, 2026-12-14/15, 「ランプと側道のフラグを合わせるのが
		-- 正しいのでしょう。」 (a street with the flag meeting one without
		-- shifts the edge line at the joint [guess, the user's]).
		country = true,
		description = {
			description = _("rtr_descent_desc"),
			icon = "::/infrastructure/street/country/country_new_medium.tga",
			name = _("rtr_descent_name"),
			previewIcon = "::/infrastructure/street/country/country_new_medium_preview.tga",
		},
		emissions = { noise = 0, pollution = 0, pollutionRadius = 0, radius = 0, },
		fillGroundTex = "::/infrastructure/street/shared/town_street_fill.gtex",
		laneConfigs = {
			{ forward = false, height = 0, offset = 0, speed = 22.22, transportModes = { }, width = 0.5, },
			{ forward = false, height = 0, offset = -0.5, speed = 22.22, transportModes = { "CAR", "BUS", "TRUCK", }, width = 5, },
			{ forward = false, height = 0, offset = 0, speed = 22.22, transportModes = { "CAR", "BUS", "TRUCK", }, width = 4, },
			{ forward = true, height = 0, offset = 0, speed = 22.22, transportModes = { "CAR", "BUS", "TRUCK", }, width = 4, },
			{ forward = true, height = 0, offset = 0.5, speed = 22.22, transportModes = { "CAR", "BUS", "TRUCK", }, width = 5, },
			{ forward = true, height = 0, offset = 0, speed = 22.22, transportModes = { }, width = 0.5, },
		},
		maintenanceCost = 60,
		modifiers = { maxSpeedModifier = 0, noiseModifier = 0, pollutionModifier = 0, },
		priority = 400,
		roadType = "STREET",
		sidewalkFillGroundTex = "::/infrastructure/street/shared/highway_safety_lane.gtex",
		-- A country style, as ramp_car_only's: every base town style draws sidewalk paving and curbs on the outer lanes, which would put back the look of a sidewalk.
		streetStyle = "::/infrastructure/street/country/country_new_large.street",
		builderAudioRes = "::/gui/construction/sound/buildoze_street.builder_audio",
	}
end
