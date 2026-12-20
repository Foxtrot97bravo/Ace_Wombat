## A jet's 3D model, posed from the sim: the airframe where the jet is; the
## ailerons, elevators and rudder at the sim's angles; the gear and hook where
## they are in their travel; each strut squeezed as far as the ground pushes
## it, the wheels rolling and the nose wheel steering; and the turbine turning
## with the engine. The model is read from its glTF file as the game runs, so
## it needs no import step. Reads the sim; changes nothing in it.
extends Node3D

const SimConstants = preload("res://sim/sim_constants.gd")

## The model file for each airframe that has one.
const MODELS: Dictionary = {"light_fighter": "res://art/light_fighter/light_fighter.glb"}
## The sim's gear struts by name, and the model's parts each one moves.
const STRUTS: Dictionary = {"nose": "gear_nose", "left main": "gear_main_left", "right main": "gear_main_right"}
## How the control surfaces follow the sim: which way each one's trailing
## edge moves for a positive angle, and which of the jet's angles it takes,
## with its sign.
const SURFACES: Array = [
	{"part": "aileron_left", "moves": Vector3.DOWN, "angle": "aileron", "sign": 1.0},
	{"part": "aileron_right", "moves": Vector3.DOWN, "angle": "aileron", "sign": -1.0},
	{"part": "elevator_left", "moves": Vector3.DOWN, "angle": "elevator", "sign": -1.0},
	{"part": "elevator_right", "moves": Vector3.DOWN, "angle": "elevator", "sign": -1.0},
	{"part": "rudder", "moves": Vector3.RIGHT, "angle": "rudder", "sign": 1.0},
]
## The turbine's turns a second at idle and at full military power: slow
## enough to see.
const TURBINE_IDLE_TURNS_S: float = 2.0
const TURBINE_FULL_TURNS_S: float = 9.0

## Each model file, read once and packed; every jet of a kind is an instance
## of it, sharing its meshes and textures.
static var _templates: Dictionary = {}

var scene: Node3D
## The model's parts by name.
var parts: Dictionary = {}
var _rest: Dictionary = {}
var _gear_down: Animation
var _hook_down: Animation
var _animated: Node
var _surfaces: Array = []
var _struts: Array = []
var _turbine: Node3D
var _turbine_axis := Vector3.BACK
var _turbine_angle: float = 0.0


static func has_model(airframe_id: String) -> bool:
	return MODELS.has(airframe_id)


## Reads the model for an airframe and builds it under this node. False if
## the airframe has no model or its file can't be read.
func build(airframe_id: String) -> bool:
	var path: String = MODELS.get(airframe_id, "")
	if path == "":
		return false
	var template: PackedScene = _templates.get(path)
	if template == null:
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(path, state) != OK:
			return false
		var generated: Node = document.generate_scene(state)
		if generated == null:
			return false
		template = PackedScene.new()
		var packed: Error = template.pack(generated)
		generated.free()
		if packed != OK:
			return false
		_templates[path] = template
	scene = template.instantiate() as Node3D
	if scene == null:
		return false
	add_child(scene)
	_index(scene)
	var player: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
	if player != null:
		_animated = player.get_node(player.root_node)
		_gear_down = player.get_animation("gear_down") if player.has_animation("gear_down") else null
		_hook_down = player.get_animation("hook_down") if player.has_animation("hook_down") else null
		player.stop()
	for surface in SURFACES:
		var node: Node3D = parts.get(surface.part)
		if node == null:
			continue
		var axis: Vector3 = _extra_vector(node, "hinge_axis_local", Vector3.RIGHT)
		_surfaces.append({"node": node, "axis": axis, "turn": _turn_sign(node, _to_body(node), axis, surface.moves),
			"angle": surface.angle, "sign": surface.sign})
	for strut_name in STRUTS:
		var prefix: String = STRUTS[strut_name]
		var lower: Node3D = parts.get(prefix + "_leg_lower")
		var wheel: Node3D = parts.get(prefix + "_wheel")
		if lower == null or wheel == null:
			continue
		var steering: float = float(_extras(lower).get("steering_degrees", 0.0))
		_struts.append({
			"name": strut_name, "lower": lower, "wheel": wheel,
			"slide": _extra_vector(lower, "compression_axis_local", Vector3.UP),
			"spin": _extra_vector(wheel, "spin_axis_local", Vector3.RIGHT),
			"radius": _radius(wheel), "steers": steering > 0.0,
			"squeeze": 0.0, "roll": 0.0,
		})
	_turbine = parts.get("engine_turbine")
	if _turbine != null:
		_turbine_axis = _extra_vector(_turbine, "spin_axis_local", Vector3.BACK)
	return true


