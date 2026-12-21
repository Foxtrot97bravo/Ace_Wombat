## Structures on a map: the runway and its surface, and the carrier, with
## its deck, hull and arresting wires, and what covers the rest of the ground
## (ground_cover.gd: roads and sand), the craters bursts leave in it
## (craters.gd) and the wrecks standing on it (wrecks.gd). The landing gear
## and every vehicle read the surface under each wheel or track here, a
## vehicle driving with the craters under it (drive_surface_at) and the
## wrecks in its way; jets and everything else collide with the hull.
##
## The carrier is anchored for now: its deck doesn't move.
extends RefCounted

const GroundCover = preload("res://sim/world/ground_cover.gd")
const Craters = preload("res://sim/world/craters.gd")
const Wrecks = preload("res://sim/world/wrecks.gd")
const Native = preload("res://sim/native.gd")

## Setting any of the runway's or the deck's numbers drops what was worked
## out from them (the hull's box, the native surfaces); so does a new cover,
## or the cover set up anew.
var has_runway: bool = false:
	set(value):
		has_runway = value
		_surfaces_stale = true
var runway_threshold := Vector3.ZERO:
	set(value):
		runway_threshold = value
		_surfaces_stale = true
var runway_heading := Vector3.FORWARD:  # the landing direction, level
	set(value):
		runway_heading = value
		_surfaces_stale = true
var runway_length: float = 0.0:
	set(value):
		runway_length = value
		_surfaces_stale = true
var runway_width: float = 0.0:
	set(value):
		runway_width = value
		_surfaces_stale = true
## Surface name -> {"rolling", "braking", "cornering"} friction coefficients.
var surfaces: Dictionary = {
	"runway": {"rolling": 0.02, "braking": 0.5, "cornering": 0.75},
	"ground": {"rolling": 0.08, "braking": 0.3, "cornering": 0.5},
	"deck": {"rolling": 0.02, "braking": 0.45, "cornering": 0.7},
}

## The map's roads and sand.
var cover: RefCounted = GroundCover.new()
## The craters left in it so far, and the wrecks standing on it.
var craters: RefCounted = Craters.new()
var wrecks: RefCounted = Wrecks.new()

var has_carrier: bool = false:
	set(value):
		has_carrier = value
		_hull_bound_stale = true
		_surfaces_stale = true
var deck_centre := Vector3.ZERO:
	set(value):
		deck_centre = value
		_hull_bound_stale = true
		_surfaces_stale = true
var deck_forward := Vector3.FORWARD:  # toward the bow, level
	set(value):
		deck_forward = value
		_hull_bound_stale = true
		_surfaces_stale = true
var deck_right := Vector3.RIGHT:
	set(value):
		deck_right = value
		_hull_bound_stale = true
		_surfaces_stale = true
var deck_length: float = 0.0:
	set(value):
		deck_length = value
		_hull_bound_stale = true
		_surfaces_stale = true
var deck_width: float = 0.0:
	set(value):
		deck_width = value
		_hull_bound_stale = true
		_surfaces_stale = true
var hull_bottom: float = 0.0:
	set(value):
		hull_bottom = value
		_hull_bound_stale = true
		_surfaces_stale = true
