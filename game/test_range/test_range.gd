## The wireframe test range: fly the sim core with a gamepad, or with the
## keyboard and mouse. This scene only reads sim state and feeds input; it
## never changes the sim.
##
## Gamepad: left stick flies, triggers set the throttle, bumpers yaw (and
## steer the nose wheel on the ground), X holds the brakes, D-pad up and down
## work the gear and the hook, Back starts somewhere else. B fires a missile,
## Y the gun, A ripples rockets, a click of the right stick lets go of the
## bomb, D-pad left drops a flare and D-pad right chaff.
## Keyboard and mouse: click to fly with the mouse (it moves the stick and
## springs back to centre), W/S and A/D also fly, Q/E yaw and steer,
## Shift/Ctrl throttle, B brakes, G gear, K hook, Esc frees the mouse.
## Space fires a missile; F or the left mouse button the gun; T or the right
## mouse button ripples rockets; V lets go of the bomb; X drops a flare and C
## chaff.
## H switches Hardcore (assists off) on and off. 1 to 4 start in the air,
## on the runway, on final to the runway, or on final to the carrier. 7, 8
## and 9 start a fight against an AI pilot: a Rookie, a Veteran or an Ace in
## the same jet as yours; 5 flies you and three AI wingmen against the
## Rival Squadron's four Aces. R, or A or Start on a gamepad, flies again
## after a crash, into the same start or fight.
##
## Your jet carries a rocket pod under each wing and a heavy bomb on the
## centreline, put back every time you start. Truck drones to hit are parked
## on the flat ground past the runway's north end.
extends Node3D

