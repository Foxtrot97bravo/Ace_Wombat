## The simulation world: every body, stepped on one fixed 120 Hz tick.
## No rendering, no frame rate and no input devices live here.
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
const SHIPS_FILE: String = "res://data/naval/ships.json"
const Ship = preload("res://sim/bodies/ship.gd")
const SITES_FILE: String = "res://data/ground/sites.json"
const Site = preload("res://sim/bodies/site.gd")
const SQUADS_FILE: String = "res://data/ground/squads.json"
const Squad = preload("res://sim/bodies/squad.gd")
## A squad's shells carry a launcher number at or below this (squad_launcher),
## clear of every vehicle's.
const SQUAD_LAUNCHERS: int = -1000002
## Shells' spread is drawn from their id with this added, so no shell spreads
## like the round or rocket with the same id.
const SHELL_SPREAD_SALT: int = 1 << 29

var tick: int = 0
var jets: Array = []
## The flight feel every jet that joins gets (a data/feel file's numbers, see
## the jet's apply_feel). Empty, the jets fly as their airframes say.
var flight_feel: Dictionary = {}
## Missiles in flight, in the order they were fired.
var missiles: Array = []
## Missile types, in the order jets brought them into the world. A missile's
## state names its type by its place in this list.
var missile_types: Array = []
## How each missile that ended in the last tick ended: one Dictionary each,
## with the missile as it was when it ended.
var missile_ends: Array = []
var next_missile_id: int = 1
## Gun profiles, in the order jets brought them into the world.
var gun_types: Array = []
## Gun rounds in flight. rounds.ends says how each that ended last tick ended.
var rounds: RefCounted = Rounds.new()
var next_round_id: int = 1
## Bombs falling, in the order they were dropped.
var bombs: Array = []
## Bomb types, in the order their stores were first dropped. A bomb's state
## names its type by its place in this list.
var bomb_types: Array = []
## How each bomb that ended in the last tick ended: one Dictionary each, with
## the bomb as it was when it ended.
var bomb_ends: Array = []
var next_bomb_id: int = 1
## Rockets in flight, in the order they were fired; their types, in the
## order first loaded (a rocket's state names its type by its place in this
## list); and how each that ended in the last tick ended, as bombs do.
var rockets: Array = []
var rocket_types: Array = []
var rocket_ends: Array = []
var next_rocket_id: int = 1
## Truck drones: ground targets, in the order they were parked.
var trucks: Array = []
## Ground vehicles that drive (vehicle.gd), in the order they were added.
## Each drives on its own DriveInput, packed after every jet's SimInput.
var vehicles: Array = []
## Each vehicle's side (0 the land side, 1 the sea side), or -1 for none; and
## each jet's, set by the mission. Sights tell friend from foe by these.
var vehicle_sides := PackedInt32Array()
var jet_sides := PackedInt32Array()
## Infantry squads (squad.gd), in the order they were added, each on its own
## DriveInput, packed after every vehicle's; and each one's side.
var squads: Array = []
var squad_sides := PackedInt32Array()
## Solid ground: flat at sea level until a map's terrain is loaded.
var terrain: RefCounted
## Runways and the carrier: none until a map's structures are loaded.
var structures: RefCounted = Structures.new()
## Wind by altitude: calm until a map's weather is loaded.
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
var _squad_catalog: Dictionary = {}
var _gunnery_catalog: Dictionary = {}
var _cover_numbers: Dictionary = {}
var _resupply_numbers: Dictionary = {}
var _shell_catalog: Dictionary = {}
var _ship_catalog: Dictionary = {}
var _site_catalog: Dictionary = {}
## Active flares: each is {position: Vector3, heat: float, ticks: int, from_jet: int}.
## True Star: flares only beat a heat lock when hotter than the tailpipe.
var flares: Array = []
## Active chaff: each is {position: Vector3, ticks: int, from_jet: int}.
## True Star: chaff breaks a radar lock.
var chaff: Array = []


func _init() -> void:
	terrain = Terrain.new()
	terrain.make_flat(0.0)


func add_jet(jet: RefCounted) -> int:
	if not flight_feel.is_empty():
		jet.apply_feel(flight_feel)
	jets.append(jet)
	_flat_inputs.resize(input_width())
	_jet_from.resize(jets.size())
	_jet_from_orientation.resize(jets.size())
	if jet.base_missile != "":
		jet.missile_type = missile_type_index(jet.base_missile)
	if jet.gun != "":
		jet.gun_type = gun_type_index(jet.gun)
		jet.gun_rate = gun_types[jet.gun_type].rate
	# Every store the jet can carry, so worlds with the same jets list the
	# same bomb types in the same order, and one's state restores in another.
	for store_id in jet.store_types:
		bomb_type_index(store_id)
		if jet.store_types[store_id].rocket != "":
			rocket_type_index(jet.store_types[store_id].rocket)
	return jets.size() - 1


## The place of a missile type in missile_types, loading it from the missile
## data the first time a jet brings it.
func missile_type_index(type_id: String) -> int:
	for i in missile_types.size():
		if missile_types[i].id == type_id:
			return i
	if _missile_catalog.is_empty():
		_missile_catalog = DataFiles.load_json(MISSILES_FILE)
	assert(_missile_catalog.has(type_id), "No missile '%s' in %s" % [type_id, MISSILES_FILE])
	missile_types.append(MissileType.new().configure(type_id, _missile_catalog[type_id]))
	return missile_types.size() - 1


## The place of a gun profile in gun_types, loading it from the gun data the
## first time a jet brings it.
func gun_type_index(type_id: String) -> int:
	for i in gun_types.size():
		if gun_types[i].id == type_id:
			return i
	if _gun_catalog.is_empty():
		_gun_catalog = DataFiles.load_json(GUNS_FILE)
	assert(_gun_catalog.has(type_id), "No gun '%s' in %s" % [type_id, GUNS_FILE])
	gun_types.append(GunType.new().configure(type_id, _gun_catalog[type_id]))
	return gun_types.size() - 1


## The place of a bomb type in bomb_types, loading it from the store and
## blast data the first time one is dropped.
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


## The place of a rocket type in rocket_types, loading it from the rocket and
## blast data the first time.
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


