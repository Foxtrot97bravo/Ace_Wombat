## Stage 4 gate: ground handling. Takeoffs, landings and carrier traps run on
## the same physics: gear, brakes, crosswind and the arresting wire.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const LandingPilot = preload("res://tests/landing_pilot.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const SnappingJet = preload("res://tests/controls/snapping_jet.gd")
const SpinSnappingJet = preload("res://tests/controls/spin_snapping_jet.gd")
const SloppyHookJet = preload("res://tests/controls/sloppy_hook_jet.gd")
const RightingTorqueJet = preload("res://tests/controls/righting_torque_jet.gd")

const STAGE: String = "Stage 4: Ground handling"
const TESTS: Array[String] = [
	"test_landings",
	"test_crosswind",
	"test_carrier",
	"test_no_snap",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const AIRFRAMES: Array[String] = ["light_fighter", "heavy_interceptor"]
const RUNWAY_GLIDE_DEG: float = 3.0
const CARRIER_GLIDE_DEG: float = 3.5
## The runway glide path meets the runway this far past the threshold, m.
const RUNWAY_AIM_M: float = 300.0
## The carrier glide path puts the hook down between the second and third
## wires: this far from the deck's centre, toward the stern, m.
const CARRIER_AIM_M: float = -87.0
const FAST: float = 1.3
const CROSSWIND_KMH: float = 30.0
## All wheels off the ground this long after touchdown is a bounce, s.
const BOUNCE_S: float = 0.3


static func _jet(airframe: String, assists: bool, script: GDScript = null, data: Dictionary = {}) -> RefCounted:
	var airframe_data: Dictionary = data if not data.is_empty() else JetFactory.airframe_data(airframe)
	var jet: RefCounted
	if script == null:
		jet = JetFactory.create_from_data(airframe_data)
	else:
		jet = script.new()
		jet.configure(airframe_data, DataFiles.load_json(JetFactory.STORES_FILE))
	jet.assists = assists
	return jet


## The speed that holds a jet's approach angle of attack at 1 G.
static func approach_speed(jet: RefCounted, altitude: float) -> float:
	var a: float = jet.approach_alpha
	var a_deg: float = rad_to_deg(a)
	var normal: float = jet.lift.at(a_deg) * cos(a) + (jet.drag_zero_lift.at(0.25) + jet.drag_alpha.at(a_deg)) * sin(a)
	return sqrt(2.0 * jet.mass * SimConstants.GRAVITY / (Atmosphere.density(altitude) * jet.wing_area * normal))


static func _wind(world: RefCounted, wind: Vector3) -> void:
	if wind != Vector3.ZERO:
		world.wind.configure([{"altitude": 0.0, "wind": [wind.x, wind.y, wind.z]}])


## Puts a jet `distance` short of its aim point on a glide path, gear down,
## nose on the approach heading at roughly the angle of attack the speed
## needs, and hands it to the landing pilot, who settles the rest. `guide` is
## the body point flown down the glide path.
static func _start_approach(world: RefCounted, jet: RefCounted, aim: Vector3, heading: Vector3, speed: float,
		glide_deg: float, distance: float, guide: Vector3, offset: Vector2, hook: bool) -> RefCounted:
	var glide: float = deg_to_rad(glide_deg)
	var right: Vector3 = heading.cross(Vector3.UP)
	var start: Vector3 = aim - heading * distance + right * offset.x \
		+ Vector3.UP * (distance * tan(glide) + offset.y - guide.y)
	var air: Vector3 = (heading * cos(glide) - Vector3.UP * sin(glide)) * speed
	var alpha: float = jet.approach_alpha * pow(approach_speed(jet, start.y) / speed, 2.0)
	var attitude := Quaternion(Vector3.UP, atan2(-heading.x, -heading.z)) * Quaternion(Vector3.RIGHT, alpha - glide)
	jet.place(start, air + world.wind.wind_at(start, 0), attitude)
	jet.lower_gear(hook)
	jet.core_spool = 0.1
	world.add_jet(jet)
	jet.measure(world)
	var pilot: RefCounted = LandingPilot.new(jet)
	pilot.guide_point = guide
	pilot.approach(aim, heading, speed, glide_deg)
	return pilot


## A runway landing flown to a stop, or until the jet is clearly not
## stopping on the runway. `watch_s` above zero ends the flight then, for
## approach-only checks.
func _land(airframe: String, assists: bool, speed_factor: float, wind: Vector3, offset: Vector2,
		crab: bool = true, watch_s: float = 0.0) -> Dictionary:
	var world: RefCounted = TestWorlds.airfield()
	_wind(world, wind)
	var runway: RefCounted = world.structures
	var jet: RefCounted = _jet(airframe, assists)
	var heading: Vector3 = runway.runway_heading
	var right: Vector3 = heading.cross(Vector3.UP)
	var aim: Vector3 = runway.runway_threshold + heading * RUNWAY_AIM_M
	var main: Dictionary = jet.gear[jet.gear.size() - 1]
	var guide := Vector3(0.0, main.attach.y - main.stroke, main.attach.z)
	var pilot: RefCounted = _start_approach(world, jet, aim, heading, approach_speed(jet, aim.y) * speed_factor,
		RUNWAY_GLIDE_DEG, 3200.0, guide, offset, false)
	pilot.crab = crab
	var result := {
		"touchdown": -1.0, "touchdown_across": 0.0, "sink": 0.0, "touchdown_speed": 0.0,
		"bounced": false, "stopped_on_runway": false, "overran": false, "crashed": false,
		"stop": 0.0, "cross": 0.0, "nose": 0.0, "approach_speed": approach_speed(jet, aim.y),
	}
	var first_contact: int = -1
	var air_time: float = 0.0
	var ticks: int = roundi((watch_s if watch_s > 0.0 else 150.0) * 120.0)
	for i in ticks:
		world.step([pilot.fly_landing(jet, world)])
		var along: float = (jet.position - runway.runway_threshold).dot(heading)
		var across: float = (jet.position - runway.runway_threshold).dot(right)
		result.cross = across
		result.nose = pilot.angle_from_runway(jet.orientation * Vector3.FORWARD)
		if jet.crashed:
			result.crashed = true
			break
		if jet.weight_on_wheels:
			if first_contact < 0:
				first_contact = world.tick
				result.touchdown = along
				result.touchdown_across = across
				result.sink = -jet.velocity.y
				result.touchdown_speed = jet.velocity.length()
			air_time = 0.0
		elif first_contact >= 0:
			air_time += DT
			result.bounced = result.bounced or air_time > BOUNCE_S
		if along > runway.runway_length + 50.0:
			result.overran = true
			break
		if pilot.phase == LandingPilot.Phase.STOPPED:
			result.stop = along
			var half_track: float = absf(main.attach.x)
			result.stopped_on_runway = along >= 0.0 and along <= runway.runway_length \
				and absf(across) + half_track <= runway.runway_width * 0.5
			break
	return result


static func _random_wind(rng: RandomNumberGenerator, heading: Vector3, crosswind_max_kmh: float) -> Vector3:
	var right: Vector3 = heading.cross(Vector3.UP)
	var cross: float = rng.randf_range(-crosswind_max_kmh, crosswind_max_kmh) * KMH
	var head: float = rng.randf_range(-5.0, 15.0) * KMH
	return right * cross - heading * head


## Landings: 100 scripted landings at approach speed touch down and stop on
## the runway; at 30% too fast, flown the same way, the jet bounces or runs
## off the end. Each half is the other's control: the check that passes
## every normal landing is the check that catches every fast one.
func test_landings() -> Dictionary:
	var runs: Array = []
	for fast in [false, true]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 4004
		var outcomes: Array = []
		for n in 100:
			var airframe: String = AIRFRAMES[0] if n % 5 < 3 else AIRFRAMES[1]
			var assists: bool = n % 4 != 3
			var wind: Vector3 = _random_wind(rng, Vector3.FORWARD, 20.0)
			var offset := Vector2(rng.randf_range(-30.0, 30.0), rng.randf_range(-10.0, 10.0))
			var factor: float = (FAST if fast else 1.0) * (1.0 + rng.randf_range(-0.03, 0.03))
			outcomes.append(_land(airframe, assists, factor, wind, offset))
		runs.append(outcomes)

	var good: int = 0
	var normal_bounces: int = 0
	var touchdown := Vector2(INF, -INF)
	var stop := Vector2(INF, -INF)
	var sink_max: float = 0.0
	for r in runs[0]:
		var on_runway: bool = r.touchdown >= 0.0 and r.touchdown <= 2400.0 and absf(r.touchdown_across) <= 22.5
		if on_runway and r.stopped_on_runway and not r.crashed and not r.bounced:
			good += 1
		normal_bounces += 1 if r.bounced else 0
		touchdown = Vector2(minf(touchdown.x, r.touchdown), maxf(touchdown.y, r.touchdown))
		stop = Vector2(minf(stop.x, r.stop), maxf(stop.y, r.stop))
		sink_max = maxf(sink_max, r.sink)
	var failed: int = 0
	var bounced: int = 0
	var floated: int = 0
	var overran: int = 0
	var crashed: int = 0
	for r in runs[1]:
		var long: bool = r.overran or (r.touchdown > 2400.0)
		if r.crashed:
			crashed += 1
		if r.bounced:
			bounced += 1
		elif r.touchdown > 2400.0 or r.touchdown < 0.0:
			floated += 1
		elif r.overran:
			overran += 1
		if (r.bounced or long) and not r.stopped_on_runway:
			failed += 1
	return {
		"name": "Landings",
		"passed": good == 100 and failed == 100,
		"detail": "%d of 100 scripted landings at approach speed (light fighter and heavy interceptor, assists on and Hardcore, crosswinds up to 20 km/h, starting up to 30 m off the centreline and 10 m off the glide path) touched down on the runway %.0f to %.0f m past the threshold at up to %.1f m/s sink and stopped on it %.0f to %.0f m past the threshold, with %d bounces; at 30%% too fast, flown the same way, %d of 100 failed to stop on the runway: %d floated past its end before touching down, %d ran off the end, %d bounced (%d crashed)" % [
			good, touchdown.x, touchdown.y, sink_max, stop.x, stop.y, normal_bounces, failed, floated, overran, bounced, crashed],
	}


## Crosswind: with a 30 km/h crosswind, a pilot who holds the nose on the
## runway heading drifts downwind; one who tracks the centreline crabs into
## the wind and doesn't. Control: in calm air the first pilot doesn't drift.
## Then the crabbing pilots land in the crosswind and stop on the runway.
func test_crosswind() -> Dictionary:
	var wind_speed: float = CROSSWIND_KMH * KMH
	var watch: float = 30.0
	var drift_least: float = INF
	var drift_wrong_way: int = 0
	var crab_track_worst: float = 0.0
	var crab_angle_error: float = 0.0
	var calm_drift: float = 0.0
	var landed: int = 0
	var cases: int = 0
	var slip_worst: float = 0.0
	for airframe in AIRFRAMES:
		for assists in [true, false]:
			for side in [1.0, -1.0]:
				cases += 1
				var wind := Vector3(side * wind_speed, 0.0, 0.0)
				var held: Dictionary = _land(airframe, assists, 1.0, wind, Vector2.ZERO, false, watch)
				# Downwind is the wind's own direction: +x for a wind toward +x.
				var drift: float = held.cross * side
				drift_least = minf(drift_least, drift / (wind_speed * watch))
				drift_wrong_way += 1 if drift <= 0.0 else 0
				var tracked: Dictionary = _land(airframe, assists, 1.0, wind, Vector2.ZERO, true, watch)
				crab_track_worst = maxf(crab_track_worst, absf(tracked.cross))
				var expected: float = -side * asin(wind_speed / tracked.approach_speed)
				crab_angle_error = maxf(crab_angle_error, absf(rad_to_deg(tracked.nose - expected)))
				var calm: Dictionary = _land(airframe, assists, 1.0, Vector3.ZERO, Vector2.ZERO, false, watch)
				calm_drift = maxf(calm_drift, absf(calm.cross))
				var landing: Dictionary = _land(airframe, assists, 1.0, wind, Vector2.ZERO, true)
				if landing.stopped_on_runway and not landing.crashed and not landing.bounced and landing.touchdown >= 0.0:
					landed += 1
				slip_worst = maxf(slip_worst, absf(landing.touchdown_across))
	var passed: bool = drift_least >= 0.8 and drift_wrong_way == 0 and crab_track_worst <= 5.0 \
		and crab_angle_error <= 1.0 and calm_drift <= 1.0 and landed == cases
	return {
		"name": "Crosswind",
		"passed": passed,
		"detail": "on approach in a 30 km/h crosswind from either side, a pilot holding the nose on the runway heading drifted downwind every time, at least %.0f%% of the wind's own drift in %d s (%.0f m); a pilot tracking the centreline crabbed into the wind within %.2f° of the angle the wind needs and stayed within %.2f m of the centreline; control: in calm air the first pilot drifted %.2f m; then all %d crabbed approaches kicked out the crab, landed within %.1f m of the centreline and stopped on the runway (light fighter and heavy interceptor, assists on and Hardcore)" % [
			drift_least * 100.0, int(watch), wind_speed * watch, crab_angle_error, crab_track_worst, calm_drift, landed, slip_worst],
	}


## One pass at the carrier: an approach to the deck with the hook down, up
## or lowered late, sometimes off to the side, long, or as a low pass that
## never lands. Records the hook's path and predicts, independently of the
## sim, whether and where the hook should catch: only when it's down and its
## tip crosses a wire inside the wire zone (within the wire's span and below
## its height). Returns [the wire the sim caught, the wire predicted, trapped
## and stopped on the deck, runout].
func _carrier_pass(rng: RandomNumberGenerator, n: int, script: GDScript) -> Array:
	var airframe: String = AIRFRAMES[n % 2]
	var assists: bool = (n / 2) % 4 != 3
	var lateral: float = rng.randf_range(-22.0, 22.0)
	var along: float = CARRIER_AIM_M + rng.randf_range(-20.0, 30.0)
	var hook_kind: int = rng.randi_range(0, 9)  # 0-6 down, 7-8 up, 9 lowered late
	var pass_height: float = rng.randf_range(0.0, 1.5) if rng.randf() < 0.4 else 0.0
	var late_by: float = rng.randf_range(0.2, 2.6)

	var world: RefCounted = TestWorlds.airfield()
	var deck: RefCounted = world.structures
	var jet: RefCounted = _jet(airframe, assists, script)
	var aim: Vector3 = deck.deck_centre + deck.deck_forward * along + deck.deck_right * lateral
	var speed: float = approach_speed(jet, aim.y)
	var distance: float = 1200.0
	var pilot: RefCounted = _start_approach(world, jet, aim, deck.deck_forward, speed, CARRIER_GLIDE_DEG, distance,
		jet.hook_tip, Vector2.ZERO, hook_kind <= 6)
	pilot.flare = false
	pilot.stop = false
	pilot.pass_height = pass_height
	var first_wire: float = deck.wire_positions[0]
	var press_tick: int = -1
	if hook_kind >= 9:
		press_tick = maxi(0, roundi(((distance - (along - first_wire)) / speed - late_by) * 120.0))

	# The test's own deck frame and wire zone, from the map.
	var deck_y: float = deck.deck_centre.y
	var half_span: float = deck.wire_span * 0.5
	var predicted: int = -1
	var trapped_still: int = 0
	for i in 120 * 45:
		var inputs: RefCounted = pilot.fly_landing(jet, world)
		inputs.buttons = (inputs.buttons & ~jet.BUTTON_HOOK) | (jet.BUTTON_HOOK if i == press_tick else 0)
		var tip_before: Vector3 = _hook_tip(jet, deck, deck_y)
		world.step([inputs])
		if jet.crashed:
			break
		if predicted < 0 and jet.hook_position >= 1.0:
			var a: Vector3 = _deck_frame(deck, tip_before)
			var b: Vector3 = _deck_frame(deck, _hook_tip(jet, deck, deck_y))
			for w in deck.wire_positions.size():
				var line: float = deck.wire_positions[w]
				if a.z < line and b.z >= line:
					var t: float = (line - a.z) / (b.z - a.z)
					if absf(lerpf(a.x, b.x, t)) <= half_span and lerpf(a.y, b.y, t) <= deck.wire_height:
						predicted = w
						break
		if jet.wire >= 0 and jet.velocity.length() < 0.3:
			trapped_still += 1
			if trapped_still > 120:
				break
		if _deck_frame(deck, jet.position).z > deck.deck_length * 0.5 + 20.0:
			break
	var stopped: bool = jet.wire >= 0 and jet.velocity.length() < 0.3 and deck.over_deck(jet.position.x, jet.position.z) and not jet.crashed
	var runout: float = _deck_frame(deck, jet.world_point(jet.hook_pivot)).z - jet.wire_anchor if jet.wire >= 0 else 0.0
	return [jet.wire, predicted, stopped, runout, hook_kind, pass_height, absf(lateral) > half_span, jet.crashed]


## The hook's tip as the test works it out: the lowered tip on the airframe,
## riding on the deck wherever the deck is under it.
static func _hook_tip(jet: RefCounted, deck: RefCounted, deck_y: float) -> Vector3:
	var tip: Vector3 = jet.position + jet.orientation * (jet.hook_tip - jet.center_of_mass)
	var local: Vector3 = _deck_frame(deck, tip)
	if absf(local.x) <= deck.deck_width * 0.5 and absf(local.z) <= deck.deck_length * 0.5:
		tip.y = maxf(tip.y, deck_y + 0.02)
	return tip


## A point in the deck's frame: x to starboard, y above the deck, z toward the bow.
static func _deck_frame(deck: RefCounted, p: Vector3) -> Vector3:
	var d: Vector3 = p - deck.deck_centre
	var forward: Vector3 = deck.deck_forward
	var starboard: Vector3 = forward.cross(Vector3.UP).normalized()
	return Vector3(d.dot(starboard), d.y, d.dot(forward))


static func _least(counts: Dictionary) -> int:
	var least: int = 1 << 30
	for key in counts:
		least = mini(least, int(counts[key]))
	return least


## Carrier: the hook catches the wire only when it's down and inside the wire
## zone. Every pass is checked against the test's own prediction from the
## hook's path. Control: a jet whose hook catches any wire it passes near,
## up or down, is caught disagreeing.
func test_carrier() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8008
	var passes: int = 200
	var agree: int = 0
	var catches: int = 0
	var stopped: int = 0
	var runout := Vector2(INF, -INF)
	var refused := {"hook up": 0, "hook still lowering": 0, "outside the span": 0, "above the wire": 0, "past the wires": 0}
	var crashed: int = 0
	for n in passes:
		var r: Array = _carrier_pass(rng, n, null)
		if r[0] == r[1]:
			agree += 1
		crashed += 1 if r[7] else 0
		if r[0] >= 0:
			catches += 1
			if r[2]:
				stopped += 1
			runout = Vector2(minf(runout.x, r[3]), maxf(runout.y, r[3]))
		else:
			if r[4] == 7 or r[4] == 8:
				refused["hook up"] += 1
			elif r[4] >= 9:
				refused["hook still lowering"] += 1
			elif r[6]:
				refused["outside the span"] += 1
			elif r[5] > 0.0:
				refused["above the wire"] += 1
			else:
				refused["past the wires"] += 1
	var control_rng := RandomNumberGenerator.new()
	control_rng.seed = 8008
	var control_disagree: int = 0
	var control_passes: int = 60
	for n in control_passes:
		var r: Array = _carrier_pass(control_rng, n, SloppyHookJet)
		control_disagree += 1 if r[0] != r[1] else 0
	var kinds: PackedStringArray = []
	for key in refused:
		kinds.append("%s %d" % [key, refused[key]])
	return {
		"name": "Carrier",
		"passed": agree == passes and catches >= 40 and _least(refused) >= 5 and control_disagree > 0 and stopped == catches,
		"detail": "in %d carrier passes (both airframes, assists on and Hardcore, up to 22 m off the centreline, short and long, low passes 0 to 1.5 m over the deck, hook down, up or lowered late) the hook caught a wire %d times and the sim agreed with the test's own prediction from the hook's path every time (%d of %d); passes that caught nothing: %s; every trap stopped the jet on the deck, %.0f to %.0f m of runout (%d crashed); control: a hook that catches any wire it passes near, up or down, disagreed with the prediction in %d of %d passes, and was caught" % [
			passes, catches, agree, passes, ", ".join(kinds), runout.x, runout.y, crashed, control_disagree, control_passes],
	}


## A touchdown just above the runway: banked, crabbed and sinking, hands off.
## Returns [the worst tick's turn beyond what its angular velocity carried
## (rad), bank at first contact (deg), the low wing's main touched first,
## crashed].
func _touchdown(airframe: String, assists: bool, bank: float, crab: float, sink: float, pitch: float,
		script: GDScript = null) -> Array:
	var world: RefCounted = TestWorlds.airfield()
	var jet: RefCounted = _jet(airframe, assists, script)
	_drop_onto_runway(world, jet, approach_speed(jet, 40.0), bank, crab, sink, pitch)
	var hands_off := SimInput.new()
	var first_contact: int = -1
	var contact_bank: float = 0.0
	var low_side_first: bool = true
	var attitudes: Array[Quaternion] = [jet.orientation]
	var spins := PackedVector3Array([jet.angular_velocity])
	for i in 120 * 5:
		world.step([hands_off])
		attitudes.append(jet.orientation)
		spins.append(jet.angular_velocity)
		if first_contact < 0 and jet.weight_on_wheels:
			first_contact = i
			contact_bank = rad_to_deg(LandingPilot.bank_of(jet))
			var left: Vector3 = jet.world_point(jet.gear[1].attach)
			var right: Vector3 = jet.world_point(jet.gear[2].attach)
			if absf(contact_bank) >= 3.0:
				low_side_first = (right.y < left.y) == (contact_bank > 0.0)
		if first_contact >= 0 and i - first_contact > 360:
			break
	# Each tick the attitude may turn by the angular velocity it carried, which
	# lies between the tick's start and end values, give or take the change in
	# angular velocity around that tick (the integrator turns at a mid-tick
	# rate). Anything beyond that turned without angular velocity.
	var worst: float = 0.0
	for k in attitudes.size() - 1:
		var d: Quaternion = attitudes[k].inverse() * attitudes[k + 1]
		var turned: float = 2.0 * atan2(Vector3(d.x, d.y, d.z).length(), absf(d.w))
		var change: float = (spins[k + 1] - spins[k]).length()
		if k > 0:
			change = maxf(change, (spins[k] - spins[k - 1]).length())
		if k + 2 < spins.size():
			change = maxf(change, (spins[k + 2] - spins[k + 1]).length())
		var allowed: float = (maxf(spins[k].length(), spins[k + 1].length()) + change) * DT
		worst = maxf(worst, turned - allowed)
	return [worst, contact_bank, low_side_first, jet.crashed]


## Places a jet over the runway at a speed along it, nose yawed by `crab`,
## banked, pitched and sinking, with its lowest wheel 0.15 m up, gear down,
## engine at idle.
static func _drop_onto_runway(world: RefCounted, jet: RefCounted, speed: float, bank: float, crab: float,
		sink: float, pitch: float) -> void:
	var runway: RefCounted = world.structures
	var heading: Vector3 = runway.runway_heading
	var yaw: float = atan2(-heading.x, -heading.z) - crab
	var attitude := Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch) * Quaternion(Vector3.FORWARD, bank)
	var ground: float = runway.runway_threshold.y
	var start: Vector3 = runway.runway_threshold + heading * 600.0 + Vector3.UP * 4.0
	jet.place(start, heading * speed - Vector3.UP * sink, attitude)
	jet.lower_gear()
	jet.core_spool = 0.0
	var lowest: float = INF
	for strut in jet.gear:
		lowest = minf(lowest, _wheel_bottom(jet.position, jet.orientation, jet, strut).y)
	jet.position = jet.position - Vector3(0.0, lowest - ground - 0.15, 0.0)
	world.add_jet(jet)