const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const RivalSquadron = preload("res://sim/missions/rival_squadron.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const FixedStepDriver = preload("res://sim/fixed_step_driver.gd")
const TickHistory = preload("res://sim/tick_history.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TerrainShader = preload("res://game/test_range/terrain_view.gdshader")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const VignetteShader = preload("res://game/test_range/g_vignette.gdshader")
const SoundMixer = preload("res://game/test_range/sound_mixer.gd")
const Feedback = preload("res://game/feedback/feedback.gd")
const JetModel = preload("res://game/models/jet_model.gd")
const StormCell = preload("res://sim/air/storm_cell.gd")
const TracerPaths = preload("res://game/test_range/tracer_paths.gd")
const Gunsight = preload("res://sim/bodies/gunsight.gd")
const Hitboxes = preload("res://sim/world/hitboxes.gd")
const Killcam = preload("res://game/killcam.gd")
const OrdnanceView = preload("res://game/test_range/ordnance_view.gd")
const AirSpecks = preload("res://game/test_range/air_specks.gd")
const GroundClutter = preload("res://game/test_range/ground_clutter.gd")
const CloudView = preload("res://game/test_range/cloud_view.gd")
const CloudPuff = preload("res://sim/air/cloud_puff.gd")
const Telemetry = preload("res://sim/telemetry.gd")
## After you go down, the sim runs on this long before the killcam plays.
const KILLCAM_DELAY_TICKS: int = 60
const DRONE_NAMES: Array[String] = ["the turning drone", "the jinking drone", "the straight drone"]
## Tracers: how long an ended round's tracer stays drawn, in ticks, and how
## many of its last points make the streak.
const TRACER_FADE_TICKS: int = 12
## How long a spark shows where a round hit, ticks.
const SPARK_TICKS: int = 10
const TRACER_STREAK: int = 4

const TERRAIN_FILE: String = "res://data/terrain/test_range.terrain"
const MAP_FILE: String = "res://data/maps/test_range.json"
const WEATHER_FILE: String = "res://data/weather/test_range_weather.json"
## Cloud puffs at fight height, added to the weather above.
const CLOUD_FIELD_FILE: String = "res://data/weather/test_range_cloud_field.json"
## Cloud as drawn: storm cells dark, cloud banks pale.
const STORM_COLOR := Color(0.24, 0.26, 0.31, 0.9)
const BANK_COLOR := Color(0.86, 0.88, 0.92, 0.7)
## Clear-air haze, and how fast the view closes in and opens up again as the
## camera goes in and out of cloud (per second).
const HAZE_DENSITY: float = 0.00004
const HAZE_COLOR := Color(0.62, 0.70, 0.80)
const CLOUD_FOG_COLOR := Color(0.70, 0.72, 0.76)
const STORM_FOG_COLOR := Color(0.27, 0.29, 0.33)
## The flight instruments drawn over the view: green, edged in black so they
## read against sky, ground and cloud.
const HUD_GREEN := Color(0.6, 1.0, 0.6)
const HUD_EDGE := Color(0.0, 0.0, 0.0, 0.7)
const FOG_RATE: float = 4.0
## The AI pilots' home in the test range's fights: over the airfield.
const SPAWN_POSITION := Vector3(0.0, 1500.0, 0.0)
## The Air start: low over the farmland south-east of the airfield, heading
## north at 450 m (about 330 m above the fields), under the cloud field, with
## the woods, farms and the 700 m tower going past. The ridge 9 km ahead
## (about 1,100 m) comes up in about 22 s at the start's speed: climb over it
## into the clouds or turn away.
const AIR_START := Vector3(2000.0, 450.0, 5000.0)
const SPAWN_VELOCITY := Vector3(0.0, 0.0, -200.0)
## Nose up by the angle of attack that holds 1 G at the spawn speed.
const SPAWN_NOSE_UP: float = 0.05
const SPAWN_ATTITUDE := Quaternion(Vector3.RIGHT, SPAWN_NOSE_UP)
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
	"brakes": KEY_B,
	"gear": KEY_G,
	"hook": KEY_K,
	"fire_missile": KEY_SPACE,
	"fire_gun": KEY_F,
	"fire_rockets": KEY_T,
	"release_store": KEY_V,
	"drop_flare": KEY_X,
	"drop_chaff": KEY_C,
	"start_air": KEY_1,
	"start_runway": KEY_2,
	"start_final": KEY_3,
	"start_carrier": KEY_4,
	"fight_rookie": KEY_7,
	"fight_veteran": KEY_8,
	"fight_ace": KEY_9,
	"rival_squadron": KEY_5,
	"switch_feel": KEY_0,
}

## The flight feel the test range flies while it's being tuned (the Build
## plan's Flight feel stage); the 0 key switches between it and the jets as
## their airframes say.
const FEEL_FILE: String = "res://data/feel/test_build.json"

## The starts, in the order Back cycles them: the last three are fights.
enum Start { AIR, RUNWAY, FINAL, CARRIER, FIGHT_ROOKIE, FIGHT_VETERAN, FIGHT_ACE, SQUADRON }
const START_ACTIONS: Array[String] = ["start_air", "start_runway", "start_final", "start_carrier", "fight_rookie", "fight_veteran", "fight_ace", "rival_squadron"]

## A fight: you and one Stage 15 AI pilot in the same jet, nose to nose 5 km
## apart at 1,300 m over the hills east of the airfield, in among the low
## cloud puffs, with the woods and farms below. The AI pilot flies through the
## same controls you do and knows only what its own senses give it.
const FIGHT_AT := Vector3(3000.0, 1300.0, 3000.0)
const FIGHT_APART_M: float = 5000.0
const FIGHT_TEMPERAMENT: String = "turn_fighter"
const FIGHT_NAMES: Array[String] = ["the Rookie", "the Veteran", "the Ace"]
## Jets for AI pilots: one fight's opponent, or a Rival Squadron match's
## three wingmen and four Aces. A jet not in use circles far outside the map,
## beyond every sensor's reach, flown by a drone pilot.
const AI_SLOTS: int = 7
const OPPONENT_AWAY := Vector3(60000.0, 9000.0, 60000.0)
## How many radio calls the screen shows, and how long a call stays on it.
const RADIO_LINES: int = 5
const RADIO_SHOW_S: float = 8.0

## Truck drones to bomb and rocket, on the flat ground 1 to 1.4 km past the
## runway's north end: a convoy of four on the road heading east, and four
## parked in two rows facing north. Each is [x, z, heading in degrees].
const TRUCKS: Array = [
	[-120.0, -2400.0, 90.0], [-60.0, -2400.0, 90.0], [0.0, -2400.0, 90.0], [60.0, -2400.0, 90.0],
	[-20.0, -2250.0, 0.0], [20.0, -2250.0, 0.0], [-20.0, -2215.0, 0.0], [20.0, -2215.0, 0.0],
]

## Target drones in the test range: a steady turn round the airfield, a
## jinking target to the north and a straight runner to the east.
const DRONES: Array = [
	{"airframe": "light_fighter", "move": DronePilot.Move.TURN, "position": Vector3(1500.0, 2500.0, -3000.0), "heading": 270.0, "speed_kmh": 650.0, "g": 3.0, "direction": -1.0},
	{"airframe": "light_fighter", "move": DronePilot.Move.JINK, "position": Vector3(0.0, 3000.0, -6000.0), "heading": 0.0, "speed_kmh": 750.0},
	{"airframe": "heavy_interceptor", "move": DronePilot.Move.STRAIGHT, "position": Vector3(-2000.0, 2000.0, -1500.0), "heading": 90.0, "speed_kmh": 800.0},
]

var world: RefCounted
var driver: RefCounted
var history: RefCounted
var player: RefCounted = SimInput.new()
## Flying the test build's flight feel (FEEL_FILE), or the jets as their
## airframes say.
var feel_test_build: bool = true
var throttle_level: float = 0.8
var _packed := PackedFloat32Array()
var _key_stick := Vector3.ZERO  # pitch, roll, yaw from the keys, rate-limited
var _mouse_stick := Vector2.ZERO  # roll (x) and pitch (y) from the mouse

var _prev_position: Vector3
var _prev_rotation: Quaternion
var _cur_position: Vector3
var _cur_rotation: Quaternion

## The player's jet as drawn: its 3D model if its airframe has one, else a
## wireframe with the gear and hook drawn in.
var _jet_visual: Node3D
var _gear_visual: MeshInstance3D
var _hook_visual: MeshInstance3D
var _camera: Camera3D
## The chase camera's lens: what it sees from the top of the screen to the
## bottom, in degrees (a wider screen sees more at the sides). Godot's default
## is 75°, a wide-angle lens that stretches whatever is near the screen's
## edges: the storm cell's tower flared like a trumpet.
var chase_fov_deg: float = 55.0
## Where the chase camera sits behind and above the jet (m), and how far below
## the jet's nose it looks (degrees). With the 55° lens these keep the jet the
## size and in the place on screen it had with the 75° lens 22 m back.
var chase_offset := Vector3(0.0, 5.9, 32.4)
var chase_look_down_deg: float = 4.9
## The camera answers speed. The lens widens as the jet goes faster, from
## chase_fov_deg at speed_fov_from_kmh to speed_fov_deg more at
## speed_fov_top_kmh, easing in over about half a second. Lighting the
## afterburner kicks the camera back burner_push_m and widens the lens a
## few degrees more for a moment, with a shake; and near top speed the view
## buzzes faintly.
var speed_fov_from_kmh: float = 700.0
var speed_fov_top_kmh: float = 2400.0
var speed_fov_deg: float = 14.0
var burner_push_m: float = 5.0
var burner_push_s: float = 1.2
var burner_widen_deg: float = 4.0
var burner_shake_deg: float = 0.6
var speed_shake_deg: float = 0.12
var _speed_fov: float = 0.0
var _burner_kick: float = 0.0
var _was_burning: bool = false
var _shake_time: float = 0.0
## How quickly the chase camera follows the jet's turns, s: it closes about
## two-thirds of the gap in this time, so the jet visibly rolls and pitches on
## screen before the camera swings round after it. Roll follows faster than
## pitch and yaw, so a quick roll doesn't leave the horizon far behind.
var chase_roll_lag_s: float = 0.12
var chase_turn_lag_s: float = 0.3
## The chase camera follows the way the jet is going, not its nose: pull and
## the nose rises on screen by the angle of attack as the view swings round
## with the turn; let go and the nose settles back toward the path, with no
## bounce. Slower than CHASE_PATH_FROM_MS (taxiing) it follows the nose.
var chase_follows_path: bool = true
const CHASE_PATH_FROM_MS: float = 30.0
var _chase_rotation := Quaternion.IDENTITY
## On the next frame the camera jumps straight behind the jet (at the start
## and when you fly again) instead of swinging round from where it was.
var _chase_snap: bool = true
var _hud: Label
var _start: int = Start.AIR
var _pad_buttons: Dictionary = {}  # last frame's state, for presses
var _drone_pilots: Array = []
## The AI jets: the first one's world slot; for each, a fight's AI pilot
## (null otherwise), the drone pilot that keeps it away when it's not in
## use, its drawing and its last two poses. A Rival Squadron match flies its
## own seven.
var _ai_index: int = -1
var _ai_pilots: Array = []
var _away_pilots: Array = []
var _ai_visuals: Array[Node3D] = []
var _ai_prev: Array[Transform3D] = []
var _ai_cur: Array[Transform3D] = []
var _squadron: RefCounted = null
var _ai_data: Dictionary = {}
var _fights: int = 0
var _drone_visuals: Array[Node3D] = []
var _drone_prev: Array[Transform3D] = []
var _drone_cur: Array[Transform3D] = []
var _vignette: ColorRect
var _vignette_layer: CanvasLayer
## A grey flash over the view as the camera punches into cloud, and a smaller
## one coming out.
var _cloud_flash: ColorRect
var _camera_in_cloud: bool = false
var _flash: float = 0.0
## Missiles as drawn: each one's position at the last two ticks (by id), the
## smoke trail its motor leaves, and a brief mark where each one ended.
var _missile_prev: Dictionary = {}
var _missile_cur: Dictionary = {}
var _missile_nose: Dictionary = {}
var _missile_marks: Array = []  # {"at": Vector3, "fused": bool, "until": tick}
var _missile_lines: ImmediateMesh
## Bombs, rockets, flares, chaff, the stores on your pylons and the trucks.
var _ordnance: MeshInstance3D
var _air_specks: MultiMeshInstance3D
## The air specks are off: they stood in for something to measure speed
## against, and the ground, the things on it and the clouds do that now.
## Kish found them far too much.
var show_air_specks: bool = false
## The ground shader's noise tile, and the trees, rocks and buildings laid
## out from it.
var _ground_noise: Image
var _clutter: Node3D
var _missile_material: StandardMaterial3D
var _hud_layer: CanvasLayer
var _sound: AudioStreamPlayer
## What the sim's state sounds and looks like, tick by tick.
var _feedback: RefCounted = Feedback.new().configure()
var _smoke_lines: ImmediateMesh
var _smoke_material: StandardMaterial3D
## Sparks where rounds hit: {"at", "tick"}.
var _sparks: Array = []
## Your sortie's telemetry, kept every tick; the tick you went down, and the
## killcam playing it back.
var _telemetry := Telemetry.new()
var _death_tick: int = -1
var _killcam: RefCounted = null
var _killcam_ticks: float = 0.0
var _killcam_lines: ImmediateMesh
## Every round's tracer, read from the sim each tick, and the gunsight pipper.
var _tracers := TracerPaths.new()
var _tracer_lines: ImmediateMesh
var _tracer_material: StandardMaterial3D
var _pipper: Control
var _flight_hud: Control
## How fast the sim runs against real time, measured about every half second
## from the frame rate (no clock is read here: a frame's own time is capped
## when frames are slow, so it can't tell slow motion): below 10 frames a
## second the sim falls into slow motion.
var _sim_speed: float = 1.0
var _speed_frames: int = 0
var _speed_clock_tick: int = -1
var _pipper_at := Vector2.ZERO
var _pipper_on: bool = false
## Each weather feature's cloud, drawn where the sim has it.
var _cloud_visuals: Array = []
var _environment: Environment

## For scripted runs (the visual gate tests): when set, called each frame
## with this scene to fill `player` instead of reading the devices.
var input_override: Callable
## For scripted runs: holds the sim still while the frame keeps drawing.
var frozen: bool = false


func _ready() -> void:
	_register_keyboard()
	world = SimWorld.new()
	var terrain := Terrain.new()
	if terrain.load_file(TERRAIN_FILE):
		world.terrain = terrain
	world.structures.configure(DataFiles.load_json(MAP_FILE))
	var weather: Dictionary = DataFiles.load_json(WEATHER_FILE)
	weather["features"] = weather.get("features", []) + DataFiles.load_json(CLOUD_FIELD_FILE).get("features", [])
	world.wind.configure_weather(weather)
	world.flight_feel = _flight_feel()
	_park_trucks(world)
	var jet: RefCounted = JetFactory.create()
	world.add_jet(jet)
	_place(jet, Start.AIR)
	for k in DRONES.size():
		var drone: RefCounted = JetFactory.create(DRONES[k].airframe)
		world.add_jet(drone)
		_drone_pilots.append(DronePilot.new())
	_place_drones()
	_ai_index = world.jets.size()
	for k in AI_SLOTS:
		world.add_jet(JetFactory.create("light_fighter"))
		_ai_pilots.append(null)
		_away_pilots.append(DronePilot.new())
		_ai_prev.append(Transform3D())
		_ai_cur.append(Transform3D())
	_ai_data = DataFiles.load_json(Skill.AI_FILE)
	_set_up_ai(_start)
	_feedback.observe(world)
	_telemetry.start(world)
	driver = FixedStepDriver.new(world)
	history = TickHistory.new(600)
	history.record(world.snapshot(), PackedFloat32Array())
	_packed.resize(world.input_width())

	_build_environment()
	_build_clouds()
	add_child(_make_terrain_mesh(world.terrain))
	_clutter = GroundClutter.new()
	add_child(_clutter)
	_clutter.build(world.terrain, _ground_noise, jet.position)
	add_child(_make_structures_mesh(world.structures))
	_jet_visual = _make_jet_visual(jet, Color(1.0, 0.85, 0.3))
	add_child(_jet_visual)
	for k in DRONES.size():
		var visual: Node3D = _make_jet_visual(world.jets[k + 1], Color(1.0, 0.35, 0.3))
		add_child(visual)
		_drone_visuals.append(visual)
	for k in AI_SLOTS:
		var ai_visual: Node3D = _make_jet_visual(world.jets[_ai_index + k], Color(1.0, 0.35, 0.3))
		ai_visual.visible = false
		add_child(ai_visual)
		_ai_visuals.append(ai_visual)
	_ordnance = OrdnanceView.new()
	add_child(_ordnance)
	_missile_lines = ImmediateMesh.new()
	var missile_instance := MeshInstance3D.new()
	missile_instance.mesh = _missile_lines
	add_child(missile_instance)
	_missile_material = StandardMaterial3D.new()
	_missile_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_missile_material.vertex_color_use_as_albedo = true
	_tracer_lines = ImmediateMesh.new()
	var tracer_instance := MeshInstance3D.new()
	tracer_instance.mesh = _tracer_lines
	tracer_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracer_instance)
	_killcam_lines = ImmediateMesh.new()
	var killcam_instance := MeshInstance3D.new()
	killcam_instance.mesh = _killcam_lines
	killcam_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(killcam_instance)
	_smoke_lines = ImmediateMesh.new()
	var smoke_instance := MeshInstance3D.new()
	smoke_instance.mesh = _smoke_lines
	smoke_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smoke_instance)
	_smoke_material = StandardMaterial3D.new()
	_smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_material.vertex_color_use_as_albedo = true
	_smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tracer_material = StandardMaterial3D.new()
	_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_material.vertex_color_use_as_albedo = true
	if not _jet_visual is JetModel:
		_gear_visual = _make_gear_wireframe(jet)
		_jet_visual.add_child(_gear_visual)
		_hook_visual = _make_line_mesh(PackedVector3Array([jet.hook_pivot, jet.hook_tip]), Color(1.0, 0.85, 0.3))
		_jet_visual.add_child(_hook_visual)
	_camera = Camera3D.new()
	_camera.far = 60000.0
	_camera.fov = chase_fov_deg
	add_child(_camera)
	_camera.current = true
	_air_specks = AirSpecks.new()
	add_child(_air_specks)
	_build_vignette()
	_build_hud()
	_sound = SoundMixer.new()
	add_child(_sound)

	_cur_position = jet.position
	_prev_position = jet.position
	_cur_rotation = jet.orientation
	_prev_rotation = jet.orientation
	_camera.position = jet.position + jet.orientation * chase_offset


