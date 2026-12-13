-- The settings panel in a placed approach's window (rtr_settings.res.lua):
-- the street, the tram track, the catenary and the tunnel, kept as a draft
-- until the confirm button (確定) rebuilds the approach and charges for it.
-- What it offers, costs and refuses is settings_panel.lua (tested
-- offline); this file only reads the engine and sends the commands.
--
-- The user, 2026-12-12: 「この「設定」のUIに決定ボタンがないのが他のUIたち
-- と違ってびっくりするので、変更を決定するボタン（確定）を付けたいです。
-- それに合わせて適当な置き換え費用を請求してもいいかな」, and for the tunnel
-- 「ここで設定を押したらトンネル種別を変更できたほうがいいと思うのですが」.
-- The confirm button is the base's replace button (bridge_and_tunnel.tl):
-- the same classes, the price on it, the warnings line above it.
local react = ug_require "::/gui/main/react.lua"
local builtin = ug_require "::/gui/main/builtin.lua"
local engine_react_util = ug_require "::/gui/main/engine_react_util.tl"
local content_card = ug_require "::/gui/main/content_card.tl"
local gui_react_util = ug_require "::/gui/main/gui_react_util.tl"
local empty_construction_eow = ug_require "::/gui/entity_window/empty_construction/empty_construction_eow.script.tl"
local panel = require "road_tunnel_ramp::/road_tunnel_ramp/settings_panel.lua"

-- Failures only, once each (a panel re-renders on every change).
local reported = {}
local function report(key, msg)
	if reported[key] then return end
	reported[key] = true
	local out = debugPrint or print
	pcall(out, "[road_tunnel_ramp] " .. tostring(msg))
end

local function text(key, fallback)
	local ok, s = pcall(_, key)
	if ok and type(s) == "string" and s ~= key and s ~= "" then return s end
	return fallback or key
end

local function money(n)
	local ok, s = pcall(api.util.formatMoney, n)
	if ok and type(s) == "string" then return s end
	return tostring(n)
end

