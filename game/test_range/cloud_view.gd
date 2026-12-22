## How the test range draws a cloud puff: a heap of soft blobs, a wide flat
## one at the bottom and a few rounder ones piled on top, all inside the
## puff's own squashed ball (the shape the sim flies through), so you never
## see cloud where the sim has clear air. A few shapes, drawn at each puff's
## size.
extends RefCounted

const CloudShader = preload("res://game/test_range/cloud_view.gdshader")
const SHAPES: int = 6
## Blobs stay this far inside the unit ball, so a drawn edge is never past
## the sim's.
const INSIDE: float = 0.97

static var _shapes: Array = []
static var _material: ShaderMaterial


## Shape `k` (any whole number), one unit across each way: scale it by the
## puff's half sizes.
static func shape(k: int) -> ArrayMesh:
	if _shapes.is_empty():
		for s in SHAPES:
			_shapes.append(_make(s))
	return _shapes[posmod(k, SHAPES)]


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = CloudShader
	return _material


static func _make(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 101 + seed
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	# The base: wide and flat.
	_blob(vertices, normals, indices, Vector3(0.0, -0.3, 0.0), Vector3(0.78, 0.5, 0.78))
	# The heaps on top.
	var heaps: int = rng.randi_range(3, 4)
	for h in heaps:
		var angle: float = TAU * (h + rng.randf_range(-0.3, 0.3)) / heaps
		var out: float = rng.randf_range(0.15, 0.4)
		var centre := Vector3(out * cos(angle), rng.randf_range(0.0, 0.25), out * sin(angle))
		var radius: float = minf(rng.randf_range(0.42, 0.58), INSIDE - centre.length())
		_blob(vertices, normals, indices, centre, Vector3(radius, radius * rng.randf_range(0.8, 1.0), radius))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A ball of `half` sizes at `centre`, its normals square to its surface.
static func _blob(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, centre: Vector3, half: Vector3) -> void:
	var rings: int = 10
	var sides: int = 18
	var first: int = vertices.size()
	for r in rings + 1:
		var polar: float = PI * r / rings
		for s in sides + 1:
			var around: float = TAU * s / sides
			var unit := Vector3(sin(polar) * cos(around), cos(polar), sin(polar) * sin(around))
			vertices.append(centre + unit * half)
			normals.append(Vector3(unit.x / half.x, unit.y / half.y, unit.z / half.z).normalized())
	for r in rings:
		for s in sides:
			var a: int = first + r * (sides + 1) + s
			var b: int = a + sides + 1
			# Clockwise seen from outside: Godot's front faces.
			indices.append_array([a, b, a + 1, a + 1, b, b + 1])
