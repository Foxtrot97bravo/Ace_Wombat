extends SceneTree
## Pictures of the test range's storm cell from the chase camera, the jet
## placed at a few distances and attitudes with the sim frozen, saved to
## /tmp/shots/. Run in a window (DISPLAY set): it renders.

const OUT: String = "/tmp/shots"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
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
	print("storm cell at %s, radius %.0f m, from %.0f to %.0f m; camera fov %.1f, keep_aspect %d, viewport %s" % [
		str(centre.round()), storm.radius, storm.base, storm.top, scene._camera.fov, scene._camera.keep_aspect, str(root.get_viewport().get_visible_rect().size)])
	scene.frozen = true
	# [name, distance from the cell's edge (m), height (m), bank (deg), pitch (deg), yaw off the cell (deg)]
	var views: Array = [
		["level_6km", 6000.0, 2000.0, 0.0, 0.0, 0.0],
		["level_2km", 2000.0, 2000.0, 0.0, 0.0, 0.0],
		["turning_3km", 3000.0, 2000.0, 70.0, 10.0, -25.0],
		["climbing_3km", 3000.0, 1500.0, 0.0, 35.0, 0.0],
		["low_looking_up_1km", 1000.0, 300.0, 0.0, 25.0, 0.0],
		["off_to_the_side_2km", 2000.0, 2000.0, 0.0, 0.0, 40.0],
	]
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
		for k in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = root.get_viewport().get_texture().get_image()
		image.save_png("%s/%s.png" % [OUT, v[0]])
		print("saved %s" % v[0])
	quit()
