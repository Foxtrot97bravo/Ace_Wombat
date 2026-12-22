## Smoke from burning wrecks. Every vehicle, ship or site that's wrecked
## (but not one its crew abandoned, which stands where it stopped unburnt)
## and every jet that crashes burns where it died, and its smoke rises over it in
## a column as wide as the wreck and as tall as its fire drives it, leaning
## downwind with the wind at its middle. Thick smoke hides what's behind it
## from everyone alike: a sight line through a column keeps e^-depth of its
## light, depth growing with how much smoke lies on it, as through cloud. The
## fire burns burn_s (data/ground/wrecks.json): its smoke thickens as it takes
## hold over the first catch_s, so whoever was watching sees it go up, and
## thins to nothing over the last fade_s; a burnt-out wreck still stands
## where it died.
##
## A vehicle's smoke grenades put up a screen the same way (throw_screen,
## Front Line piece 13): a row of low columns where its turret points, that
## thicken over a few seconds and thin to nothing within about a minute
## (data/ground/smoke_screens.json). Low, they hide what's behind them from
## crews on the ground but not from a jet looking down over them.
##
## The wind field (wind_field.gd) asks here for every sight line, after its
## cloud. The native crews' looks (sight_looker.cpp) work the same columns out
## line for line from what columns_at hands them, so this file's depth is in
## plain 64-bit arithmetic on each column's numbers, in the order they burn.
extends RefCounted

