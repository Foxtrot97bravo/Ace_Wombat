## The test range's drawing of what jets let go of besides missiles and
## rounds: the stores hanging on the player's pylons, bombs and rockets in
## flight (smoothed between ticks), a star where each one burst, flares and
## chaff where they hang, and the truck drones, a tall pole over each so they
## can be found from the air, wrecked ones red and crossed out. It only reads
## sim state.
extends MeshInstance3D

## How long a burst's star shows (ticks). It spans the blast's full zone: 24 m
## across for a heavy bomb, 6 m for a rocket.
const BURST_TICKS: int = 180
const POLE_M: float = 60.0
const BOMB_COLOUR := Color(0.75, 0.78, 0.72)
const POD_COLOUR := Color(0.62, 0.66, 0.6)
const ROCKET_COLOUR := Color(1.0, 1.0, 1.0)
const PLUME_COLOUR := Color(1.0, 0.65, 0.25)
const BURST_COLOUR := Color(1.0, 0.55, 0.1)
const FLARE_COLOUR := Color(1.0, 0.95, 0.6)
const CHAFF_COLOUR := Color(0.82, 0.84, 0.9)
const TRUCK_COLOUR := Color(0.55, 0.8, 0.35)
const WRECK_COLOUR := Color(0.95, 0.25, 0.15)
## Where the bits of a chaff bundle drift, round where it was let go (m).
const CHAFF_BITS: Array[Vector3] = [Vector3(0.0, 0.0, 0.0), Vector3(1.6, 0.4, -0.8), Vector3(-1.3, -0.6, 0.9),
	Vector3(0.5, 1.2, 1.4), Vector3(-0.9, 0.9, -1.5), Vector3(1.1, -1.1, 0.6)]

var _lines := ImmediateMesh.new()
var _material := StandardMaterial3D.new()
var _points := PackedVector3Array()
var _colours := PackedColorArray()
## Bombs ("b" + id) and rockets ("r" + id) in flight: where each was at the
## last two ticks, the way it's going, and whether a rocket's motor burns.
var _prev: Dictionary = {}
var _cur: Dictionary = {}
var _way: Dictionary = {}
var _burning: Dictionary = {}
## Where bombs and rockets burst: {"at", "size", "tick"}.
var _bursts: Array = []


func _init() -> void:
	mesh = _lines
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true


## Each tick: where each bomb and rocket is, and where any burst.
func track(world: RefCounted) -> void:
	for body in world.bombs:
		_follow("b%d" % body.id, body, false)
	for body in world.rockets:
		_follow("r%d" % body.id, body, body.burn > 0)
	for end in world.bomb_ends:
		_ended("b%d" % end.id, end.at, 2.0 * end.bomb.type.full_within, world.tick)
	for end in world.rocket_ends:
		_ended("r%d" % end.id, end.at, 2.0 * end.bomb.type.full_within, world.tick)
	var now: int = world.tick
	_bursts = _bursts.filter(func(burst: Dictionary) -> bool: return now - burst.tick < BURST_TICKS)


func reset() -> void:
	_prev.clear()
	_cur.clear()
	_way.clear()
	_burning.clear()
	_bursts.clear()