func _process(delta: float) -> void:
	if (world.jets[0].crashed or world.jets[0].killed) and _fly_again_pressed():
		_fly_again(_start)
	for action in START_ACTIONS:
		if Input.is_action_just_pressed(action):
			_fly_again(START_ACTIONS.find(action))
	if _pad_pressed(JOY_BUTTON_BACK):
		_fly_again((_start + 1) % Start.size())
	if Input.is_action_just_pressed("hardcore"):
		world.jets[0].assists = not world.jets[0].assists
	if Input.is_action_just_pressed("switch_feel"):
		_switch_feel()
	if input_override.is_valid():
		input_override.call(self)
	else:
		_read_controls(delta)
	player.write_to(_packed, 0)
	if not frozen:
		driver.advance(delta, _input_for_tick, _on_tick)
	_measure_sim_speed()
	var alpha: float = driver.interpolation_alpha()
	var position_now: Vector3 = _prev_position.lerp(_cur_position, alpha)
	var rotation_now: Quaternion = _prev_rotation.slerp(_cur_rotation, alpha)
	_place_visual(_jet_visual, world.jets[0], Transform3D(Basis(rotation_now), position_now))
	for k in _drone_visuals.size():
		_place_visual(_drone_visuals[k], world.jets[k + 1], _drone_prev[k].interpolate_with(_drone_cur[k], alpha))
	for k in AI_SLOTS:
		_ai_visuals[k].visible = _ai_in_use(k)
		if _ai_visuals[k].visible:
			_place_visual(_ai_visuals[k], world.jets[_ai_index + k], _ai_prev[k].interpolate_with(_ai_cur[k], alpha))
	if _gear_visual != null:
		_gear_visual.visible = world.jets[0].gear_position > 0.0
		_gear_visual.scale = Vector3(1.0, maxf(world.jets[0].gear_position, 0.05), 1.0)
		_hook_visual.visible = world.jets[0].hook_position > 0.5
	_draw_missiles(alpha)
	_ordnance.draw(world, alpha, world.jets[0], Transform3D(Basis(rotation_now), position_now), _killcam == null)
	_draw_smoke()
	_draw_tracers()
	_update_camera(position_now, rotation_now, delta)
	_update_pipper()
	_run_killcam(delta)
	_draw_air_specks(delta)
	_update_weather(delta)
	_update_pilot()
	_update_hud()
	_remember_pad()


## Each tick's inputs: the player's, then each drone pilot's, then each AI
## jet's (its AI pilot in a fight or a match, else the pilot keeping it
## away), all through the same controls.
func _input_for_tick(_next_tick: int) -> PackedFloat32Array:
	for k in _drone_pilots.size():
		_drone_pilots[k].fly(world.jets[k + 1]).write_to(_packed, (k + 1) * SimInput.FIELDS)
	for k in AI_SLOTS:
		if _squadron == null and _ai_pilots[k] != null:
			_ai_pilots[k].fly().write_to(_packed, (_ai_index + k) * SimInput.FIELDS)
		elif not _ai_in_use(k):
			_away_pilots[k].fly(world.jets[_ai_index + k]).write_to(_packed, (_ai_index + k) * SimInput.FIELDS)
	if _squadron != null:
		_squadron.fly(_packed)
	return _packed


func _on_tick(sim_world: RefCounted, inputs: PackedFloat32Array) -> void:
	var jet: RefCounted = sim_world.jets[0]
	_prev_position = _cur_position
	_prev_rotation = _cur_rotation
	_cur_position = jet.position
	_cur_rotation = jet.orientation
	for k in _drone_pilots.size():
		var drone: RefCounted = sim_world.jets[k + 1]
		_drone_prev[k] = _drone_cur[k]
		_drone_cur[k] = Transform3D(Basis(drone.orientation), drone.position)
	for k in AI_SLOTS:
		var ai_jet: RefCounted = sim_world.jets[_ai_index + k]
		_ai_prev[k] = _ai_cur[k]
		_ai_cur[k] = Transform3D(Basis(ai_jet.orientation), ai_jet.position)
	if _squadron != null:
		_squadron.after_step(sim_world)
	_track_missiles(sim_world)
	_ordnance.track(sim_world)
	for k in sim_world.jets.size():
		var visual: Node3D = _visual_of(k)
		if visual is JetModel:
			visual.advance(sim_world.jets[k], sim_world)
	_feedback.step(sim_world)
	_sound.hear(_feedback, sim_world.tick)
	for event in _feedback.events:
		if event.kind == Feedback.Kind.CLANG:
			_sparks.append({"at": event.at, "tick": sim_world.tick})
	_sparks = _sparks.filter(func(spark: Dictionary) -> bool: return sim_world.tick - spark.tick < SPARK_TICKS)
	_tracers.update(sim_world)
	_tracers.forget_before(sim_world.tick - TRACER_FADE_TICKS)
	_telemetry.record(sim_world)
	if _death_tick < 0 and (jet.killed or jet.crashed):
		_death_tick = sim_world.tick
	history.record(sim_world.snapshot(), inputs)


## Each tick: where each missile is, and where any ended.
func _track_missiles(sim_world: RefCounted) -> void:
	for missile in sim_world.missiles:
		_missile_prev[missile.id] = _missile_cur.get(missile.id, missile.position)
		_missile_cur[missile.id] = missile.position
		_missile_nose[missile.id] = missile.direction()
	for end in sim_world.missile_ends:
		_missile_prev.erase(end.id)
		_missile_cur.erase(end.id)
		_missile_nose.erase(end.id)
		_missile_marks.append({"at": end.at, "fused": end.how == Missile.End.FUSE,
			"until": sim_world.tick + 2 * SimConstants.TICK_RATE})
	_missile_marks = _missile_marks.filter(func(mark: Dictionary) -> bool: return mark.until >= sim_world.tick)


## Missiles as short white darts, a plume behind each while its motor burns,
## and a star where one ended: orange if its fuse fired.
## Smoke from the feedback, where it has drifted to by this tick, thinning as
## it spreads: each missile's motor trail grey, a hit wing's fuel streaming
## pale, a burning part's smoke dark. Sparks where rounds hit.
func _draw_smoke() -> void:
	_smoke_lines.clear_surfaces()
	if _killcam != null:
		return
	var tick: int = world.tick
	var any: bool = false
	for id in _feedback.smoke.trails:
		if _feedback.smoke.trails[id].size() > 1:
			any = true
	if not any and _feedback.damage.streams.is_empty() and _sparks.is_empty():
		return
	_smoke_lines.surface_begin(Mesh.PRIMITIVE_LINES, _smoke_material)
	for id in _feedback.smoke.trails:
		_draw_puffs(_feedback.smoke.trails[id], tick, Color(0.78, 0.78, 0.78))
	for stream in _feedback.damage.streams:
		var colour := Color(0.85, 0.9, 1.0) if stream.kind == Feedback.DamageTrails.Kind.FUEL else Color(0.18, 0.18, 0.2)
		_draw_puffs(stream.puffs, tick, colour)
	for spark in _sparks:
		var fade: float = 1.0 - float(tick - spark.tick) / SPARK_TICKS
		_smoke_lines.surface_set_color(Color(1.0, 0.75, 0.3, fade))
		for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_smoke_lines.surface_add_vertex(spark.at - axis * 0.8)
			_smoke_lines.surface_add_vertex(spark.at + axis * 0.8)
	_smoke_lines.surface_add_vertex(Vector3.ZERO)
	_smoke_lines.surface_add_vertex(Vector3.ZERO)
	_smoke_lines.surface_end()


## A line of puffs as a ribbon facing the camera: its middle line, and its
## two edges as wide as the puffs have spread, each segment as solid as its
## puff.
func _draw_puffs(puffs: RefCounted, tick: int, colour: Color) -> void:
	var count: int = puffs.size()
	if count < 2:
		return
	var eye: Vector3 = _camera.global_position
	var last: Vector3 = puffs.position_at(0, tick)
	var last_side := Vector3.ZERO
	for i in range(1, count):
		var here: Vector3 = puffs.position_at(i, tick)
		var along: Vector3 = here - last
		var side: Vector3 = along.cross(here - eye)
		side = side.normalized() * puffs.radius_at(i, tick) if side.length_squared() > 1e-12 else last_side
		if i == 1:
			last_side = side
		var opacity: float = puffs.opacity_at(i, tick)
		_smoke_lines.surface_set_color(Color(colour, 0.9 * opacity))
		_smoke_lines.surface_add_vertex(last)
		_smoke_lines.surface_add_vertex(here)
		_smoke_lines.surface_set_color(Color(colour, 0.45 * opacity))
		for edge in [1.0, -1.0]:
			_smoke_lines.surface_add_vertex(last + last_side * edge)
			_smoke_lines.surface_add_vertex(here + side * edge)
		last = here
		last_side = side


## Each round's tracer: a short streak through its last few points on its
## true path, ending where it hit.
func _draw_tracers() -> void:
	_tracer_lines.clear_surfaces()
	# A round seen at only one point yet has no streak to draw.
	var ends := PackedVector3Array()
	for id in _tracers.paths:
		var points: PackedVector3Array = _tracers.paths[id]
		for i in range(maxi(1, points.size() - TRACER_STREAK), points.size()):
			ends.append(points[i - 1])
			ends.append(points[i])
	if ends.is_empty():
		return
	_tracer_lines.surface_begin(Mesh.PRIMITIVE_LINES, _tracer_material)
	_tracer_lines.surface_set_color(Color(1.0, 0.85, 0.35))
	for point in ends:
		_tracer_lines.surface_add_vertex(point)
	_tracer_lines.surface_end()