## Parks a truck drone of a kind (res://data/ground/trucks.json) with its
## base on the ground, or a deck, at x, z, facing a heading (radians from
## north, clockwise). Returns its index in trucks.
func add_truck(truck_id: String, x: float, z: float, heading: float) -> int:
	if _truck_catalog.is_empty():
		_truck_catalog = DataFiles.load_json(TRUCKS_FILE)
	assert(_truck_catalog.has(truck_id), "No truck '%s' in %s" % [truck_id, TRUCKS_FILE])
	var truck: RefCounted = Truck.new().configure(truck_id, _truck_catalog[truck_id])
	truck.park(Vector3(x, structures.surface_at(x, z, terrain)[0], z), heading)
	trucks.append(truck)
	return trucks.size() - 1


## Adds a ground vehicle of a kind (res://data/ground/vehicles.json), parked
## still on the ground at (x, z), facing a heading (radians from north,
## clockwise), on a side (or -1 for none). It drives on the DriveInput at
## vehicle_input_offset(index). Returns its index in vehicles.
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


## Adds an infantry squad of a kind (res://data/ground/squads.json) on foot
## at a point, facing a heading, on a side. A kind with an anti-tank weapon
## (gunnery.json) carries it, as a vehicle carries its gun. Returns its place
## in squads.
func add_squad(kind: String, x: float, z: float, heading: float, side: int = -1) -> int:
	if _squad_catalog.is_empty():
		_squad_catalog = DataFiles.load_json(SQUADS_FILE)
	assert(_squad_catalog.has(kind), "No squad '%s' in %s" % [kind, SQUADS_FILE])
	var squad: RefCounted = Squad.new().configure(kind, _squad_catalog[kind], _squad_catalog)
	squad.side = side
	squad.place(self, x, z, heading)
	if _gunnery_catalog.is_empty():
		_gunnery_catalog = DataFiles.load_json(GUNNERY_FILE)
	if _gunnery_catalog.has(kind):
		var gun: Dictionary = _gunnery_catalog[kind]
		squad.arm(gun, shell_type_index(gun.shell))
	squads.append(squad)
	squad_sides.append(side)
	_flat_inputs.resize(input_width())
	return squads.size() - 1


## Puts squad k on a vehicle (its place in vehicles), at a seat in the
## vehicle's own axes from its base: it rides there until it gets off.
func squad_ride(k: int, vehicle_index: int, seat: Vector3) -> void:
	squads[k].ride(self, vehicle_index, seat)


## Adds a ship of a kind (res://data/naval/ships.json) on the water at a point,
## facing a heading, on a side. A ship is a vehicle that sails (ship.gd): it's
## in vehicles, takes its controls as they do, and is struck, seen and hit as
## they are. A kind with a gun has it, as a ground vehicle does. Returns its
## place in vehicles.
func add_ship(kind: String, x: float, z: float, heading: float, side: int = -1) -> int:
	if _ship_catalog.is_empty():
		_ship_catalog = DataFiles.load_json(SHIPS_FILE)
	assert(_ship_catalog.has(kind), "No ship '%s' in %s" % [kind, SHIPS_FILE])
	var ship: RefCounted = Ship.new().configure(kind, _ship_catalog[kind])
	ship.place(self, x, z, heading)
	if _ship_catalog[kind].has("gun"):
		var gun: Dictionary = _ship_catalog[kind].gun
		ship.arm(gun, shell_type_index(gun.shell) if gun.has("shell") else vehicle_gun_type_index(kind, gun.rounds))
	vehicles.append(ship)
	vehicle_sides.append(side)
	_flat_inputs.resize(input_width())
	return vehicles.size() - 1


## Builds a site of a kind (res://data/ground/sites.json) where the ground is
## at a point, facing a heading, on a side. A site is a vehicle that never
## moves (site.gd): it's in vehicles, takes its controls as they do, and is
## struck, seen and hit as they are. A kind with a gun has it, as a ground
## vehicle does. Returns its place in vehicles.
func add_site(kind: String, x: float, z: float, heading: float, side: int = -1) -> int:
	if _site_catalog.is_empty():
		_site_catalog = DataFiles.load_json(SITES_FILE)
	assert(_site_catalog.has(kind), "No site '%s' in %s" % [kind, SITES_FILE])
	var site: RefCounted = Site.new().configure(kind, _site_catalog[kind])
	site.place(self, x, z, heading)
	if _site_catalog[kind].has("gun"):
		var gun: Dictionary = _site_catalog[kind].gun
		site.arm(gun, shell_type_index(gun.shell) if gun.has("shell") else vehicle_gun_type_index(kind, gun.rounds))
	vehicles.append(site)
	vehicle_sides.append(side)
	_flat_inputs.resize(input_width())
	return vehicles.size() - 1


## The place of a shell type in bomb_types (shells fly as bombs), loading it
## from the shell data the first time a vehicle brings it.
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


## The place of a vehicle's gun in gun_types (its rounds fly as the jets'
## do), from its gunnery numbers.
func vehicle_gun_type_index(kind: String, numbers: Dictionary) -> int:
	var type_id: String = kind + " gun"
	for i in gun_types.size():
		if gun_types[i].id == type_id:
			return i
	gun_types.append(GunType.new().configure(type_id, numbers))
	return gun_types.size() - 1


## Where a vehicle's DriveInput starts in the packed inputs.
func vehicle_input_offset(index: int) -> int:
	return jets.size() * SimInput.FIELDS + index * DriveInput.FIELDS


## Where a squad's DriveInput starts in the packed inputs: after every
## vehicle's.
func squad_input_offset(index: int) -> int:
	return jets.size() * SimInput.FIELDS + (vehicles.size() + index) * DriveInput.FIELDS


## Lets a bomb fall. Jets drop theirs through the store button; this is where
## every bomb enters the world.
func drop_bomb(type_index: int, from_jet: int, at: Vector3, start_velocity: Vector3) -> RefCounted:
	var type: RefCounted = bomb_types[type_index]
	var bomb: RefCounted = (type.body if type.body != null else Bomb).new()
	bomb.drop(next_bomb_id, type, type_index, from_jet, at, start_velocity)
	next_bomb_id += 1
	bombs.append(bomb)
	return bomb


