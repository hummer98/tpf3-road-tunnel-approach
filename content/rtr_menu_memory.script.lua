-- Road Tunnel Approach: the GUI script of the menu memory's read port
-- (registered by rtr_menu_memory.gs.lua). guiUpdate runs every frame; the
-- save data changes only when the menu does, so it is read every
-- READ_EVERY frames. It only reads: the menu side writes
-- (gui/rtr_grade.script.lua, road_tunnel_ramp/menu_memory.lua).
local READ_EVERY = 30

local memory = nil
local failed = false
local frames = 0

local script = {}

function script.guiUpdate()
	if failed then return end
	if not memory then
		local ok, m = pcall(require, "road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua")
		if not ok or type(m) ~= "table" then
			failed = true
			pcall(print, "[road_tunnel_ramp] menu memory: read port could not start: " .. tostring(m))
			return
		end
		memory = m
	end
	frames = frames + 1
	if frames < READ_EVERY then return end
	frames = 0
	pcall(memory.refreshMirror, memory.gameStore())
end

function data()
	return script
end
