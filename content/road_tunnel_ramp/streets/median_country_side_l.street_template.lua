-- Country-look side street of the median ramp with the sidewalk on the
-- left of travel only: median_country_side_r mirrored (as median_side_l is
-- median_side_r mirrored), for left-hand traffic.
function data()
return {
		-- Hidden (no menuCategory): only the median ramp builds it.
		availability = { yearFrom = 0, yearTo = 0, },
		cost = 90,
		country = true,
		-- as the base country roads (crosswalks are a town street's)
		defaultWithCrosswalk = false,
		-- No house plots on the wall side (the right of travel here), as
		-- median_side_l (the flag: true = left).
		defaultEdgeDecorations = {
			{ "road_tunnel_ramp::/road_tunnel_ramp/streets/median_inner.edge", false, },
		},
		description = {
			description = _("rtr_median_side_country_desc"),
			icon = "::/infrastructure/street/highway/highway_new_small.tga",
			name = _("rtr_median_side_country_name"),
			previewIcon = "::/infrastructure/street/highway/highway_new_small_preview.tga",
		},
		emissions = { noise = 0, pollution = 0, pollutionRadius = 0, radius = 0, },
		fillGroundTex = "::/infrastructure/street/shared/street_fill.gtex",
		-- median_country_side_r's lanes mirrored: sidewalk 1.5 | lane 3.5 |
		-- band 1.5, the sidewalk flat (median_country_side_r says why).
		laneConfigs = {
			{ forward = false, height = 0, offset = 0, speed = 13.89, transportModes = { "PERSON", "CARGO", }, width = 1.5, },
			{ forward = true, height = 0, offset = 0, speed = 13.89, transportModes = { "CAR", "BUS", "TRUCK", }, width = 3.5, },
			{ forward = true, height = 0, offset = 0, speed = 13.89, transportModes = { }, width = 1.5, },
		},
		maintenanceCost = 15,
		modifiers = { maxSpeedModifier = 0, noiseModifier = 0, pollutionModifier = 0, },
		pedestrianWalkPenalty = true,
		priority = 400,
		roadType = "STREET",
		sidewalkFillGroundTex = "::/infrastructure/shared/none.gtex",
		streetStyle = "::/infrastructure/street/country/country_new_small.street",
		builderAudioRes = "::/gui/construction/sound/buildoze_street.builder_audio",
	}
end
