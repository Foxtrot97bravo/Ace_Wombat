extends SceneTree
## Stills from the test range for checking the speed feel work: puts the jet
## at a spot, heading and speed, flies it hands off (or on a fixed stick) and
## saves the frames asked for.
##
## DISPLAY=:99 godot --path . --fixed-fps 60 --script res://wip/speed_still_probe.gd -- \
##     name x y z heading_deg speed_kmh frames [throttle] [pitch] [roll]
## frames: comma-separated frame numbers to save, to /tmp/stills/<name>_<frame>.jpg.
## speed_kmh is the speed on the HUD (the jet's own speed).

const OUT: String = "/tmp/stills"


func _init() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var name: String = a[0]
	var spot := Vector3(float(a[1]), float(a[2]), float(a[3]))
	var heading: float = deg_to_rad(float(a[4]))
	var speed: float = float(a[5]) / 3.6
	var frames: Array = []
	for f in a[6].split(","):
		frames.append(int(f))
	var throttle: float = float(a[7]) if a.size() > 7 else 0.8
	var pitch: float = float(a[8]) if a.size() > 8 else 0.0
	var roll: float = float(a[9]) if a.size() > 9 else 0.0
	DirAccess.make_dir_recursive_absolute(OUT)
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var jet: RefCounted = scene.world.jets[0]
	if a[1] == "start":
		# The test range's own start, as it opens.
		var keep_throttle: float = throttle
		scene.input_override = func(s: Node) -> void:
			s.player.pitch = pitch
			s.player.roll = roll
			s.player.yaw = 0.0
			s.player.throttle = keep_throttle
		await _capture(scene, jet, name, frames)
		quit()
		return
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var attitude: Quaternion = Quaternion(Vector3.UP, -heading) * scene._spawn_attitude(jet)
	jet.place(spot, forward * speed, attitude)
	jet.core_spool = 0.85
	jet.measure(scene.world)
	scene.throttle_level = throttle
	scene._cur_position = jet.position
	scene._prev_position = jet.position
	scene._cur_rotation = jet.orientation
	scene._prev_rotation = jet.orientation
	scene._chase_snap = true
	scene.input_override = func(s: Node) -> void:
		s.player.pitch = pitch
		s.player.roll = roll
		s.player.yaw = 0.0
		s.player.throttle = throttle
	await _capture(scene, jet, name, frames)
	quit()


func _capture(scene: Node, jet: RefCounted, name: String, frames: Array) -> void:
	var last: int = frames.max()
	for f in last + 1:
		await process_frame
		await RenderingServer.frame_post_draw
		if f in frames:
			root.get_viewport().get_texture().get_image().save_jpg("%s/%s_%03d.jpg" % [OUT, name, f], 0.88)
	if scene.get("_clutter") != null:
		var near: Dictionary = {}
		var total: Dictionary = {}
		for mmi in scene._clutter.get_children():
			var kind: String = str(mmi.multimesh.mesh.get_instance_id())
			var tris: int = mmi.multimesh.mesh.surface_get_array_len(0) / 3
			total[tris] = total.get(tris, 0) + mmi.multimesh.instance_count
			var d: float = mmi.multimesh.get_aabb().get_center().distance_to(scene._camera.global_position)
			if d < mmi.visibility_range_end and d >= mmi.visibility_range_begin:
				near[tris] = near.get(tris, 0) + mmi.multimesh.instance_count
		print("clutter chunks %d; instances by triangles per mesh, all: %s, within reach: %s" % [scene._clutter.built, total, near])
	print("%s: %.0f km/h, %.0f m up, %.0f m above the ground, fov %.1f" % [name, jet.velocity.length() * 3.6, jet.position.y,
		jet.position.y - scene.world.terrain.height_at(jet.position.x, jet.position.z), scene._camera.fov])
