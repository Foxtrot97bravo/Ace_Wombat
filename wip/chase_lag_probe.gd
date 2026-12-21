extends SceneTree
## The test range's chase camera as the jet rolls into a turn and pulls, at a
## fixed 60 frames a second: how far the jet turns away from the camera while
## it rolls and pulls, and how soon the camera catches up after. Prints every
## 0.1 s and saves a few frames to /tmp/chase/. Run in a window with DISPLAY
## set and --fixed-fps 60, so every frame is 1/60 s of flight.

const OUT: String = "/tmp/chase"
const KMH: float = 1.0 / 3.6
## Full right stick for 0.5 s (frames 30 to 59), then full back stick for
## 2 s (frames 90 to 209): a roll into a turn and a pull.
const ROLL_FROM: int = 30
const ROLL_TO: int = 60
const PULL_FROM: int = 90
const PULL_TO: int = 210
const SHOTS: Array = [29, 50, 62, 150, 215, 240]
const FRAMES: int = 270

var counter: Dictionary = {"frame": 0}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var jet: RefCounted = scene.world.jets[0]
	# Clear air, the storm cell 25 km ahead for something to see.
	jet.place(Vector3(6000.0, 3000.0, 6000.0), Vector3(0.0, 0.0, -650.0 * KMH), Quaternion.IDENTITY)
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
		if state.frame >= ROLL_FROM and state.frame < ROLL_TO:
			s.player.roll = 1.0
		if state.frame >= PULL_FROM and state.frame < PULL_TO:
			s.player.pitch = 1.0
	print("lens %.0f deg, roll follows in %.2f s, pitch and yaw in %.2f s" % [scene.chase_fov_deg, scene.chase_roll_lag_s, scene.chase_turn_lag_s])
	var most_roll: float = 0.0
	var most_pitch: float = 0.0
	var most_dip: float = 0.0
	# The last frame the jet was still off the camera by more than 2 deg of
	# roll after the roll, or 1 deg of pitch after the pull.
	var roll_last: int = ROLL_TO
	var pitch_last: int = PULL_TO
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
		if f >= ROLL_FROM and f < ROLL_TO:
			most_roll = maxf(most_roll, absf(roll_off))
		if f >= PULL_FROM and f < PULL_TO:
			most_pitch = maxf(most_pitch, absf(pitch_off))
		if f >= ROLL_TO and f < PULL_FROM and absf(roll_off) >= 2.0:
			roll_last = f
		if f >= PULL_TO and absf(pitch_off) >= 1.0:
			pitch_last = f
		if f >= PULL_TO:
			most_dip = minf(most_dip, pitch_off)
		if f % 6 == 0:
			print("t %.2f s  stick pitch %+.1f roll %+.1f  bank %+5.0f deg  G %.1f  jet off the camera: roll %+5.1f deg, pitch %+5.1f deg" % [
				f / 60.0, scene.player.pitch, scene.player.roll, bank, jet.load_factor, roll_off, pitch_off])
		if f in SHOTS:
			root.get_viewport().get_texture().get_image().save_png("%s/frame_%03d.png" % [OUT, f])
	print("roll: the jet ran up to %.1f deg ahead of the camera; within 2 deg for good %.2f s after the roll stopped" % [most_roll, (roll_last + 1 - ROLL_TO) / 60.0])
	print("pull: the nose ran up to %.1f deg ahead of the camera; after letting go it dipped to %.1f deg and was within 1 deg for good %.2f s after" % [most_pitch, most_dip, (pitch_last + 1 - PULL_TO) / 60.0])
	quit()
