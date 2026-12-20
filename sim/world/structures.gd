## Structures on a map: the runway and its surface, and the carrier, with
## its deck, hull and arresting wires, and what covers the rest of the ground
## (ground_cover.gd: roads and sand). The landing gear and every vehicle read
## the surface under each wheel or track here; jets and everything else
## collide with the hull.
##
## The carrier is anchored for now: its deck doesn't move.
extends RefCounted

const GroundCover = preload("res://sim/world/ground_cover.gd")

var has_runway: bool = false
var runway_threshold := Vector3.ZERO
var runway_heading := Vector3.FORWARD  # the landing direction, level
var runway_length: float = 0.0
var runway_width: float = 0.0
## Surface name -> {"rolling", "braking", "cornering"} friction coefficients.
var surfaces: Dictionary = {
	"runway": {"rolling": 0.02, "braking": 0.5, "cornering": 0.75},
	"ground": {"rolling": 0.08, "braking": 0.3, "cornering": 0.5},
	"deck": {"rolling": 0.02, "braking": 0.45, "cornering": 0.7},
}

## The map's roads and sand.
var cover: RefCounted = GroundCover.new()

var has_carrier: bool = false
var deck_centre := Vector3.ZERO
var deck_forward := Vector3.FORWARD  # toward the bow, level
var deck_right := Vector3.RIGHT
var deck_length: float = 0.0
var deck_width: float = 0.0
var hull_bottom: float = 0.0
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
## "sea" for open water.
func surface_at(x: float, z: float, terrain: RefCounted) -> Array:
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