## After each sim tick: how far each strut is squeezed, how far each wheel
## has rolled, and how far the turbine has turned, from the jet's state.
func advance(jet: RefCounted, world: RefCounted) -> void:
	var dt: float = SimConstants.DT
	var down: Vector3 = jet.orientation * Vector3.DOWN
	var forward: Vector3 = jet.orientation * Vector3.FORWARD
	var heading: Vector3 = Vector3(forward.x, 0.0, forward.z).normalized()
	for strut in _struts:
		var squeeze: float = 0.0
		var sim: Dictionary = _sim_strut(jet, strut.name)
		if not sim.is_empty() and jet.gear_position >= 1.0 and not jet.crashed and down.y < -0.2:
			var bottom: Vector3 = jet.world_point(sim.attach) + down * sim.stroke
			var ground: float = world.structures.surface_at(bottom.x, bottom.z, world.terrain)[0]
			if bottom.y <= ground:
				squeeze = minf((ground - bottom.y) / -down.y, sim.stroke)
		strut.squeeze = squeeze
		if squeeze > 0.0:
			# The wheel rolls with its own speed along the way it points: the
			# jet's, plus what the jet's turning adds out where the wheel is.
			var way: Vector3 = heading.rotated(Vector3.UP, -jet.nose_steering()) if strut.steers else heading
			var contact: Vector3 = jet.world_point(sim.attach) + down * (sim.stroke - squeeze)
			var spin: Vector3 = jet.orientation * jet.angular_velocity
			var speed: float = (jet.velocity + spin.cross(contact - jet.position)).dot(way)
			strut.roll = fposmod(strut.roll - speed * dt / strut.radius, TAU)
	var turns: float = 0.0 if jet.killed or jet.crashed else lerpf(TURBINE_IDLE_TURNS_S, TURBINE_FULL_TURNS_S, jet.core_spool)
	_turbine_angle = fposmod(_turbine_angle + TAU * turns * dt, TAU)


## Each frame: the model where the jet is (`pose` is the jet's centre of mass
## and attitude) and every moving part as the sim has it.
func pose(jet: RefCounted, at: Transform3D) -> void:
	# The model's origin is the body origin; the jet's position is its centre
	# of mass, which stores can move.
	transform = Transform3D(at.basis, at.origin - at.basis * jet.center_of_mass)
	for surface in _surfaces:
		var node: Node3D = surface.node
		var rest: Transform3D = _rest[node]
		var angle: float = float(jet.get(surface.angle)) * surface.sign * surface.turn
		node.transform = Transform3D(rest.basis * Basis(surface.axis, angle), rest.origin)
	_play(_gear_down, jet.gear_position)
	_play(_hook_down, jet.hook_position)
	for strut in _struts:
		var lower: Node3D = strut.lower
		var rest: Transform3D = _rest[lower]
		var steer := Basis.IDENTITY
		if strut.steers and strut.squeeze > 0.0:
			steer = Basis(strut.slide, -jet.nose_steering())
		lower.transform = Transform3D(rest.basis * steer, rest.origin + rest.basis * (strut.slide * strut.squeeze))
		var wheel: Node3D = strut.wheel
		var wheel_rest: Transform3D = _rest[wheel]
		wheel.transform = Transform3D(wheel_rest.basis * Basis(strut.spin, strut.roll), wheel_rest.origin)
	if _turbine != null:
		var turbine_rest: Transform3D = _rest[_turbine]
		_turbine.transform = Transform3D(turbine_rest.basis * Basis(_turbine_axis, _turbine_angle), turbine_rest.origin)


## An animation posed at a share of its length, 0 stowed to 1 fully out.
func _play(animation: Animation, share: float) -> void:
	if animation == null or _animated == null:
		return
	var time: float = clampf(share, 0.0, 1.0) * animation.length
	for track in animation.get_track_count():
		var node: Node3D = _animated.get_node_or_null(animation.track_get_path(track)) as Node3D
		if node == null:
			continue
		match animation.track_get_type(track):
			Animation.TYPE_POSITION_3D:
				node.position = animation.position_track_interpolate(track, time)
			Animation.TYPE_ROTATION_3D:
				node.quaternion = animation.rotation_track_interpolate(track, time)
			Animation.TYPE_SCALE_3D:
				node.scale = animation.scale_track_interpolate(track, time)


func _index(node: Node) -> void:
	if node is Node3D:
		parts[String(node.name)] = node
		_rest[node] = (node as Node3D).transform
	for child in node.get_children():
		_index(child)


static func _sim_strut(jet: RefCounted, strut_name: String) -> Dictionary:
	for strut in jet.gear:
		if strut.name == strut_name:
			return strut
	return {}


static func _extras(node: Node) -> Dictionary:
	return node.get_meta("extras", {}) if node.has_meta("extras") else {}


static func _extra_vector(node: Node, key: String, fallback: Vector3) -> Vector3:
	var v: Variant = _extras(node).get(key)
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2])).normalized()
	return fallback


## A part's turn in the jet's axes: its own and its parents' up to the model.
func _to_body(node: Node3D) -> Basis:
	var basis: Basis = node.transform.basis
	var parent: Node = node.get_parent()
	while parent != null and parent != self:
		if parent is Node3D:
			basis = (parent as Node3D).transform.basis * basis
		parent = parent.get_parent()
	return basis


## Which way to turn a part about its hinge so its trailing edge moves the
## given way (in the jet's axes) for a positive angle: +1 or -1, from where
## the part's aftmost corner lies from its hinge. `to_body` turns the part's
## own axes into the jet's.
static func _turn_sign(node: Node3D, to_body: Basis, axis: Vector3, moves: Vector3) -> float:
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node == null or mesh_node.mesh == null:
		return 1.0
	var box: AABB = mesh_node.mesh.get_aabb()
	var trailing: Vector3 = box.position
	for k in 8:
		var corner: Vector3 = box.get_endpoint(k)
		if (to_body * corner).z > (to_body * trailing).z:
			trailing = corner
	var swing: Vector3 = to_body * axis.cross(trailing)
	return 1.0 if swing.dot(moves) >= 0.0 else -1.0


static func _radius(wheel: Node3D) -> float:
	var mesh_node: MeshInstance3D = wheel as MeshInstance3D
	if mesh_node == null or mesh_node.mesh == null:
		return 0.3
	var size: Vector3 = mesh_node.mesh.get_aabb().size
	return maxf(0.5 * maxf(size.y, size.z), 0.05)
