## Takes pictures of the test range's weapons to look at: the loadout under
## the jet, a ripple of rockets, a bomb falling, flares and chaff, and rockets
## and a bomb bursting among the trucks. Not a test: it writes PNGs to look at
## by eye, in the folder given after --, or user://test_range_shots.
## Run in a window: godot --path . --script res://tools/test_range_shots.gd -- /tmp/shots
extends SceneTree

const STEP_S: float = 1.0 / 60.0
## The truck in the middle of the convoy, and the middle of the parked rows.
const CONVOY := Vector3(0.0, 41.5, -2400.0)
const ROWS := Vector3(0.0, 41.5, -2232.0)

var scene: Node
var camera: Camera3D
var buttons: int = 0
var out_dir: String = "user://test_range_shots"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	scene = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	camera = Camera3D.new()
	camera.far = 60000.0
	root.add_child(camera)
	await _frames(3)
	scene.input_override = func(s: Node) -> void:
		s.player.pitch = 0.0
		s.player.roll = 0.0
		s.player.yaw = 0.0
		s.player.throttle = 0.9
		s.player.buttons = buttons
	var jet: RefCounted = scene.world.jets[0]
	_advance(0.3)
	await _shot("1_loadout_beside", _look(jet.position + jet.orientation * Vector3(10.0, -2.5, -3.0), jet.position))
	await _shot("1_loadout_below", _look(jet.position + jet.orientation * Vector3(3.0, -9.0, 2.0), jet.position))
	await _shot("1_loadout_front", _look(jet.position + jet.orientation * Vector3(0.0, -0.8, -13.0), jet.position + jet.orientation * Vector3(0.0, -0.8, 0.0)))
	# A ripple of rockets: the button held 0.35 s fires four pairs.
	buttons = jet.BUTTON_FIRE_ROCKETS
	_advance(0.35)
	buttons = 0
	await _shot("2_rockets_beside", _look(jet.position + jet.orientation * Vector3(30.0, 6.0, 15.0),
		jet.position + jet.orientation * Vector3(0.0, 0.0, -45.0)))
	_advance(0.1)
	await _shot("2_rockets_chase", null)
	# The bomb let go, half a second later.
	buttons = jet.BUTTON_RELEASE_STORE
	_advance(STEP_S * 2.0)
	buttons = 0
	_advance(0.5)
	var bomb: Vector3 = scene.world.bombs[0].position if not scene.world.bombs.is_empty() else jet.position
	await _shot("3_bomb_falling", _look(bomb + Vector3(14.0, 3.0, 6.0), bomb))
	# Flares and chaff, two of each.
	for k in 2:
		buttons = jet.BUTTON_DROP_FLARE
		_advance(STEP_S * 2.0)
		buttons = jet.BUTTON_DROP_CHAFF
		_advance(STEP_S * 2.0)
		buttons = 0
		_advance(0.15)
	await _shot("4_flares_chaff_chase", null)
	await _shot("4_flares_chaff_behind", _look(jet.position + jet.orientation * Vector3(-12.0, 3.0, 70.0),
		jet.position + jet.orientation * Vector3(0.0, -2.0, 30.0)))
	# The trucks from the start.
	await _shot("5_trucks", _look(ROWS + Vector3(160.0, 90.0, 140.0), ROWS + Vector3(0.0, 0.0, -80.0)))
	# Rockets at the convoy: a dive from 1,600 m out, aimed a little high for
	# the drop, then all fourteen fired.
	scene._fly_again(0)
	var from: Vector3 = CONVOY + Vector3(0.0, 600.0, 1500.0)
	var way: Vector3 = (CONVOY - from).normalized()
	var basis := Basis.looking_at(way, Vector3.UP)
	basis = basis.rotated(basis.x, deg_to_rad(0.6))
	jet.place(from, way * 250.0, Quaternion(basis))
	jet.core_spool = 1.0
	jet.measure(scene.world)
	_advance(0.1)
	buttons = jet.BUTTON_FIRE_ROCKETS
	_advance(0.7)
	buttons = 0
	for at in [1.2, 0.5, 0.5, 0.6]:
		_advance(at)
		await _shot("6_rockets_at_convoy_%.1f" % scene.world.tick, _look(CONVOY + Vector3(120.0, 60.0, 90.0), CONVOY))
	# A heavy bomb let go (by nobody) right over the west end of the parked rows.
	scene.world.drop_bomb(scene.world.bomb_type_index("heavy_bomb"), -1, ROWS + Vector3(-20.0, 60.0, 0.0), Vector3(0.0, -60.0, 0.0))
	_advance(0.95)
	await _shot("7_bomb_on_rows", _look(ROWS + Vector3(150.0, 80.0, 110.0), ROWS))
	_advance(1.0)
	await _shot("7_bomb_on_rows_after", _look(ROWS + Vector3(150.0, 80.0, 110.0), ROWS))
	print("wrecked: ", scene.world.trucks.filter(func(t: RefCounted) -> bool: return t.wrecked).size(), " of ", scene.world.trucks.size())
	quit()


## Runs the range's own frame in sim time, a sixtieth of a second at a time.
func _advance(seconds: float) -> void:
	scene.frozen = false
	var steps: int = maxi(1, roundi(seconds / STEP_S))
	for k in steps:
		scene._process(STEP_S)
	scene.frozen = true


func _look(from: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, from).looking_at(at, Vector3.UP)


## A picture from `view`, or from the range's own chase camera if it's null.
func _shot(name: String, view: Variant) -> void:
	if view == null:
		scene._camera.current = true
	else:
		camera.global_transform = view
		camera.current = true
	await _frames(4)
	var image: Image = root.get_viewport().get_texture().get_image()
	image.save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


func _frames(count: int) -> void:
	for k in count:
		await process_frame
