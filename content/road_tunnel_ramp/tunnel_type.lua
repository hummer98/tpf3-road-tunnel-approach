-- The tunnel the ramp leads into (rtr_tunnel): the base game's two car
-- tunnels, picked in the settings panel (content/gui/rtr_settings.script.lua)
-- after placement. Pure Lua (no engine calls), so tests/run.lua loads it.
--
-- Not a .con param: the build menu cannot hide an entry by year, and the
-- concrete tunnel comes in 1970 (its yearFrom, base 40460
-- res/infrastructure/tunnel/tunnel/tunnel_b_car.lua). The panel offers it
-- from that year; a missing key is the rock tunnel, the one every ramp was
-- built with before.
--
-- Only the edge type changes. The layout keeps the con's tunnelHeight
-- (10.55m, the rock tunnel's) for both: the concrete one is 0.52m lower, so
-- its portal sits under the same lid with that much to spare, and the
-- trench, lid and depth stay where they were (the panel's rebuild moves
-- nothing but the tunnel).
local M = {}

M.KEY = "rtr_tunnel"

-- The labels are the base game's own keys, so the panel says what the
-- tunnel's tooltip says (ja 岩のトンネル / コンクリートのトンネル).
M.TUNNELS = {
	{ number = 1, ref = "::/infrastructure/tunnel/tunnel_a_car.tunnel", yearFrom = 1900, label = "INFRA_TUNNEL_ROCK_NAME" },
	{ number = 2, ref = "::/infrastructure/tunnel/tunnel_b_car.tunnel", yearFrom = 1970, label = "INFRA_TUNNEL_CONCRETE_NAME" },
}

-- The tunnel's number in params: 1 (rock) when missing, not a number or
-- not one of TUNNELS.
function M.numberOf(p)
	local n = type(p) == "table" and tonumber(p[M.KEY]) or nil
	if not n or n ~= n then return 1 end
	n = math.floor(n + 0.5)
	return M.TUNNELS[n] and n or 1
end

-- The tunnel's resource: fallback (the con's cap.tunnelRef) when the key
-- is missing, so a ramp built before the key keeps exactly what it had.
function M.refOf(p, fallback)
	if type(p) ~= "table" or p[M.KEY] == nil then return fallback end
	return M.TUNNELS[M.numberOf(p)].ref
end

-- The tunnels on offer in year (nil: 1900, the game's first): those whose
-- yearFrom has come, and current (the one built) always, so a panel opened
-- on a ramp never loses the choice it shows.
function M.available(year, current)
	year = tonumber(year) or 1900
	local out = {}
	for _, t in ipairs(M.TUNNELS) do
		if t.yearFrom <= year or t.number == current then out[#out + 1] = t end
	end
	return out
end

return M
