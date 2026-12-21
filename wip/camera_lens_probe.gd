extends SceneTree
## The test range's chase camera through different lenses: the views where
## the storm cell's tower looked like a trumpet, each at a few fields of view
## with the camera moved back so the jet keeps its size and place on screen.
## Saved to /tmp/lens/<view>_<fov>.png. Run in a window (DISPLAY set).
## Args: fields of view in degrees (default 75 65 55 50).

const OUT: String = "/tmp/lens"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var fovs: Array = []
	for a in OS.get_cmdline_user_args():
		fovs.append(float(a))
	if fovs.is_empty():
		fovs = [75.0, 65.0, 55.0, 50.0]
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var world: RefCounted = scene.world
	var storm: RefCounted = null
	for f in world.wind.features:
		if f.get("radius") != null:
			storm = f
	var c: Vector2 = storm.centre_at(world.tick)
	var centre := Vector3(c.x, 0.5 * (storm.base + storm.top), c.y)
	scene.frozen = true
	# [name, distance from the cell's edge (m), height (m), bank (deg), pitch (deg), yaw off the cell (deg)]
	var views: Array = [
		["climbing_3km", 3000.0, 1500.0, 0.0, 35.0, 0.0],
		["turning_3km", 3000.0, 2000.0, 70.0, 10.0, -25.0],
		["low_looking_up_1km", 1000.0, 300.0, 0.0, 25.0, 0.0],
	]
	# The old camera: 75°, 22 m back and 4 m up, looking 2.3° below the nose.
	var up_angle: float = atan2(4.0, 22.0)
	var below_centre: float = up_angle - atan2(2.5, 62.0)
	for fov in fovs:
		var k: float = tan(deg_to_rad(37.5)) / tan(deg_to_rad(0.5 * fov))
		scene.chase_fov_deg = fov
		scene.chase_offset = Vector3(0.0, 4.0, 22.0) * k
		scene.chase_look_down_deg = rad_to_deg(up_angle - atan(tan(below_centre) / k))
		print("fov %.0f: camera %.1f m back, %.1f m up, looking %.2f deg below the nose" % [fov, scene.chase_offset.z, scene.chase_offset.y, scene.chase_look_down_deg])
		for v in views:
			var from: Vector3 = centre + Vector3(0.0, 0.0, storm.radius + float(v[1]))
			from.y = float(v[2])
			var to_cell: Vector3 = Vector3(centre.x, from.y, centre.z) - from
			var heading := Basis.looking_at(to_cell.normalized(), Vector3.UP)
			var attitude: Basis = heading * Basis(Vector3.UP, deg_to_rad(-float(v[5]))) * Basis(Vector3.RIGHT, deg_to_rad(float(v[4]))) * Basis(Vector3.FORWARD, deg_to_rad(-float(v[3])))
			var jet: RefCounted = world.jets[0]
			jet.place(from, attitude * Vector3.FORWARD * 220.0, attitude.get_rotation_quaternion())
			scene._prev_position = jet.position
			scene._cur_position = jet.position
			scene._prev_rotation = jet.orientation
			scene._cur_rotation = jet.orientation
			scene._chase_snap = true
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var image: Image = root.get_viewport().get_texture().get_image()
			image.save_png("%s/%s_%d.png" % [OUT, v[0], roundi(fov)])
	quit()
