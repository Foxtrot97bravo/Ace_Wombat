extends SceneTree
## Re-flies one batch fight and its fork, and finds the first tick each part
## of the observer's mind differs between the two: what reached it first.

const S15 = preload("res://tests/stage15_ai_pilots_test.gd")
const AIFights = preload("res://tests/ai_fights.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Radio = preload("res://sim/pilots/ai/radio.gd")


func _init() -> void:
	var seeds: Array = []
	for a in OS.get_cmdline_user_args():
		seeds.append(int(a))
	S15._warm()
	for seed in seeds:
		probe(seed)
	quit()


func fly(setup: RefCounted, forked: bool, against: Dictionary) -> Dictionary:
	var made: Array = AIFights.build(setup)
	var world: RefCounted = made[0]
	var pilots: Array = made[1]
	var radio: RefCounted = made[2]
	var skills: Array = made[4]
	var n: int = world.jets.size()
	var o: int = setup.observer
	var ticks: int = int(setup.seconds * SimConstants.TICK_RATE)
	if not against.is_empty():
		ticks = mini(ticks, int(against["ticks"]))
	var inputs := PackedFloat32Array()
	var states: Array = []
	var marks: Array = []
	var alternative: RefCounted = null
	for t in ticks:
		if forked and t == setup.fork_tick:
			alternative = DronePilot.new()
			alternative.direction = setup.fork_direction
			alternative.g = 4.0
			alternative.altitude = world.jets[setup.fork_slot].position.y
			alternative.speed = 0.0
			alternative.throttle = 0.9
			alternative.start(setup.fork_move)
		var tick_inputs: Array = []
		var mark: Dictionary = {}
		for i in n:
			var p: RefCounted = pilots[i]
			if alternative != null and i == setup.fork_slot:
				tick_inputs.append(alternative.fly(world.jets[i]))
			elif skills[i] == null:
				tick_inputs.append(p.fly(world.jets[i]))
			else:
				var picture: RefCounted = p.senses.look()
				var inp: RefCounted = p.brain.fly(picture)
				if radio != null:
					for call in p.brain.calls:
						radio.say(call, picture.tick)
				tick_inputs.append(inp)
				if i == o:
					var b: RefCounted = p.brain
					var seen: RefCounted = b._pictures[0]
					var cs: Array = []
					for c in picture.contacts:
						cs.append([c.id, c.position, c.velocity])
					var ss: Array = []
					for c in seen.contacts:
						ss.append([c.id, c.position, c.velocity])
					mark = {
						"own_hit": [picture.own.parts_hit, picture.own.structure_left, picture.own.lock_warning, picture.own.launch_warning],
						"own_kin": [picture.own.position, picture.own.velocity, picture.own.orientation, picture.own.angular_velocity, picture.own.g, picture.own.airspeed],
						"now_contacts": cs,
						"now_hud": [picture.hud_target, picture.hud_aim, picture.hud_tick, picture.hud_rate],
						"seen_contacts": ss,
						"seen_tick": seen.tick,
						"seen_hud": [seen.hud_target, seen.hud_aim, seen.hud_tick, seen.hud_rate],
						"seen_calls": seen.calls.size(),
						"mind": [b.goal, b.maneuvers.move, b.target, b.threat, b.morale, b._next_decision],
						"rng": b.rng.state,
						"hands_rng": b.hands.rng.state if b.hands.get("rng") != null else 0,
						"maneuvers_rng": b.maneuvers.rng.state if b.maneuvers.get("rng") != null else 0,
						"missiles": world.missiles.size(),
						"found": p.senses._found.duplicate(),
					}
		var flat: PackedFloat32Array = world.step(tick_inputs)
		inputs.append_array(flat)
		var state := PackedFloat64Array()
		for jet in world.jets:
			state.append_array([jet.position.x, jet.position.y, jet.position.z, jet.velocity.x, jet.velocity.y, jet.velocity.z,
				jet.orientation.x, jet.orientation.y, jet.orientation.z, jet.orientation.w])
		states.append(state)
		var hits_o: Array = []
		for end in world.rounds.ends:
			if end.has("jet") and int(end["jet"]) == o:
				hits_o.append(float(end["damage"]))
		mark["hits_on_o"] = hits_o
		mark["inputs"] = flat.slice(o * SimInput.FIELDS, (o + 1) * SimInput.FIELDS)
		marks.append(mark)
	return {"inputs": inputs, "states": states, "ticks": ticks, "marks": marks, "made": made}


func probe(seed: int) -> void:
	var item: Dictionary = S15.batch_fight(seed)
	var setup: RefCounted = item["setup"]
	var o: int = setup.observer
	# The test's own verdict on this fight.
	var record: Dictionary = AIFights.fly(setup)
	var c: Dictionary = AIFights.fly(setup, true, record)["compare"]
	print("fight %d (%s): observer %d level %d, fork slot %d at tick %d, move %d; test: parted %d, could_know %d (%s), own_moved %d, margin %d" % [
		seed, item["kind"], o, setup.sides[o].level, setup.fork_slot, setup.fork_tick, setup.fork_move,
		c["parted"], c["could_know"], c["how"], c["own_moved"], int(c["parted"]) - int(c["could_know"])])
	var original: Dictionary = fly(setup, false, {})
	var forked: Dictionary = fly(setup, true, original)
	var keys: Array = ["missiles", "found", "inputs", "own_hit", "own_kin", "now_contacts", "now_hud", "seen_contacts", "seen_hud", "seen_calls", "mind", "rng", "hands_rng", "maneuvers_rng", "hits_on_o"]
	var first: Dictionary = {}
	var a: Array = original["marks"]
	var b: Array = forked["marks"]
	for t in mini(a.size(), b.size()):
		for k in keys:
			if first.has(k):
				continue
			if str(a[t].get(k)) != str(b[t].get(k)):
				first[k] = t
	for k in keys:
		var t: int = first.get(k, -1)
		var line: String = "  %-14s first differs at tick %d (%+d from fork)" % [k, t, t - setup.fork_tick] if t >= 0 else "  %-14s never differs" % k
		if t >= 0 and k in ["mind", "own_hit", "hits_on_o", "now_hud", "seen_hud", "now_contacts", "missiles", "found"]:
			line += "   original %s | fork %s" % [str(a[t].get(k)).left(160), str(b[t].get(k)).left(160)]
		print(line)
	# Where the original and the fork first differ in any other jet's state.
	var sa: Array = original["states"]
	var sb: Array = forked["states"]
	for t in mini(sa.size(), sb.size()):
		if sa[t] != sb[t]:
			print("  world state first differs after tick %d (%+d from fork)" % [t, t - setup.fork_tick])
			break
