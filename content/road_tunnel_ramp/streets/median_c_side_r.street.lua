-- Street style of the median ramp's side street median_c_side_r.street_template
-- (11.5m, sidewalk 1.75m on the right of travel): the base game's town_new.street
-- (base/content/infrastructure/street.zip, street/town/town_new.street.lua)
-- with its paths written out, its fireplug and bin on the sidewalk's side
-- only, and no street light.
-- Why no light: where the side street meets the town street, it widens
-- into the town street's lanes, and the light on the inside of that
-- curve stood in the crossing, on the town street's tram track (the user's
-- in-game check, 2026-12-14: 「じゃあ街灯履は消してください」; lights only,
-- the fireplug and the bin stay). Base's highway and country styles have
-- no assets at all (40461, street/highway, street/country). Before that,
-- the light had been made one-sided (2026-11-24: town_new's lights both
-- sides met over the lane as an arch) and town_old's post-top
-- street_light_eu_a (town_new's eu_c stood 2.8m behind its origin).
-- With oneSideOnly true, offsetOrth is read from the street's left edge
-- (build direction) across its width [source: Bus Bay (mod.io 6437728)
-- puts its one-sided curb at 26.75 / 5.25 from the left on its right /
-- left bus bays; measured 2026-11-24 PN6: the fireplugs at 6.15 stood at
-- the outer edge on both side streets, each laid in its travel direction].
-- The fireplug and the bin stand at the outer edge, as on town_new.
-- The sidewalk spans 9.75 to 11.5m from the left edge: the empty 1.75m
-- band on the wall side (the template says why) comes first.
function data()
return {
	roadType = "STREET",
	materials = {
		streetPaving = {
			name = "::/infrastructure/street/town/mat/town_new_street_paving.mtl",
			size = { 6.0, 6.0 }
		},		
		-- The road's outer border is the highway's, a curbless shoulder
		-- (1.5.0, PLAN goal 7); the sidewalk's inner border below stays the
		-- town's. Name and size as in base's highway.street.lua. This alone
		-- did not take the curb off the wall side (the user's in-game
		-- screenshot, 2026-12-14); taken to be sidewalkCurb's, below
		-- (a guess until the in-game check).
		streetBorder = {
			name = "::/infrastructure/street/highway/mat/new_highway_border.mtl",
			size = { 24, 0.4 }
		},			
		streetLane = {
			name = "::/infrastructure/street/town/mat/town_new_streetlane.mtl",
			size = { 4.0, 4.0 }
		},
		streetStripe = {
			name = "::/infrastructure/street/town/mat/new_town_stripe.mtl",
			size = { 24.0, .37 }		
		},
		streetStripeMedian = {
			name = "::/infrastructure/street/town/mat/new_town_stripe.mtl",
			size = { 24.0, .37 }		
		},
		streetBus = {
			name = "::/infrastructure/street/town/mat/new_medium_bus.mtl",
			size = { 12, 2.7 }
		},
		streetTram = {
			name = "::/infrastructure/street/shared/mat/new_tram_paving.mtl",
			size = { 2.0, 2.0 }
		},
		streetTramTrack = {
			name = "::/infrastructure/street/shared/mat/new_tram_track.mtl",
			size = { 2.0, 2.0 }
		},
		crossingLane = {
			name = "::/infrastructure/street/town/mat/town_new_streetlane.mtl",
			size = { 4.0, 4.0 }
		},
		crossingBus = {
			name = ""		
		},
		crossingTram = {
			name = "::/infrastructure/street/shared/mat/new_tram_paving.mtl",
			size = { 2.0, 2.0 }
		},
		crossingTramTrack = {
			name = "::/infrastructure/street/shared/mat/new_tram_track.mtl",
			size = { 2.0, 2.0 }
		},
		crossingCrosswalk = {
			name = "::/infrastructure/street/shared/mat/new_crosswalk.mtl",
			size = { 3.0, 2.5 }
		},
		sidewalkPaving = {
			name = "::/infrastructure/street/town/mat/new_medium_sidewalk_prototype.mtl",
			size = { 32.0, 32.0 }
		},
		sidewalkLane = {	

		},
		sidewalkBorderInner = {
			name = "::/infrastructure/street/town/mat/new_town_sw_in.mtl",		
			size = { 24, 1.5 }
		},
		-- sidewalkBorderOuter = {
			-- name = "::/infrastructure/street/town/mat/new_medium_sidewalk_border_outer.mtl",		
			-- size = { 8.0, 0.41602 }
		-- },
		-- No curb: a curb stood on the wall side too, where there is no
		-- sidewalk, and a style has no way to draw sidewalkCurb on one
		-- side only. Both sides go without, to try (the user, 2026-12-14:
		-- 「1をやってみましょう」); the in-game check is whether the wall
		-- side's curb goes and the sidewalk's 0.15 m step still draws
		-- whole. Empty, as the town descents' styles write it.
		sidewalkCurb = {
		},
		-- sidewalkWall = {
			-- name = "::/infrastructure/street/town/mat/new_medium_sidewalk_wall.mtl",
			-- size = { 8.0, 0.41602 }
		-- },
		catenary = {
			name = "::/infrastructure/street/shared/mat/tram_cable.mtl"
		},
		junctionBorder = {
			name = "::/infrastructure/street/highway/mat/new_highway_border.mtl",
			size = { 24, 0.4 }
		},	
	},
	assets = {
		["fireplug"] = {
			name = "::/assets/streets/fireplug_c.mdl",
			offset = 10.0,
			distance = 40.0,
			prob = 0.5,
			offsetOrth = 11.15,
			randRot = false,
			oneSideOnly = true,
			alignToElevation = false,
			avoidFaceEdges = false,
		}, 
		["trash"] = {
			name = "::/assets/streets/trash_standing_c.mdl",
			offset = 20,
			distance = 50.0,
			prob = 0.5,
			offsetOrth = 11.1,
			randRot = false,
			oneSideOnly = true,
			alignToElevation = false,
			avoidFaceEdges = false,
		}, 
	},
	catenary = {
		pole = {
			name = "::/assets/streets/tram_pole.mdl",
		},
		poleCrossbar = {
			name = "::/assets/streets/tram_pole_crossbar.mdl",
		},
		poleDoubleCrossbar = {
			name = "::/assets/streets/tram_pole_double_crossbar.mdl",
		},
		isolatorStraight = "::/assets/streets/cable_isolator.mdl",
		isolatorCurve = "::/assets/streets/cable_isolator.mdl",
		junction = "::/assets/streets/cable_junction.mdl"
	},
	categoryList = {
		categories = {
			"withSidewalk",
			"town",
			"new",
		}
	},
	priority = 610,

}
end
