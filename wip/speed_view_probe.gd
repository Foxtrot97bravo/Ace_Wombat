extends SceneTree
## What speed looks like in the test range: from the Air start, full
## afterburner, hands off, every frame saved for 2.5 s (150 frames at 60 a
## second) after a half-second settle, to /tmp/speedview/ (or
## /tmp/speedview_nospecks/ with the arg "nospecks", which hides the air
## specks). Run in a window (DISPLAY set) with --fixed-fps 60.
## Args: "nospecks" to hide the specks; a speed in km/h to start at instead of
## the Air start's 720.

const SETTLE_FRAMES: int = 30
const FRAMES: int = 150


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var no_specks: bool = args.has("nospecks")
	var out: String = "/tmp/speedview" + ("_nospecks" if no_specks else "")
	var start_kmh: float = 720.0
	for a in args:
		if a.is_valid_float():
			start_kmh = float(a)
			out += "_%d" % int(start_kmh)
	DirAccess.make_dir_recursive_absolute(out)
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var jet: RefCounted = scene.world.jets[0]
	if start_kmh != 720.0:
		jet.velocity = jet.velocity.normalized() * start_kmh / 3.6
	scene.input_override = func(range_scene: Node) -> void:
		range_scene.player.pitch = 0.0
		range_scene.player.roll = 0.0
		range_scene.player.throttle = 1.0
	if no_specks:
		scene._air_specks.multimesh.visible_instance_count = 0
	await process_frame
	for f in SETTLE_FRAMES + FRAMES:
		await process_frame
		await RenderingServer.frame_post_draw
		if f >= SETTLE_FRAMES:
			root.get_viewport().get_texture().get_image().save_jpg("%s/frame_%03d.jpg" % [out, f - SETTLE_FRAMES], 0.9)
	print("%s: %.0f km/h at the end, %.0f m" % [out, jet.velocity.length() * 3.6, jet.position.y])
	quit()