## Fires a rocket. Jets fire theirs through the rocket button; this is where
## every rocket enters the world.
func fire_rocket(type_index: int, from_jet: int, at: Vector3, start_velocity: Vector3, pointing: Vector3) -> RefCounted:
	var type: RefCounted = rocket_types[type_index]
	var rocket: RefCounted = type.body.new()
	rocket.fire(next_rocket_id, type, type_index, from_jet, at, start_velocity, pointing)
	next_rocket_id += 1
	rockets.append(rocket)
	return rocket


## Puts a missile in flight. Jets fire through their missile button; this is
## where every missile enters the world.
func launch_missile(type_index: int, from_jet: int, at: Vector3, start_velocity: Vector3, line: Vector3) -> RefCounted:
	var type: RefCounted = missile_types[type_index]
	var missile: RefCounted = (type.body if type.body != null else Missile).new()
	missile.launch(next_missile_id, type, type_index, from_jet, at, start_velocity, line)
	next_missile_id += 1
	missiles.append(missile)
	return missile


## A flare's heat when it leaves the jet. Hotter than an idle or military
## tailpipe, cooler than full afterburner, so chopping the throttle matters.
const FLARE_HEAT: float = 1.15
## How long a flare burns, in ticks. It cools as it burns.
const FLARE_TICKS: int = 120 * 3
## A radar lock breaks when the target pulls at least this many G.
const HARD_TURN_G: float = 6.5
## Side-on enough to notch: the target's velocity this far off the missile's look.
## About 7 of 10 notch attempts land inside this, and the rest are too nose-on.
const NOTCH_ASPECT: float = 0.55
## How far past the target the radar looks for terrain, m.
const NOTCH_BEHIND_M: float = 1800.0
## Heat-seeker and radar range in clear air, m.
const SEEKER_RANGE_M: float = 12000.0


## Drop a flare from a jet. It starts hotter than a chopped tailpipe and cools
## as it burns, so it only holds a seeker while it stays hotter.
func drop_flare(from_jet: int, heat: float = FLARE_HEAT) -> void:
	if from_jet < 0 or from_jet >= jets.size():
		return
	var jet: RefCounted = jets[from_jet]
	var pos: Vector3 = jet.position + jet.orientation * Vector3(0.0, -1.5, 4.0)
	# The flare is left behind. It keeps only its ejection, aft and down, not
	# the jet's speed, so the jet flies off it and a seeker that takes it misses.
	var drift: Vector3 = jet.orientation * Vector3(0.0, -8.0, 25.0)
	flares.append({"position": pos, "velocity": drift, "heat": heat, "start_heat": heat,
			"ticks": FLARE_TICKS, "life": FLARE_TICKS, "from_jet": from_jet})


## Drop chaff from a jet. Breaks radar locks when near the target.
func drop_chaff(from_jet: int) -> void:
	if from_jet < 0 or from_jet >= jets.size():
		return
	var jet: RefCounted = jets[from_jet]
	var pos: Vector3 = jet.position + jet.orientation * Vector3(0.0, -1.0, 3.0)
	chaff.append({"position": pos, "ticks": 120 * 5, "from_jet": from_jet})


func input_width() -> int:
	return jets.size() * SimInput.FIELDS + (vehicles.size() + squads.size()) * DriveInput.FIELDS


## Steps one tick from live inputs: an Array with one SimInput per jet, one
## DriveInput per vehicle, and one per squad. Inputs are packed to 32-bit
## floats first, so a live flight and its replay match exactly. Returns the
## packed inputs that were applied.
func step(inputs: Array, drives: Array = [], squad_drives: Array = []) -> PackedFloat32Array:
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
	for k in squads.size():
		var offset: int = squad_input_offset(k)
		if k < squad_drives.size() and squad_drives[k] != null:
			squad_drives[k].write_to(_flat_inputs, offset)
		else:
			for f in DriveInput.FIELDS:
				_flat_inputs[offset + f] = 0.0
	step_flat(_flat_inputs)
	return _flat_inputs.duplicate()


## Steps one tick from packed inputs. Every replay and rewind uses this path.
## Every moving body checks the whole path it moved this tick against the
## terrain and the structures, so nothing skips through them at any speed.
func step_flat(flat: PackedFloat32Array) -> void:
	missile_ends.clear()
	bomb_ends.clear()
	rocket_ends.clear()
	# Age flares and chaff.
	var still_flares: Array = []
	for f in flares:
		f.ticks -= 1
		if f.ticks > 0:
			f.heat = float(f.start_heat) * float(f.ticks) / float(f.life)
			f.velocity.y -= SimConstants.GRAVITY * SimConstants.DT
			f.position += f.velocity * SimConstants.DT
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
			# Near the ground, the nose, tail and wingtips sweep too, wherever
			# they're close enough to the ground below to reach it this tick:
			# the jet hits with whichever part gets there first.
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
	# Squads after the vehicles, so their riders sit where the vehicles ended
	# the tick.
	for k in squads.size():
		squads[k].drive(flat, squad_input_offset(k), SimConstants.DT, self)
	_step_missiles()
	# Missiles fired this tick leave the rail where their jets ended the tick,
	# and fly from the next.
	for i in jets.size():
		var jet: RefCounted = jets[i]
		if jet.launch_rail >= 0:
			if not jet.crashed:
				_launch_from(i, jet)
			jet.launch_rail = -1
		# Flares and chaff dropped this tick, likewise.
		if jet.flare_to_drop and not jet.crashed:
			drop_flare(i)
		if jet.chaff_to_drop and not jet.crashed:
			drop_chaff(i)
		jet.flare_to_drop = false
		jet.chaff_to_drop = false
	rounds.step(self, _jet_from, _jet_from_orientation)
	# Rounds fired this tick leave the gun ports where their jets ended the
	# tick, and fly from the next; the vehicles' leave their muzzles likewise.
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
	bombs = _step_falling(bombs, bomb_ends)
	rockets = _step_falling(rockets, rocket_ends)
	# Bursts on the ground leave craters, which the vehicles drive through
	# from the next tick.
	structures.craters.leave(self, bomb_ends)
	structures.craters.leave(self, rocket_ends)
	# Shells fired this tick leave their muzzles where their vehicles ended
	# the tick, and fly from the next.
	for k in vehicles.size():
		var vehicle: RefCounted = vehicles[k]
		if vehicle.shells_to_fire > 0 and not vehicle.wrecked:
			_fire_shell(k, vehicle)
		vehicle.shells_to_fire = 0
	for k in squads.size():
		var squad: RefCounted = squads[k]
		if squad.shells_to_fire > 0 and not squad.wrecked:
			_fire_shell(-1, squad, squad_launcher(k))
		squad.shells_to_fire = 0
	# Smoke grenades thrown this tick burst where their vehicles' turrets
	# point, and their screens hide what's behind them from the next tick.
	for k in vehicles.size():
		var vehicle: RefCounted = vehicles[k]
		if vehicle.smoke_to_throw:
			if not vehicle.wrecked:
				wind.smoke.throw_screen(self, vehicle.position, vehicle.gun_line(), tick)
			vehicle.smoke_to_throw = false
	# Stores let go this tick leave their pylons where their jets ended the
	# tick, and fall from the next.
	for i in jets.size():
		var jet: RefCounted = jets[i]
		if not jet.dropped.is_empty():
			if not jet.crashed:
				for store in jet.dropped:
					_drop_from(i, jet, store[0], store[1])
			jet.dropped = []
		# Rockets fired this tick, likewise.
		if not jet.rockets_to_fire.is_empty():
			if not jet.crashed:
				for shot in jet.rockets_to_fire:
					_fire_from_pod(i, jet, shot[0], shot[1])
			jet.rockets_to_fire = []
	_resupply()
	# Crews whose vehicles were worn down past their bail line this tick get
	# out onto the ground beside them.
	for k in vehicles.size():
		if vehicles[k].get("bail_pending"):
			_bail_out(k)
	# What was wrecked or crashed this tick catches fire, and its smoke hangs
	# in the air from the next; a new wreck is in the way from the next.
	if wind.smoke.catch_fires(self):
		structures.wrecks.gather(vehicles)
	tick += 1


