extends SceneTree
## Traces one of Stage 3's Hands off cases after the stick is let go: every
## 0.05 s the fly-by-wire's angle-of-attack command, the angle of attack and
## its rate, the elevator, the G, the pitch rate and the path angle.
## Args: case number (default 108).

const T = preload("res://tests/stage3_controls_test.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const SimInput = preload("res://sim/sim_input.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var want: int = int(args[0]) if args.size() > 0 else 108
	var test: RefCounted = T.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for n in want + 1:
		var altitude: float = rng.randf_range(500.0, 9000.0)
		var speed: float = maxf(rng.randf_range(400.0, 1000.0) * T.KMH, test._stall_speed(altitude) * 1.5)
		var throttle: float = rng.randf_range(0.5, 1.0)
		var pitch: float = rng.randf_range(0.2, 1.0)
		var roll: float = rng.randf_range(-1.0, 1.0)
		if n < want:
			continue
		var jet: RefCounted = test._jet(true)
		var world: RefCounted = TestWorlds.open_air(jet, altitude, speed, false)
		var stick := SimInput.new()
		stick.throttle = throttle
		stick.pitch = pitch
		stick.roll = roll
		print("case %d: %.0f m, %.0f km/h, pull %.2f, roll %.2f" % [n, altitude, speed * 3.6, pitch, roll])
		for i in 240:
			world.step([stick])
		stick.pitch = 0.0
		stick.roll = 0.0
		for i in 240:
			world.step([stick])
			jet.measure(world)
			if i % 6 == 0:
				var path: float = rad_to_deg(asin(clampf(jet.velocity.normalized().y, -1.0, 1.0)))
				print("  %4.2f s  command %5.1f  alpha %5.1f  elevator %6.1f  G %5.1f  pitch rate %6.1f  path %5.1f  q %5.0f  mach %.2f" % [i / 120.0,
					rad_to_deg(jet.fbw_alpha_command), rad_to_deg(jet.alpha), rad_to_deg(jet.elevator), jet.load_factor,
					rad_to_deg(jet.angular_velocity.x), path, jet.dynamic_pressure, jet.mach])
	quit()
