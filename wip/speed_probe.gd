extends SceneTree
## How fast a jet really gets on full afterburner. Level from the Air start's
## 720 km/h (times the feel's speed ratio) at sea level, 3,000 m and 9,000 m:
## speed every 2 s for 20 s, the seconds to reach 1,000, 1,500, 2,000 and
## 2,500 km/h, and the speed after 2 minutes. Then a 30° dive on full
## afterburner from 3,000 m: speed every 2 s until 500 m. Flown with assists
## on, by a simple stick that holds the height or the dive. Headless.
## Args: the airframe (default light_fighter), then a feel file to fly with
## (default none: today's flight).

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")
const DataFiles = preload("res://sim/data_files.gd")

const KMH: float = 1.0 / 3.6
const TICK: float = 1.0 / 120.0
const MARKS: Array = [1000.0, 1500.0, 2000.0, 2500.0]

var _feel: Dictionary = {}
var _ratio: float = 1.0


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var airframe: String = args[0] if args.size() > 0 else "light_fighter"
	if args.size() > 1:
		_feel = DataFiles.load_json(args[1])
		_ratio = float(_feel.get("speed_ratio", 1.0))
	print("%s, full afterburner from %.0f km/h, feel %s" % [airframe, 720.0 * _ratio, args[1] if args.size() > 1 else "today's"])
	for altitude in [0.0, 3000.0, 9000.0]:
		_level(airframe, altitude)
	_dive(airframe, 3000.0, 30.0)
	quit()


## Open air with nothing to hit, the jet level at the speed, trimmed at the
## angle of attack that holds 1 G, engine at full afterburner.
func _world(airframe: String, altitude: float, speed: float) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(-10000.0)
	world.flight_feel = _feel
	var jet: RefCounted = JetFactory.create(airframe)
	jet.place(Vector3(0.0, altitude, 0.0), Vector3(0.0, 0.0, -speed), Quaternion.IDENTITY)
	world.add_jet(jet)
	jet.measure(world)
	var lift_needed: float = jet.mass * 9.80665 / maxf(jet.dynamic_pressure * jet.wing_area, 1.0)
	var a: float = 0.0
	while a < deg_to_rad(20.0) and jet.lift_coefficient_at(a) * jet.lift_mach.at(jet.mach) < lift_needed:
		a += deg_to_rad(0.02)
	jet.place(Vector3(0.0, altitude, 0.0), Vector3(0.0, 0.0, -speed), Quaternion(Vector3.RIGHT, a))
	jet.core_spool = 1.0
	jet.afterburner = 1.0
	jet.measure(world)
	return world


## A stick that holds a flight-path angle (rad), with the fly-by-wire on.
func _stick(jet: RefCounted, path_wanted: float) -> SimInput:
	var i := SimInput.new()
	i.throttle = 1.0
	var path: float = asin(clampf(jet.velocity.y / maxf(jet.velocity.length(), 1.0), -1.0, 1.0))
	i.pitch = clampf(3.0 * (path_wanted - path), -0.5, 0.5)
	return i


func _level(airframe: String, altitude: float) -> void:
	var world: RefCounted = _world(airframe, altitude, 720.0 * _ratio * KMH)
	var jet: RefCounted = world.jets[0]
	var reached: Dictionary = {}
	var every: String = ""
	for t in 120 * 120:
		var hold: float = clampf((altitude - jet.position.y) * 0.002, -0.1, 0.1)
		world.step([_stick(jet, hold)])
		var kmh: float = jet.velocity.length() / KMH
		for m in MARKS:
			if not reached.has(m) and kmh >= m:
				reached[m] = (t + 1) * TICK
		if (t + 1) % 240 == 0 and t + 1 <= 2400:
			every += " %2ds %4.0f" % [(t + 1) / 120, kmh]
	var marks: String = ""
	for m in MARKS:
		marks += "  %d km/h: %s" % [int(m), ("%.1f s" % reached[m]) if reached.has(m) else "never"]
	print("level at %5.0f m:%s | 2 min: %4.0f km/h, Mach %.2f, height %.0f m\n   %s" % [altitude, every, jet.velocity.length() / KMH, jet.mach, jet.position.y, marks])


func _dive(airframe: String, altitude: float, angle_deg: float) -> void:
	var world: RefCounted = _world(airframe, altitude, 720.0 * _ratio * KMH)
	var jet: RefCounted = world.jets[0]
	var every: String = ""
	var t: int = 0
	while jet.position.y > 500.0 and t < 120 * 120:
		world.step([_stick(jet, deg_to_rad(-angle_deg))])
		t += 1
		if t % 240 == 0:
			every += " %2ds %4.0f" % [t / 120, jet.velocity.length() / KMH]
	print("%.0f° dive from %.0f m:%s | at %.0f m after %.1f s: %4.0f km/h, Mach %.2f" % [
		angle_deg, altitude, every, jet.position.y, t * TICK, jet.velocity.length() / KMH, jet.mach])