## The bottom of a strut's wheel, fully extended, for a jet state.
static func _wheel_bottom(position: Vector3, orientation: Quaternion, jet: RefCounted, strut: Dictionary) -> Vector3:
	return position + orientation * (strut.attach - jet.center_of_mass) + orientation * Vector3(0.0, -strut.stroke, 0.0)


## A gear drop test: the jet dropped onto the runway at walking pace, banked,
## so the air does next to nothing and the ground does everything. While
## exactly one wheel is down, all the ground's push acts at that wheel, so
## every change in the jet's spin must be that push's moment about the centre
## of mass: the test works the push out from how the jet's motion changed,
## and the moment from how its spin changed, and checks one against the
## other. Returns [worst mismatch as a fraction of the push's moment, ticks
## checked, came level (bank under 0.5° by the end), crashed].
func _drop_test(airframe: String, bank: float, sink: float, pitch: float, script: GDScript = null) -> Array:
	var world: RefCounted = TestWorlds.airfield()
	var jet: RefCounted = _jet(airframe, false, script)
	_drop_onto_runway(world, jet, 5.0, bank, 0.0, sink, pitch)
	var ground: float = world.structures.runway_threshold.y
	var hands_off := SimInput.new()
	var worst: float = 0.0
	var checked: int = 0
	for i in 120 * 4:
		var p0: Vector3 = jet.position
		var v0: Vector3 = jet.velocity
		var q0: Quaternion = jet.orientation
		var w0: Vector3 = jet.angular_velocity
		var down0: Array = _wheels_down(p0, q0, jet, ground)
		world.step([hands_off])
		if jet.crashed:
			break
		var down1: Array = _wheels_down(jet.position, jet.orientation, jet, ground)
		if down0.size() != 1 or down1.size() != 1 or down0[0] != down1[0]:
			continue
		# The ground's push: all the force that isn't weight or thrust (the air
		# at walking pace pushes a few newtons).
		var q_mid: Quaternion = q0.slerp(jet.orientation, 0.5)
		var p_mid: Vector3 = (p0 + jet.position) * 0.5
		var thrust: Vector3 = Vector3(0.0, 0.0, -jet.thrust)
		var push: Vector3 = jet.mass * ((jet.velocity - v0) / DT + Vector3(0.0, SimConstants.GRAVITY, 0.0)) - q_mid * thrust
		# The ground's moment: all the moment the spin shows, less the thrust's.
		var w_mid: Vector3 = (w0 + jet.angular_velocity) * 0.5
		var spin_moment: Vector3 = jet.inertia * ((jet.angular_velocity - w0) / DT) + w_mid.cross(jet.inertia * w_mid)
		var ground_moment: Vector3 = spin_moment - (-jet.center_of_mass).cross(thrust)
		# Where the push acts: where that wheel's strut meets the runway.
		var strut: Dictionary = jet.gear[down0[0]]
		var bottom: Vector3 = _wheel_bottom(p_mid, q_mid, jet, strut)
		var down: Vector3 = q_mid * Vector3.DOWN
		var contact: Vector3 = bottom - down * ((ground - bottom.y) / -down.y)
		var expected: Vector3 = q_mid.inverse() * (contact - p_mid).cross(push)
		var scale: float = maxf((contact - p_mid).length() * push.length(), 1000.0)
		worst = maxf(worst, (ground_moment - expected).length() / scale)
		checked += 1
	return [worst, checked, absf(rad_to_deg(LandingPilot.bank_of(jet))) < 0.5, jet.crashed]


