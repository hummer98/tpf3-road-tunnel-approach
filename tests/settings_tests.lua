-- The settings panel in a placed approach's window (2026-12-12; the user:
-- 「この「設定」のUIに決定ボタンがないのが他のUIたちと違ってびっくりする
-- ので、変更を決定するボタン（確定）を付けたいです。それに合わせて適当な
-- 置き換え費用を請求してもいいかな」, and for the tunnel 「ここで設定を押し
-- たらトンネル種別を変更できたほうがいいと思うのですが」).
-- road_tunnel_ramp/tunnel_type.lua, road_tunnel_ramp/settings_panel.lua and
-- gui/rtr_settings.script.lua (the last in an env of stubs: the engine's
-- React and api are not here, so what is checked is what the script asks of
-- them, not what the game draws).
local test, eq, near, root, d = ...
local rampGeo, medianGeo, medianCap = d.rampGeo, d.medianGeo, d.medianCap
local script, medianScript, defaultCap, defaultParams = d.script, d.medianScript, d.defaultCap, d.defaultParams

local tunnel = require "road_tunnel_ramp::/road_tunnel_ramp/tunnel_type.lua"
local panel = require "road_tunnel_ramp::/road_tunnel_ramp/settings_panel.lua"

local ROCK = "::/infrastructure/tunnel/tunnel_a_car.tunnel"
local CONCRETE = "::/infrastructure/tunnel/tunnel_b_car.tunnel"

