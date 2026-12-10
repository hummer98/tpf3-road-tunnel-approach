-- Road Tunnel Approach: registers the GUI script that copies the build
-- menu's per-save memory (road_tunnel_ramp/menu_memory.lua) where a
-- read-only tf3ctl eval can read it (docs/e2e.md). guiUpdate is the state
-- that eval runs in, and a read-only eval cannot call api.gui itself (the
-- probe takes api.gui out). No game script. Never rename or move this file
-- or the script: a save names its scripts by their resource names (the same
-- note in rtr_approach_tram.gs.lua).
function data()
	return {
		guiUpdateScript = { fileName = "rtr_menu_memory.script@guiUpdate" },
	}
end