## The wheels whose bottoms are at or below the runway, by strut index.
static func _wheels_down(position: Vector3, orientation: Quaternion, jet: RefCounted, ground: float) -> Array:
	var down: Array = []
	for k in jet.gear.size():
		if _wheel_bottom(position, orientation, jet, jet.gear[k]).y <= ground:
			down.append(k)
	return down


## Runs the drop tests on a kind of jet. Returns [worst mismatch, ticks
## checked, came level, drops, crashed].
func _drop_tests(count: int, script: GDScript) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7007
	var worst: float = 0.0
	var checked: int = 0
	var level: int = 0
	var crashed: int = 0
	for n in count:
		var airframe: String = AIRFRAMES[n % 2]
		var bank: float = deg_to_rad(rng.randf_range(3.0, 8.0) * (1.0 if rng.randf() < 0.5 else -1.0))
		var r: Array = _drop_test(airframe, bank, rng.randf_range(0.5, 3.0), deg_to_rad(rng.randf_range(2.0, 6.0)), script)
		worst = maxf(worst, r[0])
		checked += r[1]
		level += 1 if r[2] else 0
		crashed += 1 if r[3] else 0
	return [worst, checked, level, count, crashed]


## Runs the touchdowns on a kind of jet. Returns [worst turn beyond the
## angular velocity (deg), banked touchdowns, of which the low wing's wheel
## touched first, crashed, touchdowns].
func _touchdowns(count: int, script: GDScript) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9009
	var worst: float = 0.0
	var banked: int = 0
	var low_first: int = 0
	var crashed: int = 0
	for n in count:
		var airframe: String = AIRFRAMES[n % 2]
		var assists: bool = (n / 2) % 4 != 3
		var bank: float = deg_to_rad(rng.randf_range(3.0, 8.0) * (1.0 if rng.randf() < 0.5 else -1.0))
		if n % 5 == 4:
			bank = deg_to_rad(rng.randf_range(-1.0, 1.0))
		var crab: float = deg_to_rad(rng.randf_range(-6.0, 6.0))
		var sink: float = rng.randf_range(0.5, 3.0)
		var pitch: float = deg_to_rad(rng.randf_range(4.0, 12.0))
		var r: Array = _touchdown(airframe, assists, bank, crab, sink, pitch, script)
		worst = maxf(worst, r[0])
		crashed += 1 if r[3] else 0
		if absf(r[1]) >= 3.0:
			banked += 1
			low_first += 1 if r[2] else 0
	return [rad_to_deg(worst), banked, low_first, crashed, count]


