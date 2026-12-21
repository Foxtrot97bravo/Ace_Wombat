extends RefCounted
const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const Structures = preload("res://sim/world/structures.gd")
const WindField = preload("res://sim/air/wind_field.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const MissileType = preload("res://sim/bodies/missile_type.gd")
const GunType = preload("res://sim/bodies/gun_type.gd")
const Rounds = preload("res://sim/bodies/rounds.gd")
const Fuse = preload("res://sim/bodies/fuse.gd")
const Blast = preload("res://sim/bodies/blast.gd")
const Bomb = preload("res://sim/bodies/bomb.gd")
const BombType = preload("res://sim/bodies/bomb_type.gd")
const BombBlast = preload("res://sim/bodies/bomb_blast.gd")
const Rocket = preload("res://sim/bodies/rocket.gd")
const Truck = preload("res://sim/bodies/truck.gd")
const Vehicle = preload("res://sim/bodies/vehicle.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const DataFiles = preload("res://sim/data_files.gd")
const MISSILES_FILE: String = "res://data/missiles/missiles.json"
const GUNS_FILE: String = "res://data/guns/guns.json"
const STORES_FILE: String = "res://data/stores/stores.json"
const BOMB_BLASTS_FILE: String = "res://data/stores/blasts.json"
const ROCKETS_FILE: String = "res://data/stores/rockets.json"
const TRUCKS_FILE: String = "res://data/ground/trucks.json"
const VEHICLES_FILE: String = "res://data/ground/vehicles.json"
const GUNNERY_FILE: String = "res://data/ground/gunnery.json"
const COVER_FILE: String = "res://data/ground/cover.json"
const RESUPPLY_FILE: String = "res://data/ground/resupply.json"
const Resupply = preload("res://sim/world/resupply.gd")
const SHELLS_FILE: String = "res://data/ground/shells.json"
const SHELL_SPREAD_SALT: int = 1 << 29
var tick: int = 0
var jets: Array = []
var missiles: Array = []
var missile_types: Array = []
var missile_ends: Array = []
var next_missile_id: int = 1
var gun_types: Array = []
var rounds: RefCounted = Rounds.new()
var next_round_id: int = 1
var bombs: Array = []
var bomb_types: Array = []
var bomb_ends: Array = []
var next_bomb_id: int = 1
var rockets: Array = []
var rocket_types: Array = []
var rocket_ends: Array = []
var next_rocket_id: int = 1
var trucks: Array = []
var vehicles: Array = []
var vehicle_sides := PackedInt32Array()
var jet_sides := PackedInt32Array()
var terrain: RefCounted
var structures: RefCounted = Structures.new()
var wind: RefCounted = WindField.new()
var _flat_inputs := PackedFloat32Array()
var _jet_from := PackedVector3Array()
var _jet_from_orientation: Array = []
var _gun_catalog: Dictionary = {}
var _missile_catalog: Dictionary = {}
var _store_catalog: Dictionary = {}
var _bomb_blast_catalog: Dictionary = {}
var _rocket_catalog: Dictionary = {}
var _truck_catalog: Dictionary = {}
var _vehicle_catalog: Dictionary = {}
var _gunnery_catalog: Dictionary = {}
var _cover_numbers: Dictionary = {}
var _resupply_numbers: Dictionary = {}
var _shell_catalog: Dictionary = {}
var flares: Array = []
var chaff: Array = []
func _init() -> void:
	terrain = Terrain.new()
	terrain.make_flat(0.0)
func add_jet(jet: RefCounted) -> int:
	jets.append(jet)
	_flat_inputs.resize(input_width())
	_jet_from.resize(jets.size())
	_jet_from_orientation.resize(jets.size())
	if jet.base_missile != "":
		jet.missile_type = missile_type_index(jet.base_missile)
	if jet.gun != "":
		jet.gun_type = gun_type_index(jet.gun)
		jet.gun_rate = gun_types[jet.gun_type].rate
	for store_id in jet.store_types:
		bomb_type_index(store_id)
		if jet.store_types[store_id].rocket != "":
			rocket_type_index(jet.store_types[store_id].rocket)
	return jets.size() - 1
func missile_type_index(type_id: String) -> int:
	for i in missile_types.size():
		if missile_types[i].id == type_id:
			return i
	if _missile_catalog.is_empty():
		_missile_catalog = DataFiles.load_json(MISSILES_FILE)
	assert(_missile_catalog.has(type_id), "No missile '%s' in %s" % [type_id, MISSILES_FILE])
	missile_types.append(MissileType.new().configure(type_id, _missile_catalog[type_id]))
	return missile_types.size() - 1
func gun_type_index(type_id: String) -> int:
	for i in gun_types.size():
		if gun_types[i].id == type_id:
			return i
	if _gun_catalog.is_empty():
		_gun_catalog = DataFiles.load_json(GUNS_FILE)
	assert(_gun_catalog.has(type_id), "No gun '%s' in %s" % [type_id, GUNS_FILE])
	gun_types.append(GunType.new().configure(type_id, _gun_catalog[type_id]))
	return gun_types.size() - 1
func bomb_type_index(store_id: String) -> int:
	for i in bomb_types.size():
		if bomb_types[i].id == store_id:
			return i
	if _store_catalog.is_empty():
		_store_catalog = DataFiles.load_json(STORES_FILE)
		_bomb_blast_catalog = DataFiles.load_json(BOMB_BLASTS_FILE)
	assert(_store_catalog.has(store_id), "No store '%s' in %s" % [store_id, STORES_FILE])
	bomb_types.append(BombType.new().configure(store_id, _store_catalog[store_id], _bomb_blast_catalog.get(store_id, {})))
	return bomb_types.size() - 1
func rocket_type_index(rocket_id: String) -> int:
	for i in rocket_types.size():
		if rocket_types[i].id == rocket_id:
			return i
	if _rocket_catalog.is_empty():
		_rocket_catalog = DataFiles.load_json(ROCKETS_FILE)
	if _bomb_blast_catalog.is_empty():
		_bomb_blast_catalog = DataFiles.load_json(BOMB_BLASTS_FILE)
	assert(_rocket_catalog.has(rocket_id), "No rocket '%s' in %s" % [rocket_id, ROCKETS_FILE])
	var type: RefCounted = BombType.new().configure(rocket_id, _rocket_catalog[rocket_id], _bomb_blast_catalog.get(rocket_id, {}))
	type.body = Rocket
	rocket_types.append(type)
	return rocket_types.size() - 1
func add_truck(truck_id: String, x: float, z: float, heading: float) -> int:
	if _truck_catalog.is_empty():
		_truck_catalog = DataFiles.load_json(TRUCKS_FILE)
	assert(_truck_catalog.has(truck_id), "No truck '%s' in %s" % [truck_id, TRUCKS_FILE])
	var truck: RefCounted = Truck.new().configure(truck_id, _truck_catalog[truck_id])
	truck.park(Vector3(x, structures.surface_at(x, z, terrain)[0], z), heading)
	trucks.append(truck)
	return trucks.size() - 1
func add_vehicle(kind: String, x: float, z: float, heading: float, side: int = -1) -> int:
	if _vehicle_catalog.is_empty():
		_vehicle_catalog = DataFiles.load_json(VEHICLES_FILE)
	assert(_vehicle_catalog.has(kind), "No vehicle '%s' in %s" % [kind, VEHICLES_FILE])
	var vehicle: RefCounted = Vehicle.new().configure(kind, _vehicle_catalog[kind])
	vehicle.place(self, x, z, heading)
	if _cover_numbers.is_empty():
		_cover_numbers = DataFiles.load_json(COVER_FILE)
	vehicle.cover_numbers = _cover_numbers
	if _resupply_numbers.is_empty():
		_resupply_numbers = DataFiles.load_json(RESUPPLY_FILE)
	if _resupply_numbers.carriers.has(kind):
		vehicle.stock_shells = int(_resupply_numbers.carriers[kind].shells)
		vehicle.stock_rounds = int(_resupply_numbers.carriers[kind].rounds)
	if _gunnery_catalog.is_empty():
		_gunnery_catalog = DataFiles.load_json(GUNNERY_FILE)
	if _gunnery_catalog.has(kind):
		var gun: Dictionary = _gunnery_catalog[kind]
		vehicle.arm(gun, shell_type_index(gun.shell) if gun.has("shell") else vehicle_gun_type_index(kind, gun.rounds))
	vehicles.append(vehicle)
	vehicle_sides.append(side)
	_flat_inputs.resize(input_width())
	return vehicles.size() - 1
func shell_type_index(shell_id: String) -> int:
	for i in bomb_types.size():
		if bomb_types[i].id == shell_id:
			return i
	if _shell_catalog.is_empty():
		_shell_catalog = DataFiles.load_json(SHELLS_FILE)
	assert(_shell_catalog.has(shell_id), "No shell '%s' in %s" % [shell_id, SHELLS_FILE])
	var shell: Dictionary = _shell_catalog[shell_id]
	bomb_types.append(BombType.new().configure(shell_id, shell, shell.get("blast", {})))
	return bomb_types.size() - 1
func vehicle_gun_type_index(kind: String, numbers: Dictionary) -> int:
	var type_id: String = kind + " gun"
	for i in gun_types.size():
		if gun_types[i].id == type_id:
			return i
	gun_types.append(GunType.new().configure(type_id, numbers))
	return gun_types.size() - 1
func vehicle_input_offset(index: int) -> int:
	return jets.size() * SimInput.FIELDS + index * DriveInput.FIELDS
func drop_bomb(type_index: int, from_jet: int, at: Vector3, start_velocity: Vector3) -> RefCounted:
	var type: RefCounted = bomb_types[type_index]
	var bomb: RefCounted = (type.body if type.body != null else Bomb).new()
	bomb.drop(next_bomb_id, type, type_index, from_jet, at, start_velocity)
	next_bomb_id += 1
	bombs.append(bomb)
	return bomb
func fire_rocket(type_index: int, from_jet: int, at: Vector3, start_velocity: Vector3, pointing: Vector3) -> RefCounted:
	var type: RefCounted = rocket_types[type_index]
	var rocket: RefCounted = type.body.new()
	rocket.fire(next_rocket_id, type, type_index, from_jet, at, start_velocity, pointing)
	next_rocket_id += 1
	rockets.append(rocket)
	return rocket
func launch_missile(type_index: int, from_jet: int, at: Vector3, start_velocity: Vector3, line: Vector3) -> RefCounted:
	var type: RefCounted = missile_types[type_index]
	var missile: RefCounted = (type.body if type.body != null else Missile).new()
	missile.launch(next_missile_id, type, type_index, from_jet, at, start_velocity, line)
	next_missile_id += 1
	missiles.append(missile)
	return missile
func drop_flare(from_jet: int, heat: float = 1.8) -> void:
	if from_jet < 0 or from_jet >= jets.size():
		return
	var jet: RefCounted = jets[from_jet]
	var pos: Vector3 = jet.position + jet.orientation * Vector3(0.0, -1.5, 4.0)
	flares.append({"position": pos, "heat": heat, "ticks": 120 * 4, "from_jet": from_jet})
func drop_chaff(from_jet: int) -> void:
	if from_jet < 0 or from_jet >= jets.size():
		return
	var jet: RefCounted = jets[from_jet]
	var pos: Vector3 = jet.position + jet.orientation * Vector3(0.0, -1.0, 3.0)
	chaff.append({"position": pos, "ticks": 120 * 5, "from_jet": from_jet})
func input_width() -> int:
	return jets.size() * SimInput.FIELDS + vehicles.size() * DriveInput.FIELDS
func step(inputs: Array, drives: Array = []) -> PackedFloat32Array:
	for i in jets.size():
		var offset: int = i * SimInput.FIELDS
		if i < inputs.size() and inputs[i] != null:
			inputs[i].write_to(_flat_inputs, offset)
		else:
			for f in SimInput.FIELDS:
				_flat_inputs[offset + f] = 0.0
	for k in vehicles.size():
		var offset: int = vehicle_input_offset(k)
		if k < drives.size() and drives[k] != null:
			drives[k].write_to(_flat_inputs, offset)
		else:
			for f in DriveInput.FIELDS:
				_flat_inputs[offset + f] = 0.0
	step_flat(_flat_inputs)
	return _flat_inputs.duplicate()
func step_flat(flat: PackedFloat32Array) -> void:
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
	for i in jets.size():
		var jet: RefCounted = jets[i]
		_jet_from[i] = jet.position
		_jet_from_orientation[i] = jet.orientation
		if jet.crashed:
			continue
		var from: Vector3 = jet.position
		var from_orientation: Quaternion = jet.orientation
		jet.step(flat, i * SimInput.FIELDS, SimConstants.DT, self)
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
				var t: float = _first_hit(a, b, 0.0)
				if t >= 0.0 and (hit < 0.0 or t < hit):
					hit = t
			if hit < 0.0 and jet.gear_position >= 1.0 and jet.gear_collapsed(self):
				hit = 1.0
		if hit >= 0.0:
			jet.crash(from.lerp(jet.position, hit), from_orientation.slerp(jet.orientation, hit))
	for k in vehicles.size():
		vehicles[k].drive(flat, vehicle_input_offset(k), SimConstants.DT, self)
	_step_missiles()
	for i in jets.size():
		var jet: RefCounted = jets[i]
		if jet.launch_rail >= 0:
			if not jet.crashed:
				_launch_from(i, jet)
			jet.launch_rail = -1
		if jet.drop_store >= 0:
			if not jet.crashed:
				_drop_from(i, jet)
			jet.drop_store = -1
		if jet.fire_rocket >= 0:
			if not jet.crashed:
				_rocket_from(i, jet)
			jet.fire_rocket = -1
		if jet.flare_to_drop and not jet.crashed:
			drop_flare(i)
			jet.flare_to_drop = false
		if jet.chaff_to_drop and not jet.crashed:
			drop_chaff(i)
			jet.chaff_to_drop = false
	tick += 1
func _launch_from(jet_index: int, jet: RefCounted) -> void:
	var type: RefCounted = missile_types[jet.missile_type]
	var rail: Vector3 = jet.world_point(jet.rail_point)
	var line: Vector3 = jet.orientation * Vector3(0.0, 0.0, -1.0)
	var kick: Vector3 = line * type.ejection_speed
	launch_missile(jet.missile_type, jet_index, rail, jet.velocity + kick, line)
	for j in jets.size():
		if j != jet_index and not jets[j].crashed:
			jets[j].launch_warning = true
func _drop_from(jet_index: int, jet: RefCounted) -> void:
	var store: Dictionary = jet.stores[jet.drop_store]
	var type_index: int = bomb_type_index(store.id)
	var pylon: Vector3 = jet.world_point(store.point)
	drop_bomb(type_index, jet_index, pylon, jet.velocity)
	jet.stores.remove_at(jet.drop_store)
func _rocket_from(jet_index: int, jet: RefCounted) -> void:
	var store: Dictionary = jet.stores[jet.fire_rocket]
	var rocket_id: String = jet.store_types[store.id].rocket
	var type_index: int = rocket_type_index(rocket_id)
	var pylon: Vector3 = jet.world_point(store.point)
	var pointing: Vector3 = jet.orientation * Vector3(0.0, 0.0, -1.0)
	fire_rocket(type_index, jet_index, pylon, jet.velocity, pointing)
	jet.stores.remove_at(jet.fire_rocket)
func _step_missiles() -> void:
	var any_ended: bool = false
	for missile in missiles:
		var from: Vector3 = missile.position
		var from_velocity: Vector3 = missile.velocity
		var was_armed: bool = missile.armed
		missile.step(self)
		var solid_top: float = structures.surface_at(missile.position.x, missile.position.z, terrain)[0] + 2.0
		if missile.target >= 0 and not missile.lock_lost:
			var tgt: RefCounted = jets[missile.target]
			if not tgt.crashed:
				var dir: Vector3 = (tgt.position - missile.position).normalized()
				if missile.direction().dot(dir) < missile.type.seeker_cone_cos:
					missile.lock_lost = true
					missile.target = -1
		if missile.target >= 0 and missile.type.seeker == "radar" and not missile.lock_lost:
			var tgt: RefCounted = jets[missile.target]
			if not tgt.crashed:
				var chaff_broke: bool = false
				for c in chaff:
					if c.position.distance_to(tgt.position) < 250.0:
						chaff_broke = true
						break
				if chaff_broke:
					missile.lock_lost = true
					missile.target = -1
				elif tgt.angular_rate > 1.6:
					missile.lock_lost = true
					missile.target = -1
				else:
					var look: Vector3 = (tgt.position - missile.position).normalized()
					var aspect: float = abs(look.dot(tgt.orientation * Vector3(0.0, 0.0, -1.0)))
					if aspect < 0.25:
						var behind: Vector3 = tgt.position + look * 1200.0
						var ground_behind: float = structures.surface_at(behind.x, behind.z, terrain)[0]
						var ground_under: float = structures.surface_at(tgt.position.x, tgt.position.z, terrain)[0]
						if ground_behind > tgt.position.y - 150.0 or ground_under > tgt.position.y - 80.0:
							missile.lock_lost = true
							missile.target = -1
		if missile.target < 0 and not missile.lock_lost:
			var best: int = -1
			var best_score: float = -1.0
			var missile_dir: Vector3 = missile.direction()
			for j in jets.size():
				if j == missile.launcher or jets[j].crashed:
					continue
				var to: Vector3 = jets[j].position - missile.position
				var dist: float = to.length()
				var max_range: float = 12000.0
				if missile.type.seeker == "heat":
					max_range *= sight_through(missile.position, jets[j].position, tick)
				if dist < 80.0 or dist > max_range:
					continue
				var dir: Vector3 = to / dist
				if missile_dir.dot(dir) < missile.type.seeker_cone_cos:
					continue
				var score: float = 1000.0 / dist
				if missile.type.seeker == "heat":
					var heat: float = jets[j].heat()
					score *= heat
				if score > best_score:
					best_score = score
					best = j
			if missile.type.seeker == "heat":
				for f in flares:
					var to_f: Vector3 = f.position - missile.position
					var dist_f: float = to_f.length()
					var max_flare: float = 8000.0
					max_flare *= sight_through(missile.position, f.position, tick)
					if dist_f < 50.0 or dist_f > max_flare:
						continue
					var dir_f: Vector3 = to_f / dist_f
					if missile_dir.dot(dir_f) < missile.type.seeker_cone_cos:
						continue
					var jet_heat: float = 0.2
					if f.from_jet >= 0 and f.from_jet < jets.size():
						var fj: RefCounted = jets[f.from_jet]
						jet_heat = fj.heat()
					if f.heat <= jet_heat:
						continue
					var flare_score: float = (1000.0 / dist_f) * f.heat
					if flare_score > best_score:
						best_score = flare_score
						best = -3
			if missile.type.seeker == "heat":
				var sun_dir: Vector3 = Vector3(0.3, 0.7, 0.2).normalized()
				var sun_dot: float = missile_dir.dot(sun_dir)
				if sun_dot >= missile.type.seeker_cone_cos:
					var sun_heat: float = 1.2 + (sun_dot - 0.98) * 40.0
					var sun_score: float = sun_heat * 0.35
					if sun_score > best_score:
						best = -2
						best_score = sun_score
			if best >= 0:
				missile.target = best
			elif best == -2:
				missile.target = -2
			elif best == -3:
				missile.target = -3
		var end: Variant = _missile_end(missile, from, was_armed, solid_top)
		if end != null:
			end["from_velocity"] = from_velocity
			missile_ends.append(end)
			any_ended = true
	if any_ended:
		var flying: Array = []
		var ended: Dictionary = {}
		for end in missile_ends:
			ended[end.missile] = true
		for missile in missiles:
			if not ended.has(missile):
				flying.append(missile)
		missiles = flying
func _missile_end(missile: RefCounted, from: Vector3, was_armed: bool, solid_top: float) -> Variant:
	var to: Vector3 = missile.position
	var crash_at: float = -1.0
	if minf(from.y, to.y) <= solid_top:
		crash_at = _first_hit(from, to, 0.0)
	var fuse: Dictionary = _fuse_decision(missile, from, to, was_armed)
	var fuse_at: float = fuse.get("at", -1.0)
	if crash_at >= 0.0 and (fuse_at < 0.0 or crash_at <= fuse_at):
		return _ended(missile, Missile.End.CRASH, from.lerp(to, crash_at), crash_at, -1, 0.0)
	if fuse_at >= 0.0:
		var how: int = Missile.End.HIT if fuse.dud else Missile.End.FUSE
		var end: Dictionary = _ended(missile, how, from.lerp(to, fuse_at), fuse_at, fuse.jet, fuse.miss)
		end["part"] = fuse.part
		end["damage"] = _blast(missile, end, fuse.dud)
		return end
	if missile.out_of_energy():
		return _ended(missile, Missile.End.OUT_OF_ENERGY, to, 1.0, -1, 0.0)
	return null
func _fuse_decision(missile: RefCounted, from: Vector3, to: Vector3, was_armed: bool) -> Dictionary:
	var best: Dictionary = {}
	for j in jets.size():
		if j == missile.launcher or jets[j].crashed:
			continue
		var jet: RefCounted = jets[j]
		var hit: Dictionary = jet.hitboxes.struck(from, to, jet.position, jet.orientation)
		if not hit.is_empty():
			var at: float = hit.t
			if best.is_empty() or at < best.at:
				best = {"at": at, "jet": j, "miss": 0.0, "part": hit.part, "dud": not was_armed}
			continue
		if not was_armed:
			continue
		var fuse: Dictionary = Fuse.decision(from, to, missile.velocity, jet.position, jet.orientation, jet.hitboxes, missile.type.fuse_outer)
		if not fuse.is_empty():
			var at: float = fuse.t
			if best.is_empty() or at < best.at:
				best = {"at": at, "jet": j, "miss": fuse.miss, "part": fuse.part, "dud": false}
	return best
func _blast(missile: RefCounted, end: Dictionary, dud: bool) -> Dictionary:
	if dud:
		return {}
	var damage: Dictionary = {}
	var jet: RefCounted = jets[end.jet]
	var miss: float = end.miss
	var outer: float = missile.type.fuse_outer
	if miss < 1.0:
		damage["center"] = 90.0
	elif miss < 3.0:
		damage["center"] = 40.0
		damage["engine"] = 20.0
	elif miss < outer:
		damage["center"] = 8.0
		damage["left_wing"] = 4.0
		damage["right_wing"] = 4.0
	return damage
func _ended(missile: RefCounted, how: int, at: Vector3, t: float, jet: int, miss: float) -> Dictionary:
	return {
		"missile": missile,
		"how": how,
		"at": at,
		"t": t,
		"jet": jet,
		"miss": miss,
	}
func sight_through(a: Vector3, b: Vector3, at_tick: int) -> float:
	return wind.sight(a, b, at_tick)
func _first_hit(p0: Vector3, p1: Vector3, clearance: float) -> float:
	var t: float = terrain.first_hit(p0, p1, clearance)
	var h: float = structures.first_hit(p0, p1, clearance)
	if h >= 0.0 and (t < 0.0 or h < t):
		return h
	return t
func snapshot() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.append(float(tick))
	for jet in jets:
		jet.write_state(out)
	out.append(float(next_missile_id))
	out.append(float(missiles.size()))
	for missile in missiles:
		missile.write_state(out)
	out.append(float(next_round_id))
	out.append_array(rounds.write_state())
	out.append(float(flares.size()))
	for f in flares:
		out.append(f.position.x)
		out.append(f.position.y)
		out.append(f.position.z)
		out.append(f.heat)
		out.append(float(f.ticks))
		out.append(float(f.from_jet))
	out.append(float(chaff.size()))
	for c in chaff:
		out.append(c.position.x)
		out.append(c.position.y)
		out.append(c.position.z)
		out.append(float(c.ticks))
		out.append(float(c.from_jet))
	out.append(float(next_bomb_id))
	out.append(float(bombs.size()))
	for bomb in bombs:
		bomb.write_state(out)
	out.append(float(next_rocket_id))
	out.append(float(rockets.size()))
	for rocket in rockets:
		rocket.write_state(out)
	out.append(float(trucks.size()))
	for truck in trucks:
		truck.write_state(out)
	out.append(float(vehicles.size()))
	for vehicle in vehicles:
		vehicle.write_state(out)
	return out
func restore(state: PackedFloat64Array) -> void:
	var i: int = 0
	tick = int(state[i])
	i += 1
	for jet in jets:
		i = jet.read_state(state, i)
	next_missile_id = int(state[i])
	i += 1
	var missile_count: int = int(state[i])
	i += 1
	missiles.clear()
	for _m in missile_count:
		var missile: RefCounted = Missile.new()
		i = missile.read_state(state, i, missile_types)
		missiles.append(missile)
	next_round_id = int(state[i])
	i += 1
	i = rounds.read_state(state, i)
	var flare_count: int = int(state[i])
	i += 1
	flares.clear()
	for _f in flare_count:
		var pos := Vector3(state[i], state[i+1], state[i+2])
		i += 3
		var heat: float = state[i]
		i += 1
		var ticks: int = int(state[i])
		i += 1
		var from_jet: int = int(state[i])
		i += 1
		flares.append({"position": pos, "heat": heat, "ticks": ticks, "from_jet": from_jet})
	var chaff_count: int = int(state[i])
	i += 1
	chaff.clear()
	for _c in chaff_count:
		var pos := Vector3(state[i], state[i+1], state[i+2])
		i += 3
		var ticks: int = int(state[i])
		i += 1
		var from_jet: int = int(state[i])
		i += 1
		chaff.append({"position": pos, "ticks": ticks, "from_jet": from_jet})
	next_bomb_id = int(state[i])
	i += 1
	var bomb_count: int = int(state[i])
	i += 1
	bombs.clear()
	for _b in bomb_count:
		var bomb: RefCounted = Bomb.new()
		i = bomb.read_state(state, i, bomb_types)
		bombs.append(bomb)
	next_rocket_id = int(state[i])
	i += 1
	var rocket_count: int = int(state[i])
	i += 1
	rockets.clear()
	for _r in rocket_count:
		var rocket: RefCounted = Rocket.new()
		i = rocket.read_state(state, i, rocket_types)
		rockets.append(rocket)
	var truck_count: int = int(state[i])
	i += 1
	trucks.clear()
	for _t in truck_count:
		var truck: RefCounted = Truck.new()
		i = truck.read_state(state, i)
		trucks.append(truck)
	var vehicle_count: int = int(state[i])
	i += 1
	vehicles.clear()
	for _v in vehicle_count:
		var vehicle: RefCounted = Vehicle.new()
		i = vehicle.read_state(state, i)
		vehicles.append(vehicle)
