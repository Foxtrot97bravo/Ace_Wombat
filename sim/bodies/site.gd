## A site (Prototype missions: Front Line): an emplacement that never moves,
## built where a side holds ground (res://data/ground/sites.json): an
## anti-air gun, a coastal gun, a radar, or one of a base's core buildings.
## It's a vehicle that doesn't drive: it's in the world's vehicles, takes its
## controls as they do (only its gun's, if it has one), and is struck, seen
## and hit as they are. It sits level on the ground where it's built, dug in
## by its kind's share of its height, so only the part above the earth shows
## and takes blasts, as a dug-in vehicle's does (vehicle.gd).
extends "res://sim/bodies/vehicle.gd"

## The share of its height dug into the earth.
var dug_in: float = 0.0


func configure(site_id: String, data: Dictionary) -> RefCounted:
	# A truck drone's box and structure (truck.gd); no engine, no wheels.
	id = site_id
	name = String(data.get("name", site_id))
	var size: Array = data["size_m"]
	half = Vector3(float(size[0]), float(size[1]), float(size[2])) * 0.5
	strength = float(data["structure"])
	structure = strength
	wrecked = false
	power = 0.0
	speed = 0.0
	dug_in = float(data.get("dug_in_share", 0.0))
	covered = dug_in
	return self


## Builds it whole where the ground is at a point, level, facing a heading,
## dug in.
func place(world: RefCounted, x: float, z: float, toward: float) -> void:
	super.place(world, x, z, toward)
	up = Vector3.UP
	covered = dug_in
	was_orientation = orientation()


## A tick: it never moves; it only works its gun on the controls at `offset`
## in the packed inputs.
func drive(flat: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	was_position = position
	was_orientation = orientation()
	speed = 0.0
	if wrecked:
		return
	controls.read_from(flat, offset)
	controls.clamp_ranges()
	if has_gun:
		_work_gun(dt)