## The hull's box in the world, a metre larger all round: a path whose own box
## stays clear of it, grown by its clearance (twice across, for a hull turned
## any way), can't reach the hull (first_hit's quick check). Worked out again
## whenever the hull changes; boundless for a deck that isn't level and
## square, which the quick check can't bound this simply.
var _hull_low := Vector3(-INF, -INF, -INF)
var _hull_high := Vector3(INF, INF, INF)
var _hull_bound_stale: bool = true
## The native surfaces (ground_surfaces.cpp), set up from the deck, the runway
## and the cover when first wanted after any of them changed (the cover by
## its version), or null without the native module.
var _surfaces: Object = null
var _surfaces_stale: bool = true
var _surfaces_cover: int = -1
var _surfaces_cover_object: RefCounted = null
## Whether the surfaces come from the native copy: there is one, and neither
## this script nor the cover's changes how a surface is found.
var _surfaces_native: bool = false
## Whether this script changes surface_at or drive_surface_at, or the
## craters' script how a crater is found: 1 or 0, or -1 until asked.
var _surface_at_changed: int = -1
## Which craters the native surfaces hold: the craters' version and how many
## of them, handed over in order; version -1 until they're handed over anew.
var _surfaces_crater_version: int = -1
var _surfaces_crater_count: int = 0
var _surfaces_craters_object: RefCounted = null
## Which wrecks the native surfaces hold: the wrecks' version, -1 until
## they're handed over anew.
var _surfaces_wreck_version: int = -1
var _surfaces_wrecks_object: RefCounted = null
var wire_positions := PackedFloat64Array()  # along the deck, from the centre, toward the bow
var wire_span: float = 0.0
var wire_height: float = 0.0
## The arresting engines: set for each jet's weight, they brake the wire's
## payout so a jet stops in this runout whatever its speed, then hold it.
var wire_runout: float = 100.0
## Payout over which the pull builds as the cable comes taut, m.
var wire_take_up: float = 15.0
var wire_force_max: float = 0.0
var wire_hold: float = 0.0


func configure(data: Dictionary) -> void:
	if data.has("surfaces"):
		surfaces = data["surfaces"]
	cover.configure(data)
	var runway: Dictionary = data.get("runway", {})
	has_runway = not runway.is_empty()
	if has_runway:
		runway_threshold = _vector(runway["threshold"])
		runway_heading = _level(_vector(runway["heading"]))
		runway_length = float(runway["length_m"])
		runway_width = float(runway["width_m"])
	var carrier: Dictionary = data.get("carrier", {})
	has_carrier = not carrier.is_empty()
	if has_carrier:
		deck_centre = _vector(carrier["deck_centre"])
		deck_forward = _level(_vector(carrier["heading"]))
		deck_right = deck_forward.cross(Vector3.UP).normalized()
		deck_length = float(carrier["length_m"])
		deck_width = float(carrier["width_m"])
		hull_bottom = float(carrier["hull_bottom_m"])
		wire_positions = PackedFloat64Array()
		for from_stern in carrier["wires_from_stern_m"]:
			wire_positions.append(float(from_stern) - deck_length * 0.5)
		wire_span = float(carrier["wire_span_m"])
		wire_height = float(carrier["wire_height_m"])
		wire_runout = float(carrier["wire_runout_m"])
		wire_take_up = float(carrier["wire_take_up_m"])
		wire_force_max = float(carrier["wire_force_max_n"])
		wire_hold = float(carrier["wire_hold_n_per_m"])