## The gunsight pipper: when the gun ranges on a jet ahead, a ring where the
## sight says to put it.
func _update_pipper() -> void:
	_pipper_on = false
	var jet: RefCounted = world.jets[0]
	var target: int = Gunsight.target_for(world, 0) if jet.gun_type >= 0 and not jet.crashed and not jet.killed else -1
	if target >= 0:
		var sight: Dictionary = Gunsight.solve(world, jet, world.jets[target])
		var point: Vector3 = jet.position + sight.pipper * jet.position.distance_to(world.jets[target].position)
		if sight.valid and not _camera.is_position_behind(point):
			_pipper_at = _camera.unproject_position(point)
			_pipper_on = true
	_pipper.queue_redraw()


func _draw_pipper() -> void:
	if _pipper_on:
		_pipper.draw_arc(_pipper_at, 14.0, 0.0, TAU, 32, Color(0.6, 1.0, 0.6), 2.0, true)
		_pipper.draw_circle(_pipper_at, 2.0, Color(0.6, 1.0, 0.6))


func _draw_missiles(alpha: float) -> void:
	_missile_lines.clear_surfaces()
	if _missile_cur.is_empty() and _missile_marks.is_empty():
		return
	_missile_lines.surface_begin(Mesh.PRIMITIVE_LINES, _missile_material)
	for id in _missile_cur:
		var at: Vector3 = (_missile_prev[id] as Vector3).lerp(_missile_cur[id], alpha)
		var nose: Vector3 = _missile_nose[id]
		_missile_lines.surface_set_color(Color(1.0, 1.0, 1.0))
		_missile_lines.surface_add_vertex(at - nose * 1.5)
		_missile_lines.surface_add_vertex(at + nose * 1.5)
		# The motor's plume, while it burns.
		if _feedback.smoke.burned_now(id, world.tick):
			_missile_lines.surface_set_color(Color(1.0, 0.7, 0.3))
			_missile_lines.surface_add_vertex(at - nose * 1.5)
			_missile_lines.surface_add_vertex(at - nose * 7.0)
	for mark in _missile_marks:
		_missile_lines.surface_set_color(Color(1.0, 0.55, 0.1) if mark.fused else Color(0.6, 0.6, 0.6))
		for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_missile_lines.surface_add_vertex(mark.at - axis * 6.0)
			_missile_lines.surface_add_vertex(mark.at + axis * 6.0)
	_missile_lines.surface_end()


## Target drones over the airfield, each flying its move through the same
## controls a player uses. The test range only: in a match, drones spawn
## through the sim like everything else.
func _place_drones() -> void:
	_drone_prev.clear()
	_drone_cur.clear()
	for k in DRONES.size():
		var setup: Dictionary = DRONES[k]
		var drone: RefCounted = world.jets[k + 1]
		var heading: float = deg_to_rad(setup.heading)
		var forward := Vector3(sin(heading), 0.0, -cos(heading))
		var speed: float = setup.speed_kmh / 3.6 * drone.speed_ratio
		drone.place(setup.position, forward * speed, Quaternion(Vector3.UP, -heading) * Quaternion(Vector3.RIGHT, 0.04 / drone.alpha_scale))
		drone.measure(world)
		var pilot: RefCounted = _drone_pilots[k]
		pilot.altitude = setup.position.y
		pilot.speed = speed
		pilot.heading = heading
		pilot.g = setup.get("g", 4.0)
		pilot.direction = setup.get("direction", 1.0)
		pilot.start(setup.move)
		var pose := Transform3D(Basis(drone.orientation), drone.position)
		_drone_prev.append(pose)
		_drone_cur.append(pose)


## R, or a fresh press of Start or A (A also fires rockets, so holding it
## through being shot down doesn't skip the killcam).
func _fly_again_pressed() -> bool:
	return Input.is_action_just_pressed("fly_again") or _pad_pressed(JOY_BUTTON_START) or _pad_pressed(JOY_BUTTON_A)


## A gamepad button pressed this frame.
func _pad_pressed(button: int) -> bool:
	for pad in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(pad, button) and not _pad_buttons.get(button, false):
			return true
	return false


func _pad_held(button: int) -> bool:
	for pad in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(pad, button):
			return true
	return false


func _remember_pad() -> void:
	for button in [JOY_BUTTON_BACK, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_START, JOY_BUTTON_A]:
		_pad_buttons[button] = _pad_held(button)


## Puts the jet at a start: in the air over the airfield, parked on the
## runway, on final to the runway, or on final to the carrier with the hook
## down. The test range only: in a match, spawns go through the sim like
## everything else.
func _place(jet: RefCounted, start: int) -> void:
	_arm(jet)
	var structures: RefCounted = world.structures
	match start:
		Start.AIR:
			jet.place(AIR_START, SPAWN_VELOCITY * jet.speed_ratio, _spawn_attitude(jet))
			throttle_level = 0.8
		Start.RUNWAY:
			var heading: Vector3 = structures.runway_heading
			var main: Dictionary = jet.gear[jet.gear.size() - 1]
			var spot: Vector3 = structures.runway_threshold + heading * 60.0 + Vector3.UP * (main.stroke - main.attach.y)
			jet.place(spot, Vector3.ZERO, Quaternion(Vector3.UP, atan2(-heading.x, -heading.z)))
			jet.lower_gear()
			jet.core_spool = 0.0
			throttle_level = 0.0
		Start.FINAL, Start.CARRIER:
			var carrier: bool = start == Start.CARRIER
			var heading: Vector3 = structures.deck_forward if carrier else structures.runway_heading
			var aim: Vector3 = structures.deck_centre + heading * -87.0 if carrier else structures.runway_threshold + heading * 300.0
			var glide: float = deg_to_rad(3.5 if carrier else 3.0)
			var distance: float = 2000.0 if carrier else 3000.0
			var speed: float = _approach_speed(jet, aim.y)
			var spot: Vector3 = aim - heading * distance + Vector3.UP * (distance * tan(glide) + 2.5)
			var velocity: Vector3 = (heading * cos(glide) - Vector3.UP * sin(glide)) * speed
			jet.place(spot, velocity, Quaternion(Vector3.UP, atan2(-heading.x, -heading.z)) * Quaternion(Vector3.RIGHT, jet.approach_alpha - glide))
			jet.lower_gear(carrier)
			jet.core_spool = 0.1
			throttle_level = 0.08
		Start.FIGHT_ROOKIE, Start.FIGHT_VETERAN, Start.FIGHT_ACE:
			jet.place(FIGHT_AT, SPAWN_VELOCITY * jet.speed_ratio, _spawn_attitude(jet))
			throttle_level = 0.8
		Start.SQUADRON:
			# The match puts you at your start with the rest (_set_up_ai).
			throttle_level = 0.8
	jet.measure(world)
	_start = start


## Puts the AI jets where a start wants them. In a fight, the first starts
## nose to nose with you, FIGHT_APART_M to the north at your speed, flown by
## a fresh AI pilot of the fight's level; your side is yours alone, and the
## target drones are on its side, so it fights you and leaves them be. In a
## Rival Squadron match, all seven are the match's: your three wingmen and
## the four Aces, and the drones go away. Every AI jet not in use circles far
## away, flown by a drone pilot.
func _set_up_ai(start: int) -> void:
	_squadron = null
	for k in AI_SLOTS:
		_ai_pilots[k] = null
	var level: int = start - Start.FIGHT_ROOKIE
	if start == Start.SQUADRON:
		_fights += 1
		for k in DRONES.size():
			_send_away(world.jets[k + 1], _drone_pilots[k], k + 1)
		var at := PackedInt32Array([0])
		for k in AI_SLOTS:
			at.append(_ai_index + k)
		_squadron = RivalSquadron.new()
		_squadron.set_up(world, at, _fights)
		for k in AI_SLOTS:
			_tint(_ai_visuals[k] if not _ai_visuals.is_empty() else null, _squadron.liveries[_ai_index + k])
	elif level >= 0 and level <= 2:
		var opponent: RefCounted = world.jets[_ai_index]
		opponent.place(FIGHT_AT + Vector3.FORWARD * FIGHT_APART_M, -SPAWN_VELOCITY * opponent.speed_ratio,
			Quaternion(Vector3.UP, PI) * _spawn_attitude(opponent))
		opponent.core_spool = 0.85
		opponent.measure(world)
		var team_of := PackedInt32Array()
		for j in world.jets.size():
			team_of.append(0 if j == 0 else 1)
		_fights += 1
		_ai_pilots[0] = AIPilot.new(world, _ai_index, team_of, null, Skill.make(level, FIGHT_TEMPERAMENT, _ai_data), {
			"flight": PackedInt32Array([_ai_index]),
			"job": {"kind": "patrol", "centre": FIGHT_AT, "radius": 3000.0, "altitude": FIGHT_AT.y},
			"seed": _fights, "home": SPAWN_POSITION})
		_tint(_ai_visuals[0] if not _ai_visuals.is_empty() else null, Color(1.0, 0.35, 0.3))
	for k in AI_SLOTS:
		if not _ai_in_use(k):
			_send_away(world.jets[_ai_index + k], _away_pilots[k], _ai_index + k)
		var jet: RefCounted = world.jets[_ai_index + k]
		_ai_prev[k] = Transform3D(Basis(jet.orientation), jet.position)
		_ai_cur[k] = _ai_prev[k]


## Whether AI jet `k` is in a fight or a match now.
func _ai_in_use(k: int) -> bool:
	return _squadron != null or _ai_pilots[k] != null


## Sends a jet far outside the map, each to its own spot, circling there out
## of every sensor's reach under `pilot`, a drone pilot.
func _send_away(jet: RefCounted, pilot: RefCounted, slot: int) -> void:
	var at: Vector3 = OPPONENT_AWAY + Vector3(3000.0 * slot, 0.0, 0.0)
	jet.place(at, SPAWN_VELOCITY * jet.speed_ratio, _spawn_attitude(jet))
	jet.core_spool = 0.85
	jet.measure(world)
	pilot.altitude = at.y
	pilot.speed = SPAWN_VELOCITY.length() * jet.speed_ratio
	pilot.heading = 0.0
	pilot.g = 2.0
	pilot.direction = 1.0
	pilot.start(DronePilot.Move.TURN)


