## A ground unit's crew looking out: what they can see from their vehicle,
## and what they remember of it. Everything a unit's commander, driver and
## gunners know of the enemy comes from here; the tests audit that nothing
## else reaches it.
##
## The crew see an enemy only when the line from their eyes (the top of
## their vehicle, a head out of the hatch) to it is clear: no terrain or
## structure in the way, and enough light getting through the cloud (the
## weather's sight lines, Stage 12) and smoke on it. They see only as far as
## their eyes reach for something that size, the True Star's 5 km for a
## fighter in clear air, scaled by a vehicle's length against a fighter's,
## and by their optics (a scout's are better), and never past the weather's
## visibility. A vehicle in cover shows only its part above the earth: they
## look for that, and see it only as far as that smaller size allows. They look again five times a second, and a new contact counts
## as spotted only once they've had it in sight for a reaction time. What
## they lose sight of they remember: where they last saw it and which way it
## was going. They can be wrong.
##
## They see their friends the same way: each look, which of their own side's
## vehicles and jets outside their own unit are in sight (their own unit they
## know of without looking).
##
## They see infantry squads on foot as they see vehicles, at the size men show
## (squad.gd: standing, like something show_m long; gone to ground, much
## less), so a squad is seen only close in; a squad riding a vehicle is part
## of it. A squad's men look out the same way, from their own eyes.
##
## Given a hearing distance, they listen every tick: every shell, bomb or
## rocket that bursts and every gun round that strikes the ground that near
## them is fire landing on them, noted with its shooter, which their unit
## knows only if one of its crews has that shooter in sight (it sees it
## fire). Their own side's fire they don't count, but they see
## their own jets' bursts and rounds land on the enemy in front of them: near
## an enemy they've spotted and have in sight.
extends RefCounted

const Rounds = preload("res://sim/bodies/rounds.gd")
const Native = preload("res://sim/native.gd")

## Looks five times a second (the True Star's decisions re-checked).
const LOOK_TICKS: int = 24
## The True Star: a fighter spotted by eye in clear air at about 5 km. A
## vehicle is spotted that far for every FIGHTER_SIZE_M of its length.
const FIGHTER_SPOT_M: float = 5000.0
const FIGHTER_SIZE_M: float = 10.0
## A line of sight must keep this share of its light through cloud and smoke.
const SEE_THROUGH: float = 0.5
## A crew's eyes are this far above the top of their vehicle.
const EYE_ABOVE_M: float = 0.5
## A vehicle's middle or the part of it that shows is never farther than this
## from where it stands, m: anything that far beyond the eyes' reach for it is
## out of sight without working out where it shows.
const STANDS_WITHIN_M: float = 10.0

## What a crew's look works out that a sight's script may change: one that
## changes any of these looks in GDScript, never natively.
const LOOK_PARTS: Array[String] = ["sees", "shown", "_update", "reach", "_beyond", "_look_for_friends"]

## Contact keys, made once ("vehicle 3", "jet 2").
static var _vehicle_keys := PackedStringArray()
static var _jet_keys := PackedStringArray()
static var _squad_keys := PackedStringArray()
## Landings are sorted into square cells this wide, m, so a crew listens only
## to those in the cells around it.
const LANDING_CELL_M: float = 200.0

## Whether each sight script looks the way this one does (none of LOOK_PARTS
## changed), so its crews can look natively: script -> bool.
static var _looks_as_base: Dictionary = {}
## _changes' answers: "script path method" -> bool.
static var _changed: Dictionary = {}
## What landed last tick, worked out once a tick for every crew: [key, kind,
## at, shooter's key, shooter's kind, shooter's side], for the world (by its
## instance id) and tick it was worked out for. With it, which landed in each
## cell (Vector2i -> their indices, in order) and which each side's jets
## fired (side -> their indices, in order).
static var _landings: Array = []
static var _landing_cells: Dictionary = {}
static var _jet_fire: Dictionary = {}
static var _landings_world: int = 0
static var _landings_tick: int = -1