## Each frame: everything, with bombs and rockets `alpha` of the way from
## their last tick to this one, and the player's jet at `pose` (its centre of
## mass, smoothed the same way). Only the trucks while the killcam plays.
func draw(world: RefCounted, alpha: float, jet: RefCounted, pose: Transform3D, everything: bool) -> void:
	_points.clear()
	_colours.clear()
	for truck in world.trucks:
		_truck(truck)
	if everything:
		if not jet.crashed:
			for pylon in jet.loads.size():
				var store: String = jet.store_on(pylon)
				if store != "":
					var at: Transform3D = pose * Transform3D(Basis.IDENTITY, jet.pylons[pylon].position - jet.center_of_mass)
					if jet.store_types[store].rockets > 0:
						_pod(at)
					else:
						_bomb(at.translated_local(Vector3(0.0, -0.35, 0.0)))
		for key in _cur:
			var at: Vector3 = (_prev[key] as Vector3).lerp(_cur[key], alpha)
			var way: Vector3 = _way[key]
			if key.begins_with("b"):
				_bomb(Transform3D(_facing(way), at))
			else:
				_rocket(at, way, _burning[key])
		for burst in _bursts:
			_star(burst.at, burst.size, BURST_COLOUR)
		for flare in world.flares:
			_star(flare.position, 1.2, FLARE_COLOUR)
		for bundle in world.chaff:
			for bit in CHAFF_BITS:
				_star(bundle.position + bit, 0.35, CHAFF_COLOUR)
	_lines.clear_surfaces()
	if _points.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_LINES, _material)
	for i in _points.size():
		_lines.surface_set_color(_colours[i])
		_lines.surface_add_vertex(_points[i])
	_lines.surface_end()


func _follow(key: String, body: RefCounted, burning: bool) -> void:
	_prev[key] = _cur.get(key, body.position)
	_cur[key] = body.position
	if body.velocity.length() > 0.1:
		_way[key] = body.velocity.normalized()
	elif not _way.has(key):
		_way[key] = Vector3.DOWN
	_burning[key] = burning


func _ended(key: String, at: Vector3, size: float, tick: int) -> void:
	_prev.erase(key)
	_cur.erase(key)
	_way.erase(key)
	_burning.erase(key)
	_bursts.append({"at": at, "size": maxf(size, 3.0), "tick": tick})


func _line(a: Vector3, b: Vector3, colour: Color) -> void:
	_points.append(a)
	_points.append(b)
	_colours.append(colour)
	_colours.append(colour)


