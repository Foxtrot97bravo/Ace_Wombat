## Things standing on the test range's ground, so there's always something
## going past, near and far, to measure speed against: woods where the ground
## shader paints its copses, trees along the hedges and on the hillsides,
## rocks on the high ground, and farm buildings among the fields. Scenery for
## now: the sim doesn't know they're there, so nothing collides with them.
##
## The ground is cut into square chunks. Each chunk's trees, rocks and
## buildings are worked out once, off the main thread, nearest the start
## first, from the same noise and field pattern the ground shader draws, so
## the woods stand on the copses and the hedge trees on the hedges; the same
## every run. Each chunk shows only within reach of the camera.
extends Node3D

const CHUNK_M: float = 1000.0
## How far each kind shows, m.
const REACH: Dictionary = {"conifer": 3000.0, "broadleaf": 3000.0, "rock": 2200.0, "house": 4500.0}
## Trees past this far, m, are drawn with a plainer mesh: a few faces each,
## where they're too small for more to show.
const TREE_DETAIL_M: float = 1500.0
## The ground shader's field pattern (terrain_view.gdshader): cells this big,
## turned this far off north, with hedges this wide either side of the line.
const FIELD_M: float = 260.0
const FIELD_TURN: float = 0.35
const HEDGE_M: float = 2.5
## No clutter on the airfield or the beach: the airfield's strip, x from..to,
## z from..to.
const AIRFIELD := Rect2(-1150.0, -3300.0, 1500.0, 9300.0)
const BEACH_M: float = 4.0
const NOISE_SIZE: int = 512

## How many chunks have their clutter in the scene, and how many to go.
var built: int = 0
var queued: int = 0

var _terrain: RefCounted
var _noise := PackedByteArray()
var _meshes: Dictionary = {}
var _materials: Dictionary = {}
var _mutex := Mutex.new()
var _done: Array = []  # [chunk x, chunk z, {kind: PackedFloat32Array}] waiting to be added
var _tasks: Array = []


## Starts working out every chunk on the map, nearest `around` first. `noise`
## is the ground shader's detail tile.
func build(terrain: RefCounted, noise: Image, around: Vector3) -> void:
	_terrain = terrain
	var base := noise.duplicate() as Image
	base.clear_mipmaps()
	base.convert(Image.FORMAT_L8)
	_noise = base.get_data()
	_make_meshes()
	var chunks: Array = []
	var x0: int = floori(terrain.origin_x / CHUNK_M)
	var z0: int = floori(terrain.origin_z / CHUNK_M)
	var x1: int = ceili((terrain.origin_x + terrain.cells_x * terrain.cell_size) / CHUNK_M)
	var z1: int = ceili((terrain.origin_z + terrain.cells_z * terrain.cell_size) / CHUNK_M)
	for cz in range(z0, z1):
		for cx in range(x0, x1):
			chunks.append(Vector2i(cx, cz))
	var at := Vector2(around.x, around.z)
	chunks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (Vector2(a) + Vector2(0.5, 0.5)).distance_squared_to(at / CHUNK_M) < (Vector2(b) + Vector2(0.5, 0.5)).distance_squared_to(at / CHUNK_M))
	queued = chunks.size()
	for chunk in chunks:
		_tasks.append(WorkerThreadPool.add_task(_work.bind(chunk.x, chunk.y)))


func _process(_delta: float) -> void:
	_mutex.lock()
	var ready: Array = _done.slice(0, 4)
	_done = _done.slice(4)
	_mutex.unlock()
	for item in ready:
		_add_chunk(item[0], item[1], item[2])
		built += 1
		queued -= 1
	if queued == 0 and not _tasks.is_empty():
		for task in _tasks:
			WorkerThreadPool.wait_for_task_completion(task)
		_tasks.clear()


func _exit_tree() -> void:
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()


func _work(cx: int, cz: int) -> void:
	var made: Dictionary = _make_chunk(cx, cz)
	_mutex.lock()
	_done.append([cx, cz, made])
	_mutex.unlock()


