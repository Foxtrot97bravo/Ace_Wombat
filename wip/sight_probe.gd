extends SceneTree
## Flies a batch fight's fork and, over a span of ticks, sets the observer's
## own eyes and radar against the Stage 15 test's generous senses for every
## other jet, with the geometry: does the test ever miss what the pilot saw?
## Args: seed first_tick last_tick [original]

const S15 = preload("res://tests/stage15_ai_pilots_test.gd")
const AIFights = preload("res://tests/ai_fights.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const SearchRadar = preload("res://sim/avionics/search_radar.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const SUN := Vector3(0.321394, 0.766044, 0.55667)


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	S15._warm()
	var seed: int = int(args[0])
	var from_t: int = int(args[1])
	var to_t: int = int(args[2])
	var forked: bool = not (args.size() > 3 and args[3] == "original")
	var item: Dictionary = S15.batch_fight(seed)
	var setup: RefCounted = item["setup"]
	var made: Array = AIFights.build(setup)
	var world: RefCounted = made[0]
	var pilots: Array = made[1]
	var radio: RefCounted = made[2]
	var skills: Array = made[4]
	var o: int = setup.observer
	var radar: RefCounted = SearchRadar.fitted(world.jets[o].airframe_id)
	var alternative: RefCounted = null
	for t in to_t + 1:
		if forked and t == setup.fork_tick:
			alternative = DronePilot.new()
			alternative.direction = setup.fork_direction
			alternative.g = 4.0
			alternative.altitude = world.jets[setup.fork_slot].position.y
			alternative.speed = 0.0
			alternative.throttle = 0.9
			alternative.start(setup.fork_move)
		if t >= from_t:
			_report(world, pilots[o], o, radar, t)
		var tick_inputs: Array = []
		for i in world.jets.size():
			var p: RefCounted = pilots[i]
			if alternative != null and i == setup.fork_slot:
				tick_inputs.append(alternative.fly(world.jets[i]))
			elif skills[i] == null:
				tick_inputs.append(p.fly(world.jets[i]))
			else:
				tick_inputs.append(p.fly())
		if t >= from_t:
			print("    after the look: found %s" % str(pilots[o].senses._found))
		world.step(tick_inputs)
	quit()


func _report(world: RefCounted, pilot: RefCounted, o: int, radar: RefCounted, t: int) -> void:
	var senses: RefCounted = pilot.senses
	var jet: RefCounted = world.jets[o]
	var eye: Vector3 = jet.position
	var back: Quaternion = jet.orientation.inverse()
	var nose: Vector3 = jet.orientation * Vector3.FORWARD
	for j in world.jets.size():
		if j == o:
			continue
		var point: Vector3 = world.jets[j].position
		var to: Vector3 = point - eye
		var d: float = to.length()
		var line: Vector3 = to / d
		var local: Vector3 = back * line
		var up: float = rad_to_deg(asin(clampf(local.y, -1.0, 1.0)))
		var round_from_nose: float = rad_to_deg(absf(atan2(local.x, -local.z)))
		var ai_eyes: bool = senses._eyes_see(eye, back, point, senses._fighter_m, senses._found.has(j), t, jet.pilot.vignette())
		var ai_radar: bool = senses._radar.shows(world.terrain, eye, nose, point)
		var test_sees: bool = AIFights.could_detect(world, o, point, t, radar)
		print("tick %d (world tick %d) jet %d: d %.0f m, up %.1f deg, round from nose %.1f deg, off nose %.1f deg, sun %.1f deg, cloud %.3f, LOS %s, vignette %.2f | pilot eyes %s radar %s | test %s%s" % [
			t, world.tick, j, d, up, round_from_nose, rad_to_deg(nose.angle_to(to)), rad_to_deg(line.angle_to(SUN)),
			world.wind.sight(eye, point, t), world.terrain.line_of_sight(eye, point), jet.pilot.vignette(),
			ai_eyes, ai_radar, test_sees, "   <-- MISSED" if (ai_eyes or ai_radar) and not test_sees else ""])