## Axes whose -z (forward) points along `way`.
static func _facing(way: Vector3) -> Basis:
	var up: Vector3 = Vector3.UP if absf(way.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	return Basis.looking_at(way, up)


## A heavy bomb, nose forward (-z): a round body, a pointed nose and a tail
## with four fins, about 4 m long.
func _bomb(at: Transform3D) -> void:
	var r: float = 0.3
	var sides: Array[Vector3] = [Vector3(r, 0.0, 0.0), Vector3(0.0, r, 0.0), Vector3(-r, 0.0, 0.0), Vector3(0.0, -r, 0.0)]
	for k in 4:
		var s: Vector3 = sides[k]
		var next: Vector3 = sides[(k + 1) % 4]
		_line(at * Vector3(0.0, 0.0, -2.1), at * (s + Vector3(0.0, 0.0, -1.4)), BOMB_COLOUR)
		_line(at * (s + Vector3(0.0, 0.0, -1.4)), at * (s + Vector3(0.0, 0.0, 1.3)), BOMB_COLOUR)
		_line(at * (s + Vector3(0.0, 0.0, 1.3)), at * (s * 0.5 + Vector3(0.0, 0.0, 1.9)), BOMB_COLOUR)
		_line(at * (s + Vector3(0.0, 0.0, -1.4)), at * (next + Vector3(0.0, 0.0, -1.4)), BOMB_COLOUR)
		_line(at * (s + Vector3(0.0, 0.0, 1.3)), at * (next + Vector3(0.0, 0.0, 1.3)), BOMB_COLOUR)
		# A fin.
		_line(at * (s * 0.5 + Vector3(0.0, 0.0, 1.9)), at * (s * 2.0 + Vector3(0.0, 0.0, 2.0)), BOMB_COLOUR)
		_line(at * (s * 2.0 + Vector3(0.0, 0.0, 2.0)), at * (s + Vector3(0.0, 0.0, 1.3)), BOMB_COLOUR)


## A rocket pod hanging under its pylon: a short tube, 3 m long, with the
## rockets' noses showing in its front.
func _pod(pylon: Transform3D) -> void:
	var at: Transform3D = pylon.translated_local(Vector3(0.0, -0.3, 0.0))
	var r: float = 0.24
	var sides: Array[Vector3] = [Vector3(r, 0.0, 0.0), Vector3(0.0, r, 0.0), Vector3(-r, 0.0, 0.0), Vector3(0.0, -r, 0.0)]
	for k in 4:
		var s: Vector3 = sides[k]
		var next: Vector3 = sides[(k + 1) % 4]
		_line(at * (s + Vector3(0.0, 0.0, -1.5)), at * (s + Vector3(0.0, 0.0, 1.5)), POD_COLOUR)
		_line(at * (s + Vector3(0.0, 0.0, -1.5)), at * (next + Vector3(0.0, 0.0, -1.5)), POD_COLOUR)
		_line(at * (s + Vector3(0.0, 0.0, 1.5)), at * (next + Vector3(0.0, 0.0, 1.5)), POD_COLOUR)
		_line(at * (s * 0.6 + Vector3(0.0, 0.0, 1.5)), at * Vector3(0.0, 0.0, 1.8), POD_COLOUR)
	_line(at * Vector3(-0.1, 0.0, -1.55), at * Vector3(0.1, 0.0, -1.55), ROCKET_COLOUR)
	_line(at * Vector3(0.0, -0.1, -1.55), at * Vector3(0.0, 0.1, -1.55), ROCKET_COLOUR)


## A rocket: a white dart 2.8 m long with fins at the back, and its motor's
## flame behind it while it burns.
func _rocket(at: Vector3, way: Vector3, burning: bool) -> void:
	var basis: Basis = _facing(way)
	var tail: Vector3 = at - way * 1.4
	_line(tail, at + way * 1.4, ROCKET_COLOUR)
	for side in [basis.x, -basis.x, basis.y, -basis.y]:
		_line(tail + way * 0.3, tail - way * 0.1 + side * 0.25, ROCKET_COLOUR)
	if burning:
		_line(tail, tail - way * 7.0, PLUME_COLOUR)
		_line(tail - basis.x * 0.15, tail - way * 4.0 + basis.x * 0.3, PLUME_COLOUR)
		_line(tail + basis.x * 0.15, tail - way * 4.0 - basis.x * 0.3, PLUME_COLOUR)


## A star of six spokes and three axes, `size` metres across.
func _star(at: Vector3, size: float, colour: Color) -> void:
	var h: float = size * 0.5
	for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		_line(at - axis * h, at + axis * h, colour)
	var d: float = h * 0.6
	_line(at + Vector3(-d, -d, -d), at + Vector3(d, d, d), colour)
	_line(at + Vector3(-d, d, -d), at + Vector3(d, -d, d), colour)
	_line(at + Vector3(d, -d, -d), at + Vector3(-d, d, d), colour)
	_line(at + Vector3(d, d, -d), at + Vector3(-d, -d, d), colour)


## A truck drone: its box, and a pole above it to find it by from the air.
## A wreck is red, crossed out over its roof.
func _truck(truck: RefCounted) -> void:
	var colour: Color = WRECK_COLOUR if truck.wrecked else TRUCK_COLOUR
	var centre: Vector3 = truck.centre()
	var turn: Quaternion = truck.orientation()
	var h: Vector3 = truck.half
	var corners: Array[Vector3] = []
	for k in 8:
		corners.append(centre + turn * Vector3(h.x * (1 if k & 1 else -1), h.y * (1 if k & 2 else -1), h.z * (1 if k & 4 else -1)))
	for pair in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
		_line(corners[pair[0]], corners[pair[1]], colour)
	if truck.wrecked:
		_line(corners[2], corners[7], colour)
		_line(corners[3], corners[6], colour)
	var roof: Vector3 = centre + Vector3(0.0, h.y, 0.0)
	_line(roof, roof + Vector3(0.0, POLE_M, 0.0), colour)
