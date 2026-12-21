extends SceneTree
## Pictures of the test range's flight instruments with the jet held in a few
## attitudes (the sim frozen), saved to /tmp/hud/. Run in a window with
## DISPLAY set.

const OUT: String = "/tmp/hud"
const KMH: float = 1.0 / 3.6


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.frozen = true
	# [name, position, heading (deg), climb of the nose (deg), bank (deg, right
	#  wing down positive), angle of attack (deg), speed (km/h), afterburner]
	var views: Array = [
		["level", Vector3(6000.0, 3000.0, 6000.0), 0.0, 3.0, 0.0, 3.0, 650.0, 0.0],
		["climbing_banked", Vector3(6000.0, 3000.0, 6000.0), 45.0, 18.0, 30.0, 4.0, 600.0, 0.0],
		["hard_turn", Vector3(6000.0, 3000.0, 6000.0), 270.0, 6.0, 75.0, 16.0, 650.0, 0.0],
		["diving", Vector3(6000.0, 2000.0, 6000.0), 180.0, -30.0, 0.0, 1.0, 900.0, 0.0],
		["low_afterburner", Vector3(0.0, 300.0, 1500.0), 0.0, 2.0, 0.0, 2.0, 1000.0, 1.0],
		["inverted", Vector3(6000.0, 3000.0, 6000.0), 90.0, 0.0, 180.0, -3.0, 650.0, 0.0],
	]
	for v in views:
		var heading: float = deg_to_rad(float(v[2]))
		var attitude: Basis = Basis(Vector3.UP, -heading) * Basis(Vector3.RIGHT, deg_to_rad(float(v[3]))) * Basis(Vector3.FORWARD, deg_to_rad(float(v[4])))
		# The jet flies below its nose by the angle of attack.
		var along: Vector3 = attitude * (Basis(Vector3.RIGHT, -deg_to_rad(float(v[5]))) * Vector3.FORWARD)
		var jet: RefCounted = scene.world.jets[0]
		jet.place(v[1], along * float(v[6]) * KMH, attitude.get_rotation_quaternion())
		jet.afterburner = float(v[7])
		scene.throttle_level = 1.0 if float(v[7]) > 0.0 else 0.8
		jet.measure(scene.world)
		scene._prev_position = jet.position
		scene._cur_position = jet.position
		scene._prev_rotation = jet.orientation
		scene._cur_rotation = jet.orientation
		scene._chase_snap = true
		for k in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, v[0]])
		print("saved %s" % v[0])
	quit()