## Vehicle k's crew bails out: a squad of the crew kind, as many men as its
## crew, on the ground beside it on its left, clear of any riders getting off
## on its right (where it stands, if that's the sea), facing its way, on its
## side. Returns the squad's place in squads.
func _bail_out(k: int) -> int:
	var vehicle: RefCounted = vehicles[k]
	vehicle.bail_pending = false
	var right := Vector3(cos(vehicle.heading), 0.0, sin(vehicle.heading))
	var at: Vector3 = vehicle.position - right * (vehicle.half.x + Squad.OFF_SIDE_M)
	if structures.surface_at(at.x, at.z, terrain)[1] == "sea":
		at = vehicle.position
	var s: int = add_squad("crew", at.x, at.z, vehicle.heading, vehicle_sides[k])
	var crew: RefCounted = squads[s]
	crew.men = vehicle.crew
	crew.men_full = vehicle.crew
	crew.crew_of = vehicle
	return s


## The launcher number a vehicle's shells carry, and its rounds' shooter
## number: negative, so no jet's index matches it.
static func vehicle_launcher(index: int) -> int:
	return -2 - index


## The launcher number a squad's shells carry: at or below SQUAD_LAUNCHERS,
## so no jet's or vehicle's matches it.
static func squad_launcher(index: int) -> int:
	return SQUAD_LAUNCHERS - index


## A shell out of a vehicle's gun, or a squad's weapon (`launcher` given):
## from its muzzle, along the gun line turned by the gun's spread, at its
## muzzle velocity plus the vehicle's or the squad's own.
func _fire_shell(index: int, vehicle: RefCounted, launcher: int = 0) -> void:
	var off: Vector2 = GunType.spread(next_bomb_id + SHELL_SPREAD_SALT, float(vehicle.gun.dispersion_mrad) * 0.001)
	var line: Vector3 = _turned(vehicle.gun_line(), off)
	drop_bomb(vehicle.shell_type, vehicle_launcher(index) if launcher == 0 else launcher, vehicle.muzzle(),
			vehicle.velocity() + line * float(vehicle.gun.muzzle_m_s))


## A round out of a vehicle's gun: from its muzzle, a barrel's width to the
## side for each barrel in turn, spread as the gun spreads.
func _fire_vehicle_round(index: int, vehicle: RefCounted) -> void:
	var type: RefCounted = gun_types[vehicle.gun_type]
	var line: Vector3 = vehicle.gun_line()
	var side: Vector3 = line.cross(Vector3.UP).normalized() if absf(line.y) < 0.999 else Vector3.RIGHT
	var at: Vector3 = vehicle.muzzle()
	if type.barrels > 1:
		at += side * (0.4 if vehicle.rounds_fired % type.barrels == 0 else -0.4)
	var off: Vector2 = GunType.spread(next_round_id, type.dispersion)
	rounds.add(next_round_id, vehicle_launcher(index), vehicle.gun_type, at, vehicle.velocity() + _turned(line, off) * type.muzzle_velocity)
	next_round_id += 1
	vehicle.rounds_fired += 1


## A direction turned by a spread: `off.x` radians to its right, `off.y` up.
static func _turned(way: Vector3, off: Vector2) -> Vector3:
	var right: Vector3 = way.cross(Vector3.UP).normalized() if absf(way.y) < 0.999 else Vector3.RIGHT
	var up: Vector3 = right.cross(way).normalized()
	return (way + right * off.x + up * off.y).normalized()


## A round out of a jet's gun: from its next port, with the jet's velocity
## there (its spin included) plus the gun's muzzle velocity along the gun
## line, spread as the gun spreads.
func _fire_round(index: int, jet: RefCounted) -> void:
	var type: RefCounted = gun_types[jet.gun_type]
	var port: Vector3 = Vector3(0.0, 0.0, -jet.chord)
	if not jet.gun_ports.is_empty():
		port = jet.gun_ports[jet.rounds_fired % mini(type.barrels, jet.gun_ports.size())]
	var spin: Vector3 = jet.orientation * jet.angular_velocity.cross(port - jet.center_of_mass)
	var off: Vector2 = GunType.spread(next_round_id, type.dispersion)
	var line: Vector3 = jet.orientation * Vector3(off.x, off.y, -1.0).normalized()
	rounds.add(next_round_id, index, jet.gun_type, jet.world_point(port), jet.velocity + spin + line * type.muzzle_velocity)
	next_round_id += 1
	jet.rounds_fired += 1


