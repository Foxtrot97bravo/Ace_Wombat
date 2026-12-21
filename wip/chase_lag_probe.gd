extends SceneTree
## The test range's chase camera through a full-stick roll and a full pull,
## at a fixed 60 frames a second: how far the jet turns away from the camera
## while it rolls and pulls, and how soon the camera catches up after. Prints
## every 0.1 s and saves a few frames to /tmp/chase/. Run in a window with
## DISPLAY set and --fixed-fps 60, so every frame is 1/60 s of flight.

const OUT: String = "/tmp/chase"
const KMH: float = 1.0 / 3.6
## [first frame, last frame, pitch, roll]: a 1 s roll, then a 2 s pull.
const STICK: Array = [[30, 90, 0.0, 1.0], [150, 270, 1.0, 0.0]]
const SHOTS: Array = [29, 60, 92, 110, 210, 275, 300]
const FRAMES: int = 330

var counter: Dictionary = {"frame": 0}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var jet: RefCounted = scene.world.jets[0]
	jet.place(Vector3(0.0, 3000.0, 0.0), Vector3(0.0, 0.0, -650.0 * KMH), Quaternion.IDENTITY)
	jet.measure(scene.world)
	scene._prev_position = jet.position
	scene._cur_position = jet.position
	scene._prev_rotation = jet.orientation
	scene._cur_rotation = jet.orientation
	scene._chase_snap = true
	var state: Dictionary = counter
	scene.input_override = func(s: Node) -> void:
		s.player.pitch = 0.0
		s.player.roll = 0.0
		s.player.yaw = 0.0
		s.player.throttle = 0.8
		for st in STICK:
			if state.frame >= st[0] and state.frame < st[1]:
				s.player.pitch = st[2]
				s.player.roll = st[3]
	print("lens %.0f deg, roll follows in %.2f s, pitch and yaw in %.2f s" % [scene.chase_fov_deg, scene.chase_roll_lag_s, scene.chase_turn_lag_s])
	var most_roll: float = 0.0
	var most_pitch: float = 0.0
	var roll_settled: float = -1.0
	var pitch_settled: float = -1.0
	for f in FRAMES:
		counter.frame = f
		await process_frame
		await RenderingServer.frame_post_draw
		var alpha: float = scene.driver.interpolation_alpha()
		var rotation_now: Quaternion = scene._prev_rotation.slerp(scene._cur_rotation, alpha)
		var off: Vector3 = Basis((scene._chase_rotation.inverse() * rotation_now).normalized()).get_euler()
		var roll_off: float = rad_to_deg(off.z)
		var pitch_off: float = rad_to_deg(off.x)
		var bank: float = rad_to_deg(Basis(rotation_now).get_euler().z)
		if f >= 30 and f < 90:
			most_roll = maxf(most_roll, absf(roll_off))
		if f >= 150 and f < 270:
			most_pitch = maxf(most_pitch, absf(pitch_off))
		if f >= 90 and roll_settled < 0.0 and absf(roll_off) < 2.0:
			roll_settled = (f - 90) / 60.0
		if f >= 270 and pitch_settled < 0.0 and absf(pitch_off) < 1.0:
			pitch_settled = (f - 270) / 60.0
		if f % 6 == 0:
			print("t %.2f s  stick pitch %+.1f roll %+.1f  bank %+5.0f deg  G %.1f  jet off the camera: roll %+5.1f deg, pitch %+5.1f deg" % [
				f / 60.0, scene.player.pitch, scene.player.roll, bank, jet.load_factor, roll_off, pitch_off])
		if f in SHOTS:
			root.get_viewport().get_texture().get_image().save_png("%s/frame_%03d.png" % [OUT, f])
	print("roll: the jet ran up to %.1f deg ahead of the camera; back within 2 deg %.2f s after the roll stopped" % [most_roll, roll_settled])
	print("pull: the nose ran up to %.1f deg ahead of the camera; back within 1 deg %.2f s after letting go" % [most_pitch, pitch_settled])
	quit()
