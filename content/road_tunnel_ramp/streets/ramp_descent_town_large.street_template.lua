-- The descent of the full-width ramp and the median's centre on
-- town_new_large (rtr_street, ramp.con.lua streets[].descent): its car lanes as
-- they are (order, widths, offsets, speed), its 3m sidewalks replaced by
-- 0.5m shoulders that carry nothing, 27m in all. The width taken off goes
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
		cost = 540,
		description = {
			description = _("rtr_descent_desc"),
			icon = "::/infrastructure/street/town/town_new_large.tga",
			name = _("rtr_descent_name"),
			previewIcon = "::/infrastructure/street/town/town_new_large_preview.tga",
		},
		emissions = { noise = 0, pollution = 0, pollutionRadius = 0, radius = 0, },
		fillGroundTex = "::/infrastructure/street/shared/town_street_fill.gtex",
		laneConfigs = {
			{ forward = false, height = 0, offset = 0, speed = 16.67, transportModes = { }, width = 0.5, },
			{ forward = false, height = 0, offset = -0.5, speed = 16.67, transportModes = { "CAR", "BUS", "TRUCK", }, width = 5, },
			{ forward = false, height = 0, offset = 0, speed = 16.67, transportModes = { "CAR", "BUS", "TRUCK", }, width = 4, },
			{ forward = false, height = 0, offset = 0, speed = 16.67, transportModes = { "CAR", "BUS", "TRUCK", }, width = 4, },
			{ forward = true, height = 0, offset = 0, speed = 16.67, transportModes = { "CAR", "BUS", "TRUCK", }, width = 4, },
			{ forward = true, height = 0, offset = 0, speed = 16.67, transportModes = { "CAR", "BUS", "TRUCK", }, width = 4, },
			{ forward = true, height = 0, offset = 0.5, speed = 16.67, transportModes = { "CAR", "BUS", "TRUCK", }, width = 5, },
			{ forward = true, height = 0, offset = 0, speed = 16.67, transportModes = { }, width = 0.5, },
		},
		maintenanceCost = 90,
		modifiers = { maxSpeedModifier = 0, noiseModifier = 0, pollutionModifier = 0, },
		priority = 400,
		roadType = "STREET",
		sidewalkFillGroundTex = "::/infrastructure/street/shared/highway_safety_lane.gtex",
		-- The town street's own lines without its curbs and sidewalk paving
		-- (ramp_descent_town_large.street): every base town style draws those on the
		-- outer lanes, and the country style used before put yellow lines
		-- after the town street's white ones (the user: 「導入路と手前の道の
		-- 種類が合ってないきがしますが」, 2026-11-26).
		streetStyle = "road_tunnel_ramp::/road_tunnel_ramp/streets/ramp_descent_town_large.street",
		builderAudioRes = "::/gui/construction/sound/buildoze_street.builder_audio",
	}
end