func _step_missiles() -> void:
	var any_ended: bool = false
	var solid_top: float = maxf(terrain.max_height, structures.top())
	for jet in jets:
		jet.lock_warning = false
		jet.launch_warning = false
	for missile in missiles:
		var from: Vector3 = missile.position
		var from_velocity: Vector3 = missile.velocity
		var was_armed: bool = missile.armed
		missile.step(self)
		_update_seeker(missile)
		if missile.target >= 0 and not missile.lock_lost and missile.target < jets.size():
			var warned: RefCounted = jets[missile.target]
			# Radar locks warn at once. A heat-seeker stays silent unless the
			# jet carries a missile approach warning part.
			if _warns(missile, warned):
				warned.lock_warning = true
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


## How a missile's flight ended this tick, if it did: the whole path it moved
## is checked against the ground, the structures and every jet, and the first
## thing it reaches ends it.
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


## The missile against every jet's hitboxes this tick: the first jet it
## strikes, or the first jet its armed proximity fuse goes off on. A strike sets
## off an armed warhead; unarmed, the missile is a dud. The fuse, armed since
## before this tick, goes off at the closest point of the pass, if that's
## inside the outer edge and the jet is inside its forward cone (fuse.gd):
## never before that point, never after it, and never on a jet it has flown
## past. A jet it is still closing on at the end of the tick is watched, so a
## closest point right on the turn of the tick is caught next tick.
## Returns {} or {"at": fraction of the tick, "jet", "miss": metres from the
## jet's hitboxes, "part": the nearest part, "dud": an unarmed strike}.
func _fuse_decision(missile: RefCounted, from: Vector3, to: Vector3, was_armed: bool) -> Dictionary:
	var best: Dictionary = {}
	var watch: int = 0
	var edge: float = missile.type.fuse_radius
	for j in jets.size():
		var jet: RefCounted = jets[j]
		if j == missile.launcher or jet.crashed:
			continue
		var near_pass: Dictionary = Fuse.pass_on(jet, from, to, _jet_from[j], _jet_from_orientation[j], edge,
			was_armed and missile.watching(j), missile.direction(), missile.type.fuse_cone_cos)
		if near_pass.is_empty():
			continue
		var event: Dictionary = {}
		if was_armed and near_pass.burst >= 0.0:
			event = {"at": near_pass.burst, "jet": j, "miss": near_pass.miss, "part": near_pass.part, "dud": false}
		if near_pass.contact >= 0.0 and (event.is_empty() or near_pass.contact < event.at):
			event = {"at": near_pass.contact, "jet": j, "miss": 0.0, "part": near_pass.contact_part, "dud": not was_armed}
		if was_armed and near_pass.watch and j < Missile.WATCH_LIMIT:
			watch |= 1 << j
		if not event.is_empty() and (best.is_empty() or event.at < best.at):
			best = event
	missile.fuse_watch = watch
	return best


## A burst's damage (blast.gd): {jet index: damage per part}. Tests swap in
## controls here.
func _blast(missile: RefCounted, end: Dictionary, dud: bool) -> Dictionary:
	return Blast.burst(self, missile, end, _jet_from, _jet_from_orientation, dud)


## `share`: how far through the tick it ended, 0 to 1.
func _ended(missile: RefCounted, how: int, at: Vector3, share: float, jet: int, miss: float) -> Dictionary:
	return {
		"missile": missile, "id": missile.id, "launcher": missile.launcher, "how": how,
		"tick": tick, "share": share, "at": at, "jet": jet, "miss": miss,
		"from_launch": at.distance_to(missile.launch_point),
	}


## A missile off one of a jet's rails: at the rail, with the jet's velocity
## there (its spin included) plus the ejection kick straight down from the
## jet, on the line the jet's nose was pointing.
func _launch_from(index: int, jet: RefCounted) -> void:
	var type: RefCounted = missile_types[jet.missile_type]
	var rail: Vector3 = jet.missile_rails[jet.launch_rail]
	var at: Vector3 = jet.world_point(rail)
	var spin: Vector3 = jet.orientation * jet.angular_velocity.cross(rail - jet.center_of_mass)
	var kick: Vector3 = jet.orientation * Vector3(0.0, -type.ejection_speed, 0.0)
	var m: RefCounted = launch_missile(jet.missile_type, index, at, jet.velocity + spin + kick, jet.orientation * Vector3.FORWARD)
	if m != null:
		var dir: Vector3 = (jet.orientation * Vector3.FORWARD).normalized()
		for j in jets.size():
			if j == index or jets[j].crashed:
				continue
			var to: Vector3 = jets[j].position - at
			var d: float = to.length()
			if d > 1.0 and d < 8000.0 and dir.dot(to / d) > 0.85:
				# Radar launches warn at once. Heat-seekers stay silent unless
				# the jet carries a missile approach warning part.
				if _launch_warns(type, jets[j]):
					jets[j].launch_warning = true
				break

## A store off one of a jet's pylons: at the pylon, with the jet's velocity
## there, its spin included.
func _drop_from(index: int, jet: RefCounted, pylon: int, store_id: String) -> void:
	var at: Vector3 = jet.pylons[pylon].position
	var spin: Vector3 = jet.orientation * jet.angular_velocity.cross(at - jet.center_of_mass)
	drop_bomb(bomb_type_index(store_id), index, jet.world_point(at), jet.velocity + spin)


