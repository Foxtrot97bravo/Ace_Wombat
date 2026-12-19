## Stage 6 gate: drone pilots. Target drones fly scripted and reactive moves
## through the same controls a player uses, with no physics of their own.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const InputPatterns = preload("res://tests/input_patterns.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const CheatingDronePilot = preload("res://tests/controls/cheating_drone_pilot.gd")
const WrongWayDronePilot = preload("res://tests/controls/wrong_way_drone_pilot.gd")

const STAGE: String = "Stage 6: Drone pilots"
const TESTS: Array[String] = [
	"test_no_drone_physics",
	"test_drone_flies_a_player_recording",
	"test_scripted_moves",
	"test_reactive_moves",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const AIRFRAMES: Array[String] = ["light_fighter", "heavy_interceptor"]
const DRONE_PILOT_FILE: String = "res://sim/pilots/drone_pilot.gd"
## "0.60 s" when a range's ends print the same, else "0.58 to 0.62 s".
static func _span(ends: Vector2, unit: String) -> String:
	var low: String = "%.2f" % ends.x
	var high: String = "%.2f" % ends.y
	return "%s %s" % [low, unit] if low == high else "%s to %s %s" % [low, high, unit]


## A break into the threat turns at least this far toward its side before it
## arrives.
const MIN_TURN_INTO_DEG: float = 10.0


## A threat for the reactive moves until missiles arrive in Stage 7: a point
## that flies straight at the drone at a fixed speed. It isn't part of the
## sim; it only tells the drone where something is coming from.
class Threat:
	var position: Vector3
	var velocity: Vector3
	var speed: float = 700.0

	func chase(target: Vector3, dt: float) -> void:
		velocity = (target - position).normalized() * speed
		position += velocity * dt


## A drone in open air at 3,000 m and 700 km/h, flying north, and its pilot.
static func _drone(airframe: String, pilot_script: GDScript = null) -> Array:
	var jet: RefCounted = JetFactory.create(airframe)
	var world: RefCounted = TestWorlds.open_air(jet, 3000.0, 700.0 * KMH, false)
	jet.core_spool = 0.8
	var pilot: RefCounted = pilot_script.new() if pilot_script != null else DronePilot.new()
	pilot.altitude = 3000.0
	pilot.speed = 700.0 * KMH
	pilot.heading = 0.0
	return [world, jet, pilot]


## Flies a drone through one move (or a reactive defence) for `seconds`,
## recording the inputs its pilot gave and the path it flew. Returns
## [inputs, path, start state].
func _fly_move(airframe: String, move: int, reactive: bool, seconds: float, pilot_script: GDScript = null) -> Array:
	var made: Array = _drone(airframe, pilot_script)
	var world: RefCounted = made[0]
	var jet: RefCounted = made[1]
	var pilot: RefCounted = made[2]
	var threat := Threat.new()
	threat.position = jet.position + Vector3(-9000.0, 0.0, -4000.0)
	pilot.threat = threat
	pilot.reactive = reactive
	pilot.direction = -1.0 if move == DronePilot.Move.BREAK else 1.0
	pilot.start(move)
	var start: PackedFloat64Array = world.snapshot()
	var inputs := PackedFloat32Array()
	var path := PackedFloat64Array()
	var flat := PackedFloat32Array()
	flat.resize(SimInput.FIELDS)
	for i in roundi(seconds * 120.0):
		if reactive:
			threat.chase(jet.position, DT)
		pilot.fly(jet).write_to(flat, 0)
		inputs.append_array(flat)
		world.step_flat(flat)
		path.append_array(world.snapshot())
	return [inputs, path, start]


## Flies recorded inputs on a plain jet, from a start state. Returns the path.
func _replay(airframe: String, inputs: PackedFloat32Array, start: PackedFloat64Array) -> PackedFloat64Array:
	var jet: RefCounted = JetFactory.create(airframe)
	var world: RefCounted = TestWorlds.open_air(jet, 3000.0, 700.0 * KMH, false)
	world.restore(start)
	var path := PackedFloat64Array()
	for i in inputs.size() / SimInput.FIELDS:
		world.step_flat(inputs.slice(i * SimInput.FIELDS, (i + 1) * SimInput.FIELDS))
		path.append_array(world.snapshot())
	return path


## Writes to a jet in a pilot's code: assignments to its state, or calls that
## move it.
static func _writes_to_jet(source: String) -> PackedStringArray:
	var found: PackedStringArray = []
	var regex := RegEx.new()
	regex.compile("jet\\.(position|velocity|orientation|angular_velocity|elevator|aileron|rudder|core_spool|afterburner|mass)(\\.[xyzw])?\\s*([-+*/]?=)(?!=)|jet\\.(place|crash|read_state|lower_gear|release_store|load_store)\\(")
	for m in regex.search_all(source):
		found.append(m.get_string().strip_edges())
	return found


## No drone physics: no code sets a drone's position, speed or heading
## directly. Every scripted move and a reactive defence are flown, and the
## inputs the drone's pilot gave are replayed on a plain jet from the same
## start: if anything but those inputs had moved the drone, the two flights
## would part. And the pilot's code is read for any write to a jet. Control:
## a drone pilot that also nudges its jet's heading directly is caught both
## ways.
func test_no_drone_physics() -> Dictionary:
	var flights: int = 0
	var identical: int = 0
	for airframe in AIRFRAMES:
		for move in [DronePilot.Move.STRAIGHT, DronePilot.Move.TURN, DronePilot.Move.JINK, DronePilot.Move.BREAK,
				DronePilot.Move.CLIMB, DronePilot.Move.BEAM, -1]:
			var reactive: bool = move == -1
			var flown: Array = _fly_move(airframe, DronePilot.Move.STRAIGHT if reactive else move, reactive, 20.0)
			flights += 1
			if _replay(airframe, flown[0], flown[2]) == flown[1]:
				identical += 1
	var writes: PackedStringArray = _writes_to_jet(FileAccess.get_file_as_string(DRONE_PILOT_FILE))
	var cheat: Array = _fly_move("light_fighter", DronePilot.Move.TURN, false, 20.0, CheatingDronePilot)
	var cheat_caught: bool = _replay("light_fighter", cheat[0], cheat[2]) != cheat[1]
	var cheat_writes: PackedStringArray = _writes_to_jet(FileAccess.get_file_as_string("res://tests/controls/cheating_drone_pilot.gd"))
	return {
		"name": "No drone physics",
		"passed": identical == flights and writes.is_empty() and cheat_caught and not cheat_writes.is_empty(),
		"detail": "%d of %d drone flights (straight and level, a 4 G turn, jinks, a break turn, a 30° climb, beaming, and a reactive defence against an incoming threat, on both airframes, 20 s each) flew the same path to the tick when only the inputs their pilot gave were replayed on a plain jet; the drone pilot's code writes to no jet (%d writes found); control: a drone pilot that also nudges its heading directly a tenth of a degree a second parted from its replay, and its code shows %d writes; it was caught both ways" % [
			identical, flights, writes.size(), cheat_writes.size()],
	}


## A drone given a player's input recording flies the same path to the tick:
## a minute of a player's dogfight flying over the test range, recorded, then
## flown by a drone whose pilot plays it back. Control: a drone with physics
## of its own (2% more thrust) parts from the player's path.
func test_drone_flies_a_player_recording() -> Dictionary:
	var recording: RefCounted = InputPatterns.airborne_flight(1, 60 * SimConstants.TICK_RATE, 6006)
	var player: PackedFloat64Array = _fly_recording(recording, false)
	var drone: PackedFloat64Array = _fly_recording(recording, true)
	var cheat: PackedFloat64Array = _fly_recording(recording, true, 1.02)
	var flown: float = Vector3(player[player.size() - _stride() + 1] - player[1], 0.0, player[player.size() - _stride() + 3] - player[3]).length()
	return {
		"name": "A drone flies a player's recording",
		"passed": drone == player and cheat != player,
		"detail": "a player's 60-second dogfight recording over the test range (%d ticks, %.1f km flown), played back by a drone's pilot, flew the same path as the player's jet to the last tick; control: a drone with 2%% more thrust than the player's jet parted from the path, and was caught" % [
			recording.tick_count(), flown / 1000.0],
	}


## One snapshot's length in the recorded path: a one-jet world with no
## missiles in flight.
static func _stride() -> int:
	return TestWorlds.jets(1).snapshot().size()


## Flies a one-jet recording in the test range, as the player's jet or as a
## drone whose pilot plays it back. `thrust` scales the drone's engine, for
## the control.
func _fly_recording(recording: RefCounted, as_drone: bool, thrust: float = 1.0) -> PackedFloat64Array:
	var world: RefCounted = TestWorlds.jets(1)
	var jet: RefCounted = world.jets[0]
	jet.thrust_military *= thrust
	jet.thrust_afterburner *= thrust
	var pilot: RefCounted = DronePilot.new()
	pilot.recording = recording.data
	pilot.start(DronePilot.Move.PLAYBACK)
	var path := PackedFloat64Array()
	for i in recording.tick_count():
		if as_drone:
			world.step([pilot.fly(jet)])
		else:
			world.step_flat(recording.flat_at(i))
		path.append_array(world.snapshot())
	return path


## The G a jet could pull right now: the lift peak at this speed, or the
## computer's G limit, whichever is less.
static func _available_g(jet: RefCounted) -> float:
	var q: float = 0.5 * Atmosphere.density(jet.position.y) * jet.velocity.length_squared()
	var peak: float = 0.0
	for a in range(0, 400):
		peak = maxf(peak, jet.lift.at(a * 0.1))
	return minf(jet.fbw_g_max, peak * jet.lift_mach.at(jet.velocity.length() / Atmosphere.speed_of_sound(jet.position.y)) * q * jet.wing_area / (jet.mass * SimConstants.GRAVITY))


## The scripted moves fly as their names say, on both airframes: straight and
## level holds its heading and height; a 4 G turn holds its G and height;
## jinks reverse direction every 2.5 s near their height; a break turn reaches
## the hardest pull the jet has within 1.5 s; a 30° climb settles on 30°;
## beaming puts a threat square off a wing.
func test_scripted_moves() -> Dictionary:
	var worst: Dictionary = {"straight heading": 0.0, "straight height": 0.0, "turn G": 0.0, "turn height": 0.0,
		"jink reversals": 99, "jink height": 0.0, "break pull": 1.0, "break time": 0.0, "climb": 0.0, "beam": 0.0}
	for airframe in AIRFRAMES:
		for move in [DronePilot.Move.STRAIGHT, DronePilot.Move.TURN, DronePilot.Move.JINK, DronePilot.Move.BREAK,
				DronePilot.Move.CLIMB, DronePilot.Move.BEAM]:
			var made: Array = _drone(airframe)
			var world: RefCounted = made[0]
			var jet: RefCounted = made[1]
			var pilot: RefCounted = made[2]
			var threat := Threat.new()
			threat.position = jet.position + Vector3(-9000.0, 0.0, -4000.0)
			pilot.threat = threat
			pilot.g = 4.0
			pilot.climb_angle = deg_to_rad(30.0)
			pilot.start(move)
			var reversals: int = 0
			var last_turn: float = 0.0
			var reached: float = -1.0
			var best_pull: float = 0.0
			for i in 120 * 20:
				var heading_before: float = DronePilot.heading_of(jet)
				world.step([pilot.fly(jet)])
				var t: float = (i + 1) / 120.0
				var turn: float = wrapf(DronePilot.heading_of(jet) - heading_before, -PI, PI)
				var height_error: float = absf(jet.position.y - 3000.0)
				match move:
					DronePilot.Move.STRAIGHT:
						if t > 2.0:
							worst["straight heading"] = maxf(worst["straight heading"], absf(rad_to_deg(DronePilot.heading_of(jet))))
							worst["straight height"] = maxf(worst["straight height"], height_error)
					DronePilot.Move.TURN:
						if t > 4.0:
							worst["turn G"] = maxf(worst["turn G"], absf(jet.load_factor - 4.0))
							worst["turn height"] = maxf(worst["turn height"], height_error)
					DronePilot.Move.JINK:
						if absf(turn) > 0.0005 and signf(turn) != signf(last_turn) and last_turn != 0.0:
							reversals += 1
						if absf(turn) > 0.0005:
							last_turn = turn
						worst["jink height"] = maxf(worst["jink height"], height_error)
					DronePilot.Move.BREAK:
						if t <= 3.0:
							var share: float = jet.load_factor / _available_g(jet)
							best_pull = maxf(best_pull, share)
							if reached < 0.0 and share >= 0.9:
								reached = t
					DronePilot.Move.CLIMB:
						if t > 8.0:
							worst["climb"] = maxf(worst["climb"], absf(rad_to_deg(DronePilot.path_of(jet)) - 30.0))
					DronePilot.Move.BEAM:
						if t > 15.0:
							var to_threat: Vector3 = threat.position - jet.position
							var off_nose: float = rad_to_deg(acos(clampf(Vector3(jet.velocity.x, 0.0, jet.velocity.z).normalized().dot(Vector3(to_threat.x, 0.0, to_threat.z).normalized()), -1.0, 1.0)))
							worst["beam"] = maxf(worst["beam"], absf(off_nose - 90.0))
			if move == DronePilot.Move.JINK:
				worst["jink reversals"] = mini(worst["jink reversals"], reversals)
			if move == DronePilot.Move.BREAK:
				worst["break pull"] = minf(worst["break pull"], best_pull)
				worst["break time"] = maxf(worst["break time"], reached if reached >= 0.0 else 99.0)
	var passed: bool = worst["straight heading"] <= 2.0 and worst["straight height"] <= 20.0 and worst["turn G"] <= 0.2 \
		and worst["turn height"] <= 30.0 and worst["jink reversals"] >= 6 and worst["jink height"] <= 300.0 \
		and worst["break pull"] >= 0.9 and worst["break time"] <= 1.5 and worst["climb"] <= 1.0 and worst["beam"] <= 5.0
	return {
		"name": "Scripted moves",
		"passed": passed,
		"detail": "on both airframes over 20 s: straight and level held its heading within %.2f° and its height within %.1f m; a 4 G turn held its G within %.2f and its height within %.1f m; jinks reversed direction at least %d times and stayed within %.0f m of their height; a break turn reached %.0f%% of the hardest pull the jet had (its lift peak or the G limit) within %.2f s; a 30° climb held within %.2f°; beaming held the threat within %.1f° of square off a wing" % [
			worst["straight heading"], worst["straight height"], worst["turn G"], worst["turn height"], worst["jink reversals"],
			worst["jink height"], worst["break pull"] * 100.0, worst["break time"], worst["climb"], worst["beam"]],
	}


## One reactive defence: a threat closes on a drone flying straight and level,
## from a bearing. Returns [seconds from the threat coming inside the drone's
## detection range to the drone reacting, the threat's angle off the nose
## when the drone broke (deg), share of the available pull in the break,
## seconds to go when it broke, how far the drone turned toward the threat's
## side from the break until the threat arrived (deg; negative is away)].
func _defend(airframe: String, bearing: float, reactive: bool, pilot_script: GDScript = null) -> Array:
	var made: Array = _drone(airframe, pilot_script)
	var world: RefCounted = made[0]
	var jet: RefCounted = made[1]
	var pilot: RefCounted = made[2]
	var threat := Threat.new()
	var b: float = deg_to_rad(bearing)
	threat.position = jet.position + Vector3(sin(b), 0.0, -cos(b)) * 12000.0
	pilot.threat = threat
	pilot.reactive = reactive
	pilot.start(DronePilot.Move.STRAIGHT)
	var inside: int = -1
	var reacted: int = -1
	var broke: int = -1
	var break_angle: float = 0.0
	var break_to_go: float = 0.0
	var pull: float = 0.0
	var side: float = 0.0
	var break_heading: float = 0.0
	for i in 120 * 40:
		threat.chase(jet.position, DT)
		var to_threat: Vector3 = threat.position - jet.position
		var distance: float = to_threat.length()
		if inside < 0 and distance <= pilot.detect_range:
			inside = i
		world.step([pilot.fly(jet)])
		if reacted < 0 and pilot.flying != DronePilot.Move.STRAIGHT:
			reacted = i
		if broke < 0 and pilot.flying == DronePilot.Move.BREAK:
			broke = i
			break_angle = rad_to_deg(acos(clampf(jet.velocity.normalized().dot(to_threat / distance), -1.0, 1.0)))
			var closing: float = -(threat.velocity - jet.velocity).dot(to_threat / distance)
			break_to_go = distance / closing
			side = 1.0 if to_threat.dot(jet.orientation * Vector3.RIGHT) >= 0.0 else -1.0
			break_heading = DronePilot.heading_of(jet)
		if broke >= 0:
			pull = maxf(pull, jet.load_factor / _available_g(jet))
		if distance < 30.0:
			break
	var turned: float = rad_to_deg(wrapf(DronePilot.heading_of(jet) - break_heading, -PI, PI)) * side
	return [(reacted - inside) / 120.0 if reacted >= 0 else -1.0, break_angle, pull, break_to_go if broke >= 0 else -1.0,
		turned if broke >= 0 else 0.0]


## Reactive moves: against a threat closing from ahead, 60° off, the beam,
## the rear quarter and behind, a drone holds its scripted move until it has
## had the threat in sight for its reaction time, then beams it, then breaks
## into it at full pull when it's 3 s away, turning toward the side it comes
## from. (Flares and chaff join in Stage 9.) Controls: a drone that isn't
## reacting holds its move throughout, and a drone that breaks away from the
## threat turns the wrong way; the check catches both.
func test_reactive_moves() -> Dictionary:
	var reaction := Vector2(INF, -INF)
	var pull: float = 1.0
	var to_go := Vector2(INF, -INF)
	var turned: float = INF
	var all_broke: bool = true
	var defences: int = 0
	for airframe in AIRFRAMES:
		for bearing in [0.0, 60.0, -90.0, 135.0, 180.0]:
			var r: Array = _defend(airframe, bearing, true)
			defences += 1
			if r[0] < 0.0 or r[3] < 0.0:
				all_broke = false
				continue
			reaction = Vector2(minf(reaction.x, r[0]), maxf(reaction.y, r[0]))
			pull = minf(pull, r[2])
			to_go = Vector2(minf(to_go.x, r[3]), maxf(to_go.y, r[3]))
			turned = minf(turned, r[4])
	var idle: Array = _defend("light_fighter", 60.0, false)
	var wrong_way: float = INF
	for bearing in [60.0, -90.0]:
		var r: Array = _defend("light_fighter", bearing, true, WrongWayDronePilot)
		wrong_way = minf(wrong_way, r[4] if r[3] >= 0.0 else INF)
	var reaction_time: float = DronePilot.new().reaction_time
	var caught_idle: bool = idle[0] < 0.0
	var caught_wrong_way: bool = wrong_way < MIN_TURN_INTO_DEG
	var passed: bool = all_broke and reaction.x >= reaction_time and reaction.y <= reaction_time + 0.1 and pull >= 0.9 \
		and to_go.x >= 2.9 and to_go.y <= 3.05 and turned >= MIN_TURN_INTO_DEG and caught_idle and caught_wrong_way
	return {
		"name": "Reactive moves",
		"passed": passed,
		"detail": "in %d defences (a threat flying straight at the drone at 700 m/s, about 2,500 km/h, from ahead, 60° off, the beam, the rear quarter and behind; both airframes at 700 km/h) every drone held its scripted move until it had seen the threat for %s (its reaction time %.1f s), then beamed it, then broke into it %s before it arrived, pulling to %.0f%% or more of the hardest pull it had and turning %.0f° or more toward the side the threat came from before it got there; controls: a drone that wasn't reacting held its move throughout (%s), and a drone that broke away from the threat turned %.0f° %s it (%s)" % [
			defences, _span(reaction, "s"), reaction_time, _span(to_go, "s"), pull * 100.0, turned,
			"caught" if caught_idle else "NOT caught", absf(wrong_way), "away from" if wrong_way < 0.0 else "toward",
			"caught" if caught_wrong_way else "NOT caught"],
	}
