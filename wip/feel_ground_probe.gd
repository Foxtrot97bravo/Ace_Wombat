extends SceneTree
## Takeoff and a carrier approach under a flight feel, headless: from the
## runway start, full afterburner and the stick eased back once past the
## speed the wing lifts at, then gear up; and from 2 km out on final to the
## carrier, hands off on the glide path. Prints how they go, so a feel's
## takeoff and landing can be seen before anyone flies them.
## Args: a feel file (default the test build's), or "today".

const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var feel: Dictionary = {}
	if not args.has("today"):
		feel = DataFiles.load_json(args[0] if args.size() > 0 else "res://data/feel/test_build.json")
	_takeoff(feel)
	quit()


func _takeoff(feel: Dictionary) -> void:
	var world: RefCounted = TestWorlds.airfield()
	world.flight_feel = feel
	var jet: RefCounted = JetFactory.create()
	world.add_jet(jet)
	var heading: Vector3 = world.structures.runway_heading
	var main: Dictionary = jet.gear[jet.gear.size() - 1]
	jet.place(world.structures.runway_threshold + heading * 60.0 + Vector3.UP * (main.stroke - main.attach.y),
		Vector3.ZERO, Quaternion(Vector3.UP, atan2(-heading.x, -heading.z)))
	jet.lower_gear()
	jet.core_spool = 0.0
	jet.measure(world)
	var start: Vector3 = jet.position
	var lifted: float = -1.0
	var line: String = ""
	var rotate_at: float = 0.0
	for t in 120 * 40:
		var i := SimInput.new()
		i.throttle = 1.0
		var s: float = t / 120.0
		var speed: float = jet.velocity.length()
		if rotate_at == 0.0 and speed > 75.0 * jet.speed_ratio:
			rotate_at = s
		if rotate_at > 0.0:
			i.pitch = 0.5 if s - rotate_at < 2.0 else 0.15
		if lifted > 0.0 and s - lifted > 3.0 and jet.gear_down:
			i.buttons = 4
		world.step([i])
		if lifted < 0.0 and not jet.weight_on_wheels and jet.position.y - start.y > 3.0:
			lifted = s
			line += " lifted off at %.1f s, %.0f km/h, %.0f m down the runway;" % [s, speed * 3.6, (jet.position - start).length()]
		if jet.crashed or jet.gear_collapsed(world):
			line += " CRASHED or gear collapsed at %.1f s;" % s
			break
		if (t + 1) % 600 == 0:
			line += " %ds %.0f km/h %.0f m up;" % [(t + 1) / 120, speed * 3.6, jet.position.y - start.y]
	print("takeoff with %s:%s" % ["today's flight" if feel.is_empty() else "the feel", line])
