extends SceneTree
## How fast a jet really gets on full afterburner. Level from the Air start's
## 720 km/h at sea level, 3,000 m and 9,000 m: speed every 5 s for 30 s, the
## seconds to reach 1,000, 1,200, 1,500 and 2,000 km/h, and the speed after
## 3 minutes. Then a 30° dive on full afterburner from 3,000 m at 720 km/h:
## speed every 5 s until 500 m. Headless.
## Args: the airframe (default light_fighter).

const TestWorlds = preload("res://tests/test_worlds.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const JetFactory = preload("res://sim/jet_factory.gd")

const KMH: float = 1.0 / 3.6
const TICK: float = 1.0 / 120.0
const MARKS: Array = [1000.0, 1200.0, 1500.0, 2000.0]


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var airframe: String = args[0] if args.size() > 0 else "light_fighter"
	print("%s, full afterburner from 720 km/h" % airframe)
	for altitude in [0.0, 3000.0, 9000.0]:
		_level(airframe, altitude)
	_dive(airframe, 3000.0, 30.0)
	quit()


func _jet(airframe: String) -> RefCounted:
	var jet: RefCounted = JetFactory.create(airframe)
	jet.assists = false
	return jet


func _level(airframe: String, altitude: float) -> void:
	var world: RefCounted = TestWorlds.open_air(_jet(airframe), altitude, 720.0 * KMH)
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.level(altitude, 0.0)
	pilot.throttle = 1.0
	var reached: Dictionary = {}
	var every: String = ""
	for t in 180 * 120:
		world.step([pilot.fly(jet, world)])
		var kmh: float = jet.velocity.length() / KMH
		for m in MARKS:
			if not reached.has(m) and kmh >= m:
				reached[m] = (t + 1) * TICK
		if (t + 1) % 600 == 0 and t + 1 <= 3600:
			every += "  %2ds %4.0f" % [(t + 1) / 120, kmh]
	var marks: String = ""
	for m in MARKS:
		marks += "  %d km/h: %s" % [int(m), ("%.0f s" % reached[m]) if reached.has(m) else "never"]
	print("level at %5.0f m:%s  | 3 min: %4.0f km/h, Mach %.2f\n   %s" % [altitude, every, jet.velocity.length() / KMH, jet.mach, marks])


func _dive(airframe: String, altitude: float, angle_deg: float) -> void:
	var world: RefCounted = TestWorlds.open_air(_jet(airframe), altitude, 720.0 * KMH)
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.throttle = 1.0
	pilot.path(deg_to_rad(-angle_deg))
	var every: String = ""
	var t: int = 0
	while jet.position.y > 500.0 and t < 120 * 120:
		world.step([pilot.fly(jet, world)])
		t += 1
		if t % 600 == 0:
			every += "  %2ds %4.0f" % [t / 120, jet.velocity.length() / KMH]
	print("%.0f° dive from %.0f m:%s  | at %.0f m after %.1f s: %4.0f km/h, Mach %.2f" % [
		angle_deg, altitude, every, jet.position.y, t * TICK, jet.velocity.length() / KMH, jet.mach])
