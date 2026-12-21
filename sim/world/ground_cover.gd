## What covers a map's ground besides its runway: its roads and its sand.
## The surface under a point (structures.gd) asks here, so tracks and wheels
## roll on the road, the sand or the open ground they're really on.
##
## A road is its centre line, a point every few tens of metres, and a width:
## anywhere within half its width of the line is road. The sand is strips
## along the coast: rows a fixed step apart north to south, each from one x to
## another, with the edges running straight between rows.
extends RefCounted

## Road segments are filed in square buckets this many metres across, so a
## lookup only measures the few segments near it.
const BUCKET: float = 100.0

var has_roads: bool = false
var has_sand: bool = false
## Counts each configure, so what's worked out from the roads and sand
## elsewhere (structures.gd's native surfaces) knows when to redo it.
var version: int = 0

## Per segment: x0, z0, x1, z1, half width.
var _segments := PackedFloat64Array()
## Vector2i bucket -> PackedInt32Array of the segments that reach into it.
var _buckets: Dictionary = {}
## Per sand strip: {"z0", "dz", "from_x": PackedFloat64Array, "to_x": ...}.
var _sand: Array = []


## Reads "roads" ({name: {"width_m", "points": [[x, z], ...]}}) and "sand"
## ([{"z0", "dz", "from_x": [...], "to_x": [...]}]) from a map's data.
func configure(data: Dictionary) -> void:
	version += 1
	_segments = PackedFloat64Array()
	_buckets = {}
	_sand = []
	var roads: Dictionary = data.get("roads", {})
	for name in roads:
		var road: Dictionary = roads[name]
		var half: float = float(road["width_m"]) * 0.5
		var points: Array = road["points"]
		for i in points.size() - 1:
			_add_segment(float(points[i][0]), float(points[i][1]), float(points[i + 1][0]), float(points[i + 1][1]), half)
	has_roads = not _segments.is_empty()
	for strip in data.get("sand", []):
		_sand.append({
			"z0": float(strip["z0"]), "dz": float(strip["dz"]),
			"from_x": PackedFloat64Array(strip["from_x"]), "to_x": PackedFloat64Array(strip["to_x"]),
		})
	has_sand = not _sand.is_empty()


func _add_segment(x0: float, z0: float, x1: float, z1: float, half: float) -> void:
	var index: int = int(_segments.size() / 5.0)
	for value in [x0, z0, x1, z1, half]:
		_segments.append(value)
	var lo := Vector2i(floori((minf(x0, x1) - half) / BUCKET), floori((minf(z0, z1) - half) / BUCKET))
	var hi := Vector2i(floori((maxf(x0, x1) + half) / BUCKET), floori((maxf(z0, z1) + half) / BUCKET))
	for bx in range(lo.x, hi.x + 1):
		for bz in range(lo.y, hi.y + 1):
			var key := Vector2i(bx, bz)
			if not _buckets.has(key):
				_buckets[key] = PackedInt32Array()
			var list: PackedInt32Array = _buckets[key]
			list.append(index)
			_buckets[key] = list


## Whether a point is on a road: within half its width of its centre line.
func on_road(x: float, z: float) -> bool:
	if not has_roads:
		return false
	var key := Vector2i(floori(x / BUCKET), floori(z / BUCKET))
	if not _buckets.has(key):
		return false
	for index in _buckets[key]:
		var b: int = index * 5
		var ax: float = _segments[b]
		var az: float = _segments[b + 1]
		var dx: float = _segments[b + 2] - ax
		var dz: float = _segments[b + 3] - az
		var half: float = _segments[b + 4]
		var length2: float = dx * dx + dz * dz
		var t: float = 0.0
		if length2 > 0.0:
			t = clampf(((x - ax) * dx + (z - az) * dz) / length2, 0.0, 1.0)
		var px: float = ax + dx * t - x
		var pz: float = az + dz * t - z
		if px * px + pz * pz <= half * half:
			return true
	return false


## Whether a point is on the sand.
func on_sand(x: float, z: float) -> bool:
	if not has_sand:
		return false
	for strip in _sand:
		var from_x: PackedFloat64Array = strip.from_x
		var row: float = (z - float(strip.z0)) / float(strip.dz)
		if row < 0.0 or row > from_x.size() - 1:
			continue
		var i: int = mini(int(row), from_x.size() - 2)
		var u: float = row - i
		var to_x: PackedFloat64Array = strip.to_x
		var west: float = from_x[i] + (from_x[i + 1] - from_x[i]) * u
		var east: float = to_x[i] + (to_x[i + 1] - to_x[i]) * u
		if x >= west and x <= east:
			return true
	return false
