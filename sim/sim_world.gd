## The simulation world: every body, stepped on one fixed 120 Hz tick.
## No rendering, no frame rate and no input devices live here.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const Structures = preload("res://sim/world/structures.gd")
const WindField = preload("res://sim/air/wind_field.gd")

var tick: int = 0
var jets: Array = []
## Solid ground: flat at sea level until a map's terrain is loaded.
var terrain: RefCounted
## Runways and the carrier: none until a map's structures are loaded.
var structures: RefCounted = Structures.new()
## Wind by altitude: calm until a map's weather is loaded.
var wind: RefCounted = WindField.new()
var _flat_inputs := PackedFloat32Array()


func _init() -> void:
	terrain = Terrain.new()
	terrain.make_flat(0.0)


func add_jet(jet: RefCounted) -> int:
	jets.append(jet)
	_flat_inputs.resize(jets.size() * SimInput.FIELDS)
	return jets.size() - 1


func input_width() -> int:
	return jets.size() * SimInput.FIELDS


## Steps one tick from live inputs: an Array with one SimInput per jet.
## Inputs are packed to 32-bit floats first, so a live flight and its replay
## match exactly. Returns the packed inputs that were applied.
func step(inputs: Array) -> PackedFloat32Array:
	for i in jets.size():
		var offset: int = i * SimInput.FIELDS
		if i < inputs.size() and inputs[i] != null:
			inputs[i].write_to(_flat_inputs, offset)
		else:
			for f in SimInput.FIELDS:
				_flat_inputs[offset + f] = 0.0
	step_flat(_flat_inputs)
	return _flat_inputs.duplicate()


## Steps one tick from packed inputs. Every replay and rewind uses this path.
## Every moving body checks the whole path it moved this tick against the
## terrain and the structures, so nothing skips through them at any speed.
func step_flat(flat: PackedFloat32Array) -> void:
	for i in jets.size():
		var jet: RefCounted = jets[i]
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
	tick += 1


func _first_hit(p0: Vector3, p1: Vector3, clearance: float) -> float:
	var t: float = terrain.first_hit(p0, p1, clearance)
	var h: float = structures.first_hit(p0, p1, clearance)
	if h >= 0.0 and (t < 0.0 or h < t):
		return h
	return t


## The whole world's state as one array: the tick, then every body in order.
func snapshot() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.append(float(tick))
	for jet in jets:
		jet.write_state(out)
	return out


func restore(state: PackedFloat64Array) -> void:
	tick = int(state[0])
	var offset: int = 1
	for jet in jets:
		offset = jet.read_state(state, offset)
