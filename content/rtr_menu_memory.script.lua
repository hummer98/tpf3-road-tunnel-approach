-- Road Tunnel Approach: the GUI script of the menu memory's read port
-- (registered by rtr_menu_memory.gs.lua). guiUpdate runs every frame; the
-- save data changes only when the menu does, so it is read every
-- READ_EVERY frames. It only reads: the menu side writes
-- (gui/rtr_grade.script.lua, road_tunnel_ramp/menu_memory.lua).
local READ_EVERY = 30

local memory = nil
local failed = false
local frames = 0
-- The ground slope Auto's read port (road_tunnel_ramp/ground_auto.lua),
-- mirrored the same way; on its own, so either failing leaves the other.
local ground = nil
local groundFailed = false

local script = {}

function script.guiUpdate()
	if failed and groundFailed then return end
	frames = frames + 1
	if frames < READ_EVERY then return end
	frames = 0
	if not memory and not failed then
		local ok, m = pcall(require, "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua")
		if ok and type(m) == "table" then
			memory = m
		else
			failed = true
			pcall(print, "[road_tunnel_ramp] menu memory: read port could not start: " .. tostring(m))
		end
	end
	if memory then pcall(memory.refreshMirror, memory.gameStore()) end
	if not ground and not groundFailed then
		local ok, g = pcall(require, "road_tunnel_ramp::/road_tunnel_ramp/ground_auto.lua")
		if ok and type(g) == "table" then
			ground = g
		else
			groundFailed = true
			pcall(print, "[road_tunnel_ramp] ground auto: read port could not start: " .. tostring(g))
		end
	end
	if ground then pcall(ground.refreshMirror, ground.gameStore()) end
end

function data()
	return script
end