## How much farther than the bare eye the crew see, by their optics.
var optics: float = 1.0
## Seconds a new contact must stay in sight before it counts as spotted.
var reaction: float = 0.35
## What they've seen: key -> {"kind": "vehicle" or "jet", "at": where it was
## last seen, "heading": its velocity then, "tick": when, "since": the tick
## it came into sight, "in_sight", "spotted"}.
var contacts: Dictionary = {}
## Their own unit's vehicles, never counted among the friends they see.
var unit: Array = []
## Where their unit's vehicles and their own lie in the world's list, as last
## found: checked against the list at each native look, and found again
## wherever it no longer holds that vehicle there.
var _unit_at := PackedInt32Array()
var _own_at: int = -1
## Friends in sight at the last look, outside their own unit: key ->
## {"kind": "vehicle" or "jet", "at"}.
var friends: Dictionary = {}
## How near, m, fire landing counts as landing on them (0: they don't
## listen), and how near an enemy in sight an own jet's burst or round must
## land to count as hitting it.
var hear_m: float = 0.0
var strike_m: float = 0.0
## Fire heard landing on them since their unit last took it: {"key": the
## burst's or round's own, "kind": "burst" or "round", "at", "d": how far
## from them, "by": its shooter's key ("vehicle k" or "jet j", as contacts
## are keyed) or "" for none in the world, "by_kind": "vehicle", "jet" or
## ""}. Whether anyone saw the shooter is for their unit to find in its
## crews' contacts.
var heard: Array = []
## Own jets' bursts and rounds seen landing on the enemy in front of them
## since their unit last took them: {"key", "kind"}.
var cheered: Array = []
## Enemy vehicles and squads they saw go up since their unit last took them,
## by contact key: a wreck they see go up they stop tracking.
var gone_up: Array = []
## Where the enemy vehicles they had spotted and in sight at their last look
## stood, by square cells (_cheer_cell() wide): each listed in every cell
## within strike_m of it and a metre more, so their own jets' fire landing
## anywhere finds every one near enough in its own cell. Worked out when first
## wanted after a look, for the strike_m in `_enemy_cells_for` (-1: not yet).
var _enemy_cells: Dictionary = {}
var _enemy_cells_for: float = -1.0
## The tick it was when they last looked out (they keep the world's time).
var now: int = 0
## Which tick of every LOOK_TICKS they look on, so a unit's crews don't all
## look at once.
var phase: int = 0
## The native view of the world for this round of looks (view_of), handed to
## the crew by its base command just before it looks and taken back after;
## with it the crew's look runs natively, to the same answers. Null: in
## GDScript.
var view: Object = null


## The crew's eyes, on top of their vehicle.
static func eyes_of(vehicle: RefCounted) -> Vector3:
	if vehicle.has_method("eyes"):
		return vehicle.eyes()
	return vehicle.position + vehicle.orientation() * Vector3(0.0, 2.0 * vehicle.half.y + EYE_ABOVE_M, 0.0)


## How far these eyes see something of a length, m, in clear air.
func reach(length: float) -> float:
	return FIGHTER_SPOT_M * length / FIGHTER_SIZE_M * optics


## Whether a line from the eyes to a point is clear, by the world's terrain,
## structures, cloud and smoke.
static func clear_line(world: RefCounted, from: Vector3, to: Vector3, tick: int) -> bool:
	if world.terrain.first_hit(from, to) >= 0.0 or world.structures.first_hit(from, to, 0.0) >= 0.0:
		return false
	return world.sight_through(from, to, tick) >= SEE_THROUGH


## Sets the crew's optics and reaction time for a kind of vehicle, from the
## sight numbers (res://data/ground/sights.json).
func configure(kind: String, numbers: Dictionary) -> RefCounted:
	optics = float(numbers.optics.get(kind, 1.0))
	reaction = float(numbers.reaction_s)
	return self


