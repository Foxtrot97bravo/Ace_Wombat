## Scratch (Operation Poseidon's wip/): a world that times every part of its
## step. Its step_flat is a copy of sim_world.gd's (as of ed6b59e) with a
## timer around each part, so it goes stale if that one changes: check it
## against sim_world.gd before trusting its numbers. The war probe reads
## `spent` each tick (microseconds) and clears it.
extends "res://sim/sim_world.gd"

static var spent: Dictionary = {}
## Whether a gunner is working its controls right now (profiling_column.gd).
static var gunning: bool = false
## Anti-air gunners' calls timed from outside, with what their crew had in
## sight: every call over a millisecond, and one in 24 of the rest. [µs, enemy
## jets in sight, enemy vehicles in sight, over a millisecond].
static var anti_air_calls: Array = []
## Every tick one vehicle's drive took over a millisecond: [tick, µs, kind,
## wrecked, speed, covered, surface, position].
static var slow_vehicles: Array = []


static func clear() -> void:
	spent = {}


static func _add(key: String, since: int) -> int:
	var now: int = Time.get_ticks_usec()
	spent[key] = spent.get(key, 0) + now - since
	return now


func step_flat(flat: PackedFloat32Array) -> void:
	var t: int = Time.get_ticks_usec()
	missile_ends.clear()
	bomb_ends.clear()
	rocket_ends.clear()
	var still_flares: Array = []
	for f in flares:
		f.ticks -= 1
		if f.ticks > 0:
			still_flares.append(f)
	flares = still_flares
	var still_chaff: Array = []
	for c in chaff:
		c.ticks -= 1
		if c.ticks > 0:
			still_chaff.append(c)
	chaff = still_chaff
	t = _add("flares", t)
	for i in jets.size():
		var jet: RefCounted = jets[i]
		_jet_from[i] = jet.position
		_jet_from_orientation[i] = jet.orientation
		if jet.crashed:
			continue
		var from: Vector3 = jet.position
		var from_orientation: Quaternion = jet.orientation
		jet.step(flat, i * SimInput.FIELDS, SimConstants.DT, self)
		t = _add("jets", t)
		var hit: float = _first_hit(from, jet.position, jet.terrain_clearance)
		var step_length: float = from.distance_to(jet.position)
		var below: float = structures.surface_at(jet.position.x, jet.position.z, terrain)[0]
		if jet.position.y - below < 2.0 * jet.reach + 12.0 * step_length + 2.0:
			for point in jet.airframe_points:
				var a: Vector3 = from + from_orientation * (point - jet.center_of_mass)
				var b: Vector3 = jet.world_point(point)
				var under: float = structures.surface_at(b.x, b.z, terrain)[0]
				if b.y - under > 12.0 * a.distance_to(b) + 2.0:
					continue
				var h: float = _first_hit(a, b, 0.0)
				if h >= 0.0 and (hit < 0.0 or h < hit):
					hit = h
			if hit < 0.0 and jet.gear_position >= 1.0 and jet.gear_collapsed(self):
				hit = 1.0
		if hit >= 0.0:
			jet.crash(from.lerp(jet.position, hit), from_orientation.slerp(jet.orientation, hit))
		t = _add("jets' ground", t)
	var worst: int = 0
	var worst_k: int = -1
	for k in vehicles.size():
		var a: int = Time.get_ticks_usec()
		vehicles[k].drive(flat, vehicle_input_offset(k), SimConstants.DT, self)
		var took: int = Time.get_ticks_usec() - a
		if took > worst:
			worst = took
			worst_k = k
	spent["one vehicle's most"] = worst
	if worst_k >= 0 and worst > 1000:
		var v: RefCounted = vehicles[worst_k]
		slow_vehicles.append([tick, worst, v.id, v.wrecked, v.speed, v.covered,
			structures.walk_surface_at(v.ground_x, v.ground_z, terrain)[1], v.position])
	t = _add("vehicles", t)
	_step_missiles()
	t = _add("missiles", t)
	for i in jets.size():
		var jet: RefCounted = jets[i]
		if jet.launch_rail >= 0:
			if not jet.crashed:
				_launch_from(i, jet)
			jet.launch_rail = -1
		if jet.flare_to_drop and not jet.crashed:
			drop_flare(i)
		if jet.chaff_to_drop and not jet.crashed:
			drop_chaff(i)
		jet.flare_to_drop = false
		jet.chaff_to_drop = false
	t = _add("launches", t)
	rounds.step(self, _jet_from, _jet_from_orientation)
	t = _add("rounds", t)
	for i in jets.size():
		var jet: RefCounted = jets[i]
		if jet.rounds_to_fire > 0 and not jet.crashed:
			for k in jet.rounds_to_fire:
				_fire_round(i, jet)
		jet.rounds_to_fire = 0
	for k in vehicles.size():
		var vehicle: RefCounted = vehicles[k]
		for n in vehicle.rounds_to_fire:
			_fire_vehicle_round(k, vehicle)
		vehicle.rounds_to_fire = 0
	t = _add("firing", t)
	bombs = _step_falling(bombs, bomb_ends)
	rockets = _step_falling(rockets, rocket_ends)
	t = _add("falling", t)
	for k in vehicles.size():
		var vehicle: RefCounted = vehicles[k]
		if vehicle.shells_to_fire > 0 and not vehicle.wrecked:
			_fire_shell(k, vehicle)
		vehicle.shells_to_fire = 0
	t = _add("shells", t)
	for i in jets.size():
		var jet: RefCounted = jets[i]
		if not jet.dropped.is_empty():
			if not jet.crashed:
				for store in jet.dropped:
					_drop_from(i, jet, store[0], store[1])
			jet.dropped = []
		if not jet.rockets_to_fire.is_empty():
			if not jet.crashed:
				for shot in jet.rockets_to_fire:
					_fire_from_pod(i, jet, shot[0], shot[1])
			jet.rockets_to_fire = []
	t = _add("stores", t)
	_resupply()
	t = _add("resupply", t)
	tick += 1
