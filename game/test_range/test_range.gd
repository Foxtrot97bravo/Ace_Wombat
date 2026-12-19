## The wireframe test range: fly the sim core with a gamepad, or with the
## keyboard and mouse. This scene only reads sim state and feeds input; it
## never changes the sim.
##
## Gamepad: left stick flies, triggers set the throttle, bumpers yaw.
## Keyboard and mouse: click to fly with the mouse (it moves the stick and
## springs back to centre), W/S and A/D also fly, Q/E yaw, Shift/Ctrl
## throttle, Esc frees the mouse. H switches Hardcore (assists off) on and
## off. R, or A or Start on a gamepad, flies again after a crash.
extends Node3D

const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const FixedStepDriver = preload("res://sim/fixed_step_driver.gd")
const TickHistory = preload("res://sim/tick_history.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TerrainShader = preload("res://game/test_range/terrain_view.gdshader")

const TERRAIN_FILE: String = "res://data/terrain/test_range.terrain"
const WIND_FILE: String = "res://data/weather/test_range_wind.json"
const SPAWN_POSITION := Vector3(0.0, 1500.0, 0.0)
const SPAWN_VELOCITY := Vector3(0.0, 0.0, -200.0)
## Nose up by the angle of attack that holds 1 G at the spawn speed.
const SPAWN_ATTITUDE := Quaternion(Vector3.RIGHT, 0.05)
const THROTTLE_RATE: float = 0.5
const STICK_DEADZONE: float = 0.12
const STICK_RATE: float = 3.0  # full travel per second, for keyboard flying
const MOUSE_SENSITIVITY: float = 0.004  # stick travel per pixel
const MOUSE_RECENTER: float = 1.5  # stick travel per second back to centre

const KEYBOARD: Dictionary = {
	"pitch_up": KEY_S,
	"pitch_down": KEY_W,
	"roll_left": KEY_A,
	"roll_right": KEY_D,
	"yaw_left": KEY_Q,
	"yaw_right": KEY_E,
	"throttle_up": KEY_SHIFT,
	"throttle_down": KEY_CTRL,
	"fly_again": KEY_R,
	"hardcore": KEY_H,
}

var world: RefCounted
var driver: RefCounted
var history: RefCounted
var player: RefCounted = SimInput.new()
var throttle_level: float = 0.8
var _packed := PackedFloat32Array()
var _key_stick := Vector3.ZERO  # pitch, roll, yaw from the keys, rate-limited
var _mouse_stick := Vector2.ZERO  # roll (x) and pitch (y) from the mouse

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
	var terrain := Terrain.new()
	if terrain.load_file(TERRAIN_FILE):
		world.terrain = terrain
	world.wind.configure(DataFiles.load_json(WIND_FILE).get("layers", []))
	var jet: RefCounted = JetFactory.create()
	jet.place(SPAWN_POSITION, SPAWN_VELOCITY, SPAWN_ATTITUDE)
	world.add_jet(jet)
	jet.measure(world)
	driver = FixedStepDriver.new(world)
	history = TickHistory.new(600)
	history.record(world.snapshot(), PackedFloat32Array())
	_packed.resize(world.input_width())

	_build_environment()
	add_child(_make_terrain_mesh(world.terrain))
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
	if world.jets[0].crashed and _fly_again_pressed():
		_fly_again()
	if Input.is_action_just_pressed("hardcore"):
		world.jets[0].assists = not world.jets[0].assists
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


func _fly_again_pressed() -> bool:
	if Input.is_action_just_pressed("fly_again"):
		return true
	for pad in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(pad, JOY_BUTTON_START) or Input.is_joy_button_pressed(pad, JOY_BUTTON_A):
			return true
	return false


## Back to the spawn point over the airfield. The test range only: in a match,
## respawns go through the sim like everything else.
func _fly_again() -> void:
	var jet: RefCounted = world.jets[0]
	jet.place(SPAWN_POSITION, SPAWN_VELOCITY, SPAWN_ATTITUDE)
	jet.measure(world)
	throttle_level = 0.8
	_cur_position = jet.position
	_prev_position = jet.position
	_cur_rotation = jet.orientation
	_prev_rotation = jet.orientation
	history = TickHistory.new(600)
	history.record(world.snapshot(), PackedFloat32Array())


func _register_keyboard() -> void:
	for action in KEYBOARD:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = KEYBOARD[action]
			InputMap.action_add_event(action, event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_mouse_stick = Vector2.ZERO
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Mouse forward pushes the stick forward; mouse right rolls right.
		_mouse_stick = (_mouse_stick + event.relative * MOUSE_SENSITIVITY).limit_length(1.0)


func _read_controls(delta: float) -> void:
	# Keys are all-or-nothing, so their stick moves at a finite rate.
	var key_target := Vector3(
		Input.get_action_strength("pitch_up") - Input.get_action_strength("pitch_down"),
		Input.get_action_strength("roll_right") - Input.get_action_strength("roll_left"),
		Input.get_action_strength("yaw_right") - Input.get_action_strength("yaw_left"))
	_key_stick = _key_stick.move_toward(key_target, STICK_RATE * delta)
	_mouse_stick = _mouse_stick.move_toward(Vector2.ZERO, MOUSE_RECENTER * delta)
	var pitch: float = _key_stick.x + _mouse_stick.y
	var roll: float = _key_stick.y + _mouse_stick.x
	var yaw: float = _key_stick.z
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
	player.pitch = clampf(pitch, -1.0, 1.0)
	player.roll = clampf(roll, -1.0, 1.0)
	player.yaw = clampf(yaw, -1.0, 1.0)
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
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.62, 0.70, 0.80)
	environment.fog_density = 0.00004
	environment.fog_sky_affect = 0.0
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


## The sim's own terrain triangles, split along the same diagonals, so what
## you see is exactly what you hit.
func _make_terrain_mesh(terrain: RefCounted) -> MeshInstance3D:
	var nx: int = terrain.cells_x + 1
	var nz: int = terrain.cells_z + 1
	var cs: float = terrain.cell_size
	var h: PackedFloat32Array = terrain.heights
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	vertices.resize(nx * nz)
	normals.resize(nx * nz)
	for j in nz:
		for i in nx:
			var k: int = j * nx + i
			vertices[k] = Vector3(terrain.origin_x + i * cs, h[k], terrain.origin_z + j * cs)
			var left: float = h[j * nx + maxi(i - 1, 0)]
			var right: float = h[j * nx + mini(i + 1, nx - 1)]
			var up: float = h[maxi(j - 1, 0) * nx + i]
			var down: float = h[mini(j + 1, nz - 1) * nx + i]
			normals[k] = Vector3(left - right, 2.0 * cs, up - down).normalized()
	var indices := PackedInt32Array()
	indices.resize(terrain.cells_x * terrain.cells_z * 6)
	var n: int = 0
	for j in terrain.cells_z:
		for i in terrain.cells_x:
			var a: int = j * nx + i
			indices[n] = a
			indices[n + 1] = a + 1
			indices[n + 2] = a + nx + 1
			indices[n + 3] = a
			indices[n + 4] = a + nx + 1
			indices[n + 5] = a + nx
			n += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = TerrainShader
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	return instance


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
	var speed: float = jet.velocity.length()
	var ground: float = world.terrain.height_at(jet.position.x, jet.position.z)
	var afterburner: String = "   Afterburner %d%%" % roundi(jet.afterburner * 100.0) if jet.afterburner > 0.005 else ""
	var lines: PackedStringArray = [
		"Speed %d km/h   Mach %.2f" % [roundi(speed * 3.6), speed / Atmosphere.speed_of_sound(jet.position.y)],
		"Altitude %d m   Above ground %d m" % [roundi(jet.position.y), roundi(jet.position.y - ground)],
		"G %.1f   Angle of attack %.1f°" % [jet.load_factor, rad_to_deg(jet.alpha)],
		"Throttle %d%%%s" % [roundi(throttle_level * 100.0), afterburner],
		"Tick %d   %s" % [world.tick, jet.display_name],
		"%s   Stick %+.2f pitch, %+.2f roll   (H switches)" % ["Assists on" if jet.assists else "HARDCORE: assists off", player.pitch, player.roll],
	]
	if jet.crashed:
		lines.append("")
		lines.append("Crashed. Press R, or A or Start on a gamepad, to fly again.")
	_hud.text = "\n".join(lines)
