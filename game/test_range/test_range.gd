## The wireframe test range: fly the sim core with a gamepad or keyboard.
## This scene only reads sim state and feeds input. It never changes the sim.
extends Node3D

const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const FixedStepDriver = preload("res://sim/fixed_step_driver.gd")
const TickHistory = preload("res://sim/tick_history.gd")

const GRID_HALF_SIZE: float = 20000.0
const GRID_SPACING: float = 500.0
const THROTTLE_RATE: float = 0.5
const STICK_DEADZONE: float = 0.12

const KEYBOARD: Dictionary = {
	"pitch_up": KEY_S,
	"pitch_down": KEY_W,
	"roll_left": KEY_A,
	"roll_right": KEY_D,
	"yaw_left": KEY_Q,
	"yaw_right": KEY_E,
	"throttle_up": KEY_SHIFT,
	"throttle_down": KEY_CTRL,
}

var world: RefCounted
var driver: RefCounted
var history: RefCounted
var player: RefCounted = SimInput.new()
var throttle_level: float = 0.8
var _packed := PackedFloat32Array()

var _prev_position: Vector3
var _prev_rotation: Quaternion
var _cur_position: Vector3
var _cur_rotation: Quaternion

var _jet_visual: MeshInstance3D
var _camera: Camera3D
var _hud: Label


func _ready() -> void:
	_register_keyboard()
	world = SimWorld.new()
	var jet: RefCounted = JetFactory.create()
	jet.place(Vector3(0.0, 1500.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
	world.add_jet(jet)
	driver = FixedStepDriver.new(world)
	history = TickHistory.new(600)
	history.record(world.snapshot(), PackedFloat32Array())
	_packed.resize(world.input_width())

	_build_environment()
	add_child(_make_ground_grid())
	_jet_visual = _make_jet_wireframe()
	add_child(_jet_visual)
	_camera = Camera3D.new()
	_camera.far = 60000.0
	add_child(_camera)
	_camera.current = true
	_build_hud()

	_cur_position = jet.position
	_prev_position = jet.position
	_cur_rotation = jet.orientation
	_prev_rotation = jet.orientation
	_camera.position = jet.position + jet.orientation * Vector3(0.0, 4.0, 22.0)


func _process(delta: float) -> void:
	_read_controls(delta)
	player.write_to(_packed, 0)
	driver.advance(delta, _input_for_tick, _on_tick)
	var alpha: float = driver.interpolation_alpha()
	var position_now: Vector3 = _prev_position.lerp(_cur_position, alpha)
	var rotation_now: Quaternion = _prev_rotation.slerp(_cur_rotation, alpha)
	_jet_visual.transform = Transform3D(Basis(rotation_now), position_now)
	_update_camera(position_now, rotation_now, delta)
	_update_hud()


func _input_for_tick(_next_tick: int) -> PackedFloat32Array:
	return _packed


func _on_tick(sim_world: RefCounted, inputs: PackedFloat32Array) -> void:
	var jet: RefCounted = sim_world.jets[0]
	_prev_position = _cur_position
	_prev_rotation = _cur_rotation
	_cur_position = jet.position
	_cur_rotation = jet.orientation
	history.record(sim_world.snapshot(), inputs)


func _register_keyboard() -> void:
	for action in KEYBOARD:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = KEYBOARD[action]
			InputMap.action_add_event(action, event)


func _read_controls(delta: float) -> void:
	var pitch: float = Input.get_action_strength("pitch_up") - Input.get_action_strength("pitch_down")
	var roll: float = Input.get_action_strength("roll_right") - Input.get_action_strength("roll_left")
	var yaw: float = Input.get_action_strength("yaw_right") - Input.get_action_strength("yaw_left")
	var throttle_change: float = Input.get_action_strength("throttle_up") - Input.get_action_strength("throttle_down")
	var pads: Array[int] = Input.get_connected_joypads()
	if not pads.is_empty():
		var pad: int = pads[0]
		var stick_x: float = Input.get_joy_axis(pad, JOY_AXIS_LEFT_X)
		var stick_y: float = Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y)
		if absf(stick_x) > STICK_DEADZONE:
			roll += stick_x
		if absf(stick_y) > STICK_DEADZONE:
			pitch += stick_y
		if Input.is_joy_button_pressed(pad, JOY_BUTTON_RIGHT_SHOULDER):
			yaw += 1.0
		if Input.is_joy_button_pressed(pad, JOY_BUTTON_LEFT_SHOULDER):
			yaw -= 1.0
		throttle_change += Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)
	throttle_level = clampf(throttle_level + throttle_change * THROTTLE_RATE * delta, 0.0, 1.0)
	player.pitch = pitch
	player.roll = roll
	player.yaw = yaw
	player.throttle = throttle_level
	player.clamp_ranges()


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.20, 0.38, 0.70)
	sky_material.sky_horizon_color = Color(0.62, 0.72, 0.85)
	sky_material.ground_horizon_color = Color(0.45, 0.50, 0.48)
	sky_material.ground_bottom_color = Color(0.10, 0.12, 0.10)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	add_child(sun)