func _add_chunk(_cx: int, _cz: int, made: Dictionary) -> void:
	for kind in made:
		var buffer: PackedFloat32Array = made[kind]
		if buffer.is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _meshes[kind]
		multimesh.instance_count = buffer.size() / 16
		multimesh.buffer = buffer
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.material_override = _materials[kind]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Reach is measured to the middle of the chunk's box.
		instance.visibility_range_end = REACH[kind] + 0.71 * CHUNK_M
		add_child(instance)
		if _meshes.has(kind + "_far"):
			instance.visibility_range_end = TREE_DETAIL_M
			var plain := MultiMesh.new()
			plain.transform_format = MultiMesh.TRANSFORM_3D
			plain.use_colors = true
			plain.mesh = _meshes[kind + "_far"]
			plain.instance_count = multimesh.instance_count
			plain.buffer = buffer
			var far := MultiMeshInstance3D.new()
			far.multimesh = plain
			far.material_override = _materials[kind]
			far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			far.visibility_range_begin = TREE_DETAIL_M
			far.visibility_range_end = REACH[kind] + 0.71 * CHUNK_M
			add_child(far)


## One chunk's clutter: per kind, 16 floats an instance (its transform's
## three rows, then its colour), as a MultiMesh buffer takes them.
func _make_chunk(cx: int, cz: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(cx, cz)) + 1
	# Plain arrays while building: they're shared, where a packed one passed
	# to _add would be a copy.
	var out: Dictionary = {"conifer": [], "broadleaf": [], "rock": [], "house": []}
	var x0: float = cx * CHUNK_M
	var z0: float = cz * CHUNK_M
	# Woods on the copses and trees scattered on the hillsides: a jittered
	# grid 22 m apart, each point kept as the ground there asks.
	var step: float = 22.0
	var n: int = int(CHUNK_M / step)
	for j in n:
		for i in n:
			var x: float = x0 + (i + rng.randf()) * step
			var z: float = z0 + (j + rng.randf()) * step
			var ground: Dictionary = _ground(x, z)
			if ground.is_empty():
				continue
			var copse: float = smoothstep(0.64, 0.70, ground.n_mid) * ground.farmland
			var scrub: float = (1.0 - ground.farmland) * (1.0 - ground.rocky) * smoothstep(0.50, 0.78, ground.n_small) * 0.22
			var sparse: float = ground.rocky * 0.03 * (1.0 - smoothstep(0.5, 0.8, ground.slope))
			var roll: float = rng.randf()
			if roll < copse * 0.9:
				# A wood: three trees to the grid point.
				_tree(out, rng, x, z, ground, "broadleaf", 1.0)
				for extra in 2:
					var ex: float = x0 + (i + rng.randf()) * step
					var ez: float = z0 + (j + rng.randf()) * step
					_tree(out, rng, ex, ez, {"h": _terrain.height_at(ex, ez)}, "broadleaf", rng.randf_range(0.8, 1.1))
			elif roll < copse * 0.9 + scrub:
				_tree(out, rng, x, z, ground, "conifer" if ground.h > 450.0 or rng.randf() < 0.3 else "broadleaf", 0.8)
			elif roll < copse * 0.9 + scrub + sparse:
				_tree(out, rng, x, z, ground, "conifer", 0.7)
	# Trees along the hedges: points dropped onto the nearest hedge line.
	for k in 420:
		var x: float = x0 + rng.randf() * CHUNK_M
		var z: float = z0 + rng.randf() * CHUNK_M
		var on: Vector2 = _onto_hedge(x, z)
		var ground: Dictionary = _ground(on.x, on.y)
		if ground.is_empty() or ground.farmland < 0.6 or rng.randf() > 0.55:
			continue
		_tree(out, rng, on.x, on.y, ground, "broadleaf", 0.85)
	# Rocks on the high ground and steep faces, a few on the hillsides.
	step = 45.0
	n = int(CHUNK_M / step)
	for j in n:
		for i in n:
			var x: float = x0 + (i + rng.randf()) * step
			var z: float = z0 + (j + rng.randf()) * step
			var ground: Dictionary = _ground(x, z)
			if ground.is_empty() or ground.slope > 0.85:
				continue
			if rng.randf() < ground.rocky * 0.45 + (1.0 - ground.farmland) * 0.03:
				var size: float = rng.randf_range(1.5, 6.5)
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size * rng.randf_range(0.8, 1.4), size * rng.randf_range(0.5, 0.9), size))
				_add(out.rock, basis, Vector3(x, ground.h - 0.3 * size, z), _shade(rng, 0.12))
	# Farmsteads among the fields: a few buildings squared to the fields.
	for k in 50:
		var x: float = x0 + rng.randf() * CHUNK_M
		var z: float = z0 + rng.randf() * CHUNK_M
		var ground: Dictionary = _ground(x, z)
		if ground.is_empty() or ground.farmland < 0.85 or ground.slope > 0.05 or rng.randf() > 0.07:
			continue
		var buildings: int = rng.randi_range(2, 4)
		for b in buildings:
			var along: float = rng.randf_range(-35.0, 35.0)
			var across: float = rng.randf_range(-25.0, 25.0)
			var turn: float = -FIELD_TURN + (PI * 0.5 if rng.randf() < 0.4 else 0.0)
			var offset := Vector2(along, across).rotated(-FIELD_TURN)
			var bx: float = x + offset.x
			var bz: float = z + offset.y
			if AIRFIELD.has_point(Vector2(bx, bz)):
				continue
			var size := Vector3(rng.randf_range(7.0, 11.0), rng.randf_range(4.0, 6.5), rng.randf_range(10.0, 18.0))
			_add(out.house, Basis(Vector3.UP, turn).scaled(size), Vector3(bx, _terrain.height_at(bx, bz) - 0.3, bz), _shade(rng, 0.10))
	var packed: Dictionary = {}
	for kind in out:
		packed[kind] = PackedFloat32Array(out[kind])
	return packed