const DataFiles = preload("res://sim/data_files.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const WRECKS_FILE: String = "res://data/ground/wrecks.json"
const SCREENS_FILE: String = "res://data/ground/smoke_screens.json"
## Koschmieder: where a dark object fades to 2% contrast against the smoke.
const VISIBILITY_EXTINCTION: float = 3.912

## Each column's numbers in _columns, in this order: its foot (x, y, z), its
## radius and height, m; how far it leans downwind in x and z for each metre
## up; its extinction, per m; the tick it caught fire and the tick it's out;
## the ticks its smoke thins over at the end; and the ticks it thickens over
## at the start.
const FIELDS: int = 12
const X: int = 0
const Y: int = 1
const Z: int = 2
const RADIUS: int = 3
const TOP: int = 4
const LEAN_X: int = 5
const LEAN_Z: int = 6
const EXTINCTION: int = 7
const START: int = 8
const OUT: int = 9
const FADE: int = 10
const CATCH: int = 11
## What columns_at hands the native looks for each column burning: its foot,
## radius, height, leans and its strength now (extinction times how thick
## its smoke still is).
const VIEW_FIELDS: int = 8

## The columns burning or yet to burn out, in the order they caught fire.
var _columns := PackedFloat64Array()
## The wrecks' numbers (WRECKS_FILE), loaded with the first fire, and the
## screens' (SCREENS_FILE), with the first screen.
var _numbers: Dictionary = {}
var _screens: Dictionary = {}
## Whether each vehicle was wrecked (burning, or abandoned) and each jet
## crashed after the last tick, so each catches fire the tick it's wrecked or
## crashes.
var _vehicles_burning := PackedByteArray()
var _jets_burning := PackedByteArray()
## columns_at's last answer, and the tick it's for.
var _view_tick: int = -1
var _view := PackedFloat64Array()
## The soonest any column goes out, as a tick.
var _next_out: float = INF


## How many columns there are, burning or not yet out.
func count() -> int:
	return int(_columns.size() / float(FIELDS))


## Column `index`'s numbers, FIELDS of them.
func column(index: int) -> PackedFloat64Array:
	return _columns.slice(index * FIELDS, (index + 1) * FIELDS)


## Sets a fire: a column of smoke at a foot, this wide and tall, leaning this
## far downwind for each metre up, burning from a tick for burn ticks, its
## smoke thickening over the first catch ticks and thinning over the last
## fade, at its thickest so thick that one sees `visibility` m into it.
func add(foot: Vector3, radius: float, top: float, lean_x: float, lean_z: float, visibility: float,
		start: int, burn: int, fade: int, catch: int) -> void:
	for value in [foot.x, foot.y, foot.z, radius, top, lean_x, lean_z, VISIBILITY_EXTINCTION / visibility,
			float(start), float(start + burn), float(fade), float(catch)]:
		_columns.append(value)
	_next_out = minf(_next_out, float(start + burn))
	_view_tick = -1


## Sets fire to every vehicle wrecked (not abandoned) and every jet crashed
## since the last tick, and lets go of the columns burnt out. A vehicle's column is as wide
## as the wreck, a jet's as its numbers say; both lean with the wind at their
## middle. Returns whether any vehicle was wrecked (or set back up) since.
func catch_fires(world: RefCounted) -> bool:
	var tick: int = world.tick
	var vehicles: Array = world.vehicles
	var changed: bool = false
	if _vehicles_burning.size() < vehicles.size():
		_vehicles_burning.resize(vehicles.size())
	for k in vehicles.size():
		var wrecked: bool = vehicles[k].wrecked
		if wrecked != (_vehicles_burning[k] != 0):
			changed = true
			_vehicles_burning[k] = 1 if wrecked else 0
			if wrecked and not vehicles[k].get("abandoned"):
				var v: RefCounted = vehicles[k]
				_set_fire(world, v.position, 2.0 * maxf(v.half.x, v.half.z), tick)
	var jets: Array = world.jets
	if _jets_burning.size() < jets.size():
		_jets_burning.resize(jets.size())
	for j in jets.size():
		var crashed: bool = jets[j].crashed
		if crashed != (_jets_burning[j] != 0):
			_jets_burning[j] = 1 if crashed else 0
			if crashed:
				_set_fire(world, jets[j].position, -1.0, tick)
	_let_go(tick)
	return changed


## How much light a line from a to b keeps through the smoke on it: 1 with
## none, e^-depth otherwise.
func through(a: Vector3, b: Vector3, tick: int) -> float:
	if _columns.is_empty():
		return 1.0
	return exp(-depth(a, b, tick))


## How much smoke lies on the straight line from a to b at a tick
## (dimensionless; sight fades as e^-depth): for each column burning, in
## order, the length of the line inside it times its strength.
func depth(a: Vector3, b: Vector3, tick: int) -> float:
	var total: float = 0.0
	var length: float = -1.0
	for c in count():
		var o: int = c * FIELDS
		if float(tick) < _columns[o + START] or float(tick) >= _columns[o + OUT]:
			continue
		var share: float = inside_share(a, b, _columns[o + X], _columns[o + Y], _columns[o + Z], _columns[o + RADIUS],
			_columns[o + TOP], _columns[o + LEAN_X], _columns[o + LEAN_Z])
		if share <= 0.0:
			continue
		if length < 0.0:
			var dx: float = float(b.x) - float(a.x)
			var dy: float = float(b.y) - float(a.y)
			var dz: float = float(b.z) - float(a.z)
			length = sqrt(dx * dx + dy * dy + dz * dz)
		total += share * length * strength(o, tick)
	return total


## How thick the smoke of the column at `o` in _columns is at a tick: its
## extinction, growing in a straight line from nothing over its first catch
## ticks and falling to nothing over its last fade ticks.
func strength(o: int, tick: int) -> float:
	var thick: float = _columns[o + EXTINCTION]
	var since: float = float(tick) - _columns[o + START]
	if since < _columns[o + CATCH]:
		thick = thick * (since / _columns[o + CATCH])
	var left: float = _columns[o + OUT] - float(tick)
	if left < _columns[o + FADE]:
		thick = thick * (left / _columns[o + FADE])
	return thick


## The share of the line from a to b inside a column: a disc of a radius about
## a foot, carried up to a height and leaning, so each level's disc sits
## lean_x and lean_z m downwind of the foot for each metre up. Sheared upright
## (x less lean_x times the height above the foot, z likewise) the column is
## an upright cylinder and the line still a line, so the share is where it's
## both between the foot's level and the top and within the radius.
static func inside_share(a: Vector3, b: Vector3, x: float, y: float, z: float, radius: float, top: float,
		lean_x: float, lean_z: float) -> float:
	var ay: float = float(a.y) - y
	var by: float = float(b.y) - y
	# Quick check: the line passes over or under it.
	if (ay < 0.0 and by < 0.0) or (ay > top and by > top):
		return 0.0
	var ax: float = float(a.x) - x - lean_x * ay
	var az: float = float(a.z) - z - lean_z * ay
	var bx: float = float(b.x) - x - lean_x * by
	var bz: float = float(b.z) - z - lean_z * by
	# Quick check: the line passes it by to one side.
	if (ax < -radius and bx < -radius) or (ax > radius and bx > radius) \
			or (az < -radius and bz < -radius) or (az > radius and bz > radius):
		return 0.0
	var lo: float = 0.0
	var hi: float = 1.0
	var dy: float = by - ay
	if dy != 0.0:
		var t0: float = (0.0 - ay) / dy
		var t1: float = (top - ay) / dy
		lo = maxf(lo, minf(t0, t1))
		hi = minf(hi, maxf(t0, t1))
		if hi <= lo:
			return 0.0
	var dx: float = bx - ax
	var dz: float = bz - az
	var qa: float = dx * dx + dz * dz
	var qb: float = ax * dx + az * dz
	var qc: float = ax * ax + az * az - radius * radius
	if qa == 0.0:
		return hi - lo if qc <= 0.0 else 0.0
	var disc: float = qb * qb - qa * qc
	if disc <= 0.0:
		return 0.0
	var root: float = sqrt(disc)
	lo = maxf(lo, (-qb - root) / qa)
	hi = minf(hi, (-qb + root) / qa)
	return hi - lo if hi > lo else 0.0


## The columns burning at a tick, VIEW_FIELDS numbers each in order, for the
## native looks (sight_looker.cpp's set_smoke).
func columns_at(tick: int) -> PackedFloat64Array:
	if tick == _view_tick:
		return _view
	_view_tick = tick
	_view = PackedFloat64Array()
	for c in count():
		var o: int = c * FIELDS
		if float(tick) < _columns[o + START] or float(tick) >= _columns[o + OUT]:
			continue
		for f in [X, Y, Z, RADIUS, TOP, LEAN_X, LEAN_Z]:
			_view.append(_columns[o + f])
		_view.append(strength(o, tick))
	return _view


func write_state(out: PackedFloat64Array) -> void:
	out.append(float(count()))
	out.append_array(_columns)
	out.append(float(_vehicles_burning.size()))
	for b in _vehicles_burning:
		out.append(float(b))
	out.append(float(_jets_burning.size()))
	for b in _jets_burning:
		out.append(float(b))


## Reads what write_state wrote, from `offset`; returns the offset after it.
func read_state(src: PackedFloat64Array, offset: int) -> int:
	var n: int = int(src[offset])
	_columns = src.slice(offset + 1, offset + 1 + n * FIELDS)
	offset += 1 + n * FIELDS
	_vehicles_burning = PackedByteArray()
	_vehicles_burning.resize(int(src[offset]))
	for k in _vehicles_burning.size():
		_vehicles_burning[k] = int(src[offset + 1 + k])
	offset += 1 + _vehicles_burning.size()
	_jets_burning = PackedByteArray()
	_jets_burning.resize(int(src[offset]))
	for j in _jets_burning.size():
		_jets_burning[j] = int(src[offset + 1 + j])
	offset += 1 + _jets_burning.size()
	_view_tick = -1
	_next_out = INF
	for c in count():
		_next_out = minf(_next_out, _columns[c * FIELDS + OUT])
	return offset


## A smoke screen thrown from `from` (a vehicle's position) the way `way`
## points (its turret's way, flattened): a row of columns across its width,
## ahead_m in front, their feet on the ground, leaning with the wind at their
## middle, starting this tick.
func throw_screen(world: RefCounted, from: Vector3, way: Vector3, tick: int) -> void:
	if _screens.is_empty():
		_screens = DataFiles.load_json(SCREENS_FILE)
	var flat := Vector3(way.x, 0.0, way.z)
	if flat.length() < 1e-6:
		return
	flat = flat.normalized()
	var across := Vector3(-flat.z, 0.0, flat.x)
	var middle: Vector3 = from + flat * float(_screens.ahead_m)
	var n: int = maxi(int(_screens.columns), 1)
	var width: float = float(_screens.width_m)
	var radius: float = float(_screens.radius_m)
	var top: float = float(_screens.height_m)
	var rise: float = float(_screens.rise_m_s)
	for c in n:
		var off: float = 0.0 if n == 1 else width * (float(c) / float(n - 1) - 0.5)
		var foot: Vector3 = middle + across * off
		foot.y = world.terrain.height_at(foot.x, foot.z)
		var wind: Vector3 = world.wind.layered_wind(foot.y + 0.5 * top)
		add(foot, radius, top, wind.x / rise, wind.z / rise, float(_screens.visibility_m), tick,
			roundi(float(_screens.burn_s) * SimConstants.TICK_RATE), roundi(float(_screens.fade_s) * SimConstants.TICK_RATE),
			roundi(float(_screens.catch_s) * SimConstants.TICK_RATE))


## A fire at a wreck `size` m across (or a jet's, for a size below 0).
func _set_fire(world: RefCounted, foot: Vector3, size: float, tick: int) -> void:
	if _numbers.is_empty():
		_numbers = DataFiles.load_json(WRECKS_FILE)
	var smoke: Dictionary = _numbers["smoke"]
	var radius: float = float(smoke["jet_radius_m"])
	if size >= 0.0:
		radius = clampf(0.5 * size * float(smoke["width_share"]), float(smoke["radius_min_m"]),
			float(smoke["radius_max_m"]))
	var top: float = minf(radius * float(smoke["height_per_radius"]), float(smoke["height_max_m"]))
	var wind: Vector3 = world.wind.layered_wind(foot.y + 0.5 * top)
	var rise: float = float(smoke["rise_m_s"])
	add(foot, radius, top, wind.x / rise, wind.z / rise, float(smoke["visibility_m"]), tick,
		roundi(float(_numbers["burn_s"]) * SimConstants.TICK_RATE), roundi(float(_numbers["fade_s"]) * SimConstants.TICK_RATE),
		roundi(float(_numbers["catch_s"]) * SimConstants.TICK_RATE))


## Lets go of the columns burnt out by a tick.
func _let_go(tick: int) -> void:
	if float(tick) < _next_out:
		return
	var kept := PackedFloat64Array()
	_next_out = INF
	for c in count():
		var o: int = c * FIELDS
		if _columns[o + OUT] > float(tick):
			kept.append_array(_columns.slice(o, o + FIELDS))
			_next_out = minf(_next_out, _columns[o + OUT])
	_columns = kept
	_view_tick = -1
