extends SceneTree
## The dive moment flown headless with the test range's loadout (rocket pods
## and a heavy bomb), printing the fly-by-wire's G trim alongside the G, so a
## pull-out that goes past the G limit can be traced to where the trim wound up.
##
## godot --headless --path . --script res://wip/feel_dive_trim_probe.gd -- [today|test] [clean] [start km/h]

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var which: String = args[0] if args.size() > 0 else "test"
	var feel: Dictionary = {}
	if which != "today":
		feel = JSON.parse_string(FileAccess.get_file_as_string("res://data/feel/test_build.json"))
	var jet: RefCounted = JetFactory.create("light_fighter")
	if not args.has("clean"):
		for pylon in jet.pylons.size():
			jet.load_store(pylon, "heavy_bomb" if jet.pylons[pylon].name == "centreline" else "rocket_pod")
	if not feel.is_empty():
		jet.apply_feel(feel)
	var k: float = jet.speed_ratio
	var start_kmh: float = 720.0
	for a in args:
		if a.is_valid_float():
			start_kmh = float(a)
	var world: RefCounted = TestWorlds.open_air(jet, 3000.0, start_kmh / 3.6 * k, false)
	# As the dive moment: settle 0.5 s, push 2.5 s, hands off to 6 s, then pull
	# until the path is level, then hands off.
	var pulling_done: bool = false
	var peak: float = 0.0
	for t in 1200:
		var s: float = t / 120.0
		var i := SimInput.new()
		i.throttle = 0.8
		var path: float = rad_to_deg(asin(jet.velocity.y / jet.velocity.length()))
		if s >= 0.5 and s < 3.0:
			i.pitch = -minf((s - 0.5) * 3.0, 1.0)
		elif s >= 6.0 and not pulling_done:
			i.pitch = minf((s - 6.0) * 3.0, 1.0)
			if path >= 0.0:
				pulling_done = true
		world.step([i])
		peak = maxf(peak, jet.load_factor)
		if t % 30 == 0:
			print("%5.2f s  stick %5.2f  path %6.1f°  G %5.2f  trim %+.4f  alpha %5.2f°  %4.0f km/h" % [
				s, i.pitch, path, jet.load_factor, jet.fbw_trim, rad_to_deg(jet.alpha), jet.airspeed * 3.6])
	print("peak %.2f G, trim %.3f deg of elevator at the end" % [peak, rad_to_deg(jet.fbw_trim)])
	quit()