func _tree(out: Dictionary, rng: RandomNumberGenerator, x: float, z: float, ground: Dictionary, kind: String, scale: float) -> void:
	var height: float
	var radius: float
	if kind == "conifer":
		height = rng.randf_range(11.0, 21.0) * scale
		radius = height * rng.randf_range(0.20, 0.27)
	else:
		height = rng.randf_range(8.0, 15.0) * scale
		radius = height * rng.randf_range(0.30, 0.42)
	var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(radius, height, radius))
	_add(out[kind], basis, Vector3(x, ground.h - 0.5, z), _shade(rng, 0.16))


static func _shade(rng: RandomNumberGenerator, spread: float) -> Color:
	var v: float = 1.0 + rng.randf_range(-spread, spread)
	return Color(v * rng.randf_range(0.95, 1.05), v, v * rng.randf_range(0.92, 1.04), 1.0)


static func _add(buffer: Array, b: Basis, origin: Vector3, colour: Color) -> void:
	buffer.append_array([b.x.x, b.y.x, b.z.x, origin.x, b.x.y, b.y.y, b.z.y, origin.y, b.x.z, b.y.z, b.z.z, origin.z,
		colour.r, colour.g, colour.b, colour.a])


## What the ground is at a point, the way the ground shader sees it, or
## nothing where clutter doesn't go (the sea, the beach, the airfield).
func _ground(x: float, z: float) -> Dictionary:
	if AIRFIELD.has_point(Vector2(x, z)):
		return {}
	var h: float = _terrain.height_at(x, z)
	if h < BEACH_M:
		return {}
	var slope: float = 1.0 - _terrain.normal_at(x, z).y
	var n_big: float = _noise_at(x, z, 1100.0)
	var n_mid: float = _noise_at(x, z, 170.0)
	var n_small: float = _noise_at(x, z, 24.0)
	var farmland: float = (1.0 - smoothstep(260.0, 420.0, h + 300.0 * (n_big - 0.5))) * (1.0 - smoothstep(0.05, 0.14, slope))
	var rocky: float = maxf(smoothstep(950.0, 1250.0, h + 250.0 * (n_big - 0.5)), smoothstep(0.30, 0.55, slope + 0.2 * (n_mid - 0.5)))
	return {"h": h, "slope": slope, "n_mid": n_mid, "n_small": n_small, "farmland": farmland, "rocky": rocky}


## The ground shader's noise at a point, its tile laid this many metres
## across: bilinear, wrapping, as the GPU samples its top level.
func _noise_at(x: float, z: float, size: float) -> float:
	var u: float = fposmod(x / size, 1.0) * NOISE_SIZE - 0.5
	var v: float = fposmod(z / size, 1.0) * NOISE_SIZE - 0.5
	var i0: int = floori(u)
	var j0: int = floori(v)
	var fu: float = u - i0
	var fv: float = v - j0
	var i1: int = posmod(i0 + 1, NOISE_SIZE)
	var j1: int = posmod(j0 + 1, NOISE_SIZE)
	i0 = posmod(i0, NOISE_SIZE)
	j0 = posmod(j0, NOISE_SIZE)
	var a: float = _noise[j0 * NOISE_SIZE + i0]
	var b: float = _noise[j0 * NOISE_SIZE + i1]
	var c: float = _noise[j1 * NOISE_SIZE + i0]
	var d: float = _noise[j1 * NOISE_SIZE + i1]
	return lerpf(lerpf(a, b, fu), lerpf(c, d, fu), fv) / 255.0


