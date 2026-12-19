## Stage 5 gate: pilot G. A hidden G meter builds with sustained G and drains
## when the pilot eases off; it drives a creeping vignette, heavy breathing and
## suit-strain sound; the pilot never loses control.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SlowClearingPilot = preload("res://tests/controls/slow_clearing_pilot.gd")
const InstantVignettePilot = preload("res://tests/controls/instant_vignette_pilot.gd")
const GLockoutJet = preload("res://tests/controls/g_lockout_jet.gd")

const STAGE: String = "Stage 5: Pilot G"
const TESTS: Array[String] = [
	"test_vignette_timing",
	"test_no_lockout",
	"test_over_g_recorded",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0

# True Star numbers (Draft): the vignette starts after about 3 s above 7 G and
# clears within 1 s of easing off.
const ONSET_G: float = 7.0
const ONSET_S: float = 3.0
const ONSET_TOLERANCE_S: float = 0.6  # "about": within 20%
const CLEAR_S: float = 1.0


static func _jet(airframe: String, assists: bool, pilot_script: GDScript = null, jet_script: GDScript = null) -> RefCounted:
	var jet: RefCounted
	if jet_script == null:
		jet = JetFactory.create(airframe)
	else:
		jet = jet_script.new()
		jet.configure(JetFactory.airframe_data(airframe), DataFiles.load_json(JetFactory.STORES_FILE))
	if pilot_script != null:
		jet.pilot = pilot_script.new()
		jet.pilot.configure(DataFiles.load_json(jet.PILOT_FILE))
	jet.assists = assists
	return jet


## A hard level turn held at a G, then eased off. Returns [seconds from first
## passing the onset G to the vignette starting (or -1), whether the G stayed
## past the onset all that while, seconds from easing off to clear vision (or
## -1), the deepest vignette].
func _pull(airframe: String, assists: bool, g: float, pilot_script: GDScript = null) -> Array:
	var jet: RefCounted = _jet(airframe, assists, pilot_script)
	var world: RefCounted = TestWorlds.open_air(jet, 1000.0, 1000.0 * KMH, true)
	var pilot := TestPilot.new(jet)
	pilot.level_turn(g, 1.0)
	pilot.throttle = 1.0
	var above: int = -1
	var onset: int = -1
	var held: bool = true
	var eased: int = -1
	var cleared: int = -1
	var deepest: float = 0.0
	for i in 120 * 20:
		world.step([pilot.fly(jet, world)])
		var past: bool = jet.load_factor > ONSET_G
		if above < 0 and past:
			above = i
		if above >= 0 and onset < 0 and not past:
			held = false
		if onset < 0 and jet.pilot.vignette() > 0.0:
			onset = i
		deepest = maxf(deepest, jet.pilot.vignette())
		# Hold the pull until the vignette has crept in for 3 s, then ease off.
		if eased < 0 and onset >= 0 and i - onset >= 360:
			pilot.level(jet.position.y, 0.0)
			eased = i
		if eased >= 0 and jet.pilot.vignette() <= 0.0:
			cleared = i
			break
	return [(onset - above) / 120.0 if onset >= 0 and above >= 0 else -1.0, held,
		(cleared - eased) / 120.0 if cleared >= 0 else -1.0, deepest]


## The vignette starts and clears on the True Star timings: after about 3 s
## above 7 G, and within 1 s of easing off. Hard turns at 7.5, 8 and 9 G on
## the light fighter and 7.5 G on the heavy interceptor (its limit), assists
## on and in Hardcore. A 6.5 G turn held 30 s never starts it. Controls: a
## pilot whose vision clears in 3 s, and one whose vision narrows the moment
## the pull passes 7 G, are caught.
func test_vignette_timing() -> Dictionary:
	var cases: Array = []
	for assists in [true, false]:
		for g in [7.5, 8.0, 9.0]:
			cases.append(["light_fighter", assists, g])
		cases.append(["heavy_interceptor", assists, 7.5])
	var onset := Vector2(INF, -INF)
	var clear_worst: float = 0.0
	var deepest: float = 1.0
	var invalid: int = 0
	for c in cases:
		var r: Array = _pull(c[0], c[1], c[2])
		if r[0] < 0.0 or r[2] < 0.0 or not r[1]:
			invalid += 1
			continue
		onset = Vector2(minf(onset.x, r[0]), maxf(onset.y, r[0]))
		clear_worst = maxf(clear_worst, r[2])
		deepest = minf(deepest, r[3])
	# Below the onset G, the vignette never starts.
	var jet: RefCounted = _jet("light_fighter", true)
	var world: RefCounted = TestWorlds.open_air(jet, 1000.0, 1000.0 * KMH, true)
	var pilot := TestPilot.new(jet)
	pilot.level_turn(6.5, 1.0)
	pilot.throttle = 1.0
	var below_vignette: float = 0.0
	for i in 120 * 30:
		world.step([pilot.fly(jet, world)])
		below_vignette = maxf(below_vignette, jet.pilot.vignette())
	var slow: Array = _pull("light_fighter", true, 8.0, SlowClearingPilot)
	var instant: Array = _pull("light_fighter", true, 8.0, InstantVignettePilot)
	var slow_caught: bool = slow[2] > CLEAR_S
	var instant_caught: bool = absf(instant[0] - ONSET_S) > ONSET_TOLERANCE_S
	var passed: bool = invalid == 0 and onset.x >= ONSET_S - ONSET_TOLERANCE_S and onset.y <= ONSET_S + ONSET_TOLERANCE_S \
		and clear_worst <= CLEAR_S and below_vignette == 0.0 and slow_caught and instant_caught
	return {
		"name": "Vignette timing",
		"passed": passed,
		"detail": "in %d hard turns (7.5, 8 and 9 G on the light fighter, 7.5 G on the heavy interceptor, assists on and Hardcore) the vignette started %.2f to %.2f s after the pull passed 7 G (True Star about 3 s, within %.1f s), crept to at least %.0f%% depth, and cleared %.2f s at most after the stick eased off (True Star within 1 s)%s; a 6.5 G turn held 30 s never started it; controls: a pilot whose vision clears in 3 s took %.2f s, and one whose vision narrows at once started it %.2f s after 7 G; both were caught" % [
			cases.size() - invalid, onset.x, onset.y, ONSET_TOLERANCE_S, deepest * 100.0, clear_worst,
			"" if invalid == 0 else "; %d turns couldn't hold the G and weren't measured" % invalid, slow[2], instant[0]],
	}


## Holds the hardest pull a jet can make for 30 s: full back stick with
## assists on, the lift peak by hand in Hardcore, rolled to a knife edge so
## the spiral keeps its speed. Returns [world, peak G, seconds past 7 G].
func _max_g_spiral(jet: RefCounted) -> Array:
	var world: RefCounted = TestWorlds.open_air(jet, 5000.0, 1100.0 * KMH, true)
	var pilot := TestPilot.new(jet)
	var stick := SimInput.new()
	stick.throttle = 1.0
	var peak: float = 0.0
	var past: float = 0.0
	for i in 120 * 30:
		var bank_error: float = wrapf(deg_to_rad(90.0) - TestPilot.bank_of(jet), -PI, PI)
		if jet.assists:
			stick.roll = clampf(2.5 * bank_error / jet.fbw_roll_rate_max, -1.0, 1.0)
			stick.pitch = 1.0
		else:
			stick.roll = clampf(1.6 * bank_error + 0.25 * jet.angular_velocity.z, -1.0, 1.0)
			stick.pitch = pilot._hold_alpha(jet, pilot.lift_peak() - deg_to_rad(1.5), jet.velocity.length(), DT)
			stick.yaw = clampf(4.0 * TestPilot.beta_of(jet), -1.0, 1.0)
		world.step([stick])
		peak = maxf(peak, jet.load_factor)
		past += DT if jet.load_factor > ONSET_G else 0.0
	return [world, peak, past]


## No lockout: stick authority is identical at 1 G and after 30 s at maximum
## G. After 30 s of the hardest pull, the jet's state is copied three ways:
## as the pull left it, with the pilot's G meter full, and with it empty, as
## if the pilot were fresh at 1 G. The same stick movements (full deflections
## in every axis, random ones, throttle) flown from all three must give the
## same flight, to the tick: the meter never reaches the controls. Control: a
## jet whose stick goes soft as the meter fills is caught.
func _lockout(jet_script: GDScript) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5005
	var differing: int = 0
	var cases: int = 0
	var peak: float = 0.0
	var past := Vector2(INF, 0.0)
	for airframe in ["light_fighter", "heavy_interceptor"]:
		for assists in [true, false]:
			var jet: RefCounted = _jet(airframe, assists, null, jet_script)
			var pull: Array = _max_g_spiral(jet)
			var world: RefCounted = pull[0]
			peak = maxf(peak, pull[1])
			past = Vector2(minf(past.x, pull[2]), maxf(past.y, pull[2]))
			var as_left: PackedFloat64Array = world.snapshot()
			# The pilot's meter is slot 34 of the jet's state, after the tick.
			var full: PackedFloat64Array = as_left.duplicate()
			full[1 + 34] = jet.pilot.onset_s + jet.pilot.creep_s
			var fresh: PackedFloat64Array = as_left.duplicate()
			fresh[1 + 34] = 0.0
			for sequence in 3:
				cases += 1
				var sticks: Array = []
				for k in 5:
					var s := SimInput.new()
					if sequence == 0:
						s.pitch = [1.0, -1.0, 0.0, 0.0, 1.0][k]
						s.roll = [0.0, 0.0, 1.0, -1.0, 1.0][k]
						s.yaw = [0.0, 0.0, 0.0, 1.0, -1.0][k]
					else:
						s.pitch = rng.randf_range(-1.0, 1.0)
						s.roll = rng.randf_range(-1.0, 1.0)
						s.yaw = rng.randf_range(-1.0, 1.0)
					s.throttle = rng.randf()
					sticks.append(s)
				var flights: Array = []
				for start in [as_left, full, fresh]:
					world.restore(start)
					var path := PackedVector3Array()
					for tick in 120 * 5:
						world.step([sticks[tick / 120]])
						path.append(jet.position)
						path.append(jet.orientation.get_euler())
					flights.append(path)
				if flights[0] != flights[1] or flights[0] != flights[2]:
					differing += 1
	return [differing, cases, peak, past]


func test_no_lockout() -> Dictionary:
	var real: Array = _lockout(null)
	var control: Array = _lockout(GLockoutJet)
	return {
		"name": "No lockout",
		"passed": real[0] == 0 and control[0] > 0,
		"detail": "after 30 s of the hardest pull each jet could make (both airframes, assists on and Hardcore, up to %.1f G, %.1f to %.1f s of it past 7 G), %d of %d stick sequences (full deflections in every axis, and random sticks and throttle) flew the same 5-second flight, to the tick, whether the pilot's G meter was as the pull left it, full, or empty as at 1 G: the meter never reaches the controls; control: a jet whose stick goes soft as the meter fills flew %d of %d differently, and was caught" % [
			real[2], real[3].x, real[3].y, real[1] - real[0], real[1], control[0], control[1]],
	}


## Over-G is recorded for each airframe, so a structural limit can be switched
## on later: in Hardcore, full back stick at speed pulls past the light
## fighter's 9 G and is recorded; with assists on, the computer holds the
## limit; a gentle turn records nothing; and the record goes with the jet's
## state through a rewind. Control: an airframe rated to 20 G records nothing
## from the same pull, so the check sees the difference.
func test_over_g_recorded() -> Dictionary:
	var results: Dictionary = {}
	for label in ["hardcore", "assists", "gentle", "rated 20 G"]:
		var jet: RefCounted = _jet("light_fighter", label != "hardcore" and label != "rated 20 G")
		if label == "rated 20 G":
			jet.g_limit = 20.0
		var world: RefCounted = TestWorlds.open_air(jet, 3000.0, 900.0 * KMH, true)
		var stick := SimInput.new()
		stick.throttle = 1.0
		stick.pitch = 0.3 if label == "gentle" else 1.0
		var peak_g: float = 0.0
		for i in 240:
			world.step([stick])
			peak_g = maxf(peak_g, jet.load_factor)
		results[label] = [jet.over_g_time, jet.over_g_peak, peak_g]
	# Through a snapshot and restore.
	var jet2: RefCounted = _jet("light_fighter", false)
	var world2: RefCounted = TestWorlds.open_air(jet2, 3000.0, 900.0 * KMH, true)
	var pull := SimInput.new()
	pull.pitch = 1.0
	pull.throttle = 1.0
	for i in 240:
		world2.step([pull])
	var saved: PackedFloat64Array = world2.snapshot()
	var recorded: Vector2 = Vector2(jet2.over_g_time, jet2.over_g_peak)
	jet2.over_g_time = 0.0
	jet2.over_g_peak = 0.0
	world2.restore(saved)
	var kept: bool = Vector2(jet2.over_g_time, jet2.over_g_peak) == recorded
	var hardcore: Array = results["hardcore"]
	var assisted: Array = results["assists"]
	var gentle: Array = results["gentle"]
	var rated: Array = results["rated 20 G"]
	var passed: bool = hardcore[0] > 0.0 and absf(hardcore[1] - (hardcore[2] - 9.0)) < 0.05 and assisted[1] < 0.2 \
		and gentle[0] == 0.0 and kept and rated[0] == 0.0
	return {
		"name": "Over-G recorded",
		"passed": passed,
		"detail": "in Hardcore, full back stick at 900 km/h pulled %.1f G, and the light fighter recorded %.2f s past its 9 G limit, %.1f G past it at worst; with assists on the computer held %.2f G, recording %.2f G past the limit; a gentle pull recorded nothing; the record came back exactly through a rewind; nothing breaks yet; control: an airframe rated to 20 G recorded nothing from the Hardcore pull, so the check sees the difference" % [
			hardcore[2], hardcore[0], hardcore[1], assisted[2], assisted[1]],
	}