local function numbersOf(list)
	local out = {}
	for _, t in ipairs(list) do out[#out + 1] = t.number end
	return table.concat(out, ",")
end

------------------------------------------------------------------------
-- tunnel_type.lua
------------------------------------------------------------------------
test("tunnel type: rock from 1900 (the initial setting), concrete from 1970, the base's two car tunnels", function()
	eq(tunnel.KEY, "rtr_tunnel")
	eq(tunnel.TUNNELS[1].ref, ROCK); eq(tunnel.TUNNELS[1].yearFrom, 1900)
	eq(tunnel.TUNNELS[2].ref, CONCRETE); eq(tunnel.TUNNELS[2].yearFrom, 1970)
	eq(tunnel.numberOf({ rtr_tunnel = 2 }), 2)
	eq(tunnel.numberOf({ rtr_tunnel = "2" }), 2, "a string number")
	for _, p in ipairs({ {}, { rtr_tunnel = 3 }, { rtr_tunnel = 0 }, { rtr_tunnel = "x" }, { rtr_tunnel = 0 / 0 }, { rtr_tunnel = true } }) do
		eq(tunnel.numberOf(p), 1, "missing or junk: rock")
	end
	eq(tunnel.numberOf(nil), 1, "nil")
	eq(tunnel.numberOf("x"), 1, "not a table")
end)

test("tunnel type: a missing key keeps the con's own tunnel; a set key gives its resource", function()
	eq(tunnel.refOf({}, "con's"), "con's", "missing: the cap's")
	eq(tunnel.refOf(nil, "con's"), "con's", "nil")
	eq(tunnel.refOf({ rtr_tunnel = 2 }, "con's"), CONCRETE)
	eq(tunnel.refOf({ rtr_tunnel = 1 }, "con's"), ROCK)
	eq(tunnel.refOf({ rtr_tunnel = 9 }, "con's"), ROCK, "junk: rock")
end)

test("tunnel type: no concrete before 1970; the one built stays on offer", function()
	eq(numbersOf(tunnel.available(1900)), "1")
	eq(numbersOf(tunnel.available(1969)), "1", "1969: rock only")
	eq(numbersOf(tunnel.available(1970)), "1,2", "1970: both")
	eq(numbersOf(tunnel.available(nil)), "1", "no year: 1900")
	eq(numbersOf(tunnel.available("junk")), "1", "junk year: 1900")
	eq(numbersOf(tunnel.available(1950, 2)), "1,2", "built concrete stays")
end)

test("tunnel type: the ramp's and the median's tunnel edges follow rtr_tunnel; missing is the con's", function()
	local cap = defaultCap()
	local function tunnelRefs(r)
		local seen, n = {}, 0
		for _, e in ipairs(r.edgeLists) do
			if e.edgeType == "TUNNEL" then seen[e.edgeTypeName] = true; n = n + 1 end
		end
		assert(n > 0, "tunnel edges")
		local out = {}
		for k in pairs(seen) do out[#out + 1] = k end
		table.sort(out)
		return table.concat(out, ",")
	end
	eq(tunnelRefs(script.updateFn(cap, defaultParams())), cap.tunnelRef, "ramp missing")
	eq(tunnelRefs(script.updateFn(cap, defaultParams({ rtr_tunnel = 2 }))), CONCRETE, "ramp concrete")
	eq(tunnelRefs(script.updateFn(cap, defaultParams({ rtr_tunnel = 1 }))), ROCK, "ramp rock")
	eq(tunnelRefs(medianScript.updateFn(medianCap, defaultParams())), medianCap.tunnelRef, "median missing")
	eq(tunnelRefs(medianScript.updateFn(medianCap, defaultParams({ rtr_tunnel = 2 }))), CONCRETE, "median concrete")
end)

test("tunnel type: the concrete tunnel moves nothing but the tunnel edges' type", function()
	local cap = defaultCap()
	local a = script.updateFn(cap, defaultParams({ rtr_tunnel = 1 }))
	local b = script.updateFn(cap, defaultParams({ rtr_tunnel = 2 }))
	eq(a.cost, b.cost, "cost")
	eq(#a.edgeLists, #b.edgeLists, "edges")
	for i, e in ipairs(a.edgeLists) do
		local f = b.edgeLists[i]
		for j = 1, #e.edges do
			for k = 1, 3 do eq(e.edges[j][1][k], f.edges[j][1][k], "edge " .. i .. " point " .. j) end
		end
	end
end)

------------------------------------------------------------------------
-- settings_panel.lua: price, charge, refusals
------------------------------------------------------------------------
test("panel price: the spec's price is the build's cost (ramp and median, many params)", function()
	local cap = defaultCap()
	local n = 0
	for _, street in ipairs({ 1, 3, 7, 8 }) do
		for _, count in ipairs({ 1, 2, 3 }) do
			for _, extra in ipairs({ {}, { constructOpt78 = 25 }, { rtr_runout = 100 }, { rtr_approach = 60 }, { rtr_tram = 2 }, { rtr_tunnel = 2 } }) do
				local p = defaultParams({ rtr_street = street, rtr_count = count })
				for k, v in pairs(extra) do p[k] = v end
				eq(panel.costOf("ramp", p), script.updateFn(cap, p).cost, "ramp street " .. street .. " count " .. count)
				n = n + 1
			end
		end
	end
	for _, street in ipairs({ 1, 2, 3, 8 }) do
		for _, extra in ipairs({ {}, { constructOpt78 = 25 }, { rtr_runout = 100 }, { rtr_tram = 3 } }) do
			local p = defaultParams({ rtr_street = street })
			for k, v in pairs(extra) do p[k] = v end
			eq(panel.costOf("median", p), medianScript.updateFn(medianCap, p).cost, "median street " .. street)
			n = n + 1
		end
	end
	assert(n > 70)
	eq(panel.costOf("ramp", nil), nil, "nil params")
	eq(panel.costOf("other", {}), nil, "not ours")
	assert(panel.costOf("ramp", {}), "empty params: the menu's initial settings")
end)

test("panel charge: nothing without a change; the difference floored at 0, plus 10% of the old price", function()
	eq(panel.FEE_SHARE, 0.1)
	local t, diff, fee = panel.charge(100000, 130000, {})
	eq(t, 0, "no change: nothing"); eq(diff, 0); eq(fee, 0)
	eq((panel.charge(100000, 130000, nil)), 0, "nil changed: nothing")
	t, diff, fee = panel.charge(100000, 130000, { rtr_street = 7 })
	eq(diff, 30000, "dearer: the difference"); eq(fee, 10000, "fee 10%"); eq(t, 40000)
	t, diff, fee = panel.charge(100000, 60000, { rtr_street = 1 })
	eq(diff, 0, "cheaper: nothing back"); eq(fee, 10000); eq(t, 10000, "the fee only")
	t, diff, fee = panel.charge(100000, 100000, { rtr_tunnel = 2 })
	eq(t, 10000, "same price (the tunnel): the fee only")
	t, diff, fee = panel.charge(nil, 130000, { rtr_street = 7 })
	eq(diff, 0, "old price unknown: no difference"); eq(fee, panel.FEE_FALLBACK); eq(t, panel.FEE_FALLBACK)
	t = panel.charge(100000, nil, { rtr_street = 7 })
	eq(t, 10000, "new price unknown: the fee")
	t = panel.charge("junk", 0 / 0, { rtr_street = 7 })
	eq(t, panel.FEE_FALLBACK, "junk prices")
end)

test("panel charge with the real prices: the settings do not change the price, so a change costs the fee only", function()
	-- The .con price is built from the length and the depth; street, tram,
	-- catenary and tunnel do not enter it. README and the mod.io text say
	-- so; this keeps them true.
	for _, kind in ipairs({ "ramp", "median" }) do
		local p = defaultParams({ rtr_placed = 1 })
		local old = panel.costOf(kind, p)
		assert(old and old > 0, kind)
		for _, c in ipairs({ { rtr_street = 3 }, { rtr_street = 7 }, { rtr_tram = 2 }, { rtr_tram_wire = 2 }, { rtr_tunnel = 2 } }) do
			local q = panel.paramsFor(p, c)
			eq(panel.costOf(kind, q), old, kind .. " same price")
			local t, diff, fee = panel.charge(old, panel.costOf(kind, q), c)
			eq(diff, 0); eq(t, fee); eq(fee, math.floor(old * panel.FEE_SHARE))
		end
	end
end)

test("panel book: the charge less what the engine took, never below 0; nothing on infinite money", function()
	eq(panel.toBook(40000, 0, 1e6), 40000, "the engine took nothing: all of it")
	eq(panel.toBook(40000, 25000, 1e6), 15000, "the rest")
	eq(panel.toBook(40000, 50000, 1e6), 0, "the engine took more: nothing")
	eq(panel.toBook(40000, nil, 1e6), 40000, "nil taken counts as 0")
	eq(panel.toBook(40000, -500, 1e6), 40000, "a balance that rose counts as 0")
	eq(panel.toBook(40000, 0, nil), 0, "infinite money")
	eq(panel.toBook(nil, 0, 1e6), 0, "nil charge")
end)

test("panel fields: ramp 8 streets, median 4; concrete only from 1970; others nothing", function()
	local f = panel.fields("ramp", 1969, {})
	eq(#f, 4)
	eq(f[1].key, "rtr_street"); eq(#f[1].options, 8); eq(f[1].combo, true)
	eq(f[2].key, "rtr_tram"); eq(#f[2].options, 4)
	eq(f[3].key, "rtr_tram_wire"); eq(#f[3].options, 2)
	eq(f[4].key, "rtr_tunnel"); eq(numbersOf(f[4].options), "1", "1969: no concrete")
	eq(numbersOf(panel.fields("ramp", 1970, {})[4].options), "1,2", "1970")
	eq(numbersOf(panel.fields("ramp", 1950, { rtr_tunnel = 2 })[4].options), "1,2", "built concrete stays")
	local m = panel.fields("median", 1980, nil)
	eq(m[1].label, "rtr_median_street_name"); eq(numbersOf(m[1].options), "1,2,3,8")
	eq(#panel.fields("other", 1980, {}), 0)
	eq(#panel.fields(nil, nil, nil), 0)
end)

test("panel changed / paramsFor: only the panel's keys that differ; the rest of the params kept, the input untouched", function()
	local cur = { rtr_street = 3, rtr_tram = 1, rtr_tram_wire = 1, rtr_tunnel = 1 }
	local c = panel.changed(cur, { rtr_street = 3, rtr_tram = "2", rtr_tunnel = 0 / 0, rtr_wall = 2, other = 9 })
	eq(c.rtr_street, nil, "same: no change"); eq(c.rtr_tram, 2, "a string number")
	eq(c.rtr_tunnel, nil, "nan"); eq(c.rtr_wall, nil, "not the panel's"); eq(c.other, nil)
	eq(next(panel.changed(cur, nil)), nil, "nil draft")
	eq(next(panel.changed(cur, {})), nil, "empty draft")
	eq(panel.changed(nil, { rtr_street = 7 }).rtr_street, 7, "nil current")
	local p = { rtr_street = 3, rtr_placed = 1, rtr_placed_street = 3, constructOpt56 = 120 }
	local q = panel.paramsFor(p, { rtr_street = 7 })
	eq(q.rtr_street, 7); eq(q.rtr_placed, 1, "the placed mark stays"); eq(q.rtr_placed_street, 3, "the laid centre stays")
	eq(q.constructOpt56, 120, "the length stays")
	eq(p.rtr_street, 3, "input untouched")
	eq(next(panel.paramsFor(nil, nil)), nil, "nil")
end)

test("panel currentOf: the build's reading of the keys (defaults and clamps); nil and empty read as the menu's initial", function()
	local c = panel.currentOf("ramp", nil)
	eq(c.rtr_street, 3); eq(c.rtr_tram, 1); eq(c.rtr_tram_wire, 1); eq(c.rtr_tunnel, 1)
	c = panel.currentOf("ramp", { rtr_street = 99, rtr_tram = "x", rtr_tunnel = 2 })
	eq(c.rtr_street, 8, "clamped"); eq(c.rtr_tram, 1, "junk: initial"); eq(c.rtr_tunnel, 2)
	eq(panel.currentOf("median", { rtr_street = 8 }).rtr_street, 8)
end)

test("panel evaluate: no change, a change, nil and empty params and draft", function()
	local p = defaultParams()
	local e = panel.evaluate("ramp", p, 1980, nil, 1e9)
	eq(next(e.changed), nil); eq(e.total, 0); eq(e.canConfirm, false, "no change: off")
	e = panel.evaluate("ramp", p, 1980, {}, 1e9)
	eq(e.canConfirm, false, "empty draft: off")
	e = panel.evaluate("ramp", p, 1980, { rtr_street = 7 }, 1e9)
	eq(e.changed.rtr_street, 7); eq(e.params.rtr_street, 7)
	eq(e.oldCost, script.updateFn(defaultCap(), p).cost)
	eq(e.fee, math.floor(e.oldCost * 0.1)); eq(e.diff, math.max(0, e.newCost - e.oldCost)); eq(e.total, e.diff + e.fee)
	eq(e.canConfirm, true); eq(e.refused, nil); eq(e.money, true)
	e = panel.evaluate("ramp", nil, nil, nil, nil)
	eq(e.canConfirm, false, "all nil")
	e = panel.evaluate("ramp", {}, 1980, { rtr_tram = 2 }, nil)
	eq(e.canConfirm, true, "empty params, infinite money")
end)

test("panel evaluate: not enough money turns the button off", function()
	local e = panel.evaluate("ramp", defaultParams(), 1980, { rtr_street = 7 }, 10)
	eq(e.money, false); eq(e.canConfirm, false)
	e = panel.evaluate("ramp", defaultParams(), 1980, { rtr_street = 7 }, nil)
	eq(e.money, true, "infinite money")
	e = panel.evaluate("ramp", defaultParams(), 1980, { rtr_street = 7 }, e.total)
	eq(e.money, true, "exactly enough")
end)

test("panel evaluate: concrete before 1970 is refused; a built concrete one stays", function()
	local e = panel.evaluate("ramp", defaultParams(), 1969, { rtr_tunnel = 2 }, 1e9)
	eq(e.refused, "tunnel_year"); eq(e.canConfirm, false)
	e = panel.evaluate("ramp", defaultParams(), 1970, { rtr_tunnel = 2 }, 1e9)
	eq(e.refused, nil); eq(e.canConfirm, true)
	eq(e.diff, 0, "the tunnel costs the same"); eq(e.total, e.fee, "the fee only")
	e = panel.evaluate("ramp", defaultParams({ rtr_tunnel = 2 }), 1950, { rtr_street = 7 }, 1e9)
	eq(e.refused, nil, "built concrete before 1970, another change: not refused")
	e = panel.evaluate("ramp", defaultParams({ rtr_tunnel = 2 }), 1950, { rtr_tunnel = 1 }, 1e9)
	eq(e.canConfirm, true, "back to rock")
end)

test("panel evaluate: a median centre that would reach the side streets is refused", function()
	local refusedOnce, keptOnce = false, false
	for _, laid in ipairs({ 1, 2, 3, 8 }) do
		for _, asked in ipairs({ 1, 2, 3, 8 }) do
			if asked ~= laid then
				local p = defaultParams({ rtr_placed = 1, rtr_placed_street = laid, rtr_street = laid })
				local s = medianGeo.spec(medianCap, panel.paramsFor(p, { rtr_street = asked }))
				local e = panel.evaluate("median", p, 1980, { rtr_street = asked }, 1e9)
				if s.refused then
					eq(e.refused, "side_streets", laid .. " -> " .. asked)
					eq(e.canConfirm, false)
					refusedOnce = true
				else
					eq(e.refused, nil, laid .. " -> " .. asked)
					keptOnce = true
				end
			end
		end
	end
	assert(refusedOnce and keptOnce, "both cases met")
	eq(panel.refusal("ramp", { rtr_street = 7 }), nil, "the ramp has no side streets")
	eq(panel.refusal("median", nil), nil, "nil")
end)

------------------------------------------------------------------------
-- settings_panel.lua: the read port
------------------------------------------------------------------------
test("panel record: written only on a change, counted; plain fields only; a failing store is one report", function()
	panel.resetRecord()
	local saved
	local store = { set = function(t) saved = t end, get = function() return saved end }
	local rec = { entity = 7, kind = "ramp", current = { rtr_street = 3 }, draft = { rtr_tunnel = 2, junk = 1 }, last = nil, extra = function() end }
	eq(panel.record(rec, store), true)
	eq(saved.writes, 1); eq(saved.entity, 7); eq(saved.draft.rtr_tunnel, 2); eq(saved.draft.junk, nil); eq(saved.extra, nil)
	eq(panel.record(rec, store), false, "same: not written")
	rec.last = { ok = false, reason = "collision", booked = 0, changed = { rtr_tunnel = 2 }, expected = 12000.4 }
	eq(panel.record(rec, store), true)
	eq(saved.writes, 2); eq(saved.last.ok, false); eq(saved.last.reason, "collision"); eq(saved.last.expected, 12000)
	eq(saved.last.changed.rtr_tunnel, 2)
	local reports = {}
	local bad = { set = function() error("boom") end }
	rec.draft = {}
	local ok, err = panel.record(rec, bad, function(k, m) reports[#reports + 1] = m end)
	eq(ok, false); assert(err:find("boom"), err); eq(#reports, 1)
	eq(panel.record(rec, nil), false, "no store")
	panel.refreshMirror(store)
	eq(panel.mirror.writes, 2)
	panel.refreshMirror({ get = function() error("no state") end })
	assert(panel.mirror.error:find("no state"))
	eq(next(panel.plainRecord(nil)), nil, "nil")
	eq(panel.plainRecord({ kind = "other" }).kind, nil, "a kind not ours")
	panel.resetRecord()
end)

------------------------------------------------------------------------
-- gui/rtr_settings.script.lua with stubs
------------------------------------------------------------------------
local RAMP_FILE = "road_tunnel_ramp/ramp.con"
local MEDIAN_FILE = "road_tunnel_ramp/median.con"

-- One panel in an env of stubs. w: { file, params, year, balance, exists }.
-- Returns the harness: render() gives the tree; sent / books / proposals
-- what the script asked of the engine; finish(i, ...) runs the i-th build's
-- callback.
local function loadPanel(w)
	panel.resetRecord()
	local h = { sent = {}, books = {}, proposals = {}, logs = {}, saved = {}, evals = {}, events = {}, contexts = {} }
	local states, hook = {}, 0
	local function useState(init)
		hook = hook + 1
		local i = hook
		if states[i] == nil then states[i] = { v = init } end
		local s = states[i]
		-- As react: a set shows in old() from the next render on, not at once.
		return { old = function() return s.v end, set = function(_, v) h.sets = (h.sets or 0) + 1; s.nextV, s.dirty = v, true end }
	end
	local builtin = setmetatable({
		type = { Orientation = { Horizontal = 1, Vertical = 2 }, ImageViewScaling = { AutoFit = 1 } },
	}, { __index = function(_, name) return function(props) props.__kind = name; return props end end })
	local mods = {
		["::/gui/main/react.lua"] = {
			useState = useState,
			-- As the base: a handler is the render's own (the latest one wins).
			onEvent = function(name, fn) h.events[name] = fn end,
			RegisterPluginRecipe = function(ep, name, fn) h.ep, h.name = ep, name; return fn end,
		},
		["::/gui/main/builtin.lua"] = builtin,
		["::/gui/main/engine_react_util.tl"] = {
			useStepState = function(fn)
				hook = hook + 1
				return { old = function() return fn() end }
			end,
		},
		["::/gui/main/content_card.tl"] = { ContentCard = function(p) p.__kind = "ContentCard"; return p end },
		["::/gui/main/gui_react_util.tl"] = { makeHorizontalSpacer = function() return { __kind = "Spacer" } end },
		["::/gui/entity_window/empty_construction/empty_construction_eow.script.tl"] = { EmptyConstructionEowExtensionPoint = "EP" },
	}
	local J = { Type = { CONSTRUCTION = 3 }, Construction = { STREET = 2 }, Carrier = { ROAD = 1 } }
	J.new = function() return { category = {} } end
	local CONSTRUCTION = 11
	local api = {
		type = {
			ComponentType = { CONSTRUCTION = CONSTRUCTION },
			JournalEntry = J,
			Vec3f = { new = function(x, y, z) return { x, y, z } end },
			Context = { new = function() return {} end },
		},
		util = { formatMoney = function(n) return "$" .. tostring(n) end },
		engine = {
			entityExists = function(id) return id == 100 and w.exists ~= false end,
			getComponent = function(id, t)
				if id ~= 100 or t ~= CONSTRUCTION then return nil end
				return { fileName = w.file or RAMP_FILE, params = w.params, transf = "T100" }
			end,
			util = {
				getYear = function() return w.year end,
				getPlayer = function() return 5 end,
				finance = { getPlayersBalance = function() return w.balance end },
				proposal = {
					createProposalReplaceConstruction = function(id, p)
						h.proposals[#h.proposals + 1] = { id = id, params = p }
						return { params = p }
					end,
				},
			},
		},
		gui = {
			construction = {
				getRefundableEntities = function() return w.refundables end,
				updateRefundableEntities2 = function() h.refundUpdated = true end,
			},
			game = {
				setGuiSaveData = function(k, t) h.saved[k] = t end,
				getGuiSaveData = function(k) return h.saved[k] end,
			},
		},
		cmd = {
			makeWorldBuildProposalCmd = function(p, ctx, a, b) return { kind = "build", proposal = p, ctx = ctx } end,
			makeJournalBookAssetCmd = function(player, entry, v) return { kind = "book", entry = entry } end,
			sendCommand = function(cmd, cb)
				if cmd.kind == "book" then h.books[#h.books + 1] = cmd.entry.amount
				else h.sent[#h.sent + 1] = { cmd = cmd, cb = cb } end
			end,
		},
	}
	local env = setmetatable({
		ug_require = function(name) return assert(mods[name], "unexpected ug_require " .. name) end,
		require = function(name)
			assert(name == "road_tunnel_ramp::/road_tunnel_ramp/settings_panel.lua", "unexpected require " .. name)
			return panel
		end,
		_ = function(k) if k == "rtr_settings_confirm" then return "確定" end return k end,
		debugPrint = function(m) h.logs[#h.logs + 1] = m end,
		api = api,
	}, { __index = _G })
	-- w.evaluate(sp): the engine's makeProposalData (absent: a build
	-- without it, as the stubs above had before the pre-check)
	if w.evaluate then
		api.engine.util.proposal.makeProposalData = function(sp, ctx)
			h.evals[#h.evals + 1] = sp
			h.contexts[#h.evals] = ctx
			return w.evaluate(sp)
		end
		api.type.SimpleProposal = {
			new = function() return {} end,
			ConstructionEntity = { new = function() return {} end },
		}
	end
	local chunk = assert(loadfile(root .. "/content/gui/rtr_settings.script.lua"))
	setfenv(chunk, env)
	-- the panel module's gameStore reads the global api: the env's
	local savedApi = rawget(_G, "api")
	_G.api = api
	h.restore = function() _G.api = savedApi end
	eq(chunk(), nil, "the chunk returns nothing")
	local recipe = env.data().RtrSettingsPlugin
	h.recipe = recipe
	h.render = function(entityId)
		hook = 0
		for _, st in pairs(states) do
			if st.dirty then st.v, st.nextV, st.dirty = st.nextV, nil, false end
		end
		if entityId == nil then entityId = 100 end
		if entityId == false then entityId = nil end
		return recipe({ is_react_ref_info = true }, { entityId = entityId, gameCtx = {}, showCalloutOnRightSide = false })
	end
	-- tf3ctl event: react.fireEvent to the panels that listen; none before a render.
	h.fire = function(param)
		local fn = h.events[panel.TEST_EVENT]
		if fn then fn(nil, param) end
		return fn ~= nil
	end
	h.finish = function(i, success, cmdData, balanceAfter)
		if balanceAfter ~= nil then w.balance = balanceAfter end
		h.sent[i].cb(cmdData or {}, success, {})
	end
	return h
end

local function find(tree, kind, out)
	out = out or {}
	if type(tree) ~= "table" then return out end
	if tree.__kind == kind then out[#out + 1] = tree end
	for k, v in pairs(tree) do
		if k ~= "__kind" and type(v) == "table" then find(v, kind, out) end
	end
	return out
end
local function button(tree) return find(tree, "Button")[1] end
local function toggles(tree)
	-- the rows in order: rtr_tram, rtr_tram_wire, rtr_tunnel
	local rows = find(tree, "ContentCard")[1].extraChildrenPermanent[1].children
	local out = {}
	for _, r in ipairs(rows) do
		local t = find(r, "ToggleButtonGroup")[1]
		if t then out[#out + 1] = t end
	end
	return out
end
local function warning(tree)
	for _, t in ipairs(find(tree, "TextView")) do
		if t.meta and t.meta.class == "warnings, font-scale-body" then return t.text end
	end
	return nil
end
local function priceText(tree)
	local texts = find(button(tree), "TextView")
	return texts[2] and texts[2].text
end

test("panel script: registered in the empty construction window; nothing for other constructions or no entity", function()
	local h = loadPanel({ file = "other/house.con", params = {}, year = 1980, balance = 1e9 })
	eq(h.ep, "EP"); eq(h.name, "RtrSettingsPlugin")
	local tree = h.render()
	eq(tree.__kind, "BoxLayout"); eq(#tree.children, 0, "not ours: empty")
	eq(#h.render(false).children, 0, "no entity: empty")
	eq(next(h.saved), nil, "no record for them")
	h.restore()
	local h2 = loadPanel({ params = {}, year = 1980, balance = 1e9, exists = false })
	eq(#h2.render().children, 0, "gone: empty")
	h2.restore()
	local h3 = loadPanel({ params = nil, year = 1980, balance = 1e9 })
	assert(button(h3.render()), "nil params: the panel with the initial settings")
	h3.restore()
end)

test("panel script: a pick changes only the draft; nothing is rebuilt or charged before the confirm", function()
	local p = defaultParams()
	local h = loadPanel({ params = p, year = 1980, balance = 1e9 })
	local tree = h.render()
	eq(button(tree).meta.enabled, false, "no change: off")
	eq(button(tree).meta.class, "primary, costs")
	eq(#toggles(tree)[3].buttons, 2, "1980: rock and concrete")
	toggles(tree)[3].onValueChange(2)
	tree = h.render()
	eq(#h.sent, 0, "no rebuild on a pick"); eq(#h.proposals, 0); eq(#h.books, 0, "no charge on a pick")
	eq(button(tree).meta.enabled, true, "a change: on")
	local e = panel.evaluate("ramp", p, 1980, { rtr_tunnel = 2 }, 1e9)
	eq(priceText(tree), "$" .. e.total, "the price on the button")
	eq(h.saved[panel.SAVE_KEY].draft.rtr_tunnel, 2, "the read port has the draft")
	eq(h.saved[panel.SAVE_KEY].entity, 100)
	-- back to the built one: no change
	toggles(tree)[3].onValueChange(1)
	tree = h.render()
	eq(button(tree).meta.enabled, false, "picked back: off")
	eq(next(h.saved[panel.SAVE_KEY].draft), nil, "the draft empty")
	eq(#h.sent, 0)
	h.restore()
end)

test("panel script: before 1970 the tunnel row offers rock only", function()
	local h = loadPanel({ params = defaultParams(), year = 1969, balance = 1e9 })
	local tree = h.render()
	eq(#toggles(tree)[3].buttons, 1, "rock only")
	eq(toggles(tree)[3].buttons[1].content.text, "INFRA_TUNNEL_ROCK_NAME")
	h.restore()
end)

test("panel script: two clicks in the same frame send one rebuild; the next change can be confirmed after the answer", function()
	local p = defaultParams({ rtr_placed = 1 })
	local h = loadPanel({ params = p, year = 1980, balance = 1e9 })
	local tree = h.render()
	toggles(tree)[3].onValueChange(2)
	tree = h.render()
	local b = button(tree)
	b.onClick(); b.onClick()
	eq(#h.sent, 1, "the second click of the frame sends nothing")
	h.finish(1, true, { resultProposalData = { costs = 0 }, resultEntities = { 101 }, proposal = {} })
	eq(#h.books, 1, "booked once")
	tree = h.render()
	toggles(tree)[2].onValueChange(2)
	tree = h.render()
	button(tree).onClick()
	eq(#h.sent, 2, "free again after the answer")
	h.restore()
end)

test("panel script: the confirm sends one replace with the changed keys; the charge is booked once, as the engine did not take it", function()
	local p = defaultParams({ rtr_placed = 1 })
	local h = loadPanel({ params = p, year = 1980, balance = 1e9 })
	local tree = h.render()
	toggles(tree)[3].onValueChange(2)
	tree = h.render()
	local e = panel.evaluate("ramp", p, 1980, { rtr_tunnel = 2 }, 1e9)
	button(tree).onClick()
	eq(#h.sent, 1, "one build")
	eq(h.proposals[1].id, 100)
	eq(h.proposals[1].params.rtr_tunnel, 2, "the change"); eq(h.proposals[1].params.rtr_placed, 1, "the mark kept")
	eq(h.proposals[1].params.constructOpt56, p.constructOpt56, "the rest kept")
	eq(h.sent[1].cmd.ctx.player, 5, "as the player")
	tree = h.render()
	eq(button(tree).meta.enabled, false, "pending: off")
	button(tree).onClick()
	eq(#h.sent, 1, "a second click while pending sends nothing")
	h.finish(1, true, { resultProposalData = { costs = 0 }, resultEntities = { 101 }, proposal = {} })
	eq(#h.books, 1, "booked once"); eq(h.books[1], -e.total, "the whole charge")
	eq(h.refundUpdated, true)
	local last = h.saved[panel.SAVE_KEY].last
	eq(last.ok, true); eq(last.booked, e.total); eq(last.expected, e.total); eq(last.fee, e.fee); eq(last.newEntity, 101)
	eq(next(h.saved[panel.SAVE_KEY].draft), nil, "the draft cleared")
	h.restore()
end)

test("panel script: what the engine already took is not charged again", function()
	local p = defaultParams()
	local h = loadPanel({ params = p, year = 1980, balance = 1e9 })
	local tree = h.render()
	find(tree, "ComboBox")[1].onValueChange(7)
	tree = h.render()
	local e = panel.evaluate("ramp", p, 1980, { rtr_street = 7 }, 1e9)
	button(tree).onClick()
	-- the engine charged the replace in full (the balance fell by more)
	h.finish(1, true, { resultProposalData = { costs = e.total + 1 } }, 1e9 - e.total - 1)
	eq(#h.books, 0, "nothing more")
	eq(h.saved[panel.SAVE_KEY].last.booked, 0)
	h.restore()
	-- partly: the rest
	local h2 = loadPanel({ params = p, year = 1980, balance = 1e9 })
	tree = h2.render()
	find(tree, "ComboBox")[1].onValueChange(7)
	button(h2.render()).onClick()
	h2.finish(1, true, { resultProposalData = { costs = 1000 } }, 1e9 - 400)
	eq(h2.books[1], -(e.total - 1000), "the charge less the larger of the two")
	h2.restore()
end)

test("panel script: infinite money books nothing", function()
	local h = loadPanel({ params = defaultParams(), year = 1980, balance = nil })
	toggles(h.render())[1].onValueChange(2)
	button(h.render()).onClick()
	eq(#h.sent, 1)
	h.finish(1, true, {})
	eq(#h.books, 0)
	eq(h.saved[panel.SAVE_KEY].last.ok, true)
	h.restore()
end)

test("panel script: a refused rebuild charges nothing, keeps the draft and shows why", function()
	local h = loadPanel({ params = defaultParams(), year = 1980, balance = 1e9 })
	toggles(h.render())[1].onValueChange(2)
	button(h.render()).onClick()
	h.finish(1, false, { resultProposalData = { errorState = { messages = { "Collision", "Too steep" } } } })
	eq(#h.books, 0, "nothing charged")
	local tree = h.render()
	eq(warning(tree), "Collision Too steep", "the engine's reasons")
	eq(button(tree).meta.enabled, true, "the draft stays: try again")
	local last = h.saved[panel.SAVE_KEY].last
	eq(last.ok, false); eq(last.reason, "Collision Too steep"); eq(last.booked, 0)
	eq(h.saved[panel.SAVE_KEY].draft.rtr_tram, 2, "the draft in the read port")
	h.restore()
	-- no messages: the panel's own line
	local h2 = loadPanel({ params = defaultParams(), year = 1980, balance = 1e9 })
	toggles(h2.render())[1].onValueChange(2)
	button(h2.render()).onClick()
	h2.finish(1, false, nil)
	eq(warning(h2.render()), "rtr_settings_refused_engine")
	h2.restore()
end)

test("panel script: a replace that cannot be made sends nothing and says so once", function()
	local h = loadPanel({ params = defaultParams(), year = 1980, balance = 1e9 })
	toggles(h.render())[1].onValueChange(2)
	local tree = h.render()
	-- the engine gives no proposal
	h.proposals = setmetatable({}, { __newindex = function() error("raised") end })
	button(tree).onClick()
	eq(#h.sent, 0)
	tree = h.render()
	assert(warning(tree):find("rtr_settings_refused_engine", 1, true), warning(tree))
	eq(button(tree).meta.enabled, true, "not left pending")
	eq(h.saved[panel.SAVE_KEY].last.ok, false)
	eq(#h.logs, 1, "one line"); assert(h.logs[1]:find("could not be sent", 1, true), h.logs[1])
	h.restore()
end)

test("panel script: not enough money and a refused choice turn the button off with the reason", function()
	local h = loadPanel({ params = defaultParams(), year = 1980, balance = 10 })
	toggles(h.render())[1].onValueChange(2)
	local tree = h.render()
	eq(button(tree).meta.enabled, false); eq(warning(tree), "Not Enough Money")
	button(tree).onClick()
	eq(#h.sent, 0, "a click on it sends nothing")
	h.restore()
	-- the median's centre that reaches the side streets
	local laid, asked
	for _, l in ipairs({ 1, 2, 3, 8 }) do
		for _, a in ipairs({ 1, 2, 3, 8 }) do
			local q = defaultParams({ rtr_placed = 1, rtr_placed_street = l, rtr_street = a })
			if not laid and medianGeo.spec(medianCap, q).refused then laid, asked = l, a end
		end
	end
	assert(laid, "a refused pair")
	local h2 = loadPanel({ file = MEDIAN_FILE, params = defaultParams({ rtr_placed = 1, rtr_placed_street = laid, rtr_street = laid }), year = 1980, balance = 1e9 })
	find(h2.render(), "ComboBox")[1].onValueChange(asked)
	tree = h2.render()
	eq(button(tree).meta.enabled, false); eq(warning(tree), "rtr_settings_refused_side_streets")
	h2.restore()
end)

------------------------------------------------------------------------
-- The pre-check of a confirm (2026-12-13; the user: 「理由を出して「これは
-- できないので置き直して」と案内で逃げてもいいので」). The shapes of the
-- engine's answers are the rta150r e2e's (tools/sp_eval_tpl.lua).
------------------------------------------------------------------------
-- messages: as the e2e, one per refusal unless given.
local function pdOf(critical, partners, messages)
	local list = {}
	for i = 1, partners or 0 do list[i] = { entity = 11235 } end
	if messages == nil then
		messages = {}
		if critical or (partners or 0) > 0 then messages[1] = "Collision" end
	end
	return { errorState = { critical = critical, messages = messages }, collisionInfo = { collisionEntities = list }, costs = 0 }
end

test("pre-check: the engine's answer read into collisions and critical; unreadable is nil and why", function()
	local c = panel.readCheck(pdOf(false, 24))
	eq(c.collisions, 24); eq(c.critical, false); eq(c.messages, 1)
	c = panel.readCheck(pdOf(true, 0))
	eq(c.collisions, 0); eq(c.critical, true)
	c = panel.readCheck({})
	eq(c.collisions, 0, "no collision info: none"); eq(c.critical, false, "no error state: not critical")
	eq(c.messages, nil, "no error state: messages unknown")
	c = panel.readCheck({ errorState = {}, collisionInfo = {} })
	eq(c.collisions, 0, "empty"); eq(c.critical, false); eq(c.messages, nil, "no list: unknown")
	-- a messages field that throws leaves only the count unknown
	c = panel.readCheck({ errorState = setmetatable({ critical = true }, { __index = function() error("x") end }) })
	eq(c.critical, true); eq(c.messages, nil)
	local r, err = panel.readCheck(nil)
	eq(r, nil); eq(err, "no proposal data")
	-- userdata that throws on a field
	local bad = setmetatable({}, { __index = function() error("no such field") end })
	r, err = panel.readCheck(bad)
	eq(r, nil); assert(err:find("no such field", 1, true), err)
end)

test("pre-check: verdict send / collision / unbuildable / unknown", function()
	eq(panel.verdict(nil), "unknown", "nil")
	eq(panel.verdict("x"), "unknown", "not a table")
	eq(panel.verdict({}), "send", "empty: nothing against it")
	eq(panel.verdict(panel.readCheck(pdOf(false, 0))), "send", "3->5")
	eq(panel.verdict(panel.readCheck(pdOf(false, 24))), "collision", "3->1: the seam node")
	eq(panel.verdict(panel.readCheck(pdOf(true, 0))), "unbuildable", "3->7: critical, no partner")
	eq(panel.verdict({ collisions = 3, critical = true }), "collision", "both: the width is named")
	eq(panel.verdict(panel.readCheck(pdOf(false, 5, {}))), "send", "partners but no message: cleared by the build")
	eq(panel.verdict({ collisions = 5, critical = true, messages = 0 }), "unbuildable", "critical without a message still stops")
	eq(panel.verdict({ collisions = 5 }), "collision", "message count unknown: the collision stops")
	eq(panel.guardText("collision", { rtr_street = 1 }), "rtr_settings_refused_width")
	eq(panel.guardText("collision", { rtr_tram = 2 }), "rtr_settings_refused_unbuildable", "no street change: not the width")
	eq(panel.guardText("collision", nil), "rtr_settings_refused_unbuildable")
	eq(panel.guardText("unbuildable", { rtr_street = 7 }), "rtr_settings_refused_unbuildable")
	eq(panel.guardText("send", {}), nil)
	eq(panel.verdict(panel.readCheck(nil)), "unknown", "evaluation error")
	eq(panel.blocks("collision"), true); eq(panel.blocks("unbuildable"), true)
	eq(panel.blocks("send"), false); eq(panel.blocks("unknown"), false); eq(panel.blocks(nil), false)
	eq(panel.GUARD_TEXT.collision, "rtr_settings_refused_width")
	eq(panel.GUARD_TEXT.unbuildable, "rtr_settings_refused_unbuildable")
end)

test("pre-check: the draft after a stop drops the street, keeps the rest; no street change clears it", function()
	local d = panel.draftAfterGuard({ rtr_street = 1, rtr_tram = 2 }, { rtr_street = 1, rtr_tram = 2 })
	eq(d.rtr_street, nil); eq(d.rtr_tram, 2)
	eq(next(panel.draftAfterGuard({ rtr_tram = 2 }, { rtr_tram = 2 })), nil, "no street: all")
	eq(next(panel.draftAfterGuard(nil, nil)), nil, "nil")
	eq(next(panel.draftAfterGuard(nil, { rtr_street = 1 })), nil, "nil draft")
	eq(panel.comboText({ rtr_street = 3, rtr_tram = 1 }, { rtr_tram = 2, rtr_street = 1 }), "rtr_street 3->1, rtr_tram 1->2", "panel order")
	eq(panel.comboText(nil, nil), "")
end)

test("pre-check: the read port keeps the verdict, the partners, critical and the error", function()
	local r = panel.plainRecord({ entity = 1, kind = "ramp", last = { ok = false, guard = "collision", collisions = 24, critical = false, guardError = "e" } })
	eq(r.last.guard, "collision"); eq(r.last.collisions, 24); eq(r.last.critical, false); eq(r.last.guardError, "e")
	r = panel.plainRecord({ last = { guard = "other", critical = "yes" } })
	eq(r.last.guard, nil, "not a verdict"); eq(r.last.critical, nil, "not a boolean")
end)

-- One placed town-small ramp (rtr_street 3); pick street `to` and confirm.
local function guardCase(evaluate, to, extra)
	local p = defaultParams({ rtr_placed = 1, rtr_street = 3 })
	local h = loadPanel({ params = p, year = 1980, balance = 1e9, evaluate = evaluate })
	find(h.render(), "ComboBox")[1].onValueChange(to)
	if extra then extra(h) end
	button(h.render()).onClick()
	return h
end

for _, case in ipairs({
	{ name = "collision (3->1)", pd = pdOf(false, 24), to = 1, guard = "collision", line = "rtr_settings_refused_width" },
	{ name = "critical (3->7)", pd = pdOf(true, 0), to = 7, guard = "unbuildable", line = "rtr_settings_refused_unbuildable" },
}) do
	test("panel script: a replace the engine would refuse, " .. case.name .. ", is not sent; the street goes back and the card says why", function()
		local h = guardCase(function() return case.pd end, case.to)
		-- the render's estimate of the draft, then the confirm's fresh one
		eq(#h.evals, 2, "the render's and the confirm's")
		local sp = h.evals[2]
		eq(sp.constructionsToRemove[1], 100, "the ramp removed")
		eq(sp.constructionsToAdd[1].fileName, RAMP_FILE)
		eq(sp.constructionsToAdd[1].params.rtr_street, case.to, "with the street picked")
		eq(sp.constructionsToAdd[1].params.rtr_placed, 1, "the mark kept")
		eq(sp.constructionsToAdd[1].transf, "T100", "where it stands")
		eq(#h.sent, 0, "nothing sent"); eq(#h.proposals, 0, "no replace made"); eq(#h.books, 0, "nothing charged")
		local tree = h.render()
		eq(find(tree, "ComboBox")[1].value, 3, "the built street again")
		eq(warning(tree), case.line, "the line")
		eq(button(tree).meta.enabled, false, "nothing to confirm")
		local rec = h.saved[panel.SAVE_KEY]
		eq(rec.last.ok, false); eq(rec.last.guard, case.guard); eq(rec.last.booked, 0)
		eq(rec.last.changed.rtr_street, case.to, "what was refused")
		eq(rec.last.reason, case.line)
		eq(next(rec.draft), nil, "the draft back")
		eq(#h.logs, 1, "one line")
		assert(h.logs[1]:find("refused before sending: " .. case.guard .. ", rtr_street 3->" .. case.to .. ", entity 100", 1, true), h.logs[1])
		-- the combo box reporting the built value set back keeps the line
		find(tree, "ComboBox")[1].onValueChange(3)
		tree = h.render()
		eq(warning(tree), case.line, "kept on a pick of the built value")
		-- the next pick that changes something drops the line
		toggles(tree)[1].onValueChange(2)
		tree = h.render()
		eq(warning(tree), nil, "gone with the next pick")
		eq(button(tree).meta.enabled, true)
		h.restore()
	end)
end

test("panel script: a refused street with a tram pick keeps the tram pick", function()
	local h = guardCase(function() return pdOf(false, 12) end, 1, function(h)
		toggles(h.render())[1].onValueChange(2)
	end)
	eq(#h.sent, 0)
	local tree = h.render()
	eq(find(tree, "ComboBox")[1].value, 3, "the street back")
	eq(h.saved[panel.SAVE_KEY].draft.rtr_tram, 2, "the tram pick stays")
	eq(warning(tree), "rtr_settings_refused_width", "the line stays with a change left")
	h.restore()
end)

test("panel script: a collision from a tram pick alone gets the general line, not the width", function()
	local p = defaultParams({ rtr_placed = 1, rtr_street = 3 })
	local h = loadPanel({ params = p, year = 1980, balance = 1e9, evaluate = function() return pdOf(false, 4) end })
	toggles(h.render())[1].onValueChange(2)
	button(h.render()).onClick()
	eq(#h.sent, 0)
	eq(warning(h.render()), "rtr_settings_refused_unbuildable")
	eq(h.saved[panel.SAVE_KEY].last.guard, "collision", "the read port keeps what the engine said")
	h.restore()
end)

test("panel script: partners without a message are sent (the build clears them)", function()
	local h = guardCase(function() return pdOf(false, 6, {}) end, 5)
	eq(#h.sent, 1); eq(#h.logs, 0)
	h.restore()
end)

test("panel script: a replace the engine accepts is sent as before, with the verdict in the read port", function()
	local h = guardCase(function() return pdOf(false, 0) end, 5)
	eq(#h.evals, 2, "the render's and the confirm's"); eq(#h.sent, 1, "sent"); eq(h.proposals[1].params.rtr_street, 5)
	eq(#h.logs, 0, "no line")
	h.finish(1, true, { resultProposalData = { costs = 0 }, resultEntities = { 101 }, proposal = {} })
	local last = h.saved[panel.SAVE_KEY].last
	eq(last.ok, true); eq(last.guard, "send"); eq(last.collisions, 0); eq(last.critical, false)
	h.restore()
end)

test("panel script: an evaluation that fails or is missing sends as before", function()
	-- it throws
	local h = guardCase(function() error("engine says no") end, 1)
	eq(#h.sent, 1, "sent")
	eq(#h.logs, 0, "no line")
	h.finish(1, false, { resultProposalData = { errorState = { messages = { "Collision" } } } })
	local last = h.saved[panel.SAVE_KEY].last
	eq(last.guard, "unknown"); assert(last.guardError:find("engine says no", 1, true), last.guardError)
	eq(warning(h.render()), "Collision", "the engine's own reason as before")
	h.restore()
	-- it gives nothing
	local h2 = guardCase(function() return nil end, 1)
	eq(#h2.sent, 1); eq(h2.saved[panel.SAVE_KEY].last, nil, "no answer yet")
	h2.finish(1, true, {})
	eq(h2.saved[panel.SAVE_KEY].last.guard, "unknown"); eq(h2.saved[panel.SAVE_KEY].last.guardError, "not available")
	h2.restore()
	-- an answer whose fields throw (userdata of another build)
	local h3 = guardCase(function() return setmetatable({}, { __index = function() error("no field") end }) end, 1)
	eq(#h3.sent, 1, "sent")
	h3.restore()
	-- no makeProposalData at all (the stubs without evaluate): sent, no evaluation
	local h4 = guardCase(nil, 1)
	eq(#h4.sent, 1); eq(#h4.evals, 0)
	h4.finish(1, true, {})
	eq(h4.saved[panel.SAVE_KEY].last.guard, "unknown")
	h4.restore()
end)

------------------------------------------------------------------------
-- After a stop: the line follows the draft; the median; the read port
------------------------------------------------------------------------

test("panel pickClearsLast / applyPick: a pick of the built value is no change; only a stop's line goes", function()
	local cur = { rtr_street = 3, rtr_tram = 1 }
	local d = panel.applyPick({ rtr_tram = 2 }, cur, "rtr_street", 1)
	eq(d.rtr_street, 1); eq(d.rtr_tram, 2)
	eq(panel.applyPick(d, cur, "rtr_tram", 1).rtr_tram, nil, "back to the built value: out of the draft")
	eq(d.rtr_tram, 2, "the input untouched")
	eq(panel.applyPick(nil, nil, "rtr_tram", 2).rtr_tram, 2, "nil draft and current")
	local stop = { ok = false, guard = "collision" }
	eq(panel.pickClearsLast(stop, {}, {}, "rtr_street"), false, "the combo box reporting the built value set back")
	eq(panel.pickClearsLast(stop, {}, { rtr_tram = 2 }, "rtr_tram"), true, "a new pick")
	eq(panel.pickClearsLast(stop, { rtr_tram = 2 }, {}, "rtr_tram"), true, "a pick taken back by hand")
	eq(panel.pickClearsLast(stop, { rtr_tram = 2 }, { rtr_tram = 2 }, "rtr_tram"), false, "the same value again")
	eq(panel.pickClearsLast(stop, { rtr_tram = 2 }, { rtr_tram = 3 }, "rtr_tram"), true, "another value")
	eq(panel.pickClearsLast({ ok = false, guard = "send", reason = "x" }, {}, { rtr_tram = 2 }, "rtr_tram"), false, "not a stop")
	eq(panel.pickClearsLast(nil, nil, nil, "rtr_tram"), false, "nil")
	eq(panel.pickClearsLast(stop, nil, nil, "rtr_tram"), false, "nil drafts")
end)

-- The bug (2026-12-13 review): after a stop with a tram pick left, taking
-- the tram back by hand left the line beside the built values.
test("panel script: after a stop, taking the other picks back to the built values clears the line", function()
	local h = guardCase(function() return pdOf(false, 12) end, 1, function(h)
		toggles(h.render())[1].onValueChange(2)
	end)
	local tree = h.render()
	eq(warning(tree), "rtr_settings_refused_width", "the line with the tram pick left")
	toggles(tree)[1].onValueChange(1)
	tree = h.render()
	eq(next(h.saved[panel.SAVE_KEY].draft), nil, "the draft is the built values")
	eq(warning(tree), nil, "the line gone")
	eq(h.saved[panel.SAVE_KEY].last, nil, "and from the read port")
	eq(button(tree).meta.enabled, false, "nothing to confirm")
	h.restore()
end)

test("panel script: a median replace the engine would refuse is stopped the same way", function()
	-- a laid centre and a street the panel itself does not refuse
	local laid, asked
	for _, l in ipairs({ 1, 2, 3, 8 }) do
		for _, a in ipairs({ 1, 2, 3, 8 }) do
			if not laid and a ~= l then
				local p = defaultParams({ rtr_placed = 1, rtr_placed_street = l, rtr_street = l })
				if not medianGeo.spec(medianCap, panel.paramsFor(p, { rtr_street = a })).refused then laid, asked = l, a end
			end
		end
	end
	assert(laid, "a street the panel offers")
	local p = defaultParams({ rtr_placed = 1, rtr_placed_street = laid, rtr_street = laid })
	local h = loadPanel({ file = MEDIAN_FILE, params = p, year = 1980, balance = 1e9, evaluate = function() return pdOf(false, 8) end })
	find(h.render(), "ComboBox")[1].onValueChange(asked)
	button(h.render()).onClick()
	eq(#h.evals, 2, "the render's and the confirm's"); eq(h.evals[2].constructionsToAdd[1].fileName, MEDIAN_FILE, "the median evaluated")
	eq(h.evals[2].constructionsToAdd[1].params.rtr_street, asked)
	eq(h.evals[2].constructionsToAdd[1].params.rtr_placed_street, laid, "the laid centre kept")
	eq(#h.sent, 0, "nothing sent"); eq(#h.books, 0)
	local tree = h.render()
	eq(find(tree, "ComboBox")[1].value, laid, "the built street again")
	eq(warning(tree), "rtr_settings_refused_width")
	local rec = h.saved[panel.SAVE_KEY]
	eq(rec.kind, "median"); eq(rec.last.guard, "collision"); eq(rec.last.changed.rtr_street, asked)
	h.restore()
end)

test("panel script: the read port keeps the message count of the pre-check", function()
	local h = guardCase(function() return pdOf(false, 24, { "Collision", "Terrain" }) end, 1)
	local last = h.saved[panel.SAVE_KEY].last
	eq(last.messages, 2); eq(last.collisions, 24); eq(last.critical, false)
	h.restore()
	h = guardCase(function() return pdOf(false, 0) end, 5)
	h.finish(1, true, { resultProposalData = { costs = 0 }, resultEntities = { 101 }, proposal = {} })
	eq(h.saved[panel.SAVE_KEY].last.messages, 0, "a sent one: 0")
	h.restore()
	eq(panel.plainRecord({ last = { messages = "x" } }).last.messages, nil, "not a number")
end)

test("panel script: messages but no partner and not critical are sent", function()
	eq(panel.verdict({ collisions = 0, critical = false, messages = 1 }), "send")
	local h = guardCase(function() return pdOf(false, 0, { "Something" }) end, 5)
	eq(#h.sent, 1, "sent"); eq(#h.logs, 0, "no line")
	h.finish(1, true, { resultProposalData = { costs = 0 }, resultEntities = { 101 }, proposal = {} })
	local last = h.saved[panel.SAVE_KEY].last
	eq(last.guard, "send"); eq(last.messages, 1); eq(last.collisions, 0); eq(last.ok, true)
	h.restore()
end)

------------------------------------------------------------------------
-- The test confirm event
------------------------------------------------------------------------

test("panel testRequest: the entity and the panel's keys as numbers; anything else is refused with why", function()
	eq(panel.TEST_EVENT, "road_tunnel_ramp.settings_confirm")
	local rs = panel.testRequest({ entity = 100, shown = "12234" })
	eq(rs.shown, 12234); eq(next(rs.picks), nil, "shown is not a pick")
	eq(panel.testRequest({ entity = 100 }).shown, nil)
	eq(select(2, panel.testRequest({ entity = 100, shown = "x" })), "not a price: shown")
	eq(select(2, panel.testRequest({ entity = 100, shown = -1 })), "not a price: shown")
	local r = panel.testRequest({ entity = 100, rtr_street = 1, rtr_tram = "2" })
	eq(r.entity, 100); eq(r.picks.rtr_street, 1); eq(r.picks.rtr_tram, 2)
	r = panel.testRequest({ entity = 100 })
	eq(next(r.picks), nil, "no picks: the draft as it is")
	local function why(p) local x, w = panel.testRequest(p); eq(x, nil); return w end
	assert(why(nil):find("no param", 1, true))
	assert(why("x"):find("no param", 1, true))
	eq(why({}), "no entity id", "empty")
	eq(why({ entity = "abc" }), "no entity id")
	eq(why({ entity = -1 }), "no entity id")
	eq(why({ entity = 100, rtr_wall = 2 }), "unknown key rtr_wall")
	eq(why({ entity = 100, rtr_street = "wide" }), "not a number: rtr_street")
	eq(panel.offered("ramp", 1980, {}, "rtr_street", 8), true)
	eq(panel.offered("ramp", 1980, {}, "rtr_street", 9), false, "no such street")
	eq(panel.offered("ramp", 1969, {}, "rtr_tunnel", 2), false, "no concrete before 1970")
	eq(panel.offered("median", 1980, {}, "rtr_street", 5), false, "the median's four")
	eq(panel.offered("other", 1980, {}, "rtr_street", 1), false)
end)

test("test event: nothing without an open panel; another entity's panel and a bad param do nothing", function()
	local h = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = 1e9, evaluate = function() return pdOf(false, 0) end })
	eq(h.fire({ entity = 100, rtr_street = 5 }), false, "no window, no listener")
	eq(#h.evals, 0); eq(#h.sent, 0); eq(#h.logs, 0)
	h.render()
	h.fire({ entity = 101, rtr_street = 5 })
	eq(#h.evals, 0, "another entity: nothing"); eq(#h.logs, 0, "and no line")
	local bads = { [1] = nil, [2] = {}, [3] = { entity = 100, rtr_wall = 1 }, [4] = { entity = 100, rtr_street = 9 } }
	for i = 1, 4 do h.fire(bads[i]) end
	eq(#h.evals, 0); eq(#h.sent, 0)
	eq(#h.logs, 4, "one line each")
	assert(h.logs[1]:find("test confirm: refused: no param", 1, true), h.logs[1])
	assert(h.logs[2]:find("refused: no entity id", 1, true), h.logs[2])
	assert(h.logs[3]:find("refused: unknown key rtr_wall", 1, true), h.logs[3])
	assert(h.logs[4]:find("refused: rtr_street 9 is not offered for this ramp", 1, true), h.logs[4])
	eq(next(h.saved[panel.SAVE_KEY].draft), nil, "the draft untouched")
	h.restore()
	-- a construction that is not an approach: the panel is empty but listens
	local h2 = loadPanel({ file = "other/house.con", params = {}, year = 1980, balance = 1e9 })
	h2.render()
	h2.fire({ entity = 100, rtr_street = 1 })
	eq(#h2.sent, 0); eq(#h2.logs, 1)
	assert(h2.logs[1]:find("entity 100 is not an approach; nothing done", 1, true), h2.logs[1])
	h2.restore()
	-- another entity's bad param: that panel's business, not this one's
	local h3 = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = 1e9 })
	h3.render()
	h3.fire({ entity = 101, rtr_wall = 1 })
	eq(#h3.logs, 0, "no line from the other panel")
	-- a throw inside is caught and told
	h3.fire(setmetatable({}, { __index = function() error("boom") end }))
	eq(#h3.sent, 0); eq(#h3.logs, 1)
	assert(h3.logs[1]:find("test confirm: failed: ", 1, true) and h3.logs[1]:find("boom", 1, true), h3.logs[1])
	h3.restore()
end)

test("test event: a stopped street goes the button's way (pre-check, street back, line, read port, log)", function()
	local h = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = 1e9, evaluate = function() return pdOf(false, 24) end })
	h.render()
	h.fire({ entity = 100, rtr_street = 1, rtr_tram = 2 })
	-- the confirm's, then the draft left behind (the tram pick) priced on the click
	eq(#h.evals, 2, "evaluated"); eq(h.evals[1].constructionsToAdd[1].params.rtr_street, 1)
	eq(h.evals[2].constructionsToAdd[1].params.rtr_street, 3, "the left draft: the street back")
	eq(h.evals[2].constructionsToAdd[1].params.rtr_tram, 2)
	eq(h.evals[1].constructionsToAdd[1].params.rtr_tram, 2)
	eq(#h.sent, 0); eq(#h.books, 0)
	local tree = h.render()
	eq(find(tree, "ComboBox")[1].value, 3, "the street back")
	eq(warning(tree), "rtr_settings_refused_width")
	local rec = h.saved[panel.SAVE_KEY]
	eq(rec.last.guard, "collision"); eq(rec.last.messages, 1); eq(rec.draft.rtr_tram, 2, "the tram pick kept")
	eq(#h.logs, 2, "the button's line and the event's")
	assert(h.logs[1]:find("refused before sending: collision, rtr_street 3->1, rtr_tram 1->2, entity 100", 1, true), h.logs[1])
	assert(h.logs[2]:find("test confirm: entity 100, rtr_street 3->1, rtr_tram 1->2: stopped before sending: collision", 1, true), h.logs[2])
	-- the event's tram back to the built value clears the line as a click does
	local evals = #h.evals
	h.fire({ entity = 100, rtr_tram = 1 })
	tree = h.render()
	eq(warning(tree), nil, "the line gone")
	assert(h.logs[3]:find("nothing to confirm (no change)", 1, true), h.logs[3])
	eq(#h.evals, evals, "nothing evaluated again")
	h.restore()
end)

test("test event: a replace the engine accepts is sent and booked as the button does", function()
	local function run(viaEvent)
		local h = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = 1e9, evaluate = function() return pdOf(false, 0) end })
		if viaEvent then
			h.render()
			h.fire({ entity = 100, rtr_street = 5 })
		else
			find(h.render(), "ComboBox")[1].onValueChange(5)
			button(h.render()).onClick()
		end
		eq(#h.sent, 1); eq(h.proposals[1].params.rtr_street, 5)
		h.finish(1, true, { resultProposalData = { costs = 0 }, resultEntities = { 101 }, proposal = {} }, 1e9)
		local last = h.saved[panel.SAVE_KEY].last
		local out = { books = #h.books, booked = last.booked, ok = last.ok, guard = last.guard, newEntity = last.newEntity, logs = #h.logs }
		h.restore()
		return out, h
	end
	local b = run(false)
	local e, h = run(true)
	for _, k in ipairs({ "books", "booked", "ok", "guard", "newEntity" }) do eq(e[k], b[k], k) end
	eq(e.logs, b.logs + 1, "the event's own line only")
	assert(h.logs[#h.logs]:find("rtr_street 3->5: sent", 1, true), h.logs[#h.logs])
	-- while the rebuild is in flight a second event does nothing
	local h2 = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = 1e9, evaluate = function() return pdOf(false, 0) end })
	h2.render()
	h2.fire({ entity = 100, rtr_street = 5 })
	h2.render()
	h2.fire({ entity = 100, rtr_street = 6 })
	eq(#h2.sent, 1, "one rebuild")
	assert(h2.logs[#h2.logs]:find("busy", 1, true), h2.logs[#h2.logs])
	h2.finish(1, true, {})
	h2.restore()
end)

------------------------------------------------------------------------
-- The button's price is the game's own estimate (2026-12-13; rta150v e2e:
-- the button said $8,300, the game took 12,234 for 3->5 and 14,364 for
-- 6->7; the user: 「A: ボタンに、ゲームが取る額を出す」). The figures are
-- the rta150r e2e's makeProposalData costs.
------------------------------------------------------------------------

-- eq of two returns against the expected pair
local function eq2(got, want, msg)
	eq(got[1], want[1], msg); eq(got[2], want[2], msg)
end

local function sendCheck(costs) return { collisions = 0, critical = false, messages = 0, costs = costs } end

test("panel price: the engine's costs of a replace it builds; else the formula's; nothing without a change", function()
	local c = { rtr_street = 5 }
	eq2({ panel.price(c, sendCheck(12234), 8300) }, { 12234, "engine" })
	eq2({ panel.price(c, sendCheck(0), 8300) }, { 0, "engine" }, "the game's 0 is a price (a tram change)")
	eq2({ panel.price(c, sendCheck(nil), 8300) }, { 8300, "formula" }, "no costs")
	eq2({ panel.price(c, sendCheck(-5), 8300) }, { 8300, "formula" }, "below 0")
	eq2({ panel.price(c, sendCheck(0 / 0), 8300) }, { 8300, "formula" }, "NaN")
	eq2({ panel.price(c, sendCheck(math.huge), 8300) }, { 8300, "formula" }, "infinite")
	eq2({ panel.price(c, nil, 8300) }, { 8300, "formula" }, "no estimate")
	eq2({ panel.price(c, "x", 8300) }, { 8300, "formula" }, "not a table")
	eq2({ panel.price(c, { collisions = 24, critical = false, costs = 12689 }, 8300) }, { 8300, "formula" }, "a refused replace's costs are not its price")
	eq2({ panel.price(c, { collisions = 0, critical = true, costs = 1 }, 8300) }, { 8300, "formula" }, "critical")
	eq2({ panel.price({}, sendCheck(12234), 8300) }, { 0, "none" })
	eq2({ panel.price(nil, sendCheck(12234), 8300) }, { 0, "none" })
	eq2({ panel.price(c, nil, nil) }, { 0, "formula" })
	eq2({ panel.price(c, sendCheck(12234.4), 8300) }, { 12234, "engine" }, "whole money")
end)

test("panel readCheck: the costs read on their own; unreadable costs leave the verdict", function()
	local r = panel.readCheck({ errorState = { critical = false, messages = {} }, collisionInfo = { collisionEntities = {} }, costs = 14364 })
	eq(r.costs, 14364); eq(panel.verdict(r), "send")
	local pd = setmetatable({ errorState = { critical = false, messages = {} }, collisionInfo = { collisionEntities = {} } },
		{ __index = function(_, k) if k == "costs" then error("no costs here") end end })
	r = panel.readCheck(pd)
	assert(r, "still read"); eq(r.costs, nil); eq(panel.verdict(r), "send")
end)

test("panel evaluate with an estimate: its price, its money; asked only for an allowed change; an error is the formula", function()
	local p = defaultParams({ rtr_placed = 1, rtr_street = 3 })
	local plain = panel.evaluate("ramp", p, 1980, { rtr_street = 5 }, 1e9)
	eq(plain.source, "formula"); eq(plain.total, plain.formulaTotal); eq(plain.total, plain.fee, "the fee only")
	local asked = 0
	local function est(changed, q)
		asked = asked + 1
		eq(changed.rtr_street, 5); eq(q.rtr_street, 5); eq(q.rtr_placed, 1)
		return sendCheck(12234)
	end
	local e = panel.evaluate("ramp", p, 1980, { rtr_street = 5 }, 1e9, est)
	eq(asked, 1); eq(e.total, 12234); eq(e.source, "engine"); eq(e.formulaTotal, plain.total)
	eq(e.fee, plain.fee, "the formula's parts kept for the read port"); eq(e.check.costs, 12234)
	eq(e.canConfirm, true)
	-- money: the engine's price, not the formula's
	assert(plain.total < 12000, "the formula is below the balance")
	e = panel.evaluate("ramp", p, 1980, { rtr_street = 5 }, 12000, est)
	eq(e.money, false); eq(e.canConfirm, false)
	eq(panel.evaluate("ramp", p, 1980, { rtr_street = 5 }, 12000).money, true, "the formula alone would have let it")
	-- no change, a refused one: not asked
	asked = 0
	e = panel.evaluate("ramp", p, 1980, {}, 1e9, est)
	eq(asked, 0); eq(e.total, 0); eq(e.source, "none")
	e = panel.evaluate("ramp", p, 1969, { rtr_tunnel = 2 }, 1e9, function() asked = asked + 1 end)
	eq(e.refused, "tunnel_year"); eq(asked, 0)
	-- an estimate that throws or gives nothing: the formula
	e = panel.evaluate("ramp", p, 1980, { rtr_street = 5 }, 1e9, function() error("boom") end)
	eq(e.source, "formula"); eq(e.total, plain.total); eq(e.check, nil)
	e = panel.evaluate("ramp", p, 1980, { rtr_street = 5 }, 1e9, function() return nil end)
	eq(e.source, "formula"); eq(e.total, plain.total)
	-- the game's 0: free, and confirmable with no money
	e = panel.evaluate("ramp", p, 1980, { rtr_tram = 2 }, 0, function() return sendCheck(0) end)
	eq(e.total, 0); eq(e.source, "engine"); eq(e.canConfirm, true)
end)

test("panel estimate cache: one per construction, by key; a nil answer is kept", function()
	local c = panel.newEstimateCache()
	eq2({ c.lookup(100, "a") }, { false, nil })
	c.store(100, "a", nil)
	eq2({ c.lookup(100, "a") }, { true, nil }, "nil kept: not asked again")
	c.store(100, "b", sendCheck(5))
	eq(c.lookup(100, "a"), false, "the last draft only")
	local hit, v = c.lookup(100, "b"); eq(hit, true); eq(v.costs, 5)
	eq(c.lookup(101, "b"), false, "another construction")
	eq(panel.paramsKey({ b = 2, a = 1, t = {}, f = function() end, [1] = 3, s = "x", y = true }), "a=1,b=2,s=x,y=true")
	eq(panel.paramsKey({ a = 1, b = 2 }), panel.paramsKey({ b = 2, a = 1 }))
	eq(panel.paramsKey(nil), "")
end)

test("panel record: the button's price and its source; anything else dropped", function()
	local r = panel.plainRecord({ price = 12234.2, source = "engine", last = { source = "formula", formulaTotal = 8300, expected = 8300 } })
	eq(r.price, 12234); eq(r.source, "engine"); eq(r.last.source, "formula"); eq(r.last.formulaTotal, 8300)
	r = panel.plainRecord({ price = "x", source = "guess", last = { source = 3 } })
	eq(r.price, nil); eq(r.source, nil); eq(r.last.source, nil)
end)

local function costPd(costs)
	local pd = pdOf(false, 0, {})
	pd.costs = costs
	return pd
end

-- A placed town-small ramp (street 3) picked to `to`, with the engine's
-- estimate `costs` (a function of the call's number when a function).
local function pricedPanel(costs, to, balance)
	local n = 0
	local h = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = balance or 1e9,
		evaluate = function()
			n = n + 1
			return costPd(type(costs) == "function" and costs(n) or costs)
		end })
	find(h.render(), "ComboBox")[1].onValueChange(to)
	return h
end

test("panel script: the button shows the game's estimate, asked once for the draft; the confirm charges it once", function()
	local h = pricedPanel(12234, 5)
	local tree = h.render()
	eq(priceText(tree), "$12234", "the game's price, 3->5")
	eq(#h.evals, 1, "asked for the draft")
	h.render(); tree = h.render()
	eq(#h.evals, 1, "the same draft: not asked again")
	eq(priceText(tree), "$12234")
	local rec = h.saved[panel.SAVE_KEY]
	eq(rec.price, 12234); eq(rec.source, "engine")
	button(tree).onClick()
	eq(#h.evals, 2, "the confirm asks again"); eq(#h.sent, 1)
	-- the engine takes what it estimated (rta150v: costs = the balance's fall)
	h.finish(1, true, { resultProposalData = { costs = 12234 }, resultEntities = { 101 }, proposal = {} }, 1e9 - 12234)
	eq(#h.books, 0, "nothing booked on top")
	local last = h.saved[panel.SAVE_KEY].last
	eq(last.expected, 12234); eq(last.source, "engine"); eq(last.booked, 0)
	eq(last.engineCost, 12234); eq(last.engineDelta, 12234, "the balance fell by the button's amount")
	h.restore()
end)

test("panel script: when the send takes less than the estimate, the rest is booked, so the button's amount is paid", function()
	local h = pricedPanel(14364, 7)
	button(h.render()).onClick()
	h.finish(1, true, { resultProposalData = { costs = 14000 }, resultEntities = { 101 }, proposal = {} }, 1e9 - 14000)
	eq(h.books[1], -364, "the rest: 14000 taken + 364 = the button's 14364")
	eq(h.saved[panel.SAVE_KEY].last.expected, 14364)
	h.restore()
end)

test("panel script: the game's 0 is shown and charged as 0 (a tram change)", function()
	local h = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = 1e9, evaluate = function() return costPd(0) end })
	toggles(h.render())[1].onValueChange(2)
	local tree = h.render()
	eq(priceText(tree), "$0"); eq(button(tree).meta.enabled, true)
	button(tree).onClick()
	h.finish(1, true, { resultProposalData = { costs = 0 }, resultEntities = { 101 }, proposal = {} }, 1e9)
	eq(#h.books, 0); eq(h.saved[panel.SAVE_KEY].last.booked, 0)
	h.restore()
end)

test("panel script: without the game's estimate the button shows the formula's, which the panel books itself", function()
	local p = defaultParams({ rtr_placed = 1, rtr_street = 3 })
	local f = panel.evaluate("ramp", p, 1980, { rtr_street = 5 }, 1e9)
	for _, ev in ipairs({ false, function() return nil end, function() error("x") end, function() return costPd(nil) end }) do
		local h = loadPanel({ params = p, year = 1980, balance = 1e9, evaluate = ev or nil })
		find(h.render(), "ComboBox")[1].onValueChange(5)
		local tree = h.render()
		eq(priceText(tree), "$" .. f.total); eq(h.saved[panel.SAVE_KEY].source, "formula")
		button(tree).onClick()
		h.finish(1, true, { resultProposalData = { costs = 0 } }, 1e9)
		eq(h.books[1], -f.total, "the whole formula's charge")
		eq(h.saved[panel.SAVE_KEY].last.source, "formula")
		h.restore()
	end
	-- nil answers are kept: a build that cannot estimate is not asked every render
	local h = loadPanel({ params = p, year = 1980, balance = 1e9, evaluate = function() return nil end })
	find(h.render(), "ComboBox")[1].onValueChange(5)
	h.render(); h.render(); h.render()
	eq(#h.evals, 1)
	h.restore()
end)

test("panel script: a confirm whose fresh price is not the button's stops and shows it; the next click sends it", function()
	-- the world changed after the pick's estimate
	local h = pricedPanel(function(n) return n == 1 and 1000 or 2000 end, 5)
	local tree = h.render()
	eq(priceText(tree), "$1000")
	button(tree).onClick()
	eq(#h.sent, 0, "not sent at a price the button did not show"); eq(#h.books, 0)
	local last = h.saved[panel.SAVE_KEY].last
	eq(last.ok, false); eq(last.shown, 1000); eq(last.expected, 2000); eq(last.booked, 0)
	eq(h.saved[panel.SAVE_KEY].price, 2000, "the read port has the new price")
	tree = h.render()
	eq(priceText(tree), "$2000", "the button shows the confirm's estimate")
	eq(warning(tree), "rtr_settings_price_changed")
	eq(find(tree, "ComboBox")[1].value, 5, "the draft stays")
	eq(button(tree).meta.enabled, true)
	button(tree).onClick()
	eq(#h.sent, 1, "sent at the shown price")
	h.finish(1, true, { resultProposalData = { costs = 2000 } }, 1e9 - 2000)
	eq(h.saved[panel.SAVE_KEY].last.expected, 2000); eq(#h.books, 0)
	h.restore()
	-- the fresh one is above the balance: not sent, the button off
	local h2 = pricedPanel(function(n) return n == 1 and 1000 or 20000 end, 5, 15000)
	tree = h2.render()
	eq(button(tree).meta.enabled, true)
	button(tree).onClick()
	eq(#h2.sent, 0, "not enough money now")
	assert((h2.sets or 0) > 0, "a state set, so the game renders the new price")
	tree = h2.render()
	eq(priceText(tree), "$20000", "the cache has the confirm's")
	eq(button(tree).meta.enabled, false); eq(warning(tree), "Not Enough Money")
	h2.restore()
	-- the test event has no button: its fresh price is sent as it is
	local h3 = pricedPanel(function(n) return n == 1 and 1000 or 2000 end, 5)
	h3.render()
	h3.fire({ entity = 100 })
	eq(#h3.sent, 1, "the event sends")
	h3.finish(1, true, { resultProposalData = { costs = 2000 } }, 1e9 - 2000)
	eq(h3.saved[panel.SAVE_KEY].last.expected, 2000); eq(#h3.books, 0)
	h3.restore()
	-- with shown, the event goes the button's stop (the e2e of a moved price)
	local h4 = pricedPanel(function(n) return n == 1 and 1000 or 2000 end, 5)
	h4.render()
	h4.fire({ entity = 100, shown = 1000 })
	eq(#h4.sent, 0, "stopped"); eq(h4.saved[panel.SAVE_KEY].last.shown, 1000)
	assert(h4.logs[#h4.logs]:find("price changed 1000 -> 2000", 1, true), h4.logs[#h4.logs])
	h4.fire({ entity = 100, shown = 2000 })
	eq(#h4.sent, 1, "the shown price: sent")
	h4.restore()
end)

test("panel script: the render never asks the engine; an unpriced draft shows the formula until a pick or a click asks", function()
	local p = defaultParams({ rtr_placed = 1, rtr_street = 3 })
	local f = panel.evaluate("ramp", p, 1980, { rtr_street = 5 }, 1e9)
	local w = { params = p, year = 1980, balance = 1e9, evaluate = function() return costPd(12234) end }
	local h = loadPanel(w)
	h.render(); h.render()
	eq(#h.evals, 0, "no draft: nothing asked")
	find(h.render(), "ComboBox")[1].onValueChange(5)
	eq(#h.evals, 1, "the pick asks")
	eq(h.saved[panel.SAVE_KEY].price, 12234, "the pick's record has the price"); eq(h.saved[panel.SAVE_KEY].source, "engine")
	for _ = 1, 5 do h.render() end
	eq(#h.evals, 1, "renders do not ask")
	-- a new year: the cached estimate is not this draft's any more
	w.year = 1981
	local tree = h.render()
	eq(#h.evals, 1, "the render still does not ask")
	eq(priceText(tree), "$" .. f.total); eq(h.saved[panel.SAVE_KEY].source, "formula")
	button(tree).onClick()
	eq(#h.evals, 2, "the click asks"); eq(#h.sent, 0, "the button showed the formula's: stopped")
	tree = h.render()
	eq(priceText(tree), "$12234"); eq(#h.evals, 2)
	button(tree).onClick()
	eq(#h.sent, 1)
	h.restore()
end)

test("panel script: the estimate carries the send's context (the player, the refundables)", function()
	local h = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = 1e9,
		refundables = { 777 }, evaluate = function() return costPd(9000) end })
	find(h.render(), "ComboBox")[1].onValueChange(5)
	eq(h.contexts[1].player, 5); eq(h.contexts[1].refundableEntities[1], 777)
	button(h.render()).onClick()
	eq(h.contexts[2].refundableEntities[1], 777, "the confirm's too")
	eq(h.sent[1].cmd.ctx.refundableEntities[1], 777, "as the send's")
	h.restore()
	-- none to refund: no field
	local h2 = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = 1e9, evaluate = function() return costPd(9000) end })
	find(h2.render(), "ComboBox")[1].onValueChange(5)
	eq(h2.contexts[1].refundableEntities, nil); eq(h2.contexts[1].player, 5)
	h2.restore()
end)

test("panel script: not enough money for the game's price, though enough for the formula's", function()
	local h = pricedPanel(12234, 5, 10000)
	local tree = h.render()
	eq(button(tree).meta.enabled, false); eq(warning(tree), "Not Enough Money")
	h.restore()
end)

test("panel script: a refused estimate shows the formula's price; the confirm stops it as before", function()
	local h = loadPanel({ params = defaultParams({ rtr_placed = 1, rtr_street = 3 }), year = 1980, balance = 1e9,
		evaluate = function() local pd = pdOf(false, 24); pd.costs = 12689; return pd end })
	find(h.render(), "ComboBox")[1].onValueChange(1)
	local tree = h.render()
	local f = panel.evaluate("ramp", defaultParams({ rtr_placed = 1, rtr_street = 3 }), 1980, { rtr_street = 1 }, 1e9)
	eq(priceText(tree), "$" .. f.total, "not the refused build's 12689")
	button(tree).onClick()
	eq(#h.sent, 0); eq(warning(h.render()), "rtr_settings_refused_width")
	h.restore()
end)