## A rocket out of the pod on one of a jet's pylons: at the pod, with the
## jet's velocity there, its spin included, pointing along the jet's nose,
## both turned a little by the rocket's own spread.
func _fire_from_pod(index: int, jet: RefCounted, pylon: int, rocket_id: String) -> void:
	var at: Vector3 = jet.pylons[pylon].position
	var spin: Vector3 = jet.orientation * jet.angular_velocity.cross(at - jet.center_of_mass)
	var type_index: int = rocket_type_index(rocket_id)
	# No two rockets leave quite alike: each leaves turned a little off the
	# nose, its line and its velocity alike, so a ripple spreads over an area.
	var nose: Vector3 = jet.orientation * Vector3.FORWARD
	var off: Vector2 = _rocket_spread(rocket_types[type_index], next_rocket_id)
	var line: Vector3 = jet.orientation * Vector3(off.x, off.y, -1.0).normalized()
	var turn: Quaternion = Quaternion(nose, line) if off != Vector2.ZERO else Quaternion.IDENTITY
	fire_rocket(type_index, index, jet.world_point(at), turn * (jet.velocity + spin), line)


## How far the rocket that's about to be fired (`rocket_id`) leaves turned off
## the nose, radians right and up (rocket.gd). Tests swap in controls here.
func _rocket_spread(type: RefCounted, rocket_id: int) -> Vector2:
	if type.dispersion <= 0.0:
		return Vector2.ZERO
	return Rocket.spread(rocket_id, type.dispersion)


## Every bomb, or every rocket, in flight, one tick. Its whole path this tick
## is checked against the trucks, the terrain and the structures, so it can't
## skip through any of them at any speed; where it first strikes, it bursts,
## and how it ended goes in `ends`. Returns the ones still flying.
func _step_falling(bodies: Array, ends: Array) -> Array:
	if bodies.is_empty():
		return bodies
	var solid_top: float = maxf(terrain.max_height, structures.top())
	var flying: Array = []
	for body in bodies:
		var from: Vector3 = body.position
		body.step(self)
		var end: Variant = _bomb_end(body, from, solid_top)
		if end == null:
			flying.append(body)
		else:
			ends.append(end)
	return flying


## Whether a bomb or rocket that moved from `from` this tick struck
## something: null, or how it ended {"bomb": it, "id", "launcher", "tick",
## "share": how far through the tick, "at": where it burst, "way": the way it
## was going, "truck": the truck it struck, or -1, "vehicle": the vehicle it
## struck, or -1, "jet" and "part": the jet and part it struck, or -1}.
## Whichever it touches first along the tick's path counts: the ground or a
## structure, a truck, a vehicle, or a jet.
func _bomb_end(bomb: RefCounted, from: Vector3, solid_top: float) -> Variant:
	var to: Vector3 = bomb.position
	var hit: float = -1.0
	if minf(from.y, to.y) <= solid_top:
		hit = _first_hit(from, to, 0.0)
	var struck: int = -1
	var low: float = minf(from.y, to.y)
	var length: float = from.distance_to(to)
	for k in trucks.size():
		var truck: RefCounted = trucks[k]
		# Quick check: does this tick's path come anywhere near it?
		if low > truck.position.y + 2.0 * truck.half.y or from.distance_to(truck.centre()) > truck.half.length() + length:
			continue
		var t: float = truck.first_hit(from, to)
		if t >= 0.0 and (hit < 0.0 or t <= hit):
			hit = t
			struck = k
	var struck_vehicle: int = -1
	for k in vehicles.size():
		var vehicle: RefCounted = vehicles[k]
		if bomb.launcher == vehicle_launcher(k):
			continue
		# Quick check, allowing for how far the vehicle moved this tick.
		if from.distance_to(vehicle.centre()) > vehicle.half.length() + length + vehicle.was_position.distance_to(vehicle.position):
			continue
		var t: float = vehicle.first_hit(from, to)
		if t >= 0.0 and (hit < 0.0 or t <= hit):
			hit = t
			struck = -1
			# Low through the front or a side of a vehicle in cover, it bursts
			# on the earth.
			struck_vehicle = -1 if vehicle.strikes_earth(from, to, t) else k
	var on_jet: Vector3 = _jet_strike(bomb, from, to)
	if on_jet.x >= 0.0 and (hit < 0.0 or on_jet.x <= hit):
		hit = on_jet.x
		struck = -1
		struck_vehicle = -1
	else:
		on_jet = Vector3(-1.0, -1.0, -1.0)
	if hit < 0.0:
		return null
	var end: Dictionary = {"bomb": bomb, "id": bomb.id, "launcher": bomb.launcher, "tick": tick, "share": hit,
		"at": from.lerp(to, hit), "way": (to - from).normalized(), "truck": struck, "vehicle": struck_vehicle,
		"jet": int(on_jet.y), "part": int(on_jet.z)}
	end["damage"] = _bomb_blast(bomb, end)
	return end


## Where a bomb's or rocket's path this tick, from `from` to `to`, first meets
## a jet's hitboxes, with every jet moving as it did this tick (the swept
## check rounds use, rounds.gd): Vector3(fraction of the tick, jet, part), or
## (-1, -1, -1). Its own launcher and crashed jets are passed through. Tests
## swap in controls here.
func _jet_strike(bomb: RefCounted, from: Vector3, to: Vector3) -> Vector3:
	var best := Vector3(-1.0, -1.0, -1.0)
	for j in jets.size():
		var jet: RefCounted = jets[j]
		if j == bomb.launcher or jet.crashed:
			continue
		var hit: Vector2 = Rounds.hit_on(jet, from, to, _jet_from[j], _jet_from_orientation[j])
		if hit.x >= 0.0 and (best.x < 0.0 or hit.x < best.x):
			best = Vector3(hit.x, float(j), hit.y)
	return best


## Supply trucks top up their side's stopped vehicles (resupply.gd). Tests
## swap in controls here.
func _resupply() -> void:
	Resupply.step(self, _resupply_numbers)


## A bomb burst's damage (bomb_blast.gd): {"trucks": {index: damage},
## "vehicles": {index: damage}, "jets": {index: damage per part}, "squads":
## {index: men killed}}. Tests swap in controls here.
func _bomb_blast(bomb: RefCounted, end: Dictionary) -> Dictionary:
	var damage: Dictionary = BombBlast.burst(self, bomb, end, _jet_from, _jet_from_orientation)
	damage["squads"] = _squad_casualties(bomb, end.at)
	return damage


