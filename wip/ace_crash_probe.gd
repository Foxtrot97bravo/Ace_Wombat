extends SceneTree
## Flies a Rival Squadron match (an AI Ace in your seat) and, for every jet
## that hits the ground with no hit on it in the last 10 s, prints its last
## 20 s twice a second: height above sea and ground, speed, climb, pitch and
## bank, g, stick, throttle, buttons, the brain's goal, target and threat,
## recovering, and its warnings. Args: seed (default 1), then optionally a
## jet and a window (from s, to s) to print every 6 ticks in detail.

const RivalSquadron = preload("res://sim/missions/rival_squadron.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Decision = preload("res://sim/pilots/ai/decision.gd")

const MAX_S: float = 900.0
const KEEP: int = 40


func _init() -> void:
	var seed: int = 1
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		seed = int(args[0])
	var watch: int = int(args[1]) if args.size() > 3 else -1
	var watch_from: int = int(float(args[2]) * 120.0) if args.size() > 3 else 0
	var watch_to: int = int(float(args[3]) * 120.0) if args.size() > 3 else 0
	var world: RefCounted = TestWorlds.airfield()
	world.wind.configure_weather(DataFiles.load_json("res://data/weather/test_range_weather.json"), DataFiles.load_json("res://data/weather/weather_types.json"))
	for k in 8:
		world.add_jet(JetFactory.create("light_fighter"))
	var match_: RefCounted = RivalSquadron.new()
	match_.set_up(world, PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7]), seed, true)
	var packed := PackedFloat32Array()
	packed.resize(world.input_width())
	var rows: Array = []
	for k in 8:
		rows.append([])
	var was_down: Array = []
	for k in 8:
		was_down.append(false)
	var t: int = 0
	while t < int(MAX_S * SimConstants.TICK_RATE):
		match_.fly(packed)
		world.step_flat(packed)
		t += 1
		var ended: bool = match_.after_step(world)
		if watch >= 0 and t >= watch_from and t <= watch_to and t % 6 == 0:
			var wj: RefCounted = world.jets[watch]
			var wb: RefCounted = match_.pilots[watch].brain
			var wf: Vector3 = wj.orientation * Vector3.FORWARD
			var wo: int = watch * SimInput.FIELDS
			print("  %6.2f s  bank %5.0f  pitch %4.0f  path %4.0f  spd %4.0f  agl %4.0f  alpha %5.1f  g %4.1f  stick p %5.2f r %5.2f  rec %s bank_want %5.0f  roll_rate %5.0f" % [
				t / 120.0, rad_to_deg(atan2(-(wj.orientation * Vector3.RIGHT).y, (wj.orientation * Vector3.UP).y)),
				rad_to_deg(asin(clampf(wf.y, -1.0, 1.0))), rad_to_deg(asin(clampf(wj.velocity.y / maxf(wj.velocity.length(), 1.0), -1.0, 1.0))),
				wj.velocity.length(), wj.position.y - world.terrain.height_at(wj.position.x, wj.position.z), rad_to_deg(wj.alpha), wj.load_factor,
				packed[wo], packed[wo + 1], wb._recovering, rad_to_deg(wb._recover_bank), rad_to_deg(wj.angular_velocity.z)])
		for k in 8:
			var jet: RefCounted = world.jets[k]
			if was_down[k]:
				continue
			if t % 60 == 0 and not jet.crashed and not jet.killed:
				var pilot: RefCounted = match_.pilots[k]
				var brain: RefCounted = pilot.brain if "brain" in pilot else pilot
				var fwd: Vector3 = jet.orientation * Vector3.FORWARD
				var right: Vector3 = jet.orientation * Vector3.RIGHT
				var ground: float = world.terrain.height_at(jet.position.x, jet.position.z)
				var o: int = k * SimInput.FIELDS
				rows[k].append("%6.1f s  alt %5.0f  agl %5.0f  spd %4.0f  climb %5.0f  pitch %4.0f  bank %4.0f  g %4.1f  stick %5.2f %5.2f  thr %4.2f  btn %3d  %s tgt %d thr %d %s%s%s" % [
					t / 120.0, jet.position.y, jet.position.y - ground, jet.velocity.length(), jet.velocity.y,
					rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0))), rad_to_deg(atan2(-right.y, Vector2(right.x, right.z).length())),
					jet.load_factor, packed[o], packed[o + 1], packed[o + 3], int(packed[o + 4]),
					Decision.GOAL_NAMES[brain.goal], brain.target, brain.threat,
					" RECOVER" if brain._recovering else "", " LOCK" if jet.lock_warning else "", " LAUNCH" if jet.launch_warning else ""])
				if rows[k].size() > KEEP:
					rows[k].pop_front()
			if jet.crashed or jet.killed:
				was_down[k] = true
				var hit_by: String = ""
				for e in match_.log:
					if e[1] == k:
						hit_by = e[3]
				print("%s down at %.1f s (%s)" % [match_.callsigns[k], t / 120.0, hit_by])
				if hit_by == "ground":
					for r in rows[k]:
						print("   " + r)
		if ended:
			break
	print("match over at %.0f s, winner %d" % [t / 120.0, match_.winner()])
	quit()