static func _vector(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


static func _level(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


## A point in the deck's own frame: x across (to starboard), y above the
## deck, z along it toward the bow.
func deck_local(p: Vector3) -> Vector3:
	var d: Vector3 = p - deck_centre
	return Vector3(d.dot(deck_right), d.y, d.dot(deck_forward))


func over_deck(x: float, z: float) -> bool:
	if not has_carrier:
		return false
	var d := Vector3(x - deck_centre.x, 0.0, z - deck_centre.z)
	return absf(d.dot(deck_right)) <= deck_width * 0.5 and absf(d.dot(deck_forward)) <= deck_length * 0.5


func on_runway(x: float, z: float) -> bool:
	if not has_runway:
		return false
	var d := Vector3(x - runway_threshold.x, 0.0, z - runway_threshold.z)
	var along: float = d.dot(runway_heading)
	var across: float = d.dot(runway_heading.cross(Vector3.UP).normalized())
	return along >= 0.0 and along <= runway_length and absf(across) <= runway_width * 0.5


## The surface under a point: [height, surface name]. The deck when over it,
## otherwise the terrain, under its runway, a road, sand or open ground;
## "sea" for open water. Natively where the module is loaded and the terrain
## has its native walk, to the same answers.
func surface_at(x: float, z: float, terrain: RefCounted) -> Array:
	var walker: Object = terrain.get("_walker")
	if walker != null:
		if _surfaces_stale or _surfaces_cover != cover.version or not is_same(_surfaces_cover_object, cover):
			_set_up_surfaces()
		if _surfaces_native:
			return _surfaces.surface_at(x, z, walker)
	return walk_surface_at(x, z, terrain)


## The surface under a point for a vehicle driving there: surface_at's, but
## "crater" where a crater lies on a road, sand or open ground. Natively as
## surface_at is, to the same answers.
func drive_surface_at(x: float, z: float, terrain: RefCounted) -> Array:
	var surfaces: Object = native_surfaces(terrain.get("_walker"))
	if surfaces != null:
		return surfaces.drive_surface_at(x, z, terrain.get("_walker"))
	return walk_drive_surface_at(x, z, terrain)


## The same in GDScript.
func walk_drive_surface_at(x: float, z: float, terrain: RefCounted) -> Array:
	var under: Array = walk_surface_at(x, z, terrain)
	if Craters.DUG_IN.has(under[1]) and craters.on(x, z):
		under[1] = "crater"
	return under


## The native surfaces surface_at and drive_surface_at answer from over a
## terrain with this native walker (its _walker), holding every crater and
## wreck, for native code that finds the ground itself (vehicle.gd's drive),
## or null where they answer in GDScript: where this script changes
## surface_at or drive_surface_at, the craters' script how a crater is found
## or the wrecks' how one is in the way.
func native_surfaces(walker: Object) -> Object:
	if walker == null:
		return null
	if _surfaces_stale or _surfaces_cover != cover.version or not is_same(_surfaces_cover_object, cover):
		_set_up_surfaces()
	if not _surfaces_native:
		return null
	if _surface_at_changed < 0 or not is_same(_surfaces_craters_object, craters) \
			or not is_same(_surfaces_wrecks_object, wrecks):
		_surfaces_craters_object = craters
		_surfaces_crater_version = -1
		_surfaces_wrecks_object = wrecks
		_surfaces_wreck_version = -1
		var wreck_script: Script = wrecks.get_script()
		_surface_at_changed = 1 if Native.changes(get_script(), "surface_at") \
			or Native.changes(get_script(), "drive_surface_at") or Native.changes(get_script(), "walk_drive_surface_at") \
			or Native.changes(craters.get_script(), "on") or Native.changes(craters.get_script(), "add") \
			or Native.changes(wreck_script, "in_the_way") or Native.changes(wreck_script, "overlaps") \
			or Native.changes(wreck_script, "add") else 0
	if _surface_at_changed != 0:
		return null
	_hand_over_craters()
	if _surfaces_wreck_version != wrecks.version:
		_surfaces_wreck_version = wrecks.version
		_surfaces.clear_wrecks()
		for w in wrecks.count():
			var f: PackedFloat64Array = wrecks.foot(w)
			_surfaces.add_wreck(f[0], f[1], f[2], f[3], f[4], f[5])
	return _surfaces


## Hands the native surfaces the craters they don't hold yet: every one over
## again after the craters were set anew or replaced, or just the newest.
func _hand_over_craters() -> void:
	if _surfaces_crater_version != craters.version:
		_surfaces_crater_version = craters.version
		_surfaces_crater_count = 0
		_surfaces.clear_craters(Craters.BUCKET)
	var n: int = craters.count()
	while _surfaces_crater_count < n:
		var disc: Array = craters.disc(_surfaces_crater_count)
		_surfaces.add_crater(disc[0], disc[1], disc[2])
		_surfaces_crater_count += 1


## The same in GDScript.
func walk_surface_at(x: float, z: float, terrain: RefCounted) -> Array:
	if over_deck(x, z):
		return [deck_centre.y, "deck"]
	var h: float = terrain.height_at(x, z)
	if h <= 0.5:
		return [h, "sea"]
	if on_runway(x, z):
		return [h, "runway"]
	if cover.on_road(x, z):
		return [h, "road"]
	if cover.on_sand(x, z):
		return [h, "sand"]
	return [h, "ground"]


## The highest point of anything solid here (the carrier's deck), or -INF.
func top() -> float:
	return deck_centre.y if has_carrier else -INF


## Swept collision with the hull: the fraction along p0 -> p1 where the path,
## kept a clearance away, first meets the hull box, or -1.0.
func first_hit(p0: Vector3, p1: Vector3, clearance: float) -> float:
	if not has_carrier:
		return -1.0
	if _hull_bound_stale:
		_bound_hull()
	var across: float = 2.0 * clearance
	if minf(p0.x, p1.x) > _hull_high.x + across or maxf(p0.x, p1.x) < _hull_low.x - across \
			or minf(p0.z, p1.z) > _hull_high.z + across or maxf(p0.z, p1.z) < _hull_low.z - across \
			or minf(p0.y, p1.y) > _hull_high.y + clearance or maxf(p0.y, p1.y) < _hull_low.y - clearance:
		return -1.0
	var a: Vector3 = deck_local(p0)
	var b: Vector3 = deck_local(p1)
	var lo := Vector3(-deck_width * 0.5 - clearance, hull_bottom - deck_centre.y - clearance, -deck_length * 0.5 - clearance)
	var hi := Vector3(deck_width * 0.5 + clearance, clearance, deck_length * 0.5 + clearance)
	var t0: float = 0.0
	var t1: float = 1.0
	for axis in 3:
		var start: float = a[axis]
		var delta: float = b[axis] - a[axis]
		if delta == 0.0:
			if start < lo[axis] or start > hi[axis]:
				return -1.0
			continue
		var ta: float = (lo[axis] - start) / delta
		var tb: float = (hi[axis] - start) / delta
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 > t1:
			return -1.0
	return t0


## Hands the native surfaces the deck, the runway, the roads and the sand as
## they are now.
func _set_up_surfaces() -> void:
	_surfaces_stale = false
	_surfaces_cover = cover.version
	_surfaces_cover_object = cover
	_surfaces_crater_version = -1
	_surfaces_wreck_version = -1
	if _surfaces == null:
		_surfaces = Native.ground_surfaces()
	_surfaces_native = _surfaces != null and not Native.changes(get_script(), "over_deck") \
		and not Native.changes(get_script(), "on_runway") and not Native.changes(cover.get_script(), "on_road") \
		and not Native.changes(cover.get_script(), "on_sand")
	if not _surfaces_native:
		return
	var deck: Array = []
	if has_carrier:
		deck = [deck_centre, deck_right, deck_forward, deck_width, deck_length]
	var runway: Array = []
	if has_runway:
		runway = [runway_threshold, runway_heading, runway_length, runway_width]
	var sand: Array = []
	for strip in cover._sand:
		sand.append([strip.z0, strip.dz, strip.from_x, strip.to_x])
	_surfaces.setup(deck, runway, cover._segments, GroundCover.BUCKET, sand)


## Works out the hull's box in the world for first_hit's quick check: the
## deck's frame is level and square, so the hull spans its half width along
## the right and half length along the forward in x and z, and from the hull's
## bottom to the deck in height.
func _bound_hull() -> void:
	_hull_bound_stale = false
	_hull_low = Vector3(-INF, -INF, -INF)
	_hull_high = Vector3(INF, INF, INF)
	if deck_right.y != 0.0 or deck_forward.y != 0.0 or absf(deck_right.dot(deck_forward)) > 1e-4 \
			or absf(deck_right.length() - 1.0) > 1e-4 or absf(deck_forward.length() - 1.0) > 1e-4:
		return
	var half_x: float = absf(deck_right.x) * deck_width * 0.5 + absf(deck_forward.x) * deck_length * 0.5
	var half_z: float = absf(deck_right.z) * deck_width * 0.5 + absf(deck_forward.z) * deck_length * 0.5
	_hull_low = Vector3(deck_centre.x - half_x - 1.0, minf(hull_bottom, deck_centre.y) - 1.0, deck_centre.z - half_z - 1.0)
	_hull_high = Vector3(deck_centre.x + half_x + 1.0, maxf(hull_bottom, deck_centre.y) + 1.0, deck_centre.z + half_z + 1.0)