## Looks out from a vehicle of a side, if it's time to (every LOOK_TICKS, on
## its phase).
## Returns whether it looked.
func look(world: RefCounted, vehicle: RefCounted, side: int) -> bool:
	now = world.tick
	if vehicle.wrecked:
		return false
	if hear_m > 0.0 or strike_m > 0.0:
		_listen(world, vehicle, side)
	if (world.tick + phase) % LOOK_TICKS != 0:
		return false
	_enemy_cells_for = -1.0
	var eyes: Vector3 = eyes_of(vehicle)
	var visibility: float = world.wind.visibility_at(eyes, world.tick)
	if view != null and view.matches(world.get_instance_id(), world.tick) and _looks_natively():
		var vehicles: Array = world.vehicles
		var count: int = vehicles.size()
		if _unit_at.size() != unit.size():
			_unit_at.resize(unit.size())
			_unit_at.fill(-1)
		var own := PackedInt32Array()
		for u in unit.size():
			var k: int = _unit_at[u]
			if k < 0 or k >= count or not is_same(vehicles[k], unit[u]):
				k = vehicles.find(unit[u])
				_unit_at[u] = k
			if k >= 0:
				own.append(k)
		if _own_at < 0 or _own_at >= count or not is_same(vehicles[_own_at], vehicle):
			_own_at = vehicles.find(vehicle)
		var before: Array = contacts.keys()
		friends = view.look(contacts, eyes, side, optics, visibility, _own_at, own, reaction)
		for key in before:
			if not contacts.has(key):
				gone_up.append(key)
		_look_at_squads(world, vehicle, side, eyes, visibility)
		return true
	for k in world.vehicles.size():
		var other: RefCounted = world.vehicles[k]
		if world.vehicle_sides[k] == side or world.vehicle_sides[k] < 0:
			continue
		var key: String = vehicle_key(k)
		# A wreck is no enemy: one they never knew of they pay no mind, and one
		# they see go up they stop tracking. One that dies out of their sight
		# they remember as it was.
		if other.wrecked and not contacts.has(key):
			continue
		if _beyond(eyes, other, visibility):
			if contacts.has(key):
				contacts[key].in_sight = false
			continue
		var at: Vector3 = other.exposed_centre()
		var seen: bool = sees(world, eyes, at, shown(other), visibility)
		if seen and other.wrecked:
			contacts.erase(key)
			gone_up.append(key)
			continue
		_update(key, "vehicle", seen, at, other.velocity(), world.tick)
	for j in world.jets.size():
		if world.jet_sides.size() <= j or world.jet_sides[j] == side or world.jet_sides[j] < 0:
			continue
		var jet: RefCounted = world.jets[j]
		# A jet that has crashed is out of the sky, and out of sight.
		var in_sky: bool = not jet.crashed
		_update(jet_key(j), "jet", in_sky and sees(world, eyes, jet.position, FIGHTER_SIZE_M, visibility), jet.position,
				jet.velocity, world.tick)
	_look_for_friends(world, vehicle, side, eyes, visibility)
	_look_at_squads(world, vehicle, side, eyes, visibility)
	return true


## The world as every crew will look at it this tick, for their native looks:
## every vehicle's place, size, exposed centre and the length of it that
## shows, its velocity, whether it's wrecked and its side; every jet's place,
## velocity, whether it has crashed and its side. Worked out once for a round
## of looks, while nothing moves: a base command hands it to its crews just
## before they look (sight.view) and takes it back after. Null without the
## native module or a terrain with its native walk.
static func view_of(world: RefCounted) -> Object:
	if world.terrain.get("_walker") == null:
		return null
	var looker: Object = Native.sight_looker()
	if looker == null:
		return null
	var n: int = world.vehicles.size()
	var positions := PackedVector3Array()
	var half_z := PackedFloat64Array()
	var centres := PackedVector3Array()
	var lengths := PackedFloat64Array()
	var velocities := PackedVector3Array()
	var wrecked := PackedByteArray()
	positions.resize(n)
	half_z.resize(n)
	centres.resize(n)
	lengths.resize(n)
	velocities.resize(n)
	wrecked.resize(n)
	for k in n:
		var other: RefCounted = world.vehicles[k]
		positions[k] = other.position
		half_z[k] = other.half.z
		centres[k] = other.exposed_centre()
		lengths[k] = 2.0 * other.half.z * (1.0 - other.covered)
		velocities[k] = other.velocity()
		wrecked[k] = 1 if other.wrecked else 0
	var m: int = world.jets.size()
	var jet_positions := PackedVector3Array()
	var jet_velocities := PackedVector3Array()
	var crashed := PackedByteArray()
	jet_positions.resize(m)
	jet_velocities.resize(m)
	crashed.resize(m)
	for j in m:
		var jet: RefCounted = world.jets[j]
		jet_positions[j] = jet.position
		jet_velocities[j] = jet.velocity
		crashed[j] = 1 if jet.crashed else 0
	if n > 0:
		vehicle_key(n - 1)
	if m > 0:
		jet_key(m - 1)
	var structures: RefCounted = world.structures
	var carrier: Array = []
	if structures.has_carrier:
		carrier = [structures.deck_centre, structures.deck_right, structures.deck_forward, structures.deck_width,
			structures.deck_length, structures.hull_bottom]
	# The air: where neither the world's sight_through nor the wind's sight
	# and cloud_sight nor the smoke's way of finding its depth are changed by
	# a script, the looks work the smoke out themselves and call back only
	# for cloud, where there's any. Otherwise they call the world's
	# sight_through back, unless the air is known to be clear.
	var wind: RefCounted = world.wind
	var smoke: Script = wind.smoke.get_script()
	var custom: bool = _changes(world.get_script(), "sight_through") or _changes(wind.get_script(), "sight") \
		or _changes(wind.get_script(), "cloud_sight") or _changes(smoke, "through") or _changes(smoke, "depth") \
		or _changes(smoke, "strength") or _changes(smoke, "inside_share") or _changes(smoke, "columns_at")
	looker.set_view([positions, half_z, centres, lengths, velocities, wrecked, world.vehicle_sides],
		[jet_positions, jet_velocities, crashed, world.jet_sides], _vehicle_keys, _jet_keys, world.terrain._walker,
		carrier, Callable(world, "sight_through"), wind.features.is_empty() and not custom, world.get_instance_id(),
		world.tick)
	if not custom:
		looker.set_smoke(wind.smoke.columns_at(world.tick), Callable(wind, "cloud_sight"), not wind.features.is_empty())
	return looker