## Nothing snaps the jet upright: attitude on touchdown comes from the gear
## physics alone. Two checks. In 100 hands-off touchdowns at approach speed,
## the attitude only ever turns through the jet's angular velocity. In 50
## gear drop tests, while one wheel is down, every change in the jet's spin
## is the moment of the ground's push at that wheel. Controls: a jet that
## snaps level when a wheel touches, one that sets a levelling roll rate, and
## one with a hidden righting torque on the ground, are each caught.
func test_no_snap() -> Dictionary:
	var real: Array = _touchdowns(100, null)
	var drops: Array = _drop_tests(50, null)
	var snap: Array = _touchdowns(20, SnappingJet)
	var spin: Array = _drop_tests(20, SpinSnappingJet)
	var torque: Array = _drop_tests(20, RightingTorqueJet)
	var attitude_limit_deg: float = 0.01
	var moment_limit: float = 0.05
	var passed: bool = real[0] < attitude_limit_deg and real[2] == real[1] and real[3] == 0 \
		and drops[0] <= moment_limit and drops[2] == drops[3] and drops[4] == 0 and drops[1] > 0 \
		and snap[0] >= attitude_limit_deg and spin[0] > moment_limit and torque[0] > moment_limit
	return {
		"name": "Nothing snaps the jet upright",
		"passed": passed,
		"detail": "in %d hands-off touchdowns at approach speed (banked up to 8°, crabbed up to 6°, sinking 0.5 to 3 m/s, both airframes, assists on and Hardcore) the attitude never turned more than the jet's angular velocity carried it (worst %.5f° beyond, limit %.2f°), the low wing's wheel touched first in %d of %d banked ones, and none crashed; in %d gear drop tests (banked 3° to 8°, sinking 0.5 to 3 m/s), over %d ticks with one wheel down, every change in the jet's spin was the moment of the ground's push at that wheel, within %.2f%% (limit %d%%), and %d of %d came level; controls: a jet that snaps level when a wheel touches turned %.1f° beyond its angular velocity, one that sets a levelling roll rate showed a moment %.0f times what the push could make, and one with a hidden righting torque was off by %.0f%%; all three were caught" % [
			real[4], real[0], attitude_limit_deg, real[2], real[1], drops[3], drops[1], drops[0] * 100.0, int(moment_limit * 100.0), drops[2], drops[3],
			snap[0], spin[0], torque[0] * 100.0],
	}
