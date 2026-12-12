-- Plugs the settings panel into the window a placed approach opens (the
-- base's EmptyConstructionWidgetContent, gui/entity_window/empty_construction/
-- empty_construction.tl, for a construction with no station, depot or
-- industry). The base's only plugin there is the notification line at
-- order 0; 10 puts the panel under it. The panel shows nothing for any
-- other construction (rtr_settings.script.lua).
function data()
	return {
		type = "react-plugin ::EmptyConstructionEowExtensionPoint",
		data = {
			filePath = "road_tunnel_ramp::/gui/rtr_settings.script@RtrSettingsPlugin",
			order = 10,
		},
	}
end