## Whether a script, or one it extends, changes a method its first base has
## (it's listed more than once), worked out once a script and method.
static func _changes(script: Script, method: String) -> bool:
	var key: String = "%s %s" % [script.resource_path, method]
	if not _changed.has(key):
		var count: int = 0
		for m in script.get_script_method_list():
			if m.name == method:
				count += 1
		_changed[key] = count > 1
	return _changed[key]


## Whether this crew's sight looks the way this script does, so its look can
## run natively.
func _looks_natively() -> bool:
	var script: Script = get_script()
	if not _looks_as_base.has(script):
		var same: bool = true
		for part in LOOK_PARTS:
			same = same and not _changes(script, part)
		_looks_as_base[script] = same
	return _looks_as_base[script]


## Everything that burst or struck the ground last tick, as the crew hear it
## and see it land, in the order it landed. Their own side's they don't
## count, but their own jets' they see land near an enemy they have in
## sight; the enemy's within their hearing is fire landing on them.
func _listen(world: RefCounted, vehicle: RefCounted, side: int) -> void:
	var landings: Array = landings_of(world)
	if landings.is_empty():
		return
	if strike_m > 0.0 and _jet_fire.has(side):
		if _enemy_cells_for != strike_m:
			_map_enemies()
		if not _enemy_cells.is_empty():
			var size: float = _cheer_cell()
			for i in _jet_fire[side]:
				var landing: Array = landings[i]
				var at: Vector3 = landing[2]
				var near_enemies: Variant = _enemy_cells.get(Vector2i(floori(at.x / size), floori(at.z / size)))
				if near_enemies == null:
					continue
				for enemy in near_enemies:
					if enemy.distance_to(at) <= strike_m:
						cheered.append({"key": landing[0], "kind": landing[1]})
						break
	# Only the cells within their hearing (and a metre more) can hold fire
	# landing that near.
	var here: Vector3 = vehicle.centre()
	var r: float = hear_m + 1.0
	var near: Array = []
	for cx in range(floori((here.x - r) / LANDING_CELL_M), floori((here.x + r) / LANDING_CELL_M) + 1):
		for cz in range(floori((here.z - r) / LANDING_CELL_M), floori((here.z + r) / LANDING_CELL_M) + 1):
			var cell: Variant = _landing_cells.get(Vector2i(cx, cz))
			if cell != null:
				near.append_array(cell)
	if near.size() > 1:
		near.sort()
	for i in near:
		var landing: Array = landings[i]
		if landing[5] == side:
			continue
		var at: Vector3 = landing[2]
		var d: float = here.distance_to(at)
		if d <= hear_m:
			heard.append({"key": landing[0], "kind": landing[1], "at": at, "d": d, "by": landing[3], "by_kind": landing[4]})


