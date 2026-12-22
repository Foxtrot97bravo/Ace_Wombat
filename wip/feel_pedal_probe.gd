extends SceneTree
## Full pedal in level flight, for checking the fly-by-wire flies the sideslip
## the pedals ask for under a flight feel: prints the sideslip it settles at
## with today's flight and with the test build, from the same model speed.
##
## godot --headless --path . --script res://wip/feel_pedal_probe.gd

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")


func _init() -> void:
	var test: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/feel/test_build.json"))
	for name in ["today", "test build"]:
		for kmh in [500.0, 700.0, 900.0]:
			var jet: RefCounted = JetFactory.create("light_fighter")
			if name == "test build":
				jet.apply_feel(test)
			var world: RefCounted = TestWorlds.open_air(jet, 3000.0 / jet.height_scale, kmh / 3.6 * jet.speed_ratio, false)
			var line: String = ""
			for t in 600:
				var i := SimInput.new()
				i.throttle = 0.8
				i.yaw = 1.0 if t >= 120 else 0.0
				world.step([i])
				if t in [179, 239, 359, 599]:
					line += "  %.1f s %.2f°" % [(t - 119) / 120.0, rad_to_deg(jet.beta)]
			print("%-10s %4.0f km/h model, full pedal, sideslip:%s (asks %.1f°)" % [name, kmh, line, rad_to_deg(jet.fbw_sideslip_per_pedal)])
	quit()