## The men a burst kills: each squad (but the one that fired it) loses the
## share of its men within the blast's reach against men (squad.gd).
## Returns {index: men killed}.
func _squad_casualties(bomb: RefCounted, at: Vector3) -> Dictionary:
	var killed: Dictionary = {}
	var reach: float = bomb.type.men_reach
	if reach <= 0.0:
		return killed
	for k in squads.size():
		var squad: RefCounted = squads[k]
		if squad.wrecked or bomb.launcher == squad_launcher(k):
			continue
		# Quick check: is the burst anywhere near its men?
		var near: float = reach + squad.spread
		if at.distance_squared_to(squad.position) > near * near:
			continue
		var gone: int = squad.lose(squad.casualties(at, reach))
		if gone > 0:
			killed[k] = gone
	return killed


## How much light a line from a to b keeps through what's on it: the
## weather's cloud (Stage 12) and the burning wrecks' smoke (wind_field.gd's
## sight). 1 is clear.
func sight_through(a: Vector3, b: Vector3, at_tick: int) -> float:
	return wind.sight(a, b, at_tick)


func _first_hit(p0: Vector3, p1: Vector3, clearance: float) -> float:
	var t: float = terrain.first_hit(p0, p1, clearance)
	var h: float = structures.first_hit(p0, p1, clearance)
	if h >= 0.0 and (t < 0.0 or h < t):
		return h
	return t


## The whole world's state as one array: the tick, every jet in order, every
## missile in flight, the rounds, the flares and chaff, every bomb falling,
## every rocket flying, then every truck, then every vehicle, then the craters,
## then the burning wrecks' smoke, then every squad.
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
	rounds.write_state(out)
	# Stage 9: flares and chaff so replays stay exact
	out.append(float(flares.size()))
	for f in flares:
		out.append(f.position.x)
		out.append(f.position.y)
		out.append(f.position.z)
		out.append(f.velocity.x)
		out.append(f.velocity.y)
		out.append(f.velocity.z)
		out.append(f.heat)
		out.append(float(f.start_heat))
		out.append(float(f.ticks))
		out.append(float(f.life))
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
	for truck in trucks:
		truck.write_state(out)
	for vehicle in vehicles:
		vehicle.write_state(out)
	structures.craters.write_state(out)
	wind.smoke.write_state(out)
	for squad in squads:
		squad.write_state(out)
	return out


func restore(state: PackedFloat64Array) -> void:
	tick = int(state[0])
	var offset: int = 1
	for jet in jets:
		offset = jet.read_state(state, offset)
	next_missile_id = int(state[offset])
	var count: int = int(state[offset + 1])
	offset += 2
	missiles = []
	for k in count:
		var type: RefCounted = missile_types[int(state[offset + 1])]
		var missile: RefCounted = (type.body if type.body != null else Missile).new()
		missile.type = type
		offset = missile.read_state(state, offset)
		missiles.append(missile)
	missile_ends.clear()
	next_round_id = int(state[offset])
	offset = rounds.read_state(state, offset + 1)
	# Stage 9: restore flares and chaff
	var flare_count: int = int(state[offset])
	offset += 1
	flares = []
	for k in flare_count:
		flares.append({
			"position": Vector3(state[offset], state[offset + 1], state[offset + 2]),
			"velocity": Vector3(state[offset + 3], state[offset + 4], state[offset + 5]),
			"heat": state[offset + 6],
			"start_heat": state[offset + 7],
			"ticks": int(state[offset + 8]),
			"life": int(state[offset + 9]),
			"from_jet": int(state[offset + 10])
		})
		offset += 11
	var chaff_count: int = int(state[offset])
	offset += 1
	chaff = []
	for k in chaff_count:
		chaff.append({
			"position": Vector3(state[offset], state[offset+1], state[offset+2]),
			"ticks": int(state[offset+3]),
			"from_jet": int(state[offset+4])
		})
		offset += 5
	next_bomb_id = int(state[offset])
	count = int(state[offset + 1])
	offset += 2
	bombs = []
	for k in count:
		var type: RefCounted = bomb_types[int(state[offset + 1])]
		var bomb: RefCounted = (type.body if type.body != null else Bomb).new()
		bomb.type = type
		offset = bomb.read_state(state, offset)
		bombs.append(bomb)
	bomb_ends.clear()
	next_rocket_id = int(state[offset])
	count = int(state[offset + 1])
	offset += 2
	rockets = []
	for k in count:
		var type: RefCounted = rocket_types[int(state[offset + 1])]
		var rocket: RefCounted = type.body.new()
		rocket.type = type
		offset = rocket.read_state(state, offset)
		rockets.append(rocket)
	rocket_ends.clear()
	for truck in trucks:
		offset = truck.read_state(state, offset)
	for vehicle in vehicles:
		offset = vehicle.read_state(state, offset)
	offset = structures.craters.read_state(state, offset)
	offset = wind.smoke.read_state(state, offset)
	# Squads that came after the snapshot (crews that bailed out since) are
	# gone again; the snapshot holds every squad there was then.
	var held: int = (state.size() - offset) / Squad.STATE_SIZE
	assert(held <= squads.size(), "The snapshot holds squads this world never had")
	if squads.size() > held:
		squads.resize(held)
		squad_sides.resize(held)
		_flat_inputs.resize(input_width())
	for squad in squads:
		offset = squad.read_state(state, offset)
		squad.carrier = vehicles[squad.riding] if squad.riding >= 0 else null
	structures.wrecks.gather(vehicles)


## Radar locks and launches warn. A heat-seeker warns only a jet with the part.
func _warns(missile: RefCounted, jet: RefCounted) -> bool:
	return missile.type.seeker == "radar" or jet.missile_warning


func _launch_warns(type: RefCounted, jet: RefCounted) -> bool:
	return type.seeker == "radar" or jet.missile_warning


## Nothing solid between two points: terrain and structures both block a seeker.
func clear_sight(a: Vector3, b: Vector3) -> bool:
	if not terrain.line_of_sight(a, b):
		return false
	return structures.first_hit(a, b, 0.0) < 0.0


## The sun's heat as a heat-seeker sees it. It falls as the nose points away,
## so a shot within about 10° of the sun chases the sun about half the time
## against a jet at military throttle.
func sun_heat(way: Vector3) -> float:
	var toward: float = way.dot(SimConstants.SUN)
	if toward <= 0.0:
		return -1.0
	var angle: float = acos(clampf(toward, -1.0, 1.0))
	# 0.85 on the sun, 0.55 at 10° off it. A military tailpipe is about 0.7,
	# so the sun wins on about half of the shots inside 10°.
	return 0.85 - (angle / deg_to_rad(10.0)) * 0.30