## Sorts where the enemy vehicles they have spotted and in sight stand into
## cells, for their own jets' fire landing near them (_listen).
func _map_enemies() -> void:
	_enemy_cells = {}
	_enemy_cells_for = strike_m
	var size: float = _cheer_cell()
	var r: float = strike_m + 1.0
	for seen in contacts.values():
		if (seen.kind == "vehicle" or seen.kind == "squad") and seen.in_sight and seen.get("spotted", false) \
				and not seen.get("wrecked", false):
			var at: Vector3 = seen.at
			for cx in range(floori((at.x - r) / size), floori((at.x + r) / size) + 1):
				for cz in range(floori((at.z - r) / size), floori((at.z + r) / size) + 1):
					var cell := Vector2i(cx, cz)
					if not _enemy_cells.has(cell):
						_enemy_cells[cell] = []
					_enemy_cells[cell].append(at)


## How wide the cells of enemies are: at least twice what's near enough, so
## each enemy falls in four cells at most.
func _cheer_cell() -> float:
	return maxf(100.0, 2.0 * (strike_m + 1.0))


## Everything that burst or struck the ground last tick, with who fired it,
## worked out once a tick for all crews, with where each landed and which
## each side's jets fired.
static func landings_of(world: RefCounted) -> Array:
	if _landings_tick == world.tick and _landings_world == world.get_instance_id():
		return _landings
	_landings = []
	_landing_cells = {}
	_jet_fire = {}
	for end in world.bomb_ends:
		_landings.append(["bomb %d" % int(end.id), "burst", end.at] + shooter(world, int(end.launcher)))
	for end in world.rocket_ends:
		_landings.append(["rocket %d" % int(end.id), "burst", end.at] + shooter(world, int(end.launcher)))
	for end in world.rounds.ends:
		if int(end.how) == Rounds.End.GROUND:
			_landings.append(["round %d" % int(end.id), "round", end.at] + shooter(world, int(end.shooter)))
	for i in _landings.size():
		var at: Vector3 = _landings[i][2]
		var cell := Vector2i(floori(at.x / LANDING_CELL_M), floori(at.z / LANDING_CELL_M))
		if not _landing_cells.has(cell):
			_landing_cells[cell] = []
		_landing_cells[cell].append(i)
		if _landings[i][4] == "jet":
			if not _jet_fire.has(_landings[i][5]):
				_jet_fire[_landings[i][5]] = []
			_jet_fire[_landings[i][5]].append(i)
	_landings_world = world.get_instance_id()
	_landings_tick = world.tick
	return _landings


## Who fired something, by its launcher or shooter number (a jet's index, a
## vehicle's from SimWorld.vehicle_launcher, or a squad's from
## squad_launcher): [key, "vehicle", "jet" or "squad", side], or ["", "", -1]
## if no one in the world.
static func shooter(world: RefCounted, launcher: int) -> Array:
	if launcher >= 0 and launcher < world.jets.size():
		return [jet_key(launcher), "jet", world.jet_sides[launcher] if launcher < world.jet_sides.size() else -1]
	var k: int = -2 - launcher
	if launcher <= -2 and k < world.vehicles.size():
		return [vehicle_key(k), "vehicle", world.vehicle_sides[k]]
	var squads_from: int = world.squad_launcher(0)
	if launcher <= squads_from and squads_from - launcher < world.squads.size():
		return [squad_key(squads_from - launcher), "squad", world.squad_sides[squads_from - launcher]]
	return ["", "", -1]