## Colours a jet's wireframe drawing (a model keeps its own paint for now).
func _tint(visual: Node3D, colour: Color) -> void:
	if visual == null or visual is JetModel:
		return
	for child in visual.get_children():
		if child is MeshInstance3D and child.material_override is StandardMaterial3D:
			(child.material_override as StandardMaterial3D).albedo_color = colour


## The drawing of the jet in a world slot.
func _visual_of(k: int) -> Node3D:
	if k == 0:
		return _jet_visual
	if k >= _ai_index:
		return _ai_visuals[k - _ai_index]
	return _drone_visuals[k - 1]


## The speed that holds the approach angle of attack at 1 G.
static func _approach_speed(jet: RefCounted, altitude: float) -> float:
	var a: float = jet.approach_alpha
	var normal: float = jet.lift_coefficient_at(a) * cos(a) + (jet.drag_zero_lift.at(0.25) + jet.drag_alpha.at(rad_to_deg(a) * jet.alpha_scale)) * sin(a)
	return sqrt(2.0 * jet.mass * 9.80665 / (Atmosphere.density(altitude * jet.height_scale) * jet.wing_area * normal)) * jet.speed_ratio


## Level at the spawn speed, nose up by the angle of attack that holds 1 G
## there: under a flight feel the wing's angle is the same, the jet's smaller.
static func _spawn_attitude(jet: RefCounted) -> Quaternion:
	return Quaternion(Vector3.RIGHT, SPAWN_NOSE_UP / jet.alpha_scale)


## The test build's flight feel, or none.
func _flight_feel() -> Dictionary:
	return DataFiles.load_json(FEEL_FILE) if feel_test_build else {}


## Switches between the test build's flight feel and the jets as their
## airframes say, and starts the same start again.
func _switch_feel() -> void:
	feel_test_build = not feel_test_build
	world.flight_feel = _flight_feel()
	for jet in world.jets:
		jet.apply_feel(world.flight_feel)
	_fly_again(_start)


## The test range's loadout: a rocket pod on each wing pylon and a heavy bomb
## on the centreline. The test range only: in a match, loadouts go through the
## sim like everything else.
func _arm(jet: RefCounted) -> void:
	for pylon in jet.pylons.size():
		jet.load_store(pylon, "heavy_bomb" if jet.pylons[pylon].name == "centreline" else "rocket_pod")


## Parks the truck drones, whole, in a world: the test range's own, and the
## killcam's replays, which must hold the same trucks to restore its state.
static func _park_trucks(into: RefCounted) -> void:
	for spot in TRUCKS:
		into.add_truck("truck", spot[0], spot[1], deg_to_rad(spot[2]))


## Starts again. The test range only: in a match, respawns go through the sim
## like everything else.
func _fly_again(start: int) -> void:
	var jet: RefCounted = world.jets[0]
	_place(jet, start)
	_place_drones()
	_set_up_ai(start)
	# The trucks stand again, whole, and nothing is left in the air.
	for truck in world.trucks:
		truck.park(truck.position, truck.heading)
	world.bombs = []
	world.rockets = []
	world.flares = []
	world.chaff = []
	_ordnance.reset()
	_cur_position = jet.position
	_prev_position = jet.position
	_cur_rotation = jet.orientation
	_prev_rotation = jet.orientation
	history = TickHistory.new(600)
	history.record(world.snapshot(), PackedFloat32Array())
	_telemetry.restart(world, 0)
	_feedback.reset()
	_feedback.observe(world)
	_sound.clear()
	_sound.muted = false
	_sparks.clear()
	_death_tick = -1
	_killcam = null
	_killcam_lines.clear_surfaces()
	_chase_snap = true
	frozen = false


## When you go down: a moment later the sim pauses and the killcam plays the
## last 3 s from tick history, then your telemetry card shows.
func _run_killcam(delta: float) -> void:
	if _death_tick < 0:
		return
	if _killcam == null:
		if world.tick < _death_tick + KILLCAM_DELAY_TICKS or not history.has_tick(_death_tick - 1):
			return
		_killcam = Killcam.new().build(history, _make_replay_world, 0, _death_tick)
		_killcam_ticks = 0.0
		frozen = true
		_sound.muted = true
		_smoke_lines.clear_surfaces()
	_killcam_ticks = minf(_killcam_ticks + delta / SimConstants.DT, _killcam.frames.size() - 1)
	var k: int = int(_killcam_ticks)
	var frame: Dictionary = _killcam.frames[k]
	_place_visual(_jet_visual, world.jets[0], frame.jets[0])
	for d in _drone_visuals.size():
		_place_visual(_drone_visuals[d], world.jets[d + 1], frame.jets[d + 1])
	for a in AI_SLOTS:
		if _ai_visuals[a].visible:
			_place_visual(_ai_visuals[a], world.jets[_ai_index + a], frame.jets[_ai_index + a])
	_camera.position = _killcam.camera[k][0]
	_camera.look_at(_killcam.camera[k][1], Vector3.UP)
	_tracer_lines.clear_surfaces()
	_missile_lines.clear_surfaces()
	_pipper_on = false
	_pipper.queue_redraw()
	_killcam_lines.clear_surfaces()
	_killcam_lines.surface_begin(Mesh.PRIMITIVE_LINES, _tracer_material)
	if k > 0:
		var before: Dictionary = _killcam.frames[k - 1]
		var was: Dictionary = {}
		for r in before.rounds.size():
			was[before.round_ids[r]] = before.rounds[r]
		_killcam_lines.surface_set_color(Color(1.0, 0.85, 0.35))
		for r in frame.rounds.size():
			if was.has(frame.round_ids[r]):
				_killcam_lines.surface_add_vertex(was[frame.round_ids[r]])
				_killcam_lines.surface_add_vertex(frame.rounds[r])
	for hit in _killcam.hits:
		if hit.tick <= frame.tick:
			_killcam_lines.surface_set_color(Color(1.0, 0.4, 0.2))
			for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
				_killcam_lines.surface_add_vertex(hit.at - axis * 1.5)
				_killcam_lines.surface_add_vertex(hit.at + axis * 1.5)
	if _killcam.cause == Killcam.Cause.MISSILE:
		_killcam_lines.surface_set_color(Color(0.85, 0.85, 0.85))
		for i in range(1, _killcam.missile_path.size()):
			_killcam_lines.surface_add_vertex(_killcam.missile_path[i - 1])
			_killcam_lines.surface_add_vertex(_killcam.missile_path[i])
	if _killcam.cause == Killcam.Cause.TERRAIN:
		_killcam_lines.surface_set_color(Color(1.0, 0.4, 0.2))
		for axis in [Vector3.RIGHT, Vector3.BACK]:
			_killcam_lines.surface_add_vertex(_killcam.impact - axis * 25.0)
			_killcam_lines.surface_add_vertex(_killcam.impact + axis * 25.0)
	_killcam_lines.surface_add_vertex(Vector3.ZERO)
	_killcam_lines.surface_add_vertex(Vector3.ZERO)
	_killcam_lines.surface_end()


## A world with the same jets as this one, for the killcam to fly again.
func _make_replay_world() -> RefCounted:
	var replay: RefCounted = SimWorld.new()
	replay.flight_feel = world.flight_feel
	replay.terrain = world.terrain
	replay.structures = world.structures
	replay.wind = world.wind
	for jet in world.jets:
		replay.add_jet(JetFactory.create(jet.airframe_id))
	_park_trucks(replay)
	return replay


## The killcam's caption, then the telemetry card once it has played.
func _killcam_text() -> String:
	var names: Array = ["you"]
	names.append_array(DRONE_NAMES)
	for k in AI_SLOTS:
		if _squadron != null:
			names.append(_squadron.callsigns[_ai_index + k])
		elif k == 0 and _start >= Start.FIGHT_ROOKIE and _start <= Start.FIGHT_ACE:
			names.append(FIGHT_NAMES[_start - Start.FIGHT_ROOKIE])
		else:
			names.append("a spare jet")
	var lines: PackedStringArray = ["KILLCAM   " + _killcam.caption(names)]
	if _killcam_ticks >= _killcam.frames.size() - 1:
		var card: Dictionary = _telemetry.card(0)
		lines.append("")
		lines.append("TELEMETRY")
		lines.append("Gun: %d rounds fired, %d hits%s" % [card.rounds, card.round_hits,
			" (%d%%)" % roundi(100.0 * card.round_hits / card.rounds) if card.rounds > 0 else ""])
		lines.append("Missiles: %d fired, %d hits" % [card.missiles, card.missile_hits])
		lines.append("Average engagement speed: %s" % ("%d km/h over %.0f s" % [roundi(card.engagement_speed_kmh), card.engaged_s] if card.engaged_s > 0.0 else "never engaged"))
		lines.append("Most G pulled: %.1f" % card.max_g)
		lines.append("Closest near miss: %s" % ("%.0f m" % card.near_miss_m if card.near_miss_m < INF else "none"))
		lines.append("")
		lines.append("Press R, or A or Start on a gamepad, to fly again.")
	return "\n".join(lines)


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
	# Gear and hook toggle on each press; the sim sees the press itself.
	var jet: RefCounted = world.jets[0]
	player.buttons = 0
	if Input.is_action_pressed("brakes") or _pad_held(JOY_BUTTON_X):
		player.buttons |= jet.BUTTON_BRAKES
	if Input.is_action_pressed("gear") or _pad_held(JOY_BUTTON_DPAD_UP):
		player.buttons |= jet.BUTTON_GEAR
	if Input.is_action_pressed("hook") or _pad_held(JOY_BUTTON_DPAD_DOWN):
		player.buttons |= jet.BUTTON_HOOK
	if Input.is_action_pressed("fire_missile") or _pad_held(JOY_BUTTON_B):
		player.buttons |= jet.BUTTON_FIRE_MISSILE
	var mouse_gun: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if Input.is_action_pressed("fire_gun") or _pad_held(JOY_BUTTON_Y) or mouse_gun:
		player.buttons |= jet.BUTTON_FIRE_GUN
	var mouse_rockets: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if Input.is_action_pressed("fire_rockets") or _pad_held(JOY_BUTTON_A) or mouse_rockets:
		player.buttons |= jet.BUTTON_FIRE_ROCKETS
	if Input.is_action_pressed("release_store") or _pad_held(JOY_BUTTON_RIGHT_STICK):
		player.buttons |= jet.BUTTON_RELEASE_STORE
	if Input.is_action_pressed("drop_flare") or _pad_held(JOY_BUTTON_DPAD_LEFT):
		player.buttons |= jet.BUTTON_DROP_FLARE
	if Input.is_action_pressed("drop_chaff") or _pad_held(JOY_BUTTON_DPAD_RIGHT):
		player.buttons |= jet.BUTTON_DROP_CHAFF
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
	environment.fog_light_color = HAZE_COLOR
	environment.fog_density = HAZE_DENSITY
	environment.fog_sky_affect = 0.0
	_environment = environment
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	add_child(sun)