local function balanceNow()
	-- nil: infinite money (the base's own reading, bridge_and_tunnel.tl)
	local ok, b = pcall(function()
		return api.engine.util.finance.getPlayersBalance(api.engine.util.getPlayer())
	end)
	if ok then return b end
	return nil
end

-- What the panel needs from the engine for entityId, or nil when it is not
-- one of this mod's approaches (no panel then).
local function readTarget(entityId)
	if entityId == nil then return nil end
	local ok, t = pcall(function()
		if not api.engine.entityExists(entityId) then return nil end
		local con = api.engine.getComponent(entityId, api.type.ComponentType.CONSTRUCTION)
		if not con then return nil end
		local kind = panel.kindOf(con.fileName)
		if not kind then return nil end
		return {
			entity = entityId,
			kind = kind,
			params = panel.copyParams(con.params),
			year = api.engine.util.getYear(),
			balance = balanceNow(),
		}
	end)
	if ok then return t end
	report("read", "settings: reading the construction failed: " .. tostring(t))
	return nil
end

-- Entities with a rebuild in flight. The pending state alone lets two clicks
-- in the same frame through (useState:old() is a frame old); this table
-- changes at once.
local inFlight = {}

local store = nil
local function record(rec)
	store = store or panel.gameStore()
	pcall(panel.record, rec, store, report)
end

-- Books the panel's charge in the finance window's construction row for
-- streets (as the street build it replaces is booked).
local function book(amount)
	if amount <= 0 then return true end
	local ok, err = pcall(function()
		local J = api.type.JournalEntry
		local entry = J.new()
		entry.amount = -amount
		entry.time = -1
		entry.category.type = J.Type.CONSTRUCTION
		pcall(function()
			entry.category.construction = J.Construction.STREET
			entry.category.carrier = J.Carrier.ROAD
		end)
		api.cmd.sendCommand(api.cmd.makeJournalBookAssetCmd(api.engine.util.getPlayer(), entry, api.type.Vec3f.new(0, 0, 0)))
	end)
	if not ok then report("book", "settings: booking the charge failed: " .. tostring(err)) end
	return ok
end

-- The engine's error lines of a refused build, joined.
local function messagesOf(cmdData)
	local out = {}
	pcall(function()
		local msgs = cmdData.resultProposalData.errorState.messages
		for i = 1, #msgs do out[#out + 1] = tostring(msgs[i]) end
	end)
	return table.concat(out, " ")
end

local function engineCostOf(cmdData)
	local ok, c = pcall(function() return cmdData.resultProposalData.costs end)
	if ok then return tonumber(c) end
	return nil
end

local function newEntityOf(cmdData)
	local ok, e = pcall(function() return cmdData.resultEntities[1] end)
	if ok then return tonumber(e) end
	return nil
end

-- The engine's reading of the replace before it is sent: the same
-- remove-and-add the e2e evaluated (rta150r, 2026-12-13, tools/sp_eval_tpl.lua:
-- its answers matched every real send). Returns panel.readCheck's table,
-- or nil and why when the game cannot evaluate it (a missing function on
-- another build, an error): then the confirm is sent as before.
local function precheck(entityId, con, newParams)
	local ok, pd = pcall(function()
		local util = api.engine.util.proposal
		if util == nil or util.makeProposalData == nil then return nil end
		local SP = api.type.SimpleProposal
		if SP == nil or SP.ConstructionEntity == nil then return nil end
		local ce = SP.ConstructionEntity.new()
		ce.fileName = con.fileName
		ce.params = newParams
		ce.transf = con.transf
		ce.name = "rtr_settings_check"
		ce.playerEntity = api.engine.util.getPlayer()
		local sp = SP.new()
		sp.constructionsToAdd = { ce }
		sp.constructionsToRemove = { entityId }
		-- The context the real send carries (the player, the refundables
		-- of a just built approach), so the estimate is the send's price.
		local context = api.type.Context.new()
		context.player = api.engine.util.getPlayer()
		local refundables = api.gui.construction.getRefundableEntities()
		if refundables ~= nil then context.refundableEntities = refundables end
		return util.makeProposalData(sp, context)
	end)
	if not ok then return nil, tostring(pd) end
	if pd == nil then return nil, "not available" end
	return panel.readCheck(pd)
end

-- The game's estimates of the drafts (settings_panel.lua M.newEstimateCache).
local estimates = panel.newEstimateCache()

-- panel.evaluate's estimate for entityId: the pre-check above, whose costs
-- are what the game takes for the replace (rta150r/rta150v e2e,
-- 2026-12-13: equal to the balance's fall on every real send). Asked only
-- in a pick or a confirm (onValueChange, onClick, the test event): the
-- recipe's body runs off the main thread, where an engine call can bring
-- the game down past any pcall (tf3_kb gui.md, getApplicationTime's
-- SIGSEGV), so the render only reads what they left (cachedEstimate).
-- Leaves why it could not in out.err.
local function estimateKey(year, newParams)
	return tostring(year) .. "|" .. panel.paramsKey(newParams)
end

local function cachedEstimate(entityId, year)
	return function(changed, newParams)
		local hit, v = estimates.lookup(entityId, estimateKey(year, newParams))
		if hit then return v end
		return nil
	end
end

local function estimator(entityId, year, out)
	return function(changed, newParams)
		local key = estimateKey(year, newParams)
		local check, err
		local okCon, con = pcall(api.engine.getComponent, entityId, api.type.ComponentType.CONSTRUCTION)
		if okCon and con then
			-- The built params with only the changed keys overwritten, as
			-- the replace itself is sent.
			check, err = precheck(entityId, con, panel.paramsFor(con.params, changed))
		else
			err = okCon and "no construction" or tostring(con)
		end
		estimates.store(entityId, key, check)
		if out then out.err = err end
		return check
	end
end

local function row(label, control)
	return builtin.BoxLayout{
		orientation = builtin.type.Orientation.Horizontal,
		children = {
			builtin.TextView{ meta = { class = "font-scale-body" }, text = label },
			gui_react_util.makeHorizontalSpacer(),
			control,
		},
	}
end

local function control(field, value, onPick)
	if field.combo then
		local items = {}
		for __, o in ipairs(field.options) do
			items[#items + 1] = builtin.ComboBoxItem{
				value = o.number,
				content = builtin.TextView{ meta = { class = "font-scale-body" }, text = text(o.label) },
			}
		end
		return builtin.ComboBox{
			value = value,
			items = items,
			onValueChange = function(v) onPick(field.key, tonumber(v)) end,
		}
	end
	local buttons, selected = {}, 1
	for i, o in ipairs(field.options) do
		buttons[#buttons + 1] = { content = builtin.TextView{ meta = { class = "font-scale-body" }, text = text(o.label) } }
		if o.number == value then selected = i end
	end
	return builtin.ToggleButtonGroup{
		buttons = buttons,
		selected = selected,
		onValueChange = function(index)
			local o = field.options[tonumber(index)]
			if o then onPick(field.key, o.number) end
		end,
	}
end

local function refusalText(reason)
	if reason == "side_streets" then return text("rtr_settings_refused_side_streets") end
	if reason == "tunnel_year" then return text("rtr_settings_refused_tunnel_year") end
	return text("rtr_settings_refused_engine")
end

local function recipe(a, b)
	local params = b
	if not (type(a) == "table" and a.is_react_ref_info) then params = a end
	local entityId = params and params.entityId

	-- Hooks unconditionally, in the same order on every render.
	local targetState = engine_react_util.useStepState(function() return readTarget(entityId) end)
	local draftState = react.useState({})
	local lastState = react.useState(nil)
	local pendingState = react.useState(false)

	-- The confirm of draft d: the button's onClick and the test event both
	-- run this, so the test goes the button's whole way (the pre-check, the
	-- street set back, the line, the read port, the log, the real send).
	-- Returns what it did, for the test event's log line. shown: the price
	-- the clicked button showed (nil from the test event, which has none).
	local function confirm(d, shown)
		if pendingState:old() or inFlight[entityId] then return "busy: a rebuild is in flight" end
		-- Read again at the click: the step state may be a frame old,
		-- and the replace must start from the params built now.
		local now = readTarget(entityId)
		if not now then return "not an approach now" end
		d = d or {}
		-- One fresh estimate: its price is what is charged and its verdict
		-- stops a replace the game would refuse.
		local asked = {}
		local e = panel.evaluate(now.kind, now.params, now.year, d, now.balance, estimator(entityId, now.year, asked))
		if not e.canConfirm then
			-- A fresh price above the balance is in the cache now; the set
			-- renders it (the button off, the money line) though nothing else changed.
			if next(e.changed) ~= nil and not e.refused then draftState:set(d) end
			return "nothing to confirm (" .. tostring(e.refused or (next(e.changed) == nil and "no change") or "not enough money") .. ")"
		end
		-- The button must say what is paid: a price that moved since the
		-- render (the world changed, the year turned, the render had no
		-- estimate yet) is shown first, and the next click sends it. The
		-- fresh estimate is in the cache for the render to show.
		if shown ~= nil and e.total ~= shown and not panel.blocks(panel.verdict(e.check)) then
			local stop = {
				entity = entityId, ok = false, booked = 0, expected = e.total, source = e.source,
				formulaTotal = e.formulaTotal, shown = shown, year = now.year, changed = e.changed,
				reason = text("rtr_settings_price_changed"),
			}
			record({ entity = entityId, kind = now.kind, current = e.current, draft = d, last = stop, price = e.total, source = e.source })
			lastState:set(stop)
			draftState:set(d)
			return "stopped before sending: price changed " .. tostring(shown) .. " -> " .. tostring(e.total)
		end
		local before = balanceNow()
		local status = "sent"
		local result = {
			entity = entityId, expected = e.total, source = e.source, formulaTotal = e.formulaTotal,
			oldCost = e.oldCost, newCost = e.newCost,
			diff = e.diff, fee = e.fee, year = now.year, changed = e.changed,
		}
		local ok, err = pcall(function()
			local con = api.engine.getComponent(entityId, api.type.ComponentType.CONSTRUCTION)
			-- The built params with only the changed keys overwritten,
			-- as the base settings list does (construction.tl).
			local newParams = panel.paramsFor(con.params, e.changed)
			-- A replace the game would refuse is not sent: the street
			-- goes back to the built one and the card says to rebuild.
			local check, checkErr = e.check, asked.err
			if check == nil and checkErr == nil then checkErr = "not available" end
			result.guard = panel.verdict(check)
			if check then
				result.collisions = check.collisions
				result.messages = check.messages
				result.critical = check.critical
			else
				result.guardError = checkErr
			end
			if panel.blocks(result.guard) then
				result.ok = false
				result.booked = 0
				result.reason = text(panel.guardText(result.guard, e.changed))
				local combo = panel.comboText(e.current, e.changed)
				report("guard:" .. tostring(entityId) .. ":" .. combo, "settings: refused before sending: " .. result.guard
					.. ", " .. combo .. ", entity " .. tostring(entityId)
					.. ", collisions " .. tostring(result.collisions) .. ", critical " .. tostring(result.critical))
				local back = panel.draftAfterGuard(d, e.changed)
				-- The draft left behind is priced here, on the click: the
				-- render does not ask the engine.
				local eb = panel.evaluate(now.kind, now.params, now.year, back, now.balance, estimator(entityId, now.year))
				record({ entity = entityId, kind = now.kind, current = e.current, draft = back, last = result, price = eb.total, source = eb.source })
				draftState:set(back)
				lastState:set(result)
				status = "stopped before sending: " .. result.guard
				return
			end
			local proposal = api.engine.util.proposal.createProposalReplaceConstruction(entityId, newParams)
			if not proposal then error("no proposal") end
			local context = api.type.Context.new()
			context.player = api.engine.util.getPlayer()
			local refundables = api.gui.construction.getRefundableEntities()
			if refundables ~= nil then context.refundableEntities = refundables end
			pendingState:set(true)
			inFlight[entityId] = true
			api.cmd.sendCommand(api.cmd.makeWorldBuildProposalCmd(proposal, context, false, true), function(cmdData, success, entityAndRev)
				inFlight[entityId] = nil
				-- The window may be gone by now (a rebuild can give the
				-- approach a new entity): a failing state update must not
				-- stop the booking above it.
				local okCb, errCb = pcall(function()
					local after = balanceNow()
					result.engineCost = engineCostOf(cmdData)
					result.engineDelta = (before and after) and (before - after) or nil
					if success then
						-- In a function: a missing field must not stop the booking.
						pcall(function()
							api.gui.construction.updateRefundableEntities2(entityAndRev, cmdData.resultEntities, cmdData.proposal.proposal)
						end)
						local took = math.max(result.engineCost or 0, result.engineDelta or 0)
						result.booked = panel.toBook(e.total, took, before)
						book(result.booked)
						result.newEntity = newEntityOf(cmdData)
						result.ok = true
					else
						-- Nothing was built: nothing is charged, the draft stays.
						result.booked = 0
						result.ok = false
						local m = messagesOf(cmdData)
						result.reason = m ~= "" and m or text("rtr_settings_refused_engine")
					end
					-- The read port first: it does not depend on the window.
					record({ entity = entityId, kind = now.kind, current = e.current, draft = success and {} or d, last = result,
						price = success and 0 or e.total, source = success and "none" or e.source })
					if success then draftState:set({}) end
					lastState:set(result)
					pendingState:set(false)
				end)
				if not okCb then report("callback", "settings: after the rebuild: " .. tostring(errCb)) end
			end)
		end)
		if not ok then
			inFlight[entityId] = nil
			pendingState:set(false)
			result.ok = false
			result.booked = 0
			result.reason = text("rtr_settings_refused_engine") .. " (" .. tostring(err) .. ")"
			lastState:set(result)
			record({ entity = entityId, kind = now.kind, current = e.current, draft = d, last = result, price = e.total, source = e.source })
			report("send", "settings: the rebuild could not be sent: " .. tostring(err))
			status = "not sent: " .. tostring(err)
		end
		return status
	end

	-- The test event (settings_panel.lua M.TEST_EVENT): the picks as the
	-- rows' clicks make them, then the button's confirm. Every open empty
	-- construction window's panel hears it; only the one of that entity acts.
	local function testLog(msg)
		pcall(debugPrint or print, "[road_tunnel_ramp] settings: test confirm: " .. tostring(msg))
	end
	local function onTest(p)
		-- Another entity's panel keeps quiet, so a refusal is one line, not
		-- one per open window (only an unreadable entity is told by all).
		local id = type(p) == "table" and tonumber(p.entity) or nil
		if id ~= nil and id ~= entityId then return end
		local req, why = panel.testRequest(p)
		if not req then return testLog("refused: " .. why) end
		if req.entity ~= entityId then return end
		local now = readTarget(entityId)
		if not now then return testLog("entity " .. tostring(entityId) .. " is not an approach; nothing done") end
		local current = panel.currentOf(now.kind, now.params)
		local d = draftState:old() or {}
		local clears = false
		for __, k in ipairs(panel.KEYS) do
			local n = req.picks[k]
			if n ~= nil then
				if not panel.offered(now.kind, now.year, current, k, n) then
					return testLog("refused: " .. k .. " " .. tostring(n) .. " is not offered for this " .. now.kind)
				end
				local after = panel.applyPick(d, current, k, n)
				if panel.pickClearsLast(lastState:old(), d, after, k) then clears = true end
				d = after
			end
		end
		draftState:set(d)
		if clears then lastState:set(nil) end
		testLog("entity " .. tostring(entityId) .. ", " .. panel.comboText(current, panel.changed(current, d)) .. ": " .. confirm(d, req.shown))
	end
	if react.onEvent ~= nil then
		-- A param from outside must not throw into the GUI's event handling.
		react.onEvent(panel.TEST_EVENT, function(_, p)
			local ok, err = pcall(onTest, p)
			if not ok then testLog("failed: " .. tostring(err)) end
		end)
	end

	local t = targetState:old()
	if not t then
		return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = {} }
	end

	local draft = draftState:old() or {}
	local ev = panel.evaluate(t.kind, t.params, t.year, draft, t.balance, cachedEstimate(t.entity, t.year))
	local last = lastState:old()
	record({ entity = t.entity, kind = t.kind, current = ev.current, draft = draft, last = last, price = ev.total, source = ev.source })

	local function pick(key, number)
		local before = draftState:old() or {}
		-- A pick back to the built value is no change.
		local d = panel.applyPick(before, ev.current, key, number)
		draftState:set(d)
		-- A confirm stopped before sending put the draft back; its line
		-- goes with the next pick that changes the draft (panel.pickClearsLast:
		-- not the built value the combo box may report after the stop).
		local l = lastState:old()
		if panel.pickClearsLast(l, before, d, key) then lastState:set(nil); l = nil end
		-- The engine is asked here, on the pick, for the render to show.
		local ep = panel.evaluate(t.kind, t.params, t.year, d, t.balance, estimator(t.entity, t.year))
		record({ entity = t.entity, kind = t.kind, current = ev.current, draft = d, last = l, price = ep.total, source = ep.source })
	end

	local rows = {}
	for __, f in ipairs(panel.fields(t.kind, t.year, ev.current)) do
		local value = draft[f.key] or ev.current[f.key]
		rows[#rows + 1] = row(text(f.label), control(f, value, pick))
	end

	-- The warnings line: why the button is off, or why the last confirm
	-- did not go through.
	local warning = nil
	if ev.refused then
		warning = refusalText(ev.refused)
	elseif next(ev.changed) ~= nil and not ev.money then
		warning = text("Not Enough Money", "Not Enough Money") -- the vanilla key (ja 資金不足)
	elseif type(last) == "table" and last.ok == false and (next(ev.changed) ~= nil or panel.blocks(last.guard)) then
		warning = last.reason
	end
	if warning and warning ~= "" then
		rows[#rows + 1] = builtin.TextView{ meta = { class = "warnings, font-scale-body" }, text = warning }
	end

	local enabled = ev.canConfirm and not pendingState:old()
	rows[#rows + 1] = builtin.Button{
		meta = { class = "primary, costs", forceFocusable = true, enabled = enabled },
		content = builtin.Component{
			layout = builtin.BoxLayout{
				orientation = builtin.type.Orientation.Horizontal,
				children = {
					builtin.TextView{ meta = { class = "font-scale-body" }, text = text("rtr_settings_confirm", "Confirm") },
					gui_react_util.makeHorizontalSpacer(),
					builtin.TextView{ meta = { class = "font-scale-body" }, text = money(ev.total) },
					builtin.ImageView{
						path = "::/gui/entity_window/icons/cart_pay.tga",
						scaling = builtin.type.ImageViewScaling.AutoFit,
					},
				},
			},
		},
		onClick = function() confirm(draftState:old() or {}, ev.total) end,
	}

	local card = content_card.ContentCard{
		title = text("rtr_settings_title", "Approach settings"),
		initialCalloutTextPermanent = "",
		extraChildrenPermanent = {
			builtin.BoxLayout{
				meta = { class = "details" },
				orientation = builtin.type.Orientation.Vertical,
				children = rows,
			},
		},
		hasPermanentFocusables = true,
		gameCtx = params.gameCtx,
		showOnRightSide = params.showCalloutOnRightSide,
	}

	return builtin.BoxLayout{
		meta = { class = "box-plugin-vertical-space" },
		orientation = builtin.type.Orientation.Vertical,
		children = { card },
	}
end

local RtrSettingsPlugin = react.RegisterPluginRecipe(empty_construction_eow.EmptyConstructionEowExtensionPoint, "RtrSettingsPlugin", recipe)
if not RtrSettingsPlugin then report("register", "settings: the panel's plugin recipe was not registered") end

-- The engine calls the global data(), not the chunk's return value (a
-- trailing return aborts the GUI bootstrap).
function data()
	return { RtrSettingsPlugin = RtrSettingsPlugin }
end