## A point moved onto the nearest hedge of the ground shader's fields.
static func _onto_hedge(x: float, z: float) -> Vector2:
	var c: float = cos(FIELD_TURN)
	var s: float = sin(FIELD_TURN)
	var q := Vector2(c * x - s * z, s * x + c * z)
	var cell := Vector2(floorf(q.x / FIELD_M), floorf(q.y / FIELD_M))
	var f := Vector2(q.x / FIELD_M - cell.x, q.y / FIELD_M - cell.y)
	var split_across: bool = _hash(cell) >= 0.5
	var cut: float = 0.3 + 0.4 * _hash(cell + Vector2(17.3, 17.3))
	# The nearest of the cell's four sides and its cut line.
	var best: float = f.x
	var to := Vector2(0.0, f.y)
	if 1.0 - f.x < best:
		best = 1.0 - f.x
		to = Vector2(1.0, f.y)
	if f.y < best:
		best = f.y
		to = Vector2(f.x, 0.0)
	if 1.0 - f.y < best:
		best = 1.0 - f.y
		to = Vector2(f.x, 1.0)
	var along_cut: float = absf(f.y - cut) if split_across else absf(f.x - cut)
	if along_cut < best:
		to = Vector2(f.x, cut) if split_across else Vector2(cut, f.y)
	var on := (cell + to) * FIELD_M
	return Vector2(c * on.x + s * on.y, -s * on.x + c * on.y)


## The ground shader's hash, so the fields split the same way.
static func _hash(p: Vector2) -> float:
	var p3 := Vector3(_fract(p.x * 0.1031), _fract(p.y * 0.1031), _fract(p.x * 0.1031))
	p3 += Vector3.ONE * p3.dot(Vector3(p3.y, p3.z, p3.x) + Vector3.ONE * 33.33)
	return _fract((p3.x + p3.y) * p3.z)


static func _fract(v: float) -> float:
	return v - floorf(v)


func _make_meshes() -> void:
	var trunk := Color(0.26, 0.19, 0.12)
	_meshes["conifer"] = _mesh([_cylinder(0.0, 0.22, 0.09, 6, trunk), _cone(0.15, 0.62, 1.0, 8, Color(0.11, 0.21, 0.10)),
		_cone(0.45, 1.0, 0.72, 8, Color(0.12, 0.23, 0.11))])
	_meshes["broadleaf"] = _mesh([_cylinder(0.0, 0.42, 0.08, 5, trunk), _blob(Vector3(0.0, 0.66, 0.0), Vector3(1.0, 0.36, 1.0), Color(0.17, 0.28, 0.11), 3, false)])
	_meshes["conifer_far"] = _mesh([_cone(0.15, 1.0, 0.85, 6, Color(0.11, 0.22, 0.10), false)])
	_meshes["broadleaf_far"] = _mesh([_bipyramid(0.30, 0.66, 1.02, 1.0, 6, Color(0.17, 0.28, 0.11))])
	_meshes["rock"] = _mesh([_blob(Vector3(0.0, 0.0, 0.0), Vector3(0.5, 0.5, 0.5), Color(0.46, 0.44, 0.40), 11, false)])
	_meshes["house"] = _mesh([_box(Vector3(0.0, 0.5, 0.0), Vector3(0.5, 0.5, 0.5), Color(0.80, 0.76, 0.68)), _roof(Color(0.47, 0.22, 0.16))])
	for kind in ["conifer", "broadleaf", "rock", "house"]:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 1.0
		_materials[kind] = material


