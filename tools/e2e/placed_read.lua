-- e2e (read only, plain tf3ctl eval): whether a ramp or median approach
-- carries the placed mark (rtr_placed, content/road_tunnel_ramp/
-- placed_mark.lua), and whether each descent's start is joined to the
-- handed-over approach in front of it. Self-contained (not the mod's
-- code), so it reads the engine the same whether or not the mod's code works.
--
--   sed -e 's/__CONSTRUCTION__/12345/' tools/e2e/placed_read.lua > "$SCRATCH/placed.lua"
--   python3 .../tf3ctl.py --owner mod-keeper eval --file "$SCRATCH/placed.lua"
--
-- __CONSTRUCTION__: the construction id. Gives fileName, the params the
-- mark depends on (rtr_placed, rtr_placed_street the median's centre
-- on record, rtr_approach_hand_over, rtr_street,
-- rtr_tram, read as the mod reads them; params_* the plain params' same
-- keys), and per node of the construction's own (frozen) edges at its
-- local x = 0, z = 0 (a descent's start): the street edges there, each
-- frozen or not and its far end's local x. joined = an edge not the
-- construction's whose far end lies in front (x < -1): the approach,
-- handed over and kept through the rebuild.
local CONSTRUCTION = __CONSTRUCTION__

local CT = api.type.ComponentType
local TOL = 0.5 -- m: a node at x = 0, z = 0

local function get(e, ct)
	local ok, v = pcall(function() return api.engine.getComponent(e, ct) end)
	if ok then return v end
	return nil
end
local function try(fn)
	local ok, v = pcall(fn)
	if ok then return v end
	return nil
end
local function list(v)
	local out = {}
	if v == nil then return out end
	pcall(function() for i = 1, #v do out[#out + 1] = v[i] end end)
	if #out == 0 then pcall(function() for _, x in pairs(v) do out[#out + 1] = x end end) end
	return out
end

local out = { construction = CONSTRUCTION }
local c = get(CONSTRUCTION, CT.CONSTRUCTION)
if not c then
	out.why = "no CONSTRUCTION (gone, or not one)"
	return out
end
out.fileName = tostring(try(function() return c.fileName end))
-- (an engine table read as a plain one where it can be; nil or empty
-- gives an empty table)
local function plainOf(field)
	local p = try(function() return c[field] end)
	local t = type(p) == "userdata" and try(function() return p:asTable() end) or p
	if type(t) ~= "table" then return {} end
	return t
end
local KEYS = { "rtr_placed", "rtr_placed_street", "rtr_approach_hand_over", "rtr_street", "rtr_tram" }
-- The values the mod decides by: params_native first, params when that
-- is empty, as approach_tram.lua's constructionInfo (and so
-- placed_mark.needs) reads them; paramsFrom names which. The plain params
-- (what the mark's replacement starts from, placed_mark.rawParams) also
-- go out as params_*, so a difference between the two shows.
local native, plainP = plainOf("params_native"), plainOf("params")
local used = native
out.paramsFrom = "params_native"
if next(native) == nil then used, out.paramsFrom = plainP, "params" end
if next(used) == nil then out.paramsFrom = nil end
for _, k in ipairs(KEYS) do
	out[k] = try(function() return used[k] end)
	out["params_" .. k] = try(function() return plainP[k] end)
end
out.marked = tonumber(out.rtr_placed) == 1

local m
for _, base in ipairs({ 0, 1 }) do
	local t, all = {}, true
	pcall(function() for i = 1, 16 do t[i] = c.transf[i - 1 + base] end end)
	for i = 1, 16 do if type(t[i]) ~= "number" then all = false end end
	if all then m = t; break end
end
out.frameRead = m ~= nil
if not m then return out end
local function toLocal(pos)
	local d = { pos.x - m[13], pos.y - m[14], pos.z - m[15] }
	local r = {}
	for k, base in ipairs({ 0, 4, 8 }) do
		local ax, ay, az = m[base + 1], m[base + 2], m[base + 3]
		local n = ax * ax + ay * ay + az * az
		r[k] = n > 0 and math.floor((d[1] * ax + d[2] * ay + d[3] * az) / n * 100 + 0.5) / 100 or 0
	end
	return { x = r[1], y = r[2], z = r[3] }
end
local function nodeLocal(n)
	local bn = get(n, CT.BASE_NODE)
	local pos = bn and try(function() return bn.position end)
	return pos and toLocal({ x = pos.x, y = pos.y, z = pos.z })
end

local frozen, nodes = {}, {}
for _, e in ipairs(list(try(function() return c.frozenEdges end))) do frozen[tonumber(e)] = true end
out.frozenEdges = 0
for e in pairs(frozen) do
	out.frozenEdges = out.frozenEdges + 1
	local be = get(e, CT.BASE_EDGE)
	for _, k in ipairs({ "node0", "node1" }) do
		local n = be and tonumber(try(function() return be[k] end))
		if n then nodes[n] = true end
	end
end
out.starts = {}
for n in pairs(nodes) do
	local at = nodeLocal(n)
	if at and math.abs(at.x) <= TOL and math.abs(at.z) <= TOL then
		local s = { node = n, y = at.y, edges = {} }
		for _, e in ipairs(list(try(function() return api.engine.system.streetSystem.getNodeStreetSegments(n) end))) do
			e = tonumber(e)
			local be = get(e, CT.BASE_EDGE)
			local n0, n1 = be and tonumber(be.node0), be and tonumber(be.node1)
			local far = n0 == n and n1 or n0
			local fl = far and nodeLocal(far)
			local r = { edge = e, frozen = frozen[e] == true, farX = fl and fl.x }
			s.edges[#s.edges + 1] = r
			if not r.frozen and fl and fl.x < -1 then s.joined = e end
		end
		table.sort(s.edges, function(a, b) return a.edge < b.edge end)
		out.starts[#out.starts + 1] = s
	end
end
table.sort(out.starts, function(a, b) return a.y < b.y end)
return out