## Every squad on foot, enemy or friend, as they look at vehicles: an enemy
## squad they see becomes a contact ("squad"), one wiped out that they see is
## forgotten, and a friendly one outside their unit that they see is a
## friend. A squad stands beyond their eyes once it's farther than they could
## see men that size, the visibility allowing.
func _look_at_squads(world: RefCounted, vehicle: RefCounted, side: int, eyes: Vector3, visibility: float) -> void:
	for k in world.squads.size():
		var squad: RefCounted = world.squads[k]
		var theirs: int = world.squad_sides[k]
		if squad == vehicle or squad.riding >= 0 or theirs < 0:
			continue
		var key: String = squad_key(k)
		var enemy: bool = theirs != side
		if (not enemy and (squad.wrecked or unit.has(squad))) or (enemy and squad.wrecked and not contacts.has(key)):
			continue
		var length: float = squad.shows()
		var most: float = minf(reach(length), visibility) + STANDS_WITHIN_M
		if eyes.distance_squared_to(squad.position) > most * most:
			if enemy and contacts.has(key):
				contacts[key].in_sight = false
			continue
		var at: Vector3 = squad.eyes()
		var seen: bool = sees(world, eyes, at, length, visibility)
		if not enemy:
			if seen:
				friends[key] = {"kind": "squad", "at": at}
			continue
		if seen and squad.wrecked:
			contacts.erase(key)
			gone_up.append(key)
			continue
		_update(key, "squad", seen, at, squad.velocity(), world.tick)


## A vehicle's contact key, "vehicle k", and a jet's, "jet j".
static func vehicle_key(k: int) -> String:
	while _vehicle_keys.size() <= k:
		_vehicle_keys.append("vehicle %d" % _vehicle_keys.size())
	return _vehicle_keys[k]


static func jet_key(j: int) -> String:
	while _jet_keys.size() <= j:
		_jet_keys.append("jet %d" % _jet_keys.size())
	return _jet_keys[j]


## A squad's contact key, "squad k".
static func squad_key(k: int) -> String:
	while _squad_keys.size() <= k:
		_squad_keys.append("squad %d" % _squad_keys.size())
	return _squad_keys[k]


## Whether a vehicle stands so far beyond the eyes' reach for it, at its
## full length in the open, that no part of it can be in sight.
func _beyond(eyes: Vector3, other: RefCounted, visibility: float) -> bool:
	var most: float = minf(reach(2.0 * other.half.z), visibility) + STANDS_WITHIN_M
	return eyes.distance_squared_to(other.position) > most * most


## The size of a vehicle that shows, by which eyes reach for it: its length,
## cut to the share of it above the earth. Tests swap in controls here.
func shown(other: RefCounted) -> float:
	return 2.0 * other.half.z * (1.0 - other.covered)


## Which of their own side's vehicles and jets outside their unit are in sight.
func _look_for_friends(world: RefCounted, vehicle: RefCounted, side: int, eyes: Vector3, visibility: float) -> void:
	friends = {}
	for k in world.vehicles.size():
		if world.vehicle_sides[k] != side:
			continue
		var other: RefCounted = world.vehicles[k]
		if other == vehicle or other.wrecked or _beyond(eyes, other, visibility) or unit.has(other):
			continue
		var at: Vector3 = other.exposed_centre()
		if sees(world, eyes, at, shown(other), visibility):
			friends[vehicle_key(k)] = {"kind": "vehicle", "at": at}
	for j in mini(world.jets.size(), world.jet_sides.size()):
		if world.jet_sides[j] != side or world.jets[j].crashed:
			continue
		var jet: RefCounted = world.jets[j]
		if sees(world, eyes, jet.position, FIGHTER_SIZE_M, visibility):
			friends[jet_key(j)] = {"kind": "jet", "at": jet.position}


## Whether eyes see something of a length at a point: within their reach for
## it and the visibility, along a clear line.
func sees(world: RefCounted, eyes: Vector3, at: Vector3, length: float, visibility: float) -> bool:
	return eyes.distance_to(at) <= minf(reach(length), visibility) and clear_line(world, eyes, at, world.tick)


func _update(key: String, kind: String, seen: bool, at: Vector3, velocity: Vector3, tick: int) -> void:
	var known: Dictionary = contacts.get(key, {})
	if not seen:
		if not known.is_empty():
			known.in_sight = false
		return
	if known.is_empty() or not known.in_sight:
		known = {"kind": kind, "since": tick, "spotted": known.get("spotted", false)}
		contacts[key] = known
	known["at"] = at
	known["heading"] = velocity
	known["tick"] = tick
	known["in_sight"] = true
	if not known.spotted and (tick - int(known.since)) * (1.0 / 120.0) >= reaction:
		known.spotted = true


## The contacts spotted and in sight now, and those remembered.
func spotted() -> Array:
	var out: Array = []
	for key in contacts:
		if contacts[key].get("spotted", false):
			out.append(contacts[key])
	return out