## One tick of the seeker. A lock that leaves the cone, or loses sight of its
## jet, is gone for good. A heat-seeker then goes for the highest heat still
## in its cone: jets, flares hotter than the tailpipe, and the sun.
func _update_seeker(missile: RefCounted) -> void:
	if missile.lock_lost:
		return
	var way: Vector3 = missile.direction()
	if missile.target >= 0:
		if missile.target >= jets.size() or not _jet_in_seeker(missile, missile.target, way):
			_lose_lock(missile)
			return
		if missile.type.seeker == "radar" and _radar_broken(missile):
			_lose_lock(missile)
			return
	elif missile.target == -2:
		if way.dot(SimConstants.SUN) < missile.type.seeker_cone_cos:
			_lose_lock(missile)
			return
	elif missile.target == -3:
		# The jet lock was given up for the flare. If the flare is gone, out of
		# the cone, or no longer hotter than a tailpipe in the cone, the lock
		# is lost for good. The seeker does not go back to the jet.
		var flare_i: int = _hottest_flare(missile, way)
		if flare_i < 0 or float(flares[flare_i].heat) <= _hottest_jet_heat(missile, way):
			_lose_lock(missile)
		return
	if missile.type.seeker == "heat":
		_heat_seek(missile, way)
	elif missile.target < 0:
		_radar_seek(missile, way)


func _lose_lock(missile: RefCounted) -> void:
	missile.lock_lost = true
	missile.target = -1


func _jet_in_seeker(missile: RefCounted, index: int, way: Vector3) -> bool:
	var jet: RefCounted = jets[index]
	if jet.crashed:
		return false
	var to: Vector3 = jet.position - missile.position
	var dist: float = to.length()
	if dist < 1.0:
		return true
	if way.dot(to / dist) < missile.type.seeker_cone_cos:
		return false
	return clear_sight(missile.position, jet.position)


func _radar_broken(missile: RefCounted) -> bool:
	var tgt: RefCounted = jets[missile.target]
	if tgt.load_factor >= HARD_TURN_G:
		return true
	for c in chaff:
		if int(c.from_jet) == missile.target and c.position.distance_to(tgt.position) < 250.0:
			return true
	var to: Vector3 = tgt.position - missile.position
	var dist: float = to.length()
	if dist < 1.0 or tgt.velocity.length() < 1.0:
		return false
	var look: Vector3 = to / dist
	var aspect: float = absf(tgt.velocity.normalized().dot(look))
	if aspect > NOTCH_ASPECT:
		return false
	var behind: Vector3 = tgt.position + look * NOTCH_BEHIND_M
	return not clear_sight(tgt.position, behind)


func _heat_seek(missile: RefCounted, way: Vector3) -> void:
	var best: int = -1
	var best_heat: float = -1.0
	var best_dist: float = INF
	for j in jets.size():
		if j == missile.launcher or not _jet_seen(missile, j, way):
			continue
		var heat: float = jets[j].heat()
		var dist: float = missile.position.distance_to(jets[j].position)
		if heat > best_heat + 0.001 or (absf(heat - best_heat) <= 0.001 and dist < best_dist):
			best = j
			best_heat = heat
			best_dist = dist
	var flare_heat: float = -1.0
	var flare_i: int = _hottest_flare(missile, way)
	if flare_i >= 0:
		flare_heat = float(flares[flare_i].heat)
	# A flare only works when it burns hotter than the tailpipe it is competing with.
	var tailpipe: float = best_heat
	if missile.target >= 0 and missile.target < jets.size():
		tailpipe = jets[missile.target].heat()
	if flare_i >= 0 and flare_heat > tailpipe and flare_heat > best_heat:
		best = -3
		best_heat = flare_heat
	if way.dot(SimConstants.SUN) >= missile.type.seeker_cone_cos:
		var seen_sun: float = sun_heat(way)
		if seen_sun > best_heat:
			best = -2
			best_heat = seen_sun
	if best != -1:
		missile.target = best


## The hottest jet the seeker can see, or 0 if it sees none.
func _hottest_jet_heat(missile: RefCounted, way: Vector3) -> float:
	var best: float = 0.0
	for j in jets.size():
		if j == missile.launcher or not _jet_seen(missile, j, way):
			continue
		best = maxf(best, jets[j].heat())
	return best


func _radar_seek(missile: RefCounted, way: Vector3) -> void:
	var best: int = -1
	var best_dist: float = INF
	for j in jets.size():
		if j == missile.launcher or not _jet_seen(missile, j, way):
			continue
		var dist: float = missile.position.distance_to(jets[j].position)
		if dist < best_dist:
			best = j
			best_dist = dist
	if best >= 0:
		missile.target = best


func _jet_seen(missile: RefCounted, index: int, way: Vector3) -> bool:
	var jet: RefCounted = jets[index]
	if jet.crashed:
		return false
	var to: Vector3 = jet.position - missile.position
	var dist: float = to.length()
	var reach: float = SEEKER_RANGE_M
	if missile.type.seeker == "heat":
		reach *= sight_through(missile.position, jet.position, tick)
	if dist < 1.0 or dist > reach:
		return false
	if way.dot(to / dist) < missile.type.seeker_cone_cos:
		return false
	return clear_sight(missile.position, jet.position)


## The hottest flare in the cone and in sight, or -1.
func _hottest_flare(missile: RefCounted, way: Vector3) -> int:
	var best: int = -1
	var best_heat: float = -1.0
	for i in flares.size():
		var f: Dictionary = flares[i]
		var to: Vector3 = f.position - missile.position
		var dist: float = to.length()
		var reach: float = 8000.0 * sight_through(missile.position, f.position, tick)
		if dist < 1.0 or dist > reach:
			continue
		if way.dot(to / dist) < missile.type.seeker_cone_cos:
			continue
		if not clear_sight(missile.position, f.position):
			continue
		if float(f.heat) > best_heat:
			best_heat = float(f.heat)
			best = i
	return best