## The weather's clouds: a translucent tower for each storm cell, a
## translucent block for each cloud bank and a heap for each cloud puff, the
## same size and place as the cloud the sim flies through and sees through.
func _build_clouds() -> void:
	for feature in world.wind.features:
		var mesh_instance := MeshInstance3D.new()
		if feature.get_script() == CloudPuff:
			mesh_instance.mesh = CloudView.shape(_cloud_visuals.size())
			mesh_instance.material_override = CloudView.material()
			mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mesh_instance)
			_cloud_visuals.append(mesh_instance)
			continue
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		if feature.get_script() == StormCell:
			var tower := CylinderMesh.new()
			tower.top_radius = feature.radius
			tower.bottom_radius = feature.radius
			tower.height = feature.top - feature.base
			tower.radial_segments = 48
			tower.rings = 1
			mesh_instance.mesh = tower
			material.albedo_color = STORM_COLOR
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			var block := BoxMesh.new()
			block.size = feature.half * 2.0
			mesh_instance.mesh = block
			material.albedo_color = BANK_COLOR
		mesh_instance.material_override = material
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh_instance)
		_cloud_visuals.append(mesh_instance)
	_update_clouds()


## Moves each cloud to where the sim has it now: they drift with the wind.
func _update_clouds() -> void:
	for i in _cloud_visuals.size():
		var feature: RefCounted = world.wind.features[i]
		if feature.get_script() == StormCell:
			var c: Vector2 = feature.centre_at(world.tick)
			_cloud_visuals[i].position = Vector3(c.x, 0.5 * (feature.base + feature.top), c.y)
		elif feature.get_script() == CloudPuff:
			_cloud_visuals[i].transform = Transform3D(Basis.from_scale(feature.half), feature.centre_at(world.tick))
		else:
			_cloud_visuals[i].transform = Transform3D(Basis(Vector3.UP, -feature.heading), feature.centre_at(world.tick))


## In cloud the view closes in to the cloud's visibility, sky and all, grey in
## a cloud bank and dark in a storm; out of it, it opens back up to the
## clear-air haze.
func _update_weather(delta: float) -> void:
	_update_clouds()
	var at: Vector3 = _camera.global_position
	var seen: float = world.wind.visibility_at(at, world.tick)
	var in_cloud: bool = seen < world.wind.clear_visibility
	var color: Color = HAZE_COLOR
	for feature in world.wind.features:
		if feature.inside_cloud(at, world.tick):
			color = STORM_FOG_COLOR if feature.get_script() == StormCell else CLOUD_FOG_COLOR
			break
	if in_cloud != _camera_in_cloud:
		_flash = maxf(_flash, 1.0 if in_cloud else 0.6)
		_camera_in_cloud = in_cloud
	_flash = maxf(_flash - delta / 0.35, 0.0)
	_cloud_flash.color.a = 0.5 * _flash * _flash
	var blend: float = 1.0 - exp(-FOG_RATE * delta)
	_environment.fog_density = lerpf(_environment.fog_density, 3.912 / seen if in_cloud else HAZE_DENSITY, blend)
	_environment.fog_light_color = _environment.fog_light_color.lerp(color, blend)
	_environment.fog_sky_affect = lerpf(_environment.fog_sky_affect, 1.0 if in_cloud else 0.0, blend)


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
	material.set_shader_parameter("detail", _ground_detail())
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	return instance


## The ground shader's detail: a seamless tile of noise, the same every run,
## that it lays over the ground at several sizes. The clutter reads it too.
func _ground_detail() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 7
	noise.frequency = 0.005
	noise.fractal_octaves = 4
	_ground_noise = noise.get_seamless_image(512, 512)
	var image: Image = _ground_noise.duplicate()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A 15 m wireframe jet: fuselage, delta wing, tailplane and fin. Nose points -Z.
func _make_jet_wireframe(color: Color = Color(1.0, 0.85, 0.3)) -> MeshInstance3D:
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
	return _make_line_mesh(p, color)


## A jet as drawn: its airframe's 3D model if it has one that reads, else a
## wireframe in the given colour.
func _make_jet_visual(jet: RefCounted, colour: Color) -> Node3D:
	if JetModel.has_model(jet.airframe_id):
		var model: Node3D = JetModel.new()
		if model.build(jet.airframe_id):
			return model
		model.free()
	return _make_jet_wireframe(colour)


## Puts a jet's drawing where the jet is (`at`: its centre of mass and
## attitude), posing a model's moving parts from the sim.
func _place_visual(visual: Node3D, jet: RefCounted, at: Transform3D) -> void:
	if visual is JetModel:
		visual.pose(jet, at)
	else:
		visual.transform = at


## The runway and the carrier, drawn from the same numbers the sim uses.
func _make_structures_mesh(structures: RefCounted) -> Node3D:
	var root := Node3D.new()
	var white := Color(0.95, 0.95, 0.95)
	if structures.has_runway:
		var h: Vector3 = structures.runway_heading
		var r: Vector3 = h.cross(Vector3.UP)
		var lift := Vector3.UP * 0.1
		var t: Vector3 = structures.runway_threshold + lift
		var half: float = structures.runway_width * 0.5
		var e: Vector3 = t + h * structures.runway_length
		var p := PackedVector3Array([t - r * half, t + r * half, t + r * half, e + r * half,
			e + r * half, e - r * half, e - r * half, t - r * half])
		var along: float = 30.0
		while along < structures.runway_length - 30.0:
			p.append_array([t + h * along, t + h * (along + 30.0)])
			along += 60.0
		for k in 8:
			var x: float = -half + 3.0 + k * (structures.runway_width - 6.0) / 7.0
			p.append_array([t + r * x + h * 6.0, t + r * x + h * 36.0])
		root.add_child(_make_line_mesh(p, white))
	if structures.has_carrier:
		var f: Vector3 = structures.deck_forward
		var s: Vector3 = structures.deck_right
		var c: Vector3 = structures.deck_centre + Vector3.UP * 0.05
		var hl: float = structures.deck_length * 0.5
		var hw: float = structures.deck_width * 0.5
		var depth: Vector3 = Vector3.UP * (structures.hull_bottom - structures.deck_centre.y)
		var corners: Array = [c + f * hl + s * hw, c + f * hl - s * hw, c - f * hl - s * hw, c - f * hl + s * hw]
		var p := PackedVector3Array()
		for k in 4:
			var a: Vector3 = corners[k]
			var b: Vector3 = corners[(k + 1) % 4]
			p.append_array([a, b, a + depth, b + depth, a, a + depth])
		p.append_array([c - f * hl, c + f * hl])
		root.add_child(_make_line_mesh(p, Color(0.75, 0.78, 0.82)))
		var wires := PackedVector3Array()
		for line in structures.wire_positions:
			var mid: Vector3 = c + f * line + Vector3.UP * structures.wire_height
			wires.append_array([mid - s * structures.wire_span * 0.5, mid + s * structures.wire_span * 0.5])
		root.add_child(_make_line_mesh(wires, Color(1.0, 0.45, 0.2)))
	return root


## Gear legs from the sim's own strut geometry, fully extended. Shown while
## the gear is out.
func _make_gear_wireframe(jet: RefCounted) -> MeshInstance3D:
	var p := PackedVector3Array()
	for strut in jet.gear:
		var top: Vector3 = strut.attach - jet.center_of_mass
		var bottom: Vector3 = top + Vector3(0.0, -strut.stroke - 0.3, 0.0)
		p.append_array([top + Vector3(0.0, 1.0, 0.0), bottom])
		p.append_array([bottom + Vector3(0.0, 0.0, -0.35), bottom + Vector3(0.0, 0.0, 0.35)])
	return _make_line_mesh(p, Color(0.8, 0.9, 1.0))


## The pilot's vision under G, over the world and under the heads-up display.
func _build_vignette() -> void:
	_vignette_layer = CanvasLayer.new()
	_vignette_layer.layer = 1
	add_child(_vignette_layer)
	_cloud_flash = ColorRect.new()
	_cloud_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cloud_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cloud_flash.color = Color(0.93, 0.94, 0.96, 0.0)
	_vignette_layer.add_child(_cloud_flash)
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = VignetteShader
	_vignette.material = material
	_vignette.visible = false
	_vignette_layer.add_child(_vignette)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 2
	add_child(_hud_layer)
	_hud = Label.new()
	_hud.position = Vector2(24.0, 24.0)
	_hud.add_theme_font_size_override("font_size", 18)
	_hud.add_theme_constant_override("outline_size", 6)
	_hud.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_hud_layer.add_child(_hud)
	_flight_hud = Control.new()
	_flight_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flight_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flight_hud.draw.connect(_draw_flight_hud)
	_hud_layer.add_child(_flight_hud)
	_pipper = Control.new()
	_pipper.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pipper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pipper.draw.connect(_draw_pipper)
	_hud_layer.add_child(_pipper)


## What the G is doing to the pilot: the vignette they see and the strain
## they hear. The G meter itself stays hidden.
func _update_pilot() -> void:
	var jet: RefCounted = world.jets[0]
	var depth: float = 0.0 if jet.crashed else jet.pilot.vignette()
	_vignette.visible = depth > 0.0
	(_vignette.material as ShaderMaterial).set_shader_parameter("depth", depth)