func _make_line_mesh(points: PackedVector3Array, color: Color) -> MeshInstance3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	return instance


func _make_ground_grid() -> MeshInstance3D:
	var points := PackedVector3Array()
	var lines: int = int(GRID_HALF_SIZE / GRID_SPACING)
	for i in range(-lines, lines + 1):
		var c: float = i * GRID_SPACING
		points.append(Vector3(c, 0.0, -GRID_HALF_SIZE))
		points.append(Vector3(c, 0.0, GRID_HALF_SIZE))
		points.append(Vector3(-GRID_HALF_SIZE, 0.0, c))
		points.append(Vector3(GRID_HALF_SIZE, 0.0, c))
	return _make_line_mesh(points, Color(0.25, 0.85, 0.45))


## A 15 m wireframe jet: fuselage, delta wing, tailplane and fin. Nose points -Z.
func _make_jet_wireframe() -> MeshInstance3D:
	var p := PackedVector3Array([
		Vector3(0, 0, -8), Vector3(0, 0, 7),
		Vector3(0, 0, -3), Vector3(-5, 0, 2.5),
		Vector3(-5, 0, 2.5), Vector3(5, 0, 2.5),
		Vector3(5, 0, 2.5), Vector3(0, 0, -3),
		Vector3(0, 0, 4.5), Vector3(-2.5, 0, 7),
		Vector3(-2.5, 0, 7), Vector3(2.5, 0, 7),
		Vector3(2.5, 0, 7), Vector3(0, 0, 4.5),
		Vector3(0, 0, 4), Vector3(0, 3, 7),
		Vector3(0, 3, 7), Vector3(0, 0, 7),
		Vector3(0, 0, -6), Vector3(0, 0.8, -4),
		Vector3(0, 0.8, -4), Vector3(0, 0.6, -1),
	])
	return _make_line_mesh(p, Color(1.0, 0.85, 0.3))


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Label.new()
	_hud.position = Vector2(24.0, 24.0)
	_hud.add_theme_font_size_override("font_size", 22)
	layer.add_child(_hud)


## A rigid chase camera: always the same distance behind the jet, at any speed.
## The jet's pose is already interpolated between ticks, so it moves smoothly.
func _update_camera(position_now: Vector3, rotation_now: Quaternion, _delta: float) -> void:
	_camera.position = position_now + rotation_now * Vector3(0.0, 4.0, 22.0)
	_camera.look_at(position_now + rotation_now * Vector3(0.0, 1.5, -40.0), rotation_now * Vector3.UP)


func _update_hud() -> void:
	var jet: RefCounted = world.jets[0]
	_hud.text = "Speed %d km/h\nAltitude %d m\nThrottle %d%%\nTick %d\nPlaceholder jet: the flight solver arrives in Stage 2" % [
		int(jet.velocity.length() * 3.6), int(jet.position.y), int(throttle_level * 100.0), world.tick]
