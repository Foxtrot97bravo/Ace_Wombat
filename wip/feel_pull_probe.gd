extends SceneTree
## Full-stick pull from level flight, for checking the fly-by-wire holds the
## G limit under a flight feel. Prints the peak G, when it got there and how
## long it stayed past the limit, for each feel and model speed.
##
## godot --headless --path . --script res://wip/feel_pull_probe.gd -- [feel.json] [model km/h ...]
## With no feel file it runs today's flight, alpha_scale 3 alone, speed_ratio 2
## alone and the test build, each from the same model speed and model height.

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")

const MODEL_ALTITUDE := 940.0


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var feels: Dictionary = {}
	var speeds: Array = []
	for a in args:
		if a.ends_with(".json"):
			feels[a.get_file()] = JSON.parse_string(FileAccess.get_file_as_string(a))
		elif a.is_valid_float():
			speeds.append(float(a))
	if feels.is_empty():
		var test: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/feel/test_build.json"))
		feels = {"today": {}, "alpha_scale 3": {"alpha_scale": 3.0}, "speed_ratio 2": {"speed_ratio": 2.0}, "test build": test}
	if speeds.is_empty():
		speeds = [700.0, 850.0, 972.0, 1100.0]
	for name in feels:
		for kmh in speeds:
			print("%-14s %5.0f km/h model: %s" % [name, kmh, _pull(feels[name], kmh)])
	quit()


func _pull(feel: Dictionary, model_kmh: float) -> String:
	var jet: RefCounted = JetFactory.create("light_fighter")
	if not feel.is_empty():
		jet.apply_feel(feel)
	var k: float = jet.speed_ratio
	var world: RefCounted = TestWorlds.open_air(jet, MODEL_ALTITUDE / jet.height_scale, model_kmh / 3.6 * k, false)
	# Settle hands off for 3 s, then full stick back for 3 s.
	var peak: float = 0.0
	var peak_t: float = 0.0
	var over_t: float = 0.0
	var reach_t: float = -1.0
	var end_g: float = 0.0
	for t in 720:
		var i := SimInput.new()
		i.throttle = 1.0
		i.pitch = 1.0 if t >= 360 else 0.0
		world.step([i])
		if t >= 360:
			var g: float = jet.load_factor
			if g > peak:
				peak = g
				peak_t = (t - 360) / 120.0
			if g > jet.fbw_g_max:
				over_t += 1.0 / 120.0
			if reach_t < 0.0 and g >= 0.95 * jet.fbw_g_max:
				reach_t = (t - 360) / 120.0
			end_g = g
	return "peak %.2f G at %.2f s, 95%% of the limit at %.2f s, %.2f s past %.0f G, %.2f G at the end" % [
		peak, peak_t, reach_t, over_t, jet.fbw_g_max, end_g]
