extends SceneTree
## Replays Stage 3's Hands off test case by case (seed 404, 200 cases) and
## prints each case that doesn't settle into steady 1 G within 2 s: where it
## was, what was pulled, and the G and roll rate over its last second.

const T = preload("res://tests/stage3_controls_test.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const SimInput = preload("res://sim/sim_input.gd")


func _init() -> void:
	var test: RefCounted = T.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var bad: int = 0
	for n in 200:
		var altitude: float = rng.randf_range(500.0, 9000.0)
		var speed: float = maxf(rng.randf_range(400.0, 1000.0) * T.KMH, test._stall_speed(altitude) * 1.5)
		var jet: RefCounted = test._jet(true)
		var world: RefCounted = TestWorlds.open_air(jet, altitude, speed, false)
		var stick := SimInput.new()
		stick.throttle = rng.randf_range(0.5, 1.0)
		stick.pitch = rng.randf_range(0.2, 1.0)
		stick.roll = rng.randf_range(-1.0, 1.0)
		for i in 240:
			world.step([stick])
		var before: String = "after the pull: %.0f m, %.0f km/h, %.1f G, alpha %.1f" % [jet.position.y, jet.velocity.length() * 3.6, jet.load_factor, rad_to_deg(jet.alpha)]
		stick.pitch = 0.0
		stick.roll = 0.0
		stick.yaw = 0.0
		var steady: int = 0
		var settled: float = 99.0
		var trace := PackedStringArray()
		for i in 120 * 4:
			world.step([stick])
			jet.measure(world)
			if i % 12 == 0:
				trace.append("%.1f" % jet.load_factor)
			var calm: bool = absf(jet.load_factor - 1.0) < 0.1 and absf(jet.angular_velocity.z) < deg_to_rad(5.0)
			steady = steady + 1 if calm else 0
			if steady >= 60:
				settled = (i - 59) / 120.0
				break
		if settled > 2.0:
			bad += 1
			print("case %d: %.0f m, %.0f km/h, pull %.2f roll %.2f throttle %.2f; %s; settled %s; G every 0.1 s: %s; roll rate now %.0f deg/s, alpha %.1f" % [n, altitude, speed * 3.6, stick.pitch, stick.roll, stick.throttle, before,
				"never" if settled >= 99.0 else "%.2f s" % settled, " ".join(trace), rad_to_deg(jet.angular_velocity.z), rad_to_deg(jet.alpha)])
	print("%d of 200 didn't settle within 2 s" % bad)
	quit()
