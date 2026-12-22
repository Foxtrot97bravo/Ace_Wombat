extends SceneTree
## Proves the flight feel's defaults change nothing: flies the light fighter
## and the heavy interceptor through 25 s of pulls, pushes, rolls, rudder and
## throttle in open air (assists on and off), and a takeoff from the airfield,
## then prints a hash of every jet's full state. Run it before and after a
## change: the hashes must match.

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")


func _init() -> void:
	var lines: PackedStringArray = []
	for airframe in ["light_fighter", "heavy_interceptor"]:
		for assists in [true, false]:
			var jet: RefCounted = JetFactory.create(airframe)
			jet.assists = assists
			var world: RefCounted = TestWorlds.open_air(jet, 3000.0, 200.0)
			lines.append("%s assists %s: %s" % [airframe, assists, _fly(world, 25.0)])
	var field: RefCounted = TestWorlds.airfield()
	var parked: RefCounted = JetFactory.create()
	field.add_jet(parked)
	var heading: Vector3 = field.structures.runway_heading
	var main: Dictionary = parked.gear[parked.gear.size() - 1]
	parked.place(field.structures.runway_threshold + heading * 60.0 + Vector3.UP * (main.stroke - main.attach.y),
		Vector3.ZERO, Quaternion(Vector3.UP, atan2(-heading.x, -heading.z)))
	parked.lower_gear()
	parked.measure(field)
	lines.append("airfield takeoff: %s" % _fly(field, 40.0, true))
	for l in lines:
		print(l)
	quit()


func _fly(world: RefCounted, seconds: float, takeoff: bool = false) -> String:
	var ticks: int = roundi(seconds * 120.0)
	for t in ticks:
		var s: float = t / 120.0
		var inputs: Array = []
		for j in world.jets.size():
			var i := SimInput.new()
			if takeoff:
				i.throttle = 1.0
				i.pitch = 0.6 if s > 14.0 and s < 18.0 else (0.1 if s >= 18.0 else 0.0)
			else:
				i.throttle = 0.6 + 0.4 * sin(s * 0.7)
				i.pitch = sin(s * 1.3) * 0.9 if fmod(s, 6.0) < 4.0 else -0.5
				i.roll = sin(s * 2.1) if fmod(s, 5.0) > 2.5 else 0.0
				i.yaw = 0.3 * sin(s * 0.9)
			inputs.append(i)
		world.step(inputs)
	var out := PackedFloat64Array()
	for jet in world.jets:
		jet.write_state(out)
	return "%x (%.6f m, %.6f m/s)" % [hash(out.to_byte_array()), world.jets[0].position.y, world.jets[0].velocity.length()]