## A mesh from triangle lists, each [PackedVector3Array, Color], flat shaded.
## Each triangle is turned to face out from its part's middle (Godot's front
## faces wind clockwise), so the parts can be listed in any order.
static func _mesh(parts: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	for part in parts:
		var points: PackedVector3Array = part[0]
		var middle := Vector3.ZERO
		for point in points:
			middle += point
		middle /= maxf(points.size(), 1.0)
		for k in range(0, points.size(), 3):
			var a: Vector3 = points[k]
			var b: Vector3 = points[k + 1]
			var c: Vector3 = points[k + 2]
			var normal: Vector3 = (c - a).cross(b - a).normalized()
			if normal.dot((a + b + c) / 3.0 - middle) < 0.0:
				var swap: Vector3 = b
				b = c
				c = swap
				normal = -normal
			for point in [a, b, c]:
				vertices.append(point)
				normals.append(normal)
				colours.append(part[1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _ring(y: float, r: float, sides: int) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for k in sides:
		var a: float = TAU * k / sides
		ring.append(Vector3(r * cos(a), y, r * sin(a)))
	return ring


static func _cone(y0: float, y1: float, r: float, sides: int, colour: Color, base: bool = true) -> Array:
	var ring: PackedVector3Array = _ring(y0, r, sides)
	var tip := Vector3(0.0, y1, 0.0)
	var points := PackedVector3Array()
	for k in sides:
		var a: Vector3 = ring[k]
		var b: Vector3 = ring[(k + 1) % sides]
		points.append_array([a, tip, b])
		if base:
			points.append_array([a, b, Vector3(0.0, y0, 0.0)])
	return [points, colour]


## Two cones base to base: a far tree's crown in a dozen faces.
static func _bipyramid(y0: float, y_mid: float, y1: float, r: float, sides: int, colour: Color) -> Array:
	var ring: PackedVector3Array = _ring(y_mid, r, sides)
	var points := PackedVector3Array()
	for k in sides:
		var a: Vector3 = ring[k]
		var b: Vector3 = ring[(k + 1) % sides]
		points.append_array([a, Vector3(0.0, y1, 0.0), b, a, b, Vector3(0.0, y0, 0.0)])
	return [points, colour]


static func _cylinder(y0: float, y1: float, r: float, sides: int, colour: Color) -> Array:
	var low: PackedVector3Array = _ring(y0, r, sides)
	var high: PackedVector3Array = _ring(y1, r, sides)
	var points := PackedVector3Array()
	for k in sides:
		var n: int = (k + 1) % sides
		points.append_array([low[k], high[k], high[n], low[k], high[n], low[n]])
	return [points, colour]


## A lumpy ball: an icosahedron, split once if `split`, each corner pushed in
## or out. Unsplit it's 20 faces, cheap enough for thousands.
static func _blob(centre: Vector3, half: Vector3, colour: Color, seed: int, split: bool = true) -> Array:
	var t: float = (1.0 + sqrt(5.0)) / 2.0
	var corners: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var pushed: Dictionary = {}
	var points := PackedVector3Array()
	for face in faces:
		var a: Vector3 = corners[face[0]].normalized()
		var b: Vector3 = corners[face[1]].normalized()
		var c: Vector3 = corners[face[2]].normalized()
		var ab: Vector3 = (a + b).normalized()
		var bc: Vector3 = (b + c).normalized()
		var ca: Vector3 = (c + a).normalized()
		for tri in ([[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]] if split else [[a, b, c]]):
			for p in tri:
				var key: Vector3i = Vector3i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0))
				if not pushed.has(key):
					pushed[key] = rng.randf_range(0.82, 1.12)
				points.append(centre + p * half * pushed[key])
	return [points, colour]


static func _box(centre: Vector3, half: Vector3, colour: Color) -> Array:
	var c: Array = []
	for k in 8:
		c.append(centre + Vector3(half.x * (1 if k & 1 else -1), half.y * (1 if k & 2 else -1), half.z * (1 if k & 4 else -1)))
	var points := PackedVector3Array()
	for quad in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		points.append_array([c[quad[0]], c[quad[1]], c[quad[2]], c[quad[0]], c[quad[2]], c[quad[3]]])
	return [points, colour]


## A gable roof on the unit box, ridge along z.
static func _roof(colour: Color) -> Array:
	var l0 := Vector3(-0.56, 1.0, -0.56)
	var r0 := Vector3(0.56, 1.0, -0.56)
	var l1 := Vector3(-0.56, 1.0, 0.56)
	var r1 := Vector3(0.56, 1.0, 0.56)
	var ridge0 := Vector3(0.0, 1.55, -0.56)
	var ridge1 := Vector3(0.0, 1.55, 0.56)
	var points := PackedVector3Array([l0, ridge0, ridge1, l0, ridge1, l1, r0, r1, ridge1, r0, ridge1, ridge0,
		l0, r0, ridge0, l1, ridge1, r1])
	return [points, colour]