## A chase camera that trails the jet's turns a little: it points along the
## way the jet is going (see _chase_target), the jet rolls on screen and the
## camera swings round after it. Following the path, not the nose, keeps a
## hard pull and its let-go from bouncing the view: the nose rises by the
## angle of attack and settles back, and the view keeps turning with the
## jet. It stays the same distance behind the jet at any speed. The jet's
## pose is already interpolated between ticks, so it moves smoothly.
func _update_camera(position_now: Vector3, rotation_now: Quaternion, delta: float) -> void:
	var target: Quaternion = _chase_target(rotation_now)
	var snapping: bool = _chase_snap
	if _chase_snap:
		_chase_rotation = target
		_chase_snap = false
	else:
		# How far the target has turned from where the camera points, in the
		# camera's own axes (x pitch, y yaw, z roll); each closes its share.
		var gap: Quaternion = (_chase_rotation.inverse() * target).normalized()
		if gap.w < 0.0:
			gap = -gap
		var along: Vector3 = Vector3(gap.x, gap.y, gap.z)
		var half: float = along.length()
		var turn: Vector3 = along * (2.0 * atan2(half, gap.w) / half) if half > 1e-9 else along * 2.0
		var follow: float = 1.0 - exp(-delta / chase_turn_lag_s)
		var step := Vector3(turn.x * follow, turn.y * follow, turn.z * (1.0 - exp(-delta / chase_roll_lag_s)))
		if step.length_squared() > 1e-12:
			_chase_rotation = (_chase_rotation * Quaternion(step.normalized(), step.length())).normalized()
	var jet: RefCounted = world.jets[0]
	var kmh: float = jet.velocity.length() * 3.6
	var wanted_fov: float = speed_fov_deg * smoothstep(speed_fov_from_kmh, speed_fov_top_kmh, kmh)
	_speed_fov = wanted_fov if snapping else lerpf(_speed_fov, wanted_fov, 1.0 - exp(-delta / 0.5))
	var burning: bool = jet.afterburner > 0.05 and not (jet.crashed or jet.killed)
	if burning and not _was_burning:
		_burner_kick = 1.0
	_was_burning = burning
	_burner_kick = maxf(_burner_kick - delta / burner_push_s, 0.0)
	var kick: float = _burner_kick * _burner_kick
	_camera.fov = chase_fov_deg + _speed_fov + burner_widen_deg * kick
	_camera.position = position_now + _chase_rotation * (chase_offset + Vector3(0.0, 0.0, burner_push_m * kick))
	var down: float = deg_to_rad(chase_look_down_deg)
	_camera.look_at(_camera.position + _chase_rotation * Vector3(0.0, -sin(down), -cos(down)), _chase_rotation * Vector3.UP)
	# The shake: smooth wobbles, a burst as the burner lights and a faint
	# steady buzz near top speed.
	_shake_time += delta
	var shake: float = deg_to_rad(burner_shake_deg * kick + speed_shake_deg * smoothstep(1500.0, speed_fov_top_kmh, kmh))
	if shake > 0.0:
		var t: float = _shake_time
		_camera.rotate_object_local(Vector3.RIGHT, shake * (0.6 * sin(t * 37.0) + 0.4 * sin(t * 23.0 + 1.3)))
		_camera.rotate_object_local(Vector3.UP, shake * (0.6 * sin(t * 31.0 + 0.7) + 0.4 * sin(t * 19.0 + 2.1)))


## Specks in the air rushing past the camera at the jet's airspeed, while
## flying; none in the killcam or once the jet is down.
func _draw_air_specks(delta: float) -> void:
	var jet: RefCounted = world.jets[0]
	if not show_air_specks or _killcam != null or jet.crashed or jet.killed:
		_air_specks.visible = false
		return
	_air_specks.draw(_camera.global_position, jet.velocity - jet.wind, jet.wind, delta)


## Where the chase camera wants to point: along the jet's flight path, rolled
## with the jet, so the jet's nose sits off the middle of the screen by its
## angle of attack and sideslip. Slow, or with the nose near square to its
## path, it eases over to pointing along the nose.
func _chase_target(rotation_now: Quaternion) -> Quaternion:
	var speed: float = world.jets[0].velocity.length()
	if not chase_follows_path or speed < 1.0:
		return rotation_now
	var along: Vector3 = world.jets[0].velocity / speed
	var up: Vector3 = rotation_now * Vector3.UP
	var square: Vector3 = up - along * up.dot(along)
	var weight: float = clampf((speed - CHASE_PATH_FROM_MS) / CHASE_PATH_FROM_MS, 0.0, 1.0) * smoothstep(0.2, 0.5, square.length())
	if weight <= 0.0:
		return rotation_now
	return rotation_now.slerp(Basis.looking_at(along, square.normalized()).get_rotation_quaternion(), weight)


func _update_hud() -> void:
	var jet: RefCounted = world.jets[0]
	# Speed, altitude, G and the throttle are on the flight instruments.
	_flight_hud.queue_redraw()
	var lines: PackedStringArray = [
		"Throttle: Shift up, Ctrl down, or the gamepad triggers; past 80% is afterburner",
		"Fly: W nose down, S nose up, A/D roll, Q/E rudder, or click to fly with the mouse (Esc frees it)",
		"Tick %d   %s   %s" % [world.tick, jet.display_name, _mode_line()],
		"%s   Stick %+.2f pitch, %+.2f roll   (H switches)" % ["Assists on" if jet.assists else "HARDCORE: assists off", player.pitch, player.roll],
		"Gear %s (G or D-pad up)   Hook %s (K or D-pad down)   Brakes: B or X%s%s" % [_travel(jet.gear_position, jet.gear_down), _travel(jet.hook_position, jet.hook_down),
			"   Brakes on" if player.buttons & jet.BUTTON_BRAKES else "", "   Wheels on the ground" if jet.weight_on_wheels else ""],
	]
	if jet.reload_ticks > 0:
		lines.append("Missiles 0/%d, reloading %.1f s   (Space fires)" % [jet.magazine_size, jet.reload_left()])
	else:
		lines.append("Missiles %d/%d   (Space fires)" % [jet.magazine, jet.magazine_size])
	if jet.wire >= 0:
		lines.append("Trapped on wire %d" % (jet.wire + 1))
	if jet.gun_type >= 0:
		lines.append("Gun: %s   (F, left mouse or Y fires)" % world.gun_types[jet.gun_type].display_name)
	var rockets: int = 0
	var bombs: int = 0
	for pylon in jet.loads.size():
		var store: String = jet.store_on(pylon)
		if store != "" and jet.store_types[store].rockets > 0:
			rockets += jet.pod_rockets[pylon]
		elif store != "":
			bombs += 1
	lines.append("Rockets %d   (T, right mouse or A)   Bombs %d   (V or right stick click)" % [rockets, bombs])
	lines.append("Flare: X or D-pad left   Chaff: C or D-pad right")
	var wrecked: int = 0
	for truck in world.trucks:
		if truck.wrecked:
			wrecked += 1
	lines.append("Trucks past the runway's north end: %d of %d wrecked" % [wrecked, world.trucks.size()])
	var damage := PackedStringArray()
	for part in 4:
		if jet.structure[part] <= 0.0:
			damage.append("%s gone" % Hitboxes.PART_NAMES[part])
		elif jet.part_hit(part):
			damage.append("%s hit" % Hitboxes.PART_NAMES[part])
	if not damage.is_empty():
		lines.append("Damage: %s%s" % [", ".join(damage), "   SHOT DOWN" if jet.killed else ""])
	var seen: float = world.wind.visibility_at(jet.position, world.tick)
	if seen < world.wind.clear_visibility or jet.turbulence > 0.0:
		lines.append("In cloud: you can see %d m   Rough air: gusts %.1f m/s" % [roundi(seen), jet.turbulence] if seen < world.wind.clear_visibility
			else "Rough air: gusts %.1f m/s" % jet.turbulence)
	lines.append("Start: 1 air, 2 runway, 3 final, 4 carrier")
	lines.append("Flight feel: %s   (0 switches)" % ("test build" if feel_test_build else "today's"))
	lines.append_array(_radio_lines())
	if jet.crashed and _killcam == null:
		lines.append("")
		lines.append("Crashed. Press R, or A or Start on a gamepad, to fly again.")
	_hud.text = _killcam_text() if _killcam != null else "\n".join(lines)


## What you're flying in: a fight, a Rival Squadron match and how it stands,
## or neither, with the keys that start them.
func _mode_line() -> String:
	if _squadron != null:
		var flying := [0, 0]
		for k in 8:
			var slot: int = _squadron.slots[k]
			if not (world.jets[slot].killed or world.jets[slot].crashed):
				flying[0 if k < 4 else 1] += 1
		var outcome: String = ["   YOUR FLIGHT WINS", "   THE RIVAL SQUADRON WINS", "   NOBODY LEFT FLYING"][_squadron.winner()] if _squadron.winner() >= 0 else ""
		return "Rival Squadron: your flight %d, theirs %d%s (5 starts again)" % [flying[0], flying[1], outcome]
	if _start >= Start.FIGHT_ROOKIE and _start <= Start.FIGHT_ACE:
		return "Fighting %s (7, 8, 9 start a new fight)" % FIGHT_NAMES[_start - Start.FIGHT_ROOKIE]
	return "7, 8, 9: fight a Rookie, a Veteran or an Ace   5: the Rival Squadron"


## The last few radio calls you'd hear in a Rival Squadron match, your
## flight's and the Aces' alike, each once and only while it's fresh.
func _radio_lines() -> PackedStringArray:
	var out := PackedStringArray()
	if _squadron == null:
		return out
	var shown: Dictionary = {}
	var calls: Array = _squadron.radio.log
	for i in range(calls.size() - 1, -1, -1):
		var call: RefCounted = calls[i]
		if (world.tick - call.heard_tick) * SimConstants.DT > RADIO_SHOW_S or call.heard_tick > world.tick:
			continue
		if shown.has(call.text):
			continue
		shown[call.text] = true
		var who: String = _squadron.callsigns.get(call.from_id, "?")
		out.insert(0, call.text if call.text.begins_with(who) else "%s: %s" % [who, call.text])
		if out.size() >= RADIO_LINES:
			break
	if not out.is_empty():
		out.insert(0, "")
		out.insert(1, "RADIO")
	return out


