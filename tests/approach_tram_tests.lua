-- Offline tests of the flat approach's tram lay-again (content/road_tunnel_ramp/
-- approach_tram.lua, content/rtr_approach_tram.script.lua, tools/e2e/*.lua).
-- Called from tests/run.lua with its helpers. The engine is a stand-in
-- (fakeApi): components are copied out on read and an edge's laneConfigs
-- are copied in on write, as the engine's records are, so a lane changed
-- in place on a read copy does not reach the world.
local test, eq, root, geometry = ...

local tram = require "road_tunnel_ramp::/road_tunnel_ramp/approach_tram.lua"

local MODES = tram.MODES
local TM = {}
for i, name in ipairs(MODES) do TM[name] = i end

local function deep(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = deep(x) end
	return out
end

-- A lane as the engine gives it: transportModes keyed by the enum's value.
local function lane(forward, offset, width, names)
	local tm = {}
	for i = 1, #MODES do tm[i] = false end
	for _, n in ipairs(names) do tm[TM[n]] = true end
	return { forward = forward, offset = offset, width = width, speed = 13.89, height = 0, transportModes = tm }
end

local SW = { "PERSON", "CARGO" }
local CAR = { "CAR", "BUS", "TRUCK" }
local CAR_TRACK = { "CAR", "BUS", "TRUCK", "TRAM", "ELECTRIC_TRAM" }

-- town_new_small with tramTrackType on (both outer car lanes carry it)
local function smallBoth()
	return { lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR_TRACK), lane(true, 0.5, 5, CAR_TRACK), lane(true, -0.15, 3, SW) }
end

-- This mod's tram copies of town_new_small (tools/make_tram_templates.py):
-- the track on the last car lane (f) or the first (k).
local COPY = "road_tunnel_ramp::/road_tunnel_ramp/streets/tram_town_new_small_%s_etram.street_template"
local COPY_F, COPY_K = COPY:format("f"), COPY:format("k")
local function copyLanes(which)
	return { lane(false, 0.15, 3, SW), lane(false, -0.5, 5, which == "k" and CAR_TRACK or CAR),
		lane(true, 0.5, 5, which == "f" and CAR_TRACK or CAR), lane(true, -0.15, 3, SW) }
end

-- An edge record whose laneConfigs are copied on write.
local function edgeComp(t)
	local store = deep(t)
	return setmetatable({}, {
		__index = function(_, k) return store[k] end,
		__newindex = function(_, k, v)
			if k == "laneConfigs" then
				local c = {}
				for i, l in ipairs(v) do c[i] = deep(l) end
				store[k] = c
			else
				store[k] = v
			end
		end,
	})
end

-- The stand-in engine around a world { constructions, edges, nodes }.
local function fakeApi(world)
	local sent = {}
	local api = { sent = sent, world = world }
	-- (which tables are SimpleProposals: the engine's makeProposalData takes
	-- only those and raises on the Proposal createProposalReplaceConstruction
	-- gives [measured 2026-12-08 E-20261208-rtr130b, build 40456])
	local simple = setmetatable({}, { __mode = "k" })
	api.type = {
		ComponentType = { BASE_EDGE = "BASE_EDGE", BASE_NODE = "BASE_NODE", CONSTRUCTION = "CONSTRUCTION",
			BASE_EDGE_STREET = "BASE_EDGE_STREET", PLAYER_OWNED = "PLAYER_OWNED" },
		enum = { TransportMode = TM },
		-- (the engine's lists: an element written into one is lost, AoM
		-- 2026-11-16; a whole list given is copied in)
		SimpleProposal = { new = function()
			local store = { edgesToRemove = {}, edgesToAdd = {}, nodeConfigsToAdd = {}, nodeConfigsToRemove = {} }
			local function copy(v) local c = {} for i, x in ipairs(v) do c[i] = x end return c end
			local p = { streetProposal = setmetatable({}, {
				__index = function(_, k) return store[k] and copy(store[k]) end,
				__newindex = function(_, k, v) store[k] = copy(v) end,
			}) }
			simple[p] = true
			return p
		end },
		-- (a segment marks a comp given whole: the engine raised on that, TC8)
		SegmentAndEntity = { new = function()
			local seg = { comp = edgeComp({ laneConfigs = {} }) }
			return setmetatable({}, {
				__index = seg,
				__newindex = function(_, k, v)
					if k == "comp" then seg.whole = true end
					seg[k] = v
				end,
			})
		end },
		Context = { new = function() return {} end },
		Vec2f = { new = function(x, y) return { x = x, y = y } end },
		Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end },
		Box3 = { new = function(a, b) return { a, b } end },
	}
	local names = { COPY_F, COPY_K }
	api.res = { streetTemplateRep = {
		find = function(name) for i, n in ipairs(names) do if n == name then return i end end return -1 end,
		get = function(i) return { laneConfigs = copyLanes(i == 1 and "f" or "k"), streetStyle = "town_new.street" } end,
	} }
	api.engine = {
		-- (the constructions in id order; world.listed, when given, instead:
		-- {} for a test about one build that wants no load scan)
		forEachEntityWithComponent = function(fn, ct)
			if ct ~= "CONSTRUCTION" then error("not listed: " .. tostring(ct)) end
			local ids = world.listed
			if not ids then
				ids = {}
				for e in pairs(world.constructions) do ids[#ids + 1] = e end
				table.sort(ids)
			end
			for _, e in ipairs(ids) do fn(e) end
		end,
		getComponent = function(e, ct)
			if ct == "BASE_EDGE" then return world.edges[e] and edgeComp(world.edges[e]) or nil end
			if ct == "BASE_NODE" then return world.nodes[e] and { position = deep(world.nodes[e]) } or nil end
			if ct == "CONSTRUCTION" then return world.constructions[e] and deep(world.constructions[e]) or nil end
			if ct == "BASE_EDGE_STREET" then return world.edges[e] and { precedenceNode0 = 0 } or nil end
			if ct == "PLAYER_OWNED" then return world.edges[e] and { player = 7 } or nil end
			return nil
		end,
		system = {
			streetSystem = { getNodeStreetSegments = function(n)
				local out = {}
				for e, be in pairs(world.edges) do if be.node0 == n or be.node1 == n then out[#out + 1] = e end end
				table.sort(out)
				return out
			end },
			octreeSystem = { findIntersectingEntities = function(_box, fn)
				for e in pairs(world.constructions) do fn(e) end
			end },
		},
		util = {
			getPlayer = function() return 7 end,
			octree = { findEntitiesInCircle = function()
				local out = {}
				for e in pairs(world.edges) do out[#out + 1] = e end
				table.sort(out)
				return out
			end },
			-- the engine's replacement of an edge: a segment with its fields, and
			-- the set-ups of its two nodes
			proposal = { replaceSegment = function(e)
				local be = world.edges[e]
				local seg = api.type.SegmentAndEntity.new()
				for k, v in pairs(deep(be)) do seg.comp[k] = v end
				seg.entity = -1
				seg.type = 0
				return { proposal = { addedSegments = { seg }, nodeConfigsToAdd = { { entity = be.node0,
					comp = { laneConnections = { { withTram = true }, { withTram = false } } } }, { entity = be.node1 } },
					nodeConfigsToRemove = { be.node0, be.node1 } } }
			end,
			-- the settings window's replacement (placed_mark.lua): the params
			-- copied in, as the engine's record would take them
			createProposalReplaceConstruction = function(con, params)
				if not world.constructions[con] then error("no construction " .. tostring(con)) end
				return { replace = con, params = deep(params), streetProposal = { edgesToAdd = {}, edgesToRemove = {} } }
			end,
			-- TC8: a new edge given a whole BASE_EDGE raised std::exception;
			-- anything but a SimpleProposal raises, with the engine's words
			makeProposalData = function(p)
				if not simple[p] then error("bad argument #2 to '?' (SimpleProposal expected, got Proposal)") end
				for _, seg in ipairs(p.streetProposal.edgesToAdd) do
					if seg.whole then error("std::exception") end
				end
				return { errorState = { critical = false, messages = {} } }
			end },
		},
	}
	api.cmd = {
		makeWorldBuildProposalCmd = function(p, ctx, ignore, player) return { kind = "build", proposal = p, context = ctx, ignore = ignore, player = player } end,
		makeScriptingSendEventCmd = function(src, id, name, param) return { kind = "event", src = src, id = id, name = name, param = param } end,
		sendCommand = function(cmd, cb) sent[#sent + 1] = { cmd = cmd, cb = cb } end,
	}
	return api
end

-- A ramp turned 90 degrees (local +X = world +Y) at (1000, 2000, 50):
-- approach 10 from local (-20, 0) to (0, 0), the descent's first piece 11
-- (the construction's), and the player's road 12 in front of the approach.
local function world(opts)
	opts = opts or {}
	local function at(x, y, z) return { x = 1000 - y, y = 2000 + x, z = 50 + (z or 0) } end
	local w = {
		nodes = { [1] = at(-20, 0), [2] = at(0, 0), [3] = at(12.5, 0, -0.5), [4] = at(-40, 0) },
		edges = {
			[10] = { node0 = 1, node1 = 2, laneConfigs = opts.lanes or smallBoth(), roadTemplate = COPY_F },
			[11] = { node0 = 2, node1 = 3, laneConfigs = smallBoth(), roadTemplate = "ramp_descent_town_small_f_etram" },
			[12] = { node0 = 4, node1 = 1, laneConfigs = smallBoth(), roadTemplate = "town_new_small" },
		},
		constructions = {
			[100] = { fileName = opts.fileName or "road_tunnel_ramp/ramp.con",
				params = opts.params or { rtr_tram = 3, rtr_side = 1, rtr_placed = 1 },
				transf = { 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 1000, 2000, 50, 1 }, frozenEdges = { 11 } },
		},
	}
	if opts.reversed then w.edges[10].node0, w.edges[10].node1 = 2, 1 end
	return w
end

local function has(lc, name) return lc.transportModes[TM[name]] == true end
local function same(a, b)
	if #a ~= #b then return false end
	for i = 1, #a do if a[i] ~= b[i] then return false end end
	return true
end
local function listOf(t) return "{" .. table.concat(t, ",") .. "}" end

local function plainLanes(lanes)
	local out = {}
	for i, l in ipairs(lanes) do
		local modes = {}
		for name, v in pairs(TM) do if l.transportModes[v] then modes[name] = true end end
		out[i] = { forward = l.forward, modes = modes }
	end
	return out
end

test("approach tram: keepsInto agrees with the descent's copies (f = the forward lanes of an edge into the tunnel)", function()
	for _, tr in ipairs({ 3, 4 }) do
		for _, side in ipairs({ 1, 2 }) do
			eq(tram.keepsInto(tr, side), geometry.tramLanes(tr, side, false) == "f", "tram " .. tr .. " side " .. side)
		end
	end
end)

test("approach tram: lanesToStrip takes the other direction's track off, by forward, traffic side and the edge's way", function()
	local lanes = plainLanes(smallBoth())
	local cases = {
		{ 3, 1, true, { 2 } }, { 4, 1, true, { 3 } }, { 3, 2, true, { 3 } }, { 4, 2, true, { 2 } },
		{ 3, 1, false, { 3 } }, { 4, 1, false, { 2 } }, { 3, 2, false, { 2 } }, { 4, 2, false, { 3 } },
	}
	for _, c in ipairs(cases) do
		local got, why = tram.lanesToStrip(lanes, c[1], c[2], c[3])
		assert(same(got, c[4]), string.format("tram %d side %d runsIn %s: %s (%s)", c[1], c[2], tostring(c[3]), listOf(got), tostring(why)))
		eq(why, nil, "no why")
	end
	-- town_new_medium's six lanes: the outer car lane of the other direction
	local medium = plainLanes({ lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR_TRACK), lane(false, 0, 4, CAR),
		lane(true, 0, 4, CAR), lane(true, 0.5, 5, CAR_TRACK), lane(true, -0.15, 3, SW) })
	assert(same(tram.lanesToStrip(medium, 3, 1, true), { 2 }), "medium right")
	assert(same(tram.lanesToStrip(medium, 4, 1, true), { 5 }), "medium left")
end)

test("approach tram: lanesToStrip leaves one-way, unread, trimmed and trackless-chosen-side edges alone", function()
	local oneWay = plainLanes({ lane(true, -0.5, 5, CAR_TRACK), lane(true, 0.5, 5, CAR_TRACK) })
	local got, why = tram.lanesToStrip(oneWay, 3, 1, true)
	eq(#got, 0, "one-way"); eq(why, nil, "one-way is quiet: its track is one lane set already")
	got, why = tram.lanesToStrip({}, 3, 1, true)
	eq(#got, 0, "empty"); assert(why, "empty says why")
	got, why = tram.lanesToStrip(nil, 3, 1, true)
	eq(#got, 0, "nil"); assert(why, "nil says why")
	local unread = plainLanes(smallBoth())
	for _, l in ipairs(unread) do l.forward = nil end
	got, why = tram.lanesToStrip(unread, 3, 1, true)
	eq(#got, 0, "directions unread"); assert(why, "unread says why")
	-- already one side (Right, right-hand: lane 3 keeps it): nothing, quietly
	local trimmed = plainLanes({ lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR), lane(true, 0.5, 5, CAR_TRACK), lane(true, -0.15, 3, SW) })
	got, why = tram.lanesToStrip(trimmed, 3, 1, true)
	eq(#got, 0, "trimmed"); eq(why, nil, "trimmed is quiet")
	-- the track only on the side not chosen: taking it off would leave none
	got, why = tram.lanesToStrip(trimmed, 4, 1, true)
	eq(#got, 0, "chosen side bare"); assert(why and why:find("chosen side", 1, true), "says the chosen side has none")
	-- no track at all (a street without tramTrackType): nothing, quietly
	local bare = plainLanes({ lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR), lane(true, 0.5, 5, CAR), lane(true, -0.15, 3, SW) })
	got, why = tram.lanesToStrip(bare, 3, 1, true)
	eq(#got, 0, "bare"); eq(why, nil, "bare is quiet")
end)

test("approach tram: choice reads Right / Left, the traffic side and the hand-over; anything else is nothing to do", function()
	local c = tram.choice("road_tunnel_ramp/ramp.con", { rtr_tram = 3 })
	eq(c.tram, 3, "right"); eq(c.side, 1, "right-hand initially"); eq(c.kind, "ramp", "ramp")
	c = tram.choice("x/road_tunnel_ramp/median.con", { rtr_tram = 4, rtr_side = 2, rtr_approach_hand_over = 0 })
	eq(c.tram, 4, "left"); eq(c.side, 2, "left-hand"); eq(c.kind, "median", "median, always handed over")
	for _, p in ipairs({ { rtr_tram = 1 }, { rtr_tram = 2 }, { rtr_tram = "x" }, { rtr_x = 1 } }) do
		eq(tram.choice("road_tunnel_ramp/ramp.con", p), nil, "none / both / junk")
	end
	eq(tram.choice("road_tunnel_ramp/ramp.con", {}), nil, "empty params")
	eq(tram.choice("road_tunnel_ramp/ramp.con", nil), nil, "nil params")
	eq(tram.choice("road_tunnel_ramp/ramp.con", { rtr_tram = 3, rtr_approach_hand_over = 0 }), nil, "kept approach")
	eq(tram.choice("road_tunnel_ramp/ramp.con", { rtr_tram = 3, rtr_approach_hand_over = 2 }), nil, "depot style")
	eq(tram.choice("::/station/street/x.con", { rtr_tram = 3 }), nil, "another construction")
	eq(tram.choice(nil, { rtr_tram = 3 }), nil, "no file name")
end)

test("approach tram: approachDirection finds an approach in the construction's frame, turned and moved", function()
	local m = world().constructions[100].transf
	local function at(x, y, z) return { x = 1000 - y, y = 2000 + x, z = 50 + (z or 0) } end
	eq(tram.approachDirection(m, at(-20, 4), at(0, 4)), true, "into the tunnel")
	eq(tram.approachDirection(m, at(0, -4), at(-20, -4)), false, "out of it")
	eq(tram.approachDirection(m, at(0, 0), at(12, 0, -0.5)), nil, "the descent")
	eq(tram.approachDirection(m, at(0, 10), at(40, 10)), nil, "a median side street")
	eq(tram.approachDirection(m, at(-40, 0), at(-20, 0)), nil, "the player's road in front")
	eq(tram.approachDirection(m, at(-20, 0), at(0, 2)), nil, "not along x")
	eq(tram.approachDirection(m, at(-20, 0, 3), at(0, 0, 3)), nil, "another level")
	local l = tram.toLocal(m, at(-7, 3, 1))
	assert(math.abs(l.x + 7) < 1e-9 and math.abs(l.y - 3) < 1e-9 and math.abs(l.z - 1) < 1e-9, "toLocal")
	local p = tram.toWorld(m, -7, 3, 1)
	assert(math.abs(p.x - 997) < 1e-9 and math.abs(p.y - 1993) < 1e-9, "toWorld")
	eq(tram.matrix16(nil), nil, "no matrix")
	local zero = {}
	for i = 0, 15 do zero[i] = i end
	eq(tram.matrix16(zero)[1], 0, "0-based read")
end)

test("approach tram: plan picks the handed-over approach, not the descent or the player's road", function()
	local api = fakeApi(world())
	local plan = assert(tram.plan(api, 100))
	eq(#plan.edges, 1, "one approach"); eq(plan.edges[1].edge, 10, "edge 10")
	eq(plan.edges[1].runsIn, true, "runs in"); assert(same(plan.edges[1].strip, { 2 }), "lane 2")
	api = fakeApi(world({ reversed = true }))
	plan = assert(tram.plan(api, 100))
	eq(plan.edges[1].runsIn, false, "reversed runs out"); assert(same(plan.edges[1].strip, { 3 }), "lane 3")
	api = fakeApi(world({ params = { rtr_tram = 4, rtr_side = 2 } }))
	assert(same(assert(tram.plan(api, 100)).edges[1].strip, { 2 }), "left, left-hand")
	-- nothing to do: quiet; something wrong: worth a line
	local p, why, worth = tram.plan(fakeApi(world({ params = { rtr_tram = 2 } })), 100)
	eq(p, nil, "both"); eq(worth, false, "both is quiet")
	p, why, worth = tram.plan(fakeApi(world({ lanes = { lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR), lane(true, 0.5, 5, CAR_TRACK), lane(true, -0.15, 3, SW) } })), 100)
	eq(p, nil, "trimmed"); eq(worth, false, "trimmed is quiet")
	-- the chosen side bare (Right changed to Left on a marked ramp, say):
	-- quiet, and says so rather than "both sides"
	p, why, worth = tram.plan(fakeApi(world({ lanes = { lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR_TRACK), lane(true, 0.5, 5, CAR), lane(true, -0.15, 3, SW) } })), 100)
	eq(p, nil, "chosen side bare"); eq(worth, false, "chosen side bare is quiet"); eq(why, tram.CHOSEN_BARE, "says the chosen side")
	local w = world(); w.edges[10] = nil
	p, why, worth = tram.plan(fakeApi(w), 100)
	eq(p, nil, "no approach"); eq(worth, true, "no approach is logged"); assert(why:find("no approach", 1, true), why)
	p, why, worth = tram.plan(fakeApi(world()), 999)
	eq(p, nil, "no construction"); eq(worth, true, "no construction is logged")
end)

test("approach tram: plan is quiet on a one-way approach, takes every street of a count, and skips the median's side streets", function()
	local oneWay = { lane(true, -0.5, 5, CAR), lane(true, 0.5, 5, CAR_TRACK) }
	local p, why, worth = tram.plan(fakeApi(world({ lanes = oneWay })), 100)
	eq(p, nil, "one-way"); eq(worth, false, "one-way is quiet (" .. tostring(why) .. ")")
	-- two streets (count 2) at y = -8 and +8, both with the track on both sides
	local w = world()
	local function at(x, y, z) return { x = 1000 - y, y = 2000 + x, z = 50 + (z or 0) } end
	w.nodes[1], w.nodes[2] = at(-20, -8), at(0, -8)
	w.nodes[5], w.nodes[6], w.nodes[7] = at(-20, 8), at(0, 8), at(12.5, 8, -0.5)
	w.edges[13] = { node0 = 5, node1 = 6, laneConfigs = smallBoth(), roadTemplate = COPY_F }
	w.edges[14] = { node0 = 6, node1 = 7, laneConfigs = smallBoth(), roadTemplate = "ramp_descent" }
	w.constructions[100].frozenEdges = { 11, 14 }
	-- a median side street from x = 0 on, handed over, with a track on both sides
	w.nodes[8], w.nodes[9] = at(0, 16), at(40, 16)
	w.edges[15] = { node0 = 8, node1 = 9, laneConfigs = smallBoth(), roadTemplate = "median_side_r" }
	local plan = assert(tram.plan(fakeApi(w), 100))
	eq(#plan.edges, 2, "both approaches"); eq(plan.edges[1].edge, 10, "first"); eq(plan.edges[2].edge, 13, "second")
	local proposal = tram.makeProposal(fakeApi(w), plan, tram.VARIANTS[3])
	assert(same(proposal.streetProposal.edgesToRemove, { 10, 13 }), "a fresh-fields proposal holds both")
	eq(proposal.streetProposal.edgesToAdd[2].entity, -2, "second new id")
	-- the engine's replacement: one edge per proposal
	assert(not pcall(tram.makeProposal, fakeApi(w), plan), "replace refuses two edges")
	-- two approach edges at one node: only the first is laid, the other noted
	local w2 = world()
	w2.edges[16] = { node0 = 2, node1 = 1, laneConfigs = smallBoth(), roadTemplate = COPY_F }
	local p2 = assert(tram.plan(fakeApi(w2), 100))
	eq(#p2.edges, 1, "one of the two"); eq(p2.edges[1].edge, 10, "the first")
	assert(p2.notes[1] and p2.notes[1]:find("shares a node", 1, true), "noted")
	w.constructions[100].fileName = "road_tunnel_ramp/median.con"
	plan = assert(tram.plan(fakeApi(w), 100))
	for _, e in ipairs(plan.edges) do assert(e.edge ~= 15 and e.edge ~= 11 and e.edge ~= 14, "laid again: " .. e.edge) end
end)

test("approach tram: stillBoth reads the new edge between the old nodes after a yes", function()
	local w = world()
	local api = fakeApi(w)
	local plan = assert(tram.plan(api, 100))
	-- the engine laid it again as asked (a new id, the other side bare)
	w.edges[10] = nil
	w.edges[20] = { node0 = 1, node1 = 2, laneConfigs = { lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR),
		lane(true, 0.5, 5, CAR_TRACK), lane(true, -0.15, 3, SW) } }
	eq(#tram.stillBoth(api, plan), 0, "as asked")
	-- the engine said yes but laid both again
	w.edges[20].laneConfigs = smallBoth()
	assert(same(tram.stillBoth(api, plan), { 20 }), "both again")
	-- laid again the other way round (node1 -> node0): the same lanes read from the other end
	w.edges[20] = { node0 = 2, node1 = 1, laneConfigs = { lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR_TRACK),
		lane(true, 0.5, 5, CAR), lane(true, -0.15, 3, SW) } }
	eq(#tram.stillBoth(api, plan), 0, "reversed, as asked")
end)

test("approach tram: makeProposal lays the approach again with the other side's track off, the rest as it was", function()
	local w = world()
	local api = fakeApi(w)
	local plan = assert(tram.plan(api, 100))
	local proposal, removed = tram.makeProposal(api, plan)
	assert(same(removed, { 10 }), "removes 10")
	assert(same(proposal.streetProposal.edgesToRemove, { 10 }), "edgesToRemove")
	local adds = proposal.streetProposal.edgesToAdd
	eq(#adds, 1, "one added"); eq(adds[1].entity, -1, "new id"); eq(adds[1].type, 0, "street")
	local c = adds[1].comp
	eq(c.node0, 1, "node0 kept"); eq(c.node1, 2, "node1 kept"); eq(c.roadTemplate, COPY_F, "template kept")
	local lanes = c.laneConfigs
	eq(#lanes, 4, "four lanes")
	assert(not has(lanes[2], "TRAM") and not has(lanes[2], "ELECTRIC_TRAM"), "lane 2 track off")
	assert(has(lanes[2], "CAR") and has(lanes[2], "BUS") and has(lanes[2], "TRUCK"), "lane 2 keeps the cars")
	eq(lanes[2].forward, false, "lane 2 direction kept"); eq(lanes[2].offset, -0.5, "lane 2 offset kept"); eq(lanes[2].width, 5, "lane 2 width")
	assert(has(lanes[3], "TRAM") and has(lanes[3], "ELECTRIC_TRAM") and has(lanes[3], "CAR"), "lane 3 keeps the track")
	assert(has(lanes[1], "PERSON") and has(lanes[4], "PERSON"), "sidewalks kept")
	eq(adds[1].playerOwned, nil, "no PLAYER_OWNED (not measured)")
	eq(adds[1].whole, nil, "the engine's own segment, not given a whole record (TC8)")
	-- the replacement running the other way round: refused (the strip lanes count from node0)
	local realReplace = api.engine.util.proposal.replaceSegment
	api.engine.util.proposal.replaceSegment = function(e)
		local r = realReplace(e)
		local seg = r.proposal.addedSegments[1]
		seg.comp.node0, seg.comp.node1 = seg.comp.node1, seg.comp.node0
		return r
	end
	assert(not pcall(tram.makeProposal, api, plan), "the other way round refused")
	api.engine.util.proposal.replaceSegment = realReplace
	eq(#tram.makeProposal(api, plan, tram.VARIANTS[2]).streetProposal.nodeConfigsToAdd, 0, "noconfigs: none")
	-- the replacement's junction set-ups go with it, as whole lists
	local sp = proposal.streetProposal
	eq(#sp.nodeConfigsToAdd, 2, "both nodes' set-ups"); assert(same(sp.nodeConfigsToRemove, { 1, 2 }), "the old ones removed")
	-- the fields way: every M.FIELDS the edge has, given one by one, and BASE_EDGE_STREET
	w.edges[10].position0, w.edges[10].tangent0, w.edges[10].typeIndex, w.edges[10].roadType = { x = 1 }, { x = 2 }, 3, 0
	local pf = tram.makeProposal(api, plan, tram.VARIANTS[3])
	local sf = pf.streetProposal.edgesToAdd[1]
	eq(sf.whole, nil, "fields: never whole"); eq(sf.comp.position0.x, 1, "position0"); eq(sf.comp.tangent0.x, 2, "tangent0")
	eq(sf.comp.typeIndex, 3, "typeIndex"); eq(sf.comp.roadType, 0, "roadType"); eq(sf.comp.node0, 1, "node0")
	eq(sf.comp.roadTemplate, COPY_F, "fields: the look"); eq(sf.streetEdge.precedenceNode0, 0, "BASE_EDGE_STREET copied")
	-- the world is untouched until the engine builds it
	assert(w.edges[10].laneConfigs[2].transportModes[TM.TRAM], "world lane 2 still has its track")
	-- the plain way: the same lanes, no look
	local pw = tram.makeProposal(api, plan, tram.VARIANTS[4])
	local lw = pw.streetProposal.edgesToAdd[1].comp.laneConfigs
	assert(not has(lw[2], "TRAM") and has(lw[2], "CAR") and has(lw[3], "ELECTRIC_TRAM"), "plain: lane 2 off, lane 3 kept")
	eq(pw.streetProposal.edgesToAdd[1].comp.roadTemplate, nil, "plain: no template name")
	-- the template way: the copy's lanes (here the same) and look
	local pt = tram.makeProposal(api, plan, tram.VARIANTS[5])
	eq(pt.streetProposal.edgesToAdd[1].comp.roadTemplate, COPY_F, "template: the copy's name")
	eq(pt.streetProposal.edgesToAdd[1].comp.roadStyle, "town_new.street", "template: the copy's style")
	-- no way gives the comp whole
	for _, v in ipairs(tram.VARIANTS) do
		eq(tram.makeProposal(api, plan, v).streetProposal.edgesToAdd[1].whole, nil, v.name .. " not whole")
	end
	-- sent as electrify.tl does: not player initiated, errors not ignored; street graph left alone
	tram.send(api, proposal, nil)
	local cmd = api.sent[1].cmd
	eq(cmd.kind, "build", "a build"); eq(cmd.ignore, false, "errors not ignored"); eq(cmd.player, false, "not player initiated")
	eq(cmd.context.cleanupStreetGraph, false, "street graph left alone"); eq(cmd.context.gatherBuildings, false, "no buildings")
	assert(type(api.sent[1].cb) == "function", "with a callback")
	local answer
	tram.send(api, proposal, function(ok, msg) answer = { ok, msg } end)
	api.sent[2].cb({ resultProposalData = { errorState = { critical = true, messages = { "Collision" } } } }, false)
	eq(answer[1], false, "refused"); assert(answer[2]:find("Collision", 1, true), "messages passed on")
end)

test("approach tram: makeProposal raises on a gone edge and on lanes that do not take the write", function()
	local w = world()
	local api = fakeApi(w)
	local plan = assert(tram.plan(api, 100))
	w.edges[10] = nil
	assert(not pcall(tram.makeProposal, api, plan), "gone edge")
	-- an engine whose lanes ignore the modes written
	w = world()
	api = fakeApi(w)
	plan = assert(tram.plan(api, 100))
	api.type.SegmentAndEntity.new = function()
		local comp = setmetatable({}, { __index = function(_, k)
			if k == "laneConfigs" then return { setmetatable({}, { __index = w.edges[10].laneConfigs[2], __newindex = function() end }) } end
		end, __newindex = function() end })
		return { comp = comp }
	end
	local ok, err = pcall(tram.makeProposal, api, plan, tram.VARIANTS[3])
	assert(not ok and tostring(err):find("not written", 1, true), tostring(err))
end)

test("approach tram: templateName and templateLanes take the chosen copy only where it matches the edge lane for lane", function()
	local base = "::/infrastructure/street/town/town_new_small.street_template"
	eq(tram.templateName(base, { tram = 3, side = 1 }, {}), COPY_F, "right, right-hand: f, with catenary")
	eq(tram.templateName(base, { tram = 4, side = 1 }, {}), COPY_K, "left, right-hand: k")
	eq(tram.templateName(base, { tram = 3, side = 1 }, { rtr_tram_wire = 2 }), COPY:gsub("etram", "tram"):format("f"), "no catenary")
	eq(tram.templateName(COPY_K, { tram = 3, side = 1 }, {}), COPY_K, "the edge's own copy")
	eq(tram.templateName(nil, { tram = 3, side = 1 }, {}), nil, "no name")
	local w = world()
	local api = fakeApi(w)
	local plan = assert(tram.plan(api, 100))
	local item = plan.edges[1]
	local old = api.engine.getComponent(10, "BASE_EDGE")
	local tl, name = tram.templateLanes(api, item, old, plan.choice, {})
	assert(tl, tostring(name)); eq(name, COPY_F, "f copy")
	-- the edge's own copy is the wrong side's: refused
	w.edges[10].roadTemplate = COPY_K
	old = api.engine.getComponent(10, "BASE_EDGE")
	tl, name = tram.templateLanes(api, item, old, plan.choice, {})
	eq(tl, nil, "wrong copy refused"); assert(name:find("track", 1, true), name)
	-- a template not there, another lane count, an edge laid the other way
	w.edges[10].roadTemplate = "road_tunnel_ramp::/road_tunnel_ramp/streets/tram_x_f_etram.street_template"
	eq(tram.templateLanes(api, item, api.engine.getComponent(10, "BASE_EDGE"), plan.choice, {}), nil, "not found")
	w.edges[10].roadTemplate = COPY_F
	local six = { edge = 10, runsIn = true, strip = { 2 }, lanes = { {}, {}, {}, {}, {}, {} } }
	eq(tram.templateLanes(api, six, api.engine.getComponent(10, "BASE_EDGE"), plan.choice, {}), nil, "lane count")
	local rev = { edge = 10, runsIn = false, strip = { 3 }, lanes = item.lanes }
	eq(tram.templateLanes(api, rev, api.engine.getComponent(10, "BASE_EDGE"), plan.choice, {}), nil, "laid the other way")
	-- the template way fails there, the written ways come first anyway
	w.edges[10].roadTemplate = COPY_K
	assert(not pcall(tram.makeProposal, api, plan, tram.VARIANTS[5]), "the template way refuses the wrong copy")
	local p, way = tram.firstPassing(api, plan, {})
	assert(p, "a way"); eq(way, "replace", "the written way")
end)

test("approach tram: left-hand traffic takes the k copy for Right, and a base-typed edge gets the copy's name and style", function()
	local w = world({ params = { rtr_tram = 3, rtr_side = 2 } })
	w.edges[10].roadTemplate = COPY_K
	local api = fakeApi(w)
	local plan = assert(tram.plan(api, 100))
	assert(same(plan.edges[1].strip, { 3 }), "Right, left-hand: the forward lane's track goes")
	local tl, name = tram.templateLanes(api, plan.edges[1], api.engine.getComponent(10, "BASE_EDGE"), plan.choice, plan.params)
	assert(tl, tostring(name)); eq(name, COPY_K, "k copy")
	-- the edge typed as the base street: the copy for the choice, named on the new edge
	w.edges[10].roadTemplate = "::/infrastructure/street/town/town_new_small.street_template"
	local p = tram.makeProposal(api, plan, tram.VARIANTS[5])
	local c = p.streetProposal.edgesToAdd[1].comp
	eq(c.roadTemplate, COPY_K, "the copy's name"); eq(c.roadStyle, "town_new.street", "the copy's style")
	assert(has(c.laneConfigs[2], "TRAM") and not has(c.laneConfigs[3], "TRAM"), "track on lane 2 only")
end)

test("approach tram: firstPassing tries the ways in order until makeProposalData takes one", function()
	local w = world()
	local api = fakeApi(w)
	local plan = assert(tram.plan(api, 100))
	local p, way, fails = tram.firstPassing(api, plan, {})
	assert(p, "taken"); eq(way, "replace", "the first way"); eq(#fails, 0, "no fails")
	-- the engine raises on the first two (as TC7's std::exception)
	local n = 0
	api.engine.util.proposal.makeProposalData = function()
		n = n + 1
		if n <= 2 then error("std::exception") end
		return { errorState = { critical = false, messages = {} } }
	end
	p, way, fails = tram.firstPassing(api, plan, {})
	assert(p, "taken"); eq(way, "fields", "the third way"); eq(#fails, 2, "two fails")
	assert(fails[1]:find("std::exception", 1, true), fails[1])
	-- critical on all: none taken, every way's why
	api.engine.util.proposal.makeProposalData = function() return { errorState = { critical = true, messages = { "Collision" } } } end
	p, way, fails = tram.firstPassing(api, plan, {})
	eq(p, nil, "none"); eq(#fails, #tram.VARIANTS, "all failed"); assert(fails[4]:find("Collision", 1, true), fails[4])
end)

-- The game script, with the stand-in engine as the global api.
local function scriptWith(w)
	local fapi = fakeApi(w)
	local oldApi, oldData = api, data
	api = fapi
	data = nil
	assert(loadfile(root .. "/content/rtr_approach_tram.script.lua"))()
	local d = data()
	data = oldData
	local function state()
		return { s = {}, subs = nil, calls = {},
			get = function(self) return self.s end, set = function(self, v) self.s = v end,
			hasEventSubscriptions = function(self) return self.subs ~= nil end,
			subscribeToEvent = function(self, name)
				if self.inHandle then error("subscribeToEvent from handleEvent") end
				self.subs = self.subs or {}; self.subs[#self.subs + 1] = name
			end,
			subscribeToNoEvents = function(self) self.subs = nil end }
	end
	local lines = {}
	local function run(fn, ...)
		local oldPrint = print
		print = function(s) lines[#lines + 1] = tostring(s) end
		local saved = api
		api = fapi
		local ok, err = pcall(fn, ...)
		api, print = saved, oldPrint
		if not ok then error(err, 2) end
	end
	api = oldApi
	return d, fapi, state, run, lines
end

local function buildEvent(params, made)
	return { { toAdd = { { fileName = "road_tunnel_ramp/ramp.con", construction = { params = params },
		transf = { 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 1000, 2000, 50, 1 } } } },
		{ errorState = { critical = false } }, made or { 100 }, true }
end

test("approach tram script: build event -> update's event -> handleEvent's proposal; subscribed from update only", function()
	local d, fapi, newState, run, lines = scriptWith(world())
	eq(type(d.update), "function", "update"); eq(type(d.handleEvent), "function", "handleEvent")
	local st = newState()
	run(d.update, {}, st, 1)
	assert(st.subs and #st.subs == 3, "subscribed from update")
	st.inHandle = true
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", buildEvent({ rtr_tram = 3, rtr_side = 1, rtr_placed = 1 }))
	st.inHandle = false
	eq(#fapi.sent, 0, "nothing sent from the build event")
	eq(st.s.approach_tram_found[1].construction, 100, "noted")
	run(d.update, {}, st, 1)
	eq(#fapi.sent, 1, "one event"); eq(fapi.sent[1].cmd.kind, "event", "a script event")
	eq(fapi.sent[1].cb, nil, "without a callback from update")
	eq(fapi.sent[1].cmd.name, tram.EVENT_NAME, "its name"); eq(fapi.sent[1].cmd.src, tram.SCRIPT, "from this script")
	eq(st.s.approach_tram_found, nil, "list emptied")
	run(d.update, {}, st, 1)
	eq(#fapi.sent, 1, "sent once")
	st.inHandle = true
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, tram.EVENT_NAME, fapi.sent[1].cmd.param)
	eq(#fapi.sent, 2, "the proposal"); eq(fapi.sent[2].cmd.kind, "build", "a build")
	assert(same(fapi.sent[2].cmd.proposal.streetProposal.edgesToRemove, { 10 }), "edge 10 laid again")
	eq(#lines, 0, "nothing logged on the way")
	-- the engine's yes, with the world laid again as asked: quiet
	local w = fapi.world
	w.edges[10] = nil
	w.edges[20] = { node0 = 1, node1 = 2, laneConfigs = { lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR),
		lane(true, 0.5, 5, CAR_TRACK), lane(true, -0.15, 3, SW) } }
	run(fapi.sent[2].cb, {}, true)
	eq(#lines, 0, "nothing logged when built")
	-- a yes that left both: one line
	w.edges[20].laneConfigs = smallBoth()
	run(fapi.sent[2].cb, {}, true)
	eq(#lines, 1, "a yes that left both is logged"); assert(lines[1]:find("still has the track", 1, true), lines[1])
	table.remove(lines, 1)
	run(fapi.sent[2].cb, { resultProposalData = { errorState = { critical = true, messages = { "Collision" } } } }, false)
	eq(#lines, 1, "a refusal is logged"); assert(lines[1]:find("refused", 1, true) and lines[1]:find("Collision", 1, true), lines[1])
end)

test("approach tram script: Both, a refused build, other mods' builds and a missing approach", function()
	local d, fapi, newState, run, lines = scriptWith(world({ params = { rtr_tram = 2, rtr_placed = 1 } }))
	local st = newState()
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", buildEvent({ rtr_tram = 2 }))
	eq(st.s.approach_tram_found, nil, "Both: not noted")
	local refused = buildEvent({ rtr_tram = 3 }); refused[4] = false
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", refused)
	eq(st.s.approach_tram_found, nil, "refused build: not noted")
	local other = buildEvent({ rtr_tram = 3 }); other[1].toAdd[1].fileName = "::/station/x.con"
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", other)
	eq(st.s.approach_tram_found, nil, "another construction: not noted")
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", "junk")
	eq(#lines, 0, "all quiet")
	-- made entities that do not read: noted by place, found again there
	local w = world(); w.edges[10] = nil
	d, fapi, newState, run, lines = scriptWith(w)
	st = newState()
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", buildEvent({ rtr_tram = 3, rtr_placed = 1 }, {}))
	eq(st.s.approach_tram_found[1].x, 1000, "noted by place")
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, tram.EVENT_NAME, st.s.approach_tram_found[1])
	eq(#fapi.sent, 0, "nothing sent without an approach")
	eq(#lines, 1, "the missing approach is logged"); assert(lines[1]:find("no approach", 1, true), lines[1])
	-- the engine takes no way (TC7: std::exception): one line, nothing sent
	d, fapi, newState, run, lines = scriptWith(world())
	fapi.engine.util.proposal.makeProposalData = function() error("std::exception") end
	run(d.handleEvent, {}, newState(), "", tram.EVENT_ID, tram.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 0, "nothing sent when no way is taken")
	eq(#lines, 1, "one line"); assert(lines[1]:find("no way taken", 1, true) and lines[1]:find("std::exception", 1, true), lines[1])
	-- the first way raised, a later one taken: sent, with one line naming it
	d, fapi, newState, run, lines = scriptWith(world())
	local n = 0
	fapi.engine.util.proposal.makeProposalData = function()
		n = n + 1
		if n == 1 then error("std::exception") end
		return { errorState = { critical = false, messages = {} } }
	end
	run(d.handleEvent, {}, newState(), "", tram.EVENT_ID, tram.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 1, "sent the second way"); eq(#lines, 1, "one line")
	assert(lines[1]:find('"replace-noconfigs" way', 1, true), lines[1])
	-- the engine takes the first way, but its command raises: the next way is sent
	d, fapi, newState, run, lines = scriptWith(world())
	local made = 0
	local realMake = fapi.cmd.makeWorldBuildProposalCmd
	fapi.cmd.makeWorldBuildProposalCmd = function(...)
		made = made + 1
		if made == 1 then error("std::exception") end
		return realMake(...)
	end
	run(d.handleEvent, {}, newState(), "", tram.EVENT_ID, tram.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 1, "the second way sent"); eq(#lines, 1, "one line")
	assert(lines[1]:find('"replace-noconfigs" way', 1, true) and lines[1]:find("not sent", 1, true), lines[1])
end)

test("approach tram script: two streets (count 2) go as two proposals, each the engine's replacement", function()
	local w = world()
	local function at(x, y, z) return { x = 1000 - y, y = 2000 + x, z = 50 + (z or 0) } end
	w.nodes[5], w.nodes[6], w.nodes[7] = at(-20, 8), at(0, 8), at(12.5, 8, -0.5)
	w.edges[13] = { node0 = 5, node1 = 6, laneConfigs = smallBoth(), roadTemplate = COPY_F }
	w.edges[14] = { node0 = 6, node1 = 7, laneConfigs = smallBoth(), roadTemplate = "ramp_descent" }
	w.constructions[100].frozenEdges = { 11, 14 }
	local d, fapi, newState, run, lines = scriptWith(w)
	run(d.handleEvent, {}, newState(), "", tram.EVENT_ID, tram.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 2, "two builds"); eq(#lines, 0, "quiet")
	assert(same(fapi.sent[1].cmd.proposal.streetProposal.edgesToRemove, { 10 }), "first: edge 10")
	assert(same(fapi.sent[2].cmd.proposal.streetProposal.edgesToRemove, { 13 }), "second: edge 13")
	eq(#fapi.sent[2].cmd.proposal.streetProposal.nodeConfigsToAdd, 2, "each with its set-ups")
end)

-- The placed mark (content/road_tunnel_ramp/placed_mark.lua and its part of
-- the game script).
local placed = require "road_tunnel_ramp::/road_tunnel_ramp/placed_mark.lua"
local RAMP, MEDIAN = "road_tunnel_ramp/ramp.con", "road_tunnel_ramp/median.con"

test("placed mark: which constructions need it; nil, empty and junk params need none", function()
	eq(placed.KEY, "rtr_placed", "the key ramp_geometry reads")
	eq(placed.needs(RAMP, { rtr_tram = 1 }), true, "ramp, hand-over by default")
	eq(placed.needs(RAMP, { rtr_approach_hand_over = 1 }), true, "ramp, hand-over")
	eq(placed.needs(RAMP, { rtr_approach_hand_over = 0 }), false, "ramp, kept")
	eq(placed.needs(RAMP, { rtr_approach_hand_over = 2 }), false, "ramp, depot-style")
	eq(placed.needs(MEDIAN, { rtr_tram = 1 }), true, "median, always handed over")
	eq(placed.needs(RAMP, { rtr_placed = 1 }), false, "marked already")
	eq(placed.needs(MEDIAN, { rtr_placed = 1 }), false, "median marked already")
	eq(placed.needs(RAMP, { rtr_placed = 0 }), true, "0 is no mark")
	eq(placed.needs("::/station/x.con", { rtr_tram = 1 }), false, "another mod's")
	eq(placed.needs(nil, { rtr_tram = 1 }), false, "no file name")
	eq(placed.needs(RAMP, nil), false, "nil params")
	eq(placed.needs(RAMP, {}), false, "empty params")
	eq(placed.needs(RAMP, "junk"), false, "junk params")
end)

test("placed mark: on the median the mark records the centre it is built with (the side streets' centre)", function()
	eq(placed.marked({ rtr_street = 3 }, MEDIAN).rtr_placed_street, 3, "town")
	eq(placed.marked({ rtr_street = "2" }, MEDIAN).rtr_placed_street, 2, "a string")
	eq(placed.marked({}, MEDIAN).rtr_placed_street, 8, "missing: cars-only, as built")
	eq(placed.marked({ rtr_street = "x" }, MEDIAN).rtr_placed_street, 8, "junk: cars-only, as built")
	eq(placed.marked({ rtr_street = 5 }, MEDIAN).rtr_placed_street, 8, "not a centre: cars-only, as built")
	eq(placed.marked(nil, MEDIAN).rtr_placed_street, 8, "nil params")
	eq(placed.marked({ rtr_street = 3 }, RAMP).rtr_placed_street, nil, "not on the ramp")
	eq(placed.marked({ rtr_street = 3 }).rtr_placed_street, nil, "no file name")
	local u = newproxy(true)
	getmetatable(u).__index = { asTable = function() return { rtr_street = 1 } end }
	eq(placed.marked(u, MEDIAN).rtr_placed_street, 1, "an engine record")
end)

test("placed mark: the marked params are a copy (tables, an engine record) and the original stays", function()
	local inner = { 1, 2 }
	local p = { rtr_tram = 3, seed = 7, list = inner }
	p.self = p
	local m = placed.marked(p)
	eq(m.rtr_placed, 1, "marked"); eq(m.rtr_tram, 3, "others kept")
	eq(p.rtr_placed, nil, "original left as it is")
	assert(m.list ~= inner and m.list[2] == 2, "nested copied")
	eq(m.self, m, "a cycle stays a cycle in the copy")
	eq(placed.marked(nil).rtr_placed, 1, "nil: just the mark")
	eq(placed.marked({}).rtr_placed, 1, "empty: just the mark")
	-- an engine record (userdata) read through asTable
	local u = newproxy(true)
	getmetatable(u).__index = { asTable = function() return { rtr_tram = 4, rtr_side = 2 } end }
	local mu = placed.marked(u)
	eq(mu.rtr_tram, 4, "userdata read"); eq(mu.rtr_placed, 1, "and marked")
	-- rawParams: the construction's params, the plain copy where they do not read
	local fapi = fakeApi(world({ params = { rtr_tram = 3, deep = { 1 } } }))
	eq(placed.rawParams(fapi, 100).deep[1], 1, "the construction's params, tables too")
	eq(placed.rawParams(fapi, 999, { params = { x = 1 } }).x, 1, "unreadable: the plain copy")
	eq(next(placed.rawParams(fapi, 999)), nil, "nothing: empty")
end)

test("placed mark: tried by id and by place, capped, forgotten; nil and empty states", function()
	local info = { m = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 500, 600, 0, 1 } }
	eq(placed.tried(nil, 1, info), false, "nil state")
	eq(placed.tried({}, 1, info), false, "empty state")
	eq(placed.tried({ [placed.TRIED_KEY] = "junk" }, 1, info), false, "junk list")
	local s = {}
	placed.noteTried(s, 100, info)
	eq(placed.tried(s, 100, nil), true, "by id")
	eq(placed.tried(s, 101, { m = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 500.5, 599.5, 0, 1 } }), true, "a new id at the same place")
	eq(placed.tried(s, 101, { m = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 520, 600, 0, 1 } }), false, "another place")
	eq(placed.tried(s, 101, nil), false, "another id, no place")
	eq(placed.forget(s, 101, nil), false, "nothing to forget")
	eq(placed.forget(s, 102, info), true, "forgotten by place")
	eq(s[placed.TRIED_KEY], nil, "the list goes when empty")
	placed.noteTried(s, 5, nil)
	eq(placed.tried(s, 5, nil), true, "noted without a place")
	for i = 1, placed.TRIED_MAX + 3 do placed.noteTried(s, 1000 + i, nil) end
	eq(#s[placed.TRIED_KEY], placed.TRIED_MAX, "capped")
	eq(placed.tried(s, 5, nil), false, "the oldest dropped")
end)

-- the build event of a construction made (no toAdd params needed: made reads)
local function builtEvent(id, fileName)
	return { { toAdd = { { fileName = fileName or RAMP, construction = { params = {} },
		transf = { 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 1000, 2000, 50, 1 } } } },
		{ errorState = { critical = false } }, { id }, true }
end

test("placed mark script: the median's mark replacement carries the centre", function()
	local w = world({ params = { rtr_street = 2, rtr_tram = 1 }, fileName = MEDIAN })
	w.listed = {} -- (the build event's mark; the load scan has its tests)
	local d, fapi, newState, run, lines = scriptWith(w)
	local st = newState()
	run(d.update, {}, st, 1)
	st.inHandle = true
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", builtEvent(100, MEDIAN))
	st.inHandle = false
	run(d.update, {}, st, 1)
	eq(#fapi.sent, 1, "the mark event")
	st.inHandle = true
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, fapi.sent[1].cmd.param)
	st.inHandle = false
	eq(#fapi.sent, 2, "the replacement")
	local params = fapi.sent[2].cmd.proposal.params
	eq(params.rtr_placed, 1, "marked"); eq(params.rtr_placed_street, 2, "the centre on record")
	eq(w.constructions[100].params.rtr_placed_street, nil, "the construction's own params not written")
end)

test("placed mark script: an unmarked build gets one mark (not the tram yet), its callback then the tram", function()
	local w = world({ params = { rtr_tram = 3, rtr_side = 1 } })
	w.listed = {} -- (the build event's own mark; the load scan has its tests)
	local d, fapi, newState, run, lines = scriptWith(w)
	local st = newState()
	run(d.update, {}, st, 1)
	local subs = table.concat(st.subs, " ")
	assert(subs:find(placed.EVENT_NAME, 1, true), "subscribed to the mark event: " .. subs)
	st.inHandle = true
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", builtEvent(100))
	-- the same build event twice: still one
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", builtEvent(100))
	st.inHandle = false
	eq(#fapi.sent, 0, "nothing sent from the build event")
	eq(#st.s[placed.QUEUE_KEY], 1, "one mark noted")
	eq(st.s[placed.QUEUE_KEY][1].construction, 100, "for the construction")
	eq(st.s.approach_tram_found, nil, "the tram waits for the mark")
	run(d.update, {}, st, 1)
	eq(#fapi.sent, 1, "one event"); eq(fapi.sent[1].cmd.name, placed.EVENT_NAME, "the mark event")
	eq(fapi.sent[1].cb, nil, "without a callback from update"); eq(fapi.sent[1].cmd.src, tram.SCRIPT, "from this script")
	eq(st.s[placed.QUEUE_KEY], nil, "list emptied")
	run(d.update, {}, st, 1)
	eq(#fapi.sent, 1, "sent once")
	st.inHandle = true
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, fapi.sent[1].cmd.param)
	st.inHandle = false
	eq(#fapi.sent, 2, "the replacement"); local cmd = fapi.sent[2].cmd
	eq(cmd.kind, "build", "a build"); eq(cmd.proposal.replace, 100, "of the construction")
	eq(cmd.proposal.params.rtr_placed, 1, "with the mark"); eq(cmd.proposal.params.rtr_tram, 3, "the rest as it was")
	eq(cmd.proposal.params.rtr_placed_street, nil, "a ramp records no centre")
	eq(cmd.ignore, false, "errors not ignored"); eq(cmd.player, false, "not the player's")
	eq(w.constructions[100].params.rtr_placed, nil, "the construction's own params not written")
	assert(type(fapi.sent[2].cb) == "function", "with a callback")
	eq(placed.tried(st.s, 100, nil), true, "noted as tried")
	-- the engine built it (a new id): the callback notes the tram by place
	-- and forgets the tried entry
	w.constructions[101] = deep(w.constructions[100]); w.constructions[100] = nil
	w.constructions[101].params.rtr_placed = 1
	run(fapi.sent[2].cb, {}, true)
	eq(#lines, 0, "quiet on the way")
	eq(placed.tried(st.s, 100, nil), false, "the tried entry forgotten")
	local f = st.s.approach_tram_found
	eq(#f, 1, "the tram noted"); eq(f[1].x, 1000, "by place"); eq(f[1].y, 2000, "by place (y)")
	-- the replacement's own build event is not the player's (param[4] =
	-- playerInitiated false, as it was sent): nothing more from it
	local ev = builtEvent(101); ev[4] = false
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", ev)
	eq(st.s[placed.QUEUE_KEY], nil, "no second mark"); eq(#st.s.approach_tram_found, 1, "still one tram")
	run(d.update, {}, st, 1)
	eq(#fapi.sent, 3, "the tram event"); eq(fapi.sent[3].cmd.name, tram.EVENT_NAME, "the tram's")
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, tram.EVENT_NAME, fapi.sent[3].cmd.param)
	assert(#fapi.sent >= 4, "the new construction found by place and its approach laid again")
	eq(fapi.sent[4].cmd.kind, "build", "a build")
	eq(#lines, 0, "quiet")
end)

test("placed mark script: a mark built without Right or Left forgets the tried entry and notes no tram", function()
	local w = world({ params = { rtr_tram = 1 } })
	local d, fapi, newState, run, lines = scriptWith(w)
	local st = newState()
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 1, "the replacement"); eq(placed.tried(st.s, 100, nil), true, "tried")
	run(fapi.sent[1].cb, {}, true)
	eq(placed.tried(st.s, 100, nil), false, "forgotten"); eq(st.s.approach_tram_found, nil, "no tram")
	eq(#lines, 0, "quiet")
	-- the same place built again later: marked again, not "did not stay"
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 2, "marked again"); eq(#lines, 0, "quiet")
end)

test("placed mark script: a marked ramp rebuilt from the settings window lays the tram and forgets its tried entry", function()
	-- the settings window's rebuild is the player's (param[4] true) and
	-- the construction already carries the mark
	local w = world({ params = { rtr_tram = 3, rtr_side = 1, rtr_placed = 1 } })
	local d, fapi, newState, run, lines = scriptWith(w)
	local st = newState()
	placed.noteTried(st.s, 100, tram.constructionInfo(fapi, 100))
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", builtEvent(100))
	eq(st.s[placed.QUEUE_KEY], nil, "no mark")
	eq(st.s.approach_tram_found and #st.s.approach_tram_found, 1, "the tram noted")
	eq(st.s.approach_tram_found[1].construction, 100, "for the construction")
	eq(placed.tried(st.s, 100, nil), false, "the tried entry forgotten")
	run(d.update, {}, st, 1)
	eq(#fapi.sent, 1, "the tram event"); eq(fapi.sent[1].cmd.name, tram.EVENT_NAME, "the tram's")
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, tram.EVENT_NAME, fapi.sent[1].cmd.param)
	eq(#fapi.sent, 2, "laid again"); assert(same(fapi.sent[2].cmd.proposal.streetProposal.edgesToRemove, { 10 }), "edge 10")
	eq(#lines, 0, "quiet")
	-- params_native read first, as the engine gives it: the same
	w = world({ params = { rtr_tram = 1 } })
	w.constructions[100].params_native = { rtr_tram = 3, rtr_side = 1, rtr_placed = 1 }
	d, fapi, newState, run, lines = scriptWith(w)
	st = newState()
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", builtEvent(100))
	eq(st.s[placed.QUEUE_KEY], nil, "params_native: no mark")
	eq(st.s.approach_tram_found and #st.s.approach_tram_found, 1, "params_native: the tram noted")
	-- without Right or Left: only the tried entry goes (the state written
	-- though nothing is queued)
	w = world({ params = { rtr_tram = 1, rtr_placed = 1 } })
	d, fapi, newState, run, lines = scriptWith(w)
	st = newState()
	placed.noteTried(st.s, 100, tram.constructionInfo(fapi, 100))
	-- (the engine's state:get gives a copy: only a set keeps the change)
	st.get = function(self) return deep(self.s) end
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", builtEvent(100))
	eq(placed.tried(st.s, 100, nil), false, "forgotten and written")
	eq(st.s.approach_tram_found, nil, "no tram"); eq(st.s[placed.QUEUE_KEY], nil, "no mark")
	eq(#lines, 0, "quiet")
end)

test("approach tram script: a chosen side without track is left quietly, not \"both sides\"", function()
	local w = world({ lanes = { lane(false, 0.15, 3, SW), lane(false, -0.5, 5, CAR_TRACK), lane(true, 0.5, 5, CAR), lane(true, -0.15, 3, SW) } })
	local d, fapi, newState, run, lines = scriptWith(w)
	run(d.handleEvent, {}, newState(), "", tram.EVENT_ID, tram.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 0, "nothing sent"); eq(#lines, 0, "no line")
end)

test("placed mark script: a state that does not read in the mark's callback is one line, not a silent loss", function()
	local d, fapi, newState, run, lines = scriptWith(world({ params = { rtr_tram = 3, rtr_side = 1 } }))
	local st = newState()
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 1, "the replacement"); eq(#lines, 0, "quiet")
	st.get = function() error("not here") end
	run(fapi.sent[1].cb, {}, true)
	eq(#lines, 1, "one line"); assert(lines[1]:find("not noted", 1, true), lines[1])
end)

test("placed mark script: a mark event not sent, or a mark that raises, still lays the tram", function()
	local w = world({ params = { rtr_tram = 3, rtr_side = 1 } })
	local d, fapi, newState, run, lines = scriptWith(w)
	local st = newState()
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", builtEvent(100))
	local realSend = fapi.cmd.sendCommand
	fapi.cmd.sendCommand = function(cmd, cb)
		if cmd.name == placed.EVENT_NAME then error("std::exception") end
		return realSend(cmd, cb)
	end
	run(d.update, {}, st, 1)
	eq(#lines, 1, "one line"); assert(lines[1]:find("not marked", 1, true), lines[1])
	eq(#fapi.sent, 1, "the tram event in the same update"); eq(fapi.sent[1].cmd.name, tram.EVENT_NAME, "the tram's")
	eq(fapi.sent[1].cmd.param.construction, 100, "for the construction")
	-- the mark raising past its own guards: one line, and the tram laid
	d, fapi, newState, run, lines = scriptWith(world({ params = { rtr_tram = 3, rtr_side = 1 } }))
	local realRead = placed.rawParams
	placed.rawParams = function() error("boom") end
	local ok, err = pcall(run, d.handleEvent, {}, newState(), "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	placed.rawParams = realRead
	assert(ok, tostring(err))
	assert(#lines >= 1 and lines[1]:find("placed mark: error", 1, true), tostring(lines[1]))
	assert(#fapi.sent >= 1 and fapi.sent[1].cmd.kind == "build" and not fapi.sent[1].cmd.proposal.replace, "the tram laid")
end)

test("placed mark script: no mark for other mods, refused builds, marked or kept ramps; the median gets one", function()
	local function marksFor(params, ev, fileName)
		local w = world({ params = params, fileName = fileName })
		local d, fapi, newState, run, lines = scriptWith(w)
		local st = newState()
		run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", ev or builtEvent(100, fileName))
		eq(#lines, 0, "quiet")
		return st.s[placed.QUEUE_KEY] and #st.s[placed.QUEUE_KEY] or 0, st.s.approach_tram_found and #st.s.approach_tram_found or 0
	end
	eq(marksFor({ rtr_tram = 1 }), 1, "unmarked ramp, no tram: still marked")
	eq(marksFor({ rtr_tram = 1, rtr_placed = 1 }), 0, "marked")
	local m, t = marksFor({ rtr_tram = 3, rtr_approach_hand_over = 0 })
	eq(m, 0, "kept approach: no mark"); eq(t, 0, "nor tram")
	eq(marksFor({ rtr_tram = 1 }, nil, MEDIAN), 1, "median")
	local other = builtEvent(100); other[1].toAdd[1].fileName = "::/station/x.con"
	eq(marksFor({ rtr_tram = 1 }, other), 0, "another mod's build")
	local notPlayers = builtEvent(100); notPlayers[4] = false
	eq(marksFor({ rtr_tram = 1 }, notPlayers), 0, "a build not the player's (playerInitiated false)")
	local critical = builtEvent(100); critical[2].errorState.critical = true
	eq(marksFor({ rtr_tram = 1 }, critical), 0, "a critical build")
	eq(marksFor({}), 0, "empty params")
	-- made entities that do not read: by place, from the toAdd params
	local byPlace = builtEvent(100); byPlace[3] = {}; byPlace[1].toAdd[1].construction.params = { rtr_tram = 1 }
	local w = world({ params = { rtr_tram = 1 } })
	local d, fapi, newState, run, lines = scriptWith(w)
	local st = newState()
	run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", byPlace)
	eq(st.s[placed.QUEUE_KEY][1].x, 1000, "noted by place")
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, st.s[placed.QUEUE_KEY][1])
	eq(#fapi.sent, 1, "found there and marked"); eq(fapi.sent[1].cmd.proposal.replace, 100, "that construction")
	-- the event for one marked meanwhile: nothing, quietly
	w.constructions[100].params.rtr_placed = 1
	run(d.handleEvent, {}, newState(), "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 1, "nothing more"); eq(#lines, 0, "quiet")
	run(d.handleEvent, {}, newState(), "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 555 })
	eq(#lines, 1, "a construction that does not read: one line"); assert(lines[1]:find("placed mark", 1, true), lines[1])
end)

test("placed mark script: a mark that did not stay, refused or raising goes without it and lays the tram", function()
	-- sent once, and the event comes again for the still unmarked one
	local d, fapi, newState, run, lines = scriptWith(world({ params = { rtr_tram = 3, rtr_side = 1 } }))
	local st = newState()
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 1, "the mark sent")
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 2, "no second mark, the tram laid instead")
	assert(same(fapi.sent[2].cmd.proposal.streetProposal.edgesToRemove, { 10 }), "the approach laid again")
	eq(#lines, 1, "one line"); assert(lines[1]:find("did not stay", 1, true), lines[1])
	-- createProposalReplaceConstruction raises, no tram chosen: one line, nothing sent
	d, fapi, newState, run, lines = scriptWith(world({ params = { rtr_tram = 1 } }))
	fapi.engine.util.proposal.createProposalReplaceConstruction = function() error("boom") end
	run(d.handleEvent, {}, newState(), "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 0, "nothing sent"); eq(#lines, 1, "one line"); assert(lines[1]:find("boom", 1, true), lines[1])
	-- the command raises: one line, the tram laid
	d, fapi, newState, run, lines = scriptWith(world({ params = { rtr_tram = 3, rtr_side = 1 } }))
	local realMake = fapi.cmd.makeWorldBuildProposalCmd
	fapi.cmd.makeWorldBuildProposalCmd = function(p, ...)
		if p.replace then error("std::exception") end
		return realMake(p, ...)
	end
	run(d.handleEvent, {}, newState(), "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 1, "the tram"); eq(#lines, 1, "one line"); assert(lines[1]:find("not sent", 1, true), lines[1])
	-- sent, and the answer is no: one line, the tram noted for the next update
	d, fapi, newState, run, lines = scriptWith(world({ params = { rtr_tram = 3, rtr_side = 1 } }))
	st = newState()
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	run(fapi.sent[1].cb, { resultProposalData = { errorState = { critical = true, messages = { "Collision" } } } }, false)
	eq(#lines, 1, "one line"); assert(lines[1]:find("refused", 1, true) and lines[1]:find("Collision", 1, true), lines[1])
	eq(st.s.approach_tram_found[1].construction, 100, "the tram noted")
	run(d.update, {}, st, 1)
	eq(fapi.sent[#fapi.sent].cmd.name, tram.EVENT_NAME, "and its event sent")
end)

test("placed mark script: the mark's Proposal is sent without makeProposalData, which takes only a SimpleProposal", function()
	-- E-20261208-rtr130b: makeProposalData raised on the Proposal of
	-- createProposalReplaceConstruction and every mark was taken as refused
	local wq = world({ params = { rtr_tram = 3, rtr_side = 1 } })
	wq.listed = {} -- (no load scan: the tram's update below is not a first one)
	local d, fapi, newState, run, lines = scriptWith(wq)
	local asked, real = {}, fapi.engine.util.proposal.makeProposalData
	fapi.engine.util.proposal.makeProposalData = function(p, ...)
		asked[#asked + 1] = p
		return real(p, ...)
	end
	-- the stand-in raises as the engine did
	local okR, errR = pcall(real, fapi.engine.util.proposal.createProposalReplaceConstruction(100, { rtr_placed = 1 }), nil)
	assert(not okR and tostring(errR):find("SimpleProposal expected, got Proposal", 1, true), tostring(errR))
	local st = newState()
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#asked, 0, "the mark not asked first")
	eq(#fapi.sent, 1, "the mark sent"); eq(fapi.sent[1].cmd.proposal.replace, 100, "the replacement")
	eq(fapi.sent[1].cmd.proposal.params.rtr_placed, 1, "with the mark"); eq(fapi.sent[1].cmd.player, false, "not the player's")
	eq(#lines, 0, "no \"refuses\" line")
	-- refused in the command's answer instead: one line, the tram noted
	run(fapi.sent[1].cb, { resultProposalData = { errorState = { critical = true, messages = { "Collision" } } } }, false)
	eq(#lines, 1, "one line"); assert(lines[1]:find("refused", 1, true) and lines[1]:find("Collision", 1, true), lines[1])
	eq(st.s.approach_tram_found[1].construction, 100, "the tram noted")
	-- the tram lay-again still asks first, with its SimpleProposal
	run(d.update, {}, st, 1)
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, tram.EVENT_NAME, fapi.sent[#fapi.sent].cmd.param)
	assert(#asked >= 1, "the tram's way asked")
	eq(fapi.sent[#fapi.sent].cmd.kind, "build", "the tram laid"); eq(fapi.sent[#fapi.sent].cmd.proposal.replace, nil, "not a replacement")
	eq(#lines, 1, "still one line")
end)

-- A save begun before 1.3.0 keeps its two subscriptions, so the engine
-- never gave rtr_placed_mark to the script
test("load: a save's old subscriptions are renewed once per Lua state, rtr_placed_mark with them", function()
	local d, fapi, newState, run, lines = scriptWith(world())
	local st = newState()
	st.subs = { "onPostBuildProposal", tram.EVENT_NAME }
	local cleared = 0
	local realClear = st.subscribeToNoEvents
	st.subscribeToNoEvents = function(self) cleared = cleared + 1; return realClear(self) end
	run(d.update, {}, st, 1)
	eq(cleared, 1, "cleared once")
	eq(listOf(st.subs), listOf({ "onPostBuildProposal", tram.EVENT_NAME, placed.EVENT_NAME }), "each once, the mark's too")
	run(d.update, {}, st, 1); run(d.update, {}, st, 1)
	eq(cleared, 1, "not again in the same Lua state"); eq(#st.subs, 3, "still three")
	-- the next load (a new Lua state of the script, the same save state)
	d, fapi, newState, run, lines = scriptWith(world())
	run(d.update, {}, st, 1)
	eq(cleared, 2, "renewed again"); eq(#st.subs, 3, "three, none twice")
	eq(#lines, 0, "quiet")
	-- the mark event now reaches handleEvent's branch
	st.inHandle = true
	d, fapi, newState, run, lines = scriptWith(world({ params = { rtr_tram = 1 } }))
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 100 })
	eq(#fapi.sent, 1, "the mark's replacement")
end)

test("load: a clear that raises with subscriptions there is one line and no second subscribe; with none, subscribed", function()
	local d, fapi, newState, run, lines = scriptWith(world())
	local st = newState()
	st.subs = { "onPostBuildProposal" }
	st.subscribeToNoEvents = function() error("not here") end
	run(d.update, {}, st, 1); run(d.update, {}, st, 1)
	eq(listOf(st.subs), "{onPostBuildProposal}", "left as it was")
	eq(#lines, 1, "one line"); assert(lines[1]:find("not renewed", 1, true), lines[1])
	-- none there: the clear's failure does not matter
	d, fapi, newState, run, lines = scriptWith(world())
	st = newState()
	st.subscribeToNoEvents = function() error("not here") end
	run(d.update, {}, st, 1)
	eq(#st.subs, 3, "subscribed"); eq(#lines, 0, "quiet")
	-- hasEventSubscriptions raising too: left, one line
	d, fapi, newState, run, lines = scriptWith(world())
	st = newState()
	st.subscribeToNoEvents = function() error("not here") end
	st.hasEventSubscriptions = function() error("nor this") end
	run(d.update, {}, st, 1)
	eq(st.subs, nil, "not subscribed"); eq(#lines, 1, "one line")
	-- a subscribe that raises: one line, the partial set cleared, tried again
	d, fapi, newState, run, lines = scriptWith(world())
	st = newState()
	local fail = true
	local realSub = st.subscribeToEvent
	st.subscribeToEvent = function(self, name)
		if fail and name == placed.EVENT_NAME then error("boom") end
		return realSub(self, name)
	end
	run(d.update, {}, st, 1); run(d.update, {}, st, 1)
	eq(st.subs, nil, "the partial set cleared"); eq(#lines, 1, "logged once")
	fail = false
	run(d.update, {}, st, 1)
	eq(#st.subs, 3, "all three next time")
	-- no state: nothing raises
	d, fapi, newState, run, lines = scriptWith(world({ params = { rtr_tram = 1 } }))
	run(d.update, {}, nil, 1)
	eq(#fapi.sent, 0, "nothing sent without a state")
end)

-- n unmarked ramps side by side (ids 200..), each its own place
local function rampsWorld(n, params)
	local w = world()
	w.constructions = {}
	for i = 1, n do
		w.constructions[199 + i] = { fileName = "road_tunnel_ramp/ramp.con", params = deep(params or { rtr_tram = 1 }),
			transf = { 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 1000 + 100 * i, 2000, 50, 1 }, frozenEdges = {} }
	end
	return w
end
local function markIds(sent, from)
	local out = {}
	for k = from or 1, #sent do
		local c = sent[k].cmd
		if c.kind == "event" and c.name == placed.EVENT_NAME then out[#out + 1] = c.param.construction end
	end
	return out
end

test("load: twelve ramps without the mark all reach the mark's replacement, none dropped past the list's room", function()
	local w = rampsWorld(12)
	local d, fapi, newState, run, lines = scriptWith(w)
	local st = newState()
	-- the list already full from builds: the scan waits for room
	local q = {}
	for i = 1, placed.QUEUE_MAX do q[i] = { construction = 900 + i } end
	st.s[placed.QUEUE_KEY] = q
	-- (every write seen: sendFound empties the list within the same update)
	local most, realSet = 0, st.set
	st.set = function(self, v)
		local n = type(v[placed.QUEUE_KEY]) == "table" and #v[placed.QUEUE_KEY] or 0
		if n > most then most = n end
		return realSet(self, v)
	end
	for _ = 1, 30 do run(d.update, {}, st, 1) end
	local got = markIds(fapi.sent)
	local mine, seen = {}, {}
	for _, id in ipairs(got) do
		if id >= 200 and id < 900 then
			assert(not seen[id], "sent twice: " .. id)
			seen[id] = true; mine[#mine + 1] = id
		end
	end
	eq(#mine, 12, "every ramp sent once")
	eq(mine[1], 200, "in id order"); eq(mine[12], 211, "the last")
	local builds = 0
	for _, id in ipairs(got) do if id > 900 then builds = builds + 1 end end
	eq(builds, placed.QUEUE_MAX, "the builds' marks still sent")
	assert(most > 0 and most <= placed.QUEUE_MAX, "the list never past its room: " .. most)
	eq(st.s.placed_backlog, nil, "nothing left to go"); eq(st.s.placed_scan, 1, "the scan noted in the state")
	eq(#lines, 1, "one line on load"); assert(lines[1]:find("on load, 12 without the mark", 1, true), lines[1])
	-- each event reaches the replacement
	local before = #fapi.sent
	st.inHandle = true
	for _, id in ipairs(mine) do run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = id }) end
	st.inHandle = false
	local replaced = {}
	for k = before + 1, #fapi.sent do
		local p = fapi.sent[k].cmd.proposal
		if p and p.replace then replaced[#replaced + 1] = p.replace; eq(p.params.rtr_placed, 1, "with the mark") end
	end
	eq(#replaced, 12, "twelve replacements"); eq(fapi.sent[before + 1].cmd.player, false, "not the player's")
	-- one per update: the first update sends one only
	d, fapi, newState, run, lines = scriptWith(rampsWorld(12))
	st = newState()
	run(d.update, {}, st, 1)
	eq(#markIds(fapi.sent), 1, "one in the first update")
end)

test("load: no mark sent for marked, other mods', kept-approach, empty-params, tried or already listed ones", function()
	local w = rampsWorld(7)
	local c = w.constructions
	c[200].params = { rtr_tram = 1, rtr_placed = 1 }                       -- marked
	c[201].fileName = "station/rail/x.con"                                  -- another mod's / the game's
	c[202].params = { rtr_tram = 3, rtr_approach_hand_over = 0 }            -- kept approach
	c[203].params = {}                                                      -- empty params
	c[204].fileName = "road_tunnel_ramp/median.con"                         -- a median: sent
	c[204].params = { rtr_street = 2, rtr_tram = 1 }
	-- 205: tried before (a mark that failed), 206: in the list already
	local d, fapi, newState, run, lines = scriptWith(w)
	local st = newState()
	placed.noteTried(st.s, 205, tram.constructionInfo(fapi, 205))
	st.s[placed.QUEUE_KEY] = { { construction = 206 } }
	for _ = 1, 10 do run(d.update, {}, st, 1) end
	eq(listOf(markIds(fapi.sent)), "{206,204}", "the listed one once, then the median")
	eq(#lines, 1, "one line"); assert(lines[1]:find("1 without the mark", 1, true) and lines[1]:find("(1 not again", 1, true), lines[1])
	-- the next load: the scan is not done again (the state has it), quiet
	d, fapi, newState, run, lines = scriptWith(w)
	c[204].params.rtr_placed = 1; c[206].params.rtr_placed = 1
	for _ = 1, 5 do run(d.update, {}, st, 1) end
	eq(#markIds(fapi.sent), 0, "nothing sent again"); eq(#lines, 0, "quiet")
	-- a scan that runs again (a later version's) still leaves the tried one
	st.s.placed_scan = nil
	d, fapi, newState, run, lines = scriptWith(w)
	for _ = 1, 5 do run(d.update, {}, st, 1) end
	eq(#markIds(fapi.sent), 0, "the tried one not sent"); eq(#lines, 1, "counted")
	assert(lines[1]:find("0 without the mark", 1, true) and lines[1]:find("(1 not again", 1, true), lines[1])
	-- nothing to do: quiet
	d, fapi, newState, run, lines = scriptWith(world())
	run(d.update, {}, newState(), 1)
	eq(#fapi.sent, 0, "nothing"); eq(#lines, 0, "quiet")
	-- marked between the scan and its turn: dropped quietly
	w = rampsWorld(3)
	d, fapi, newState, run, lines = scriptWith(w)
	st = newState()
	run(d.update, {}, st, 1)
	w.constructions[201].params.rtr_placed = 1
	w.constructions[202] = nil
	for _ = 1, 5 do run(d.update, {}, st, 1) end
	eq(listOf(markIds(fapi.sent)), "{200}", "only the one still without it")
	eq(#lines, 1, "the load line only")
end)

-- update runs in several Lua states (one per worker thread), each with its
-- own locals, all on the one state of the save
test("load: two Lua states of update on one save state: the scan once, each ramp sent once, three subscriptions", function()
	local w = rampsWorld(5)
	local d1, f1, newState, run1, lines1 = scriptWith(w)
	local d2, f2, _, run2, lines2 = scriptWith(w)
	local st = newState()
	st.subs = { "onPostBuildProposal", tram.EVENT_NAME }
	for _ = 1, 10 do run1(d1.update, {}, st, 1); run2(d2.update, {}, st, 1) end
	eq(listOf(st.subs), listOf({ "onPostBuildProposal", tram.EVENT_NAME, placed.EVENT_NAME }), "three, none twice")
	local all, seen = {}, {}
	for _, id in ipairs(markIds(f1.sent)) do all[#all + 1] = id end
	for _, id in ipairs(markIds(f2.sent)) do all[#all + 1] = id end
	for _, id in ipairs(all) do assert(not seen[id], "sent twice: " .. id); seen[id] = true end
	eq(#all, 5, "each of the five once")
	eq(#lines1 + #lines2, 1, "one load line between them")
end)

test("load: a mark the scan sent that did not stay is not sent at a later scan; no scan without the renewed set or a state", function()
	local w = rampsWorld(1)
	local d, fapi, newState, run, lines = scriptWith(w)
	local st = newState()
	run(d.update, {}, st, 1)
	eq(listOf(markIds(fapi.sent)), "{200}", "sent")
	-- the replacement sent, its answer never came (the mark did not stay)
	st.inHandle = true
	run(d.handleEvent, {}, st, "", tram.EVENT_ID, placed.EVENT_NAME, { construction = 200 })
	st.inHandle = false
	assert(placed.tried(st.s, 200, tram.constructionInfo(fapi, 200)), "tried noted")
	st.s.placed_scan = nil
	d, fapi, newState, run, lines = scriptWith(w)
	for _ = 1, 3 do run(d.update, {}, st, 1) end
	eq(#markIds(fapi.sent), 0, "not again"); assert(lines[1]:find("(1 not again", 1, true), tostring(lines[1]))
	-- the old set left as it was (the clear raised): no scan, nothing sent
	d, fapi, newState, run, lines = scriptWith(rampsWorld(2))
	st = newState()
	st.subs = { "onPostBuildProposal" }
	st.subscribeToNoEvents = function() error("not here") end
	for _ = 1, 3 do run(d.update, {}, st, 1) end
	eq(#markIds(fapi.sent), 0, "no mark sent unread"); eq(st.s.placed_scan, nil, "not scanned")
	eq(#lines, 1, "the not-renewed line only")
	-- no state: nothing raises, nothing sent
	d, fapi, newState, run, lines = scriptWith(rampsWorld(2))
	run(d.update, {}, nil, 1)
	eq(#fapi.sent, 0, "nothing"); eq(#lines, 0, "quiet")
	-- a backlog that is not a list, an id that is not a number: dropped quietly
	d, fapi, newState, run, lines = scriptWith(rampsWorld(2))
	st = newState()
	st.s.placed_scan = 1
	st.s.placed_backlog = "x"
	run(d.update, {}, st, 1)
	st.s.placed_backlog = { "y", 201 }
	for _ = 1, 3 do run(d.update, {}, st, 1) end
	eq(listOf(markIds(fapi.sent)), "{201}", "the number only"); eq(#lines, 0, "quiet")
end)

test("load: a scan that raises half-way is one line in its Lua state, not one per update; a slow one says how long", function()
	local d, fapi, newState, run, lines = scriptWith(rampsWorld(2))
	local st = newState()
	local realTried = placed.tried
	placed.tried = function() error("half-way") end
	local ok, err = pcall(function() for _ = 1, 4 do run(d.update, {}, st, 1) end end)
	placed.tried = realTried
	assert(ok, tostring(err))
	eq(#lines, 1, "one line"); assert(lines[1]:find("on load: ", 1, true) and lines[1]:find("half-way", 1, true), lines[1])
	eq(st.s.placed_scan, nil, "not noted as done")
	-- a scan of two seconds or more: one line with the count and the time
	d, fapi, newState, run, lines = scriptWith(rampsWorld(2))
	local realTime, t = os.time, 100
	os.time = function() t = t + 3; return t end
	ok, err = pcall(run, d.update, {}, newState(), 1)
	os.time = realTime
	assert(ok, tostring(err))
	eq(#lines, 2, "the time and the load line")
	assert(lines[1]:find("2 constructions looked at in 3 s", 1, true), lines[1])
end)

test("load: an engine that does not list constructions is one line, the rest as before", function()
	for _, how in ipairs({ "missing", "raises" }) do
		local w = world({ params = { rtr_tram = 3, rtr_side = 1 } })
		local d, fapi, newState, run, lines = scriptWith(w)
		if how == "missing" then fapi.engine.forEachEntityWithComponent = nil
		else fapi.engine.forEachEntityWithComponent = function() error("only in the GUI") end end
		local st = newState()
		run(d.update, {}, st, 1); run(d.update, {}, st, 1)
		eq(#lines, 1, how .. ": one line"); assert(lines[1]:find("do not list", 1, true), lines[1])
		if how == "raises" then assert(lines[1]:find("only in the GUI", 1, true), lines[1]) end
		eq(#st.subs, 3, how .. ": subscribed")
		eq(#fapi.sent, 0, how .. ": nothing sent")
		-- a build still gets its mark
		st.inHandle = true
		run(d.handleEvent, {}, st, "", "", "onPostBuildProposal", builtEvent(100))
		st.inHandle = false
		run(d.update, {}, st, 1)
		eq(listOf(markIds(fapi.sent)), "{100}", how .. ": the build's mark")
		eq(st.s.placed_scan, nil, how .. ": the scan not noted as done")
	end
	-- the next load lists them: the scan goes then
	local w = rampsWorld(1)
	local d, fapi, newState, run, lines = scriptWith(w)
	fapi.engine.forEachEntityWithComponent = nil
	local st = newState()
	run(d.update, {}, st, 1)
	d, fapi, newState, run, lines = scriptWith(w)
	run(d.update, {}, st, 1)
	eq(listOf(markIds(fapi.sent)), "{200}", "sent at the next load")
end)

-- The e2e scripts, with their placeholders filled, against the stand-in.
local function e2eChunk(name, subs)
	local f = assert(io.open(root .. "/tools/e2e/" .. name, "r"))
	local src = f:read("*a"); f:close()
	for k, v in pairs(subs) do
		local n
		src, n = src:gsub(k, v)
		assert(n > 0, name .. ": no " .. k)
	end
	return assert(loadstring(src, name))
end

test("approach tram e2e scripts: the reader gives the lanes, the sender asks (dry) or sends the same proposal", function()
	local oldApi = api
	api = fakeApi(world())
	local ok, out = pcall(e2eChunk("approach_lanes.lua", { __EDGES__ = "10, 11, 999", __CONSTRUCTION__ = "100" }))
	local okD, dry = pcall(e2eChunk("approach_tram_send.lua", { __CONSTRUCTION__ = "100", __DRY__ = "1" }))
	local sentDry = #api.sent
	local okS, sent = pcall(e2eChunk("approach_tram_send.lua", { __CONSTRUCTION__ = "100", __DRY__ = "0" }))
	local fapi = api
	api = oldApi
	assert(ok, tostring(out)); assert(okD, tostring(dry)); assert(okS, tostring(sent))
	eq(out.frameRead, true, "frame read")
	local e = out.edges[1]
	eq(e.edge, 10, "edge 10"); eq(e.runsIntoTunnel, true, "runs in")
	assert(same(e.trackLanes, { 2, 3 }), "track on both: " .. listOf(e.trackLanes))
	eq(e.lanes[2].forward, false, "forward read"); eq(e.lanes[2].offset, -0.5, "offset read")
	assert(math.abs(e.node0Local.x + 20) < 1e-6, "node0 local x")
	assert(out.edges[3].why, "a missing edge says why")
	eq(dry.stage, 'dry run: the engine takes "replace"', "dry"); eq(sentDry, 0, "dry sends nothing")
	eq(dry.approaches[1].edge, 10, "approach found"); assert(same(dry.approaches[1].strip, { 2 }), "lane 2")
	eq(sent.stage, "sent", "sent"); eq(#fapi.sent, 1, "one build")
	assert(same(fapi.sent[1].cmd.proposal.streetProposal.edgesToRemove, { 10 }), "edge 10")
	local oldPrint = print
	print = function() end
	fapi.sent[1].cb({}, true)
	print = oldPrint
	eq(tram.lastManual.answer, "built", "answer kept for the next eval")
end)

test("approach tram e2e steps script: every way's steps, the first that raised, and the verdicts; nothing sent", function()
	local oldApi = api
	api = fakeApi(world())
	-- the engine refuses the lanes written mode by mode only (a guess at TC7)
	api.engine.util.proposal.makeProposalData = function(p)
		for _, seg in ipairs(p.streetProposal.edgesToAdd) do
			if seg.playerOwned or seg.whole then error("std::exception") end
		end
		return { errorState = { critical = false, messages = {} } }
	end
	local ok, out = pcall(e2eChunk("approach_tram_steps.lua", { __CONSTRUCTION__ = "100", __WAY__ = '"all"' }))
	local okOne, one = pcall(e2eChunk("approach_tram_steps.lua", { __CONSTRUCTION__ = "100", __WAY__ = '"fields"' }))
	local okBad, bad = pcall(e2eChunk("approach_tram_steps.lua", { __CONSTRUCTION__ = "100", __WAY__ = '"x"' }))
	local fapi = api
	api = oldApi
	assert(okOne, tostring(one)); eq(#one.ways, 1, "one way asked"); eq(one.ways[1].way, "fields", "that one")
	assert(okBad, tostring(bad)); assert(bad.stage:find("no way named", 1, true), bad.stage)
	assert(ok, tostring(out))
	eq(#out.ways, 12, "twelve ways"); eq(#fapi.sent, 0, "nothing sent")
	local by = {}
	for _, r in ipairs(out.ways) do by[r.way] = r end
	for _, name in ipairs({ "replace", "replace-noconfigs", "replace-same", "fields", "fields-plain", "fields-template", "fields-objects", "try-whole-lists" }) do
		eq(by[name].failedAt, nil, name .. ": every step done (" .. tostring(by[name].error) .. ")")
		eq(by[name]["makeProposalData(context)"].critical, false, name .. " taken")
		eq(by[name]["makeProposalData(nil)"].critical, false, name .. " taken without the context")
		eq(by[name]["makeWorldBuildProposalCmd (not sent)"], "made", name .. ": command made")
		eq(by[name].held.add, 1, name .. ": the proposal holds the new edge"); eq(by[name].held.remove, 1, name .. ": and the old")
	end
	eq(by["replace"].held.configsAdd, 2, "replace: its two nodes' set-ups"); eq(by["replace"].held.configsRemove, 2, "and their old ones")
	eq(by["replace"].replaceConfigs.add, 2, "replaceSegment's set-ups read")
	eq(by["replace"].replaceConfigs.withTram, 1, "the set-ups' connections with a tram counted")
	eq(by["replace-noconfigs"].held.configsAdd, 0, "noconfigs: no set-ups sent")
	eq(by["fields"].held.configsAdd, 0, "fields: no set-ups")
	eq(by["fields-template"].template, COPY_F, "template named"); eq(by["fields"].look, COPY_F, "the edge's look")
	eq(by["replace"].lanesBack[2].modes, "CAR BUS TRUCK", "lane 2 read back without track")
	assert(by["replace"].lanesBack[3].modes:find("TRAM", 1, true), "lane 3 keeps it")
	assert(by["fields-owned"]["makeProposalData(context)"].raised:find("std::exception", 1, true), "owned: raised")
	-- try.lua's element-by-element lists: lost, an empty proposal the engine takes
	eq(by["try"].held.add, 0, "try: the element written is lost"); eq(by["try"]["makeProposalData(nil)"].critical, false, "an empty proposal is taken")
	assert(by["whole-same"]["makeProposalData(nil)"].raised, "whole: raised (TC8)")
	assert(by["whole-same"]["makeProposalData(context)"].raised, "whole: raised with the context too")
	eq(by["whole-element-lists"].held.add, 0, "whole, element lists: empty")
end)

test("placed e2e script: the mark and the descent's start joined to the approach, read only", function()
	local oldApi = api
	api = fakeApi(world())
	local ok, out = pcall(e2eChunk("placed_read.lua", { __CONSTRUCTION__ = "100" }))
	local okU, unmarked
	api.world.constructions[100].params = { rtr_tram = 3 }
	okU, unmarked = pcall(e2eChunk("placed_read.lua", { __CONSTRUCTION__ = "100" }))
	local okM, missing = pcall(e2eChunk("placed_read.lua", { __CONSTRUCTION__ = "999" }))
	local fapi = api
	api = oldApi
	assert(ok, tostring(out)); assert(okU, tostring(unmarked)); assert(okM, tostring(missing))
	eq(out.marked, true, "marked"); eq(out.rtr_tram, 3, "tram read"); eq(out.frameRead, true, "frame")
	eq(out.frozenEdges, 1, "one frozen edge")
	eq(#out.starts, 1, "one start"); eq(out.starts[1].node, 2, "node 2"); eq(out.starts[1].joined, 10, "joined to edge 10")
	eq(#out.starts[1].edges, 2, "two edges there")
	eq(unmarked.marked, false, "unmarked"); eq(unmarked.rtr_placed, nil, "no key")
	assert(missing.why, "a missing construction says why")
	eq(#fapi.sent, 0, "nothing sent")
	-- the approach gone: not joined
	api = fakeApi(world()); api.world.edges[10] = nil
	local okG, gone = pcall(e2eChunk("placed_read.lua", { __CONSTRUCTION__ = "100" }))
	api = oldApi
	assert(okG, tostring(gone)); eq(gone.starts[1].joined, nil, "not joined")
	eq(out.paramsFrom, "params", "no params_native: params"); eq(out.params_rtr_placed, 1, "params' own value")
	-- params_native first, as the mod reads it; params' values beside
	api = fakeApi(world({ params = { rtr_tram = 3, rtr_placed_street = 3 } }))
	api.world.constructions[100].params_native = { rtr_tram = 4, rtr_placed = 1, rtr_placed_street = 8 }
	local okN, native = pcall(e2eChunk("placed_read.lua", { __CONSTRUCTION__ = "100" }))
	api = oldApi
	assert(okN, tostring(native))
	eq(native.paramsFrom, "params_native", "from params_native"); eq(native.marked, true, "marked as the mod reads it")
	eq(native.rtr_tram, 4, "params_native's tram"); eq(native.params_rtr_tram, 3, "params' tram beside")
	eq(native.params_rtr_placed, nil, "params' mark missing shows")
	-- the median's centre on record, both ways
	eq(native.rtr_placed_street, 8, "params_native's centre on record")
	eq(native.params_rtr_placed_street, 3, "params' centre on record beside")
	eq(out.rtr_placed_street, nil, "no record: none")
	-- an empty params_native: params, as the mod
	api = fakeApi(world()); api.world.constructions[100].params_native = {}
	local okE, empty = pcall(e2eChunk("placed_read.lua", { __CONSTRUCTION__ = "100" }))
	api = oldApi
	assert(okE, tostring(empty)); eq(empty.paramsFrom, "params", "empty native: params"); eq(empty.marked, true, "marked")
end)

test("placed scan e2e script: every construction of the mod with its mark and need, as placed_mark.needs, read only", function()
	local w = rampsWorld(5)
	local c = w.constructions
	c[200].params = { rtr_tram = 1, rtr_placed = 1 }
	c[201].fileName = "station/rail/x.con"
	c[202].params = { rtr_tram = 3, rtr_approach_hand_over = 0 }
	c[203].params = {}
	c[204].fileName = "road_tunnel_ramp/median.con"; c[204].params = { rtr_street = 2 }
	c[205] = deep(c[200]); c[205].params = { rtr_tram = 1 }; c[205].params_native = { rtr_tram = 1, rtr_placed = 1 }
	local oldApi = api
	api = fakeApi(w)
	local ok, out = pcall(e2eChunk("placed_scan.lua", {}))
	local fapi = api
	api = oldApi
	assert(ok, tostring(out))
	eq(out.listed, true, "listed"); eq(out.count, 5, "the mod's five, not the station")
	eq(out.needing, 1, "one needs it"); eq(out.marked, 2, "two marked")
	local by = {}
	for _, it in ipairs(out.items) do by[it.construction] = it end
	eq(by[201], nil, "the station left out")
	for _, id in ipairs({ 200, 202, 203, 204, 205 }) do
		local info = tram.constructionInfo(fapi, id)
		eq(by[id].needs, placed.needs(info.fileName, info.params) and true or false, id .. ": as the mod decides")
	end
	eq(by[204].kind, "median", "kind"); eq(by[205].paramsFrom, "params_native", "params_native first")
	eq(by[202].why, "the approach is kept in the construction", "why")
	eq(#fapi.sent, 0, "nothing sent")
	-- an engine that does not list: said so
	api = fakeApi(w); api.engine.forEachEntityWithComponent = nil
	local okN, none = pcall(e2eChunk("placed_scan.lua", {}))
	api = oldApi
	assert(okN, tostring(none)); eq(none.listed, false, "not listed"); assert(none.why, "why")
end)