## The test range's flight instruments, drawn over the view: the horizon and
## a pitch ladder lined up with the real horizon, the flight path marker where
## the jet is going, a heading tape, and speed, altitude, G and the throttle
## either side of the middle. A stand-in for the game's own heads-up display.
func _draw_flight_hud() -> void:
	var jet: RefCounted = world.jets[0]
	var view: Vector2 = _flight_hud.size
	# The frame rate and the sim's speed against real time, top right.
	var timing: String = "%d frames a second" % roundi(Engine.get_frames_per_second())
	if not frozen:
		timing += "   Sim speed %d%%" % roundi(minf(_sim_speed, 1.0) * 100.0)
	_hud_text(Vector2(view.x - 24.0, 40.0), timing, 18, HORIZONTAL_ALIGNMENT_RIGHT)
	if not frozen and _sim_speed < 0.95:
		_hud_text(Vector2(view.x - 24.0, 64.0), "Slow motion: this computer can't keep up", 18, HORIZONTAL_ALIGNMENT_RIGHT)
	if _killcam != null or jet.crashed or jet.killed:
		return
	var middle: Vector2 = view * 0.5
	var eye: Vector3 = _camera.global_position
	var look: Vector3 = -_camera.global_transform.basis.z
	var speed: float = jet.velocity.length()
	var path: Vector3 = jet.velocity / speed if speed > 1.0 else jet.orientation * Vector3.FORWARD
	var heading: float = atan2(path.x, -path.z)
	# The pitch ladder: a rung every 5 degrees of climb or dive, centred on
	# the way the jet is going, kept clear of the text in the corner and of
	# the jet itself. The horizon runs between speed and altitude.
	var top: float = maxf(view.y * 0.3, _hud.get_global_rect().end.y + 12.0)
	var ladder := Rect2(Vector2(view.x * 0.35, top), Vector2(view.x * 0.3, view.y * 0.8 - top))
	var on_jet: Rect2 = Rect2(_camera.unproject_position(_jet_visual.global_position), Vector2.ZERO).grow_individual(200.0, 50.0, 200.0, 50.0)
	for step in range(-17, 18):
		var climb: float = deg_to_rad(step * 5.0)
		var at: Vector3 = _direction(heading, climb)
		if at.dot(look) < 0.3:
			continue
		var mid: Vector2 = _camera.unproject_position(eye + at * 10000.0)
		var up: Vector2 = (_camera.unproject_position(eye + _direction(heading, climb + 0.01) * 10000.0) - mid).normalized()
		var across := Vector2(-up.y, up.x)
		if step == 0:
			if Rect2(Vector2.ZERO, view).grow(view.x * 0.17).has_point(mid):
				_hud_line(mid - across * view.x * 0.17, mid - across * 40.0)
				_hud_line(mid + across * 40.0, mid + across * view.x * 0.17)
			continue
		if not ladder.has_point(mid) or on_jet.has_point(mid):
			continue
		var reach: float = 80.0 if step % 2 == 0 else 45.0
		var toward_horizon: Vector2 = -up * signf(step) * 10.0
		for side in [-1.0, 1.0]:
			var near_end: Vector2 = mid + across * side * 30.0
			var far_end: Vector2 = mid + across * side * reach
			_hud_line(near_end, far_end, step < 0)
			_hud_line(far_end, far_end + toward_horizon)
			if step % 2 == 0:
				_hud_text(far_end + across * side * 12.0 + Vector2(0.0, 6.0), str(absi(step * 5)), 16,
					HORIZONTAL_ALIGNMENT_LEFT if side > 0.0 else HORIZONTAL_ALIGNMENT_RIGHT)
	# The flight path marker: where the jet is going.
	if path.dot(look) > 0.0:
		var marker: Vector2 = _camera.unproject_position(eye + path * 10000.0)
		_flight_hud.draw_arc(marker, 9.0, 0.0, TAU, 24, HUD_EDGE, 4.0, true)
		_flight_hud.draw_arc(marker, 9.0, 0.0, TAU, 24, HUD_GREEN, 2.0, true)
		_hud_line(marker + Vector2(-26.0, 0.0), marker + Vector2(-9.0, 0.0))
		_hud_line(marker + Vector2(9.0, 0.0), marker + Vector2(26.0, 0.0))
		_hud_line(marker + Vector2(0.0, -9.0), marker + Vector2(0.0, -19.0))
	# The heading tape along the bottom, 6 pixels a degree, the nose's
	# heading boxed over its middle.
	var nose: Vector3 = jet.orientation * Vector3.FORWARD
	var nose_heading: float = fposmod(rad_to_deg(atan2(nose.x, -nose.z)), 360.0)
	var tape_y: float = view.y - 96.0
	var first: int = int(ceil((nose_heading - 40.0) / 5.0)) * 5
	for mark in range(first, int(nose_heading + 40.0) + 1, 5):
		var x: float = middle.x + (mark - nose_heading) * 6.0
		var long: bool = mark % 10 == 0
		_hud_line(Vector2(x, tape_y), Vector2(x, tape_y + (12.0 if long else 6.0)))
		if mark % 30 == 0:
			var compass: int = posmod(mark, 360)
			var label: String = {0: "N", 90: "E", 180: "S", 270: "W"}.get(compass, "%03d" % compass)
			_hud_text(Vector2(x, tape_y + 34.0), label, 17, HORIZONTAL_ALIGNMENT_CENTER)
	_hud_line(Vector2(middle.x, tape_y - 4.0), Vector2(middle.x - 6.0, tape_y - 12.0))
	_hud_line(Vector2(middle.x, tape_y - 4.0), Vector2(middle.x + 6.0, tape_y - 12.0))
	_hud_text(Vector2(middle.x, tape_y - 18.0), "%03d" % (roundi(nose_heading) % 360), 22, HORIZONTAL_ALIGNMENT_CENTER)
	# Speed and the throttle to the left of the middle, altitude to the right.
	var left: float = middle.x - view.x * 0.2
	var right: float = middle.x + view.x * 0.2
	var row: float = middle.y + 30.0
	_hud_text(Vector2(left, row - 64.0), "G %.1f" % jet.load_factor, 22, HORIZONTAL_ALIGNMENT_RIGHT)
	_hud_text(Vector2(left, row - 42.0), "Angle of attack %d°" % roundi(rad_to_deg(jet.alpha)), 16, HORIZONTAL_ALIGNMENT_RIGHT)
	_hud_text(Vector2(left, row), "%d" % roundi(speed * 3.6), 32, HORIZONTAL_ALIGNMENT_RIGHT)
	# The Mach number the jet flies at: under a flight feel the sound barrier
	# scales with the speed ratio.
	_hud_text(Vector2(left, row + 24.0), "km/h   Mach %.2f" % (speed / jet.speed_ratio / Atmosphere.speed_of_sound(jet.position.y * jet.height_scale)), 16, HORIZONTAL_ALIGNMENT_RIGHT)
	_hud_text(Vector2(left, row + 52.0), "Throttle %d%%" % roundi(throttle_level * 100.0), 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_hud_text(Vector2(left, row + 70.0), "Shift up, Ctrl down", 14, HORIZONTAL_ALIGNMENT_RIGHT)
	if jet.afterburner > 0.005:
		_hud_text(Vector2(left, row + 92.0), "Afterburner %d%%" % roundi(jet.afterburner * 100.0), 18, HORIZONTAL_ALIGNMENT_RIGHT)
	var ground: float = world.structures.surface_at(jet.position.x, jet.position.z, world.terrain)[0]
	_hud_text(Vector2(right, row), "%d" % roundi(jet.position.y), 32, HORIZONTAL_ALIGNMENT_LEFT)
	_hud_text(Vector2(right, row + 24.0), "m   Above ground %d m" % roundi(jet.position.y - ground), 16, HORIZONTAL_ALIGNMENT_LEFT)


## Measures how much sim time passed against real time over about the last
## half second: that many frames take frames / frame rate of real time.
## Frozen time, and a fresh start, start the count again.
func _measure_sim_speed() -> void:
	if _speed_clock_tick < 0 or frozen or world.tick < _speed_clock_tick:
		_speed_frames = 0
		_speed_clock_tick = world.tick
		return
	_speed_frames += 1
	var fps: float = Engine.get_frames_per_second()
	if fps > 0.0 and _speed_frames >= maxi(1, roundi(fps * 0.5)):
		_sim_speed = (world.tick - _speed_clock_tick) * SimConstants.DT * fps / _speed_frames
		_speed_frames = 0
		_speed_clock_tick = world.tick


## A line of the flight instruments, edged in black.
func _hud_line(from: Vector2, to: Vector2, dashed: bool = false) -> void:
	if dashed:
		_flight_hud.draw_dashed_line(from, to, HUD_EDGE, 4.0, 8.0, true, true)
		_flight_hud.draw_dashed_line(from, to, HUD_GREEN, 2.0, 8.0, true, true)
	else:
		_flight_hud.draw_line(from, to, HUD_EDGE, 4.0, true)
		_flight_hud.draw_line(from, to, HUD_GREEN, 2.0, true)


## Text on the flight instruments, edged in black; at is the baseline, at the
## text's left, middle or right as aligned.
func _hud_text(at: Vector2, text: String, size: int, align: HorizontalAlignment) -> void:
	var font: Font = ThemeDB.fallback_font
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x: float = at.x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * 0.5
	_flight_hud.draw_string_outline(font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, HUD_EDGE)
	_flight_hud.draw_string(font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, HUD_GREEN)


## The way that's at a compass heading (0 north, along -Z; 90 east, +X) and a
## climb angle, both in radians.
static func _direction(heading: float, climb: float) -> Vector3:
	return Vector3(sin(heading) * cos(climb), sin(climb), -cos(heading) * cos(climb))


static func _travel(position: float, going_down: bool) -> String:
	if position >= 1.0:
		return "down"
	if position <= 0.0:
		return "up"
	return "going down" if going_down else "coming up"
