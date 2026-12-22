extends SceneTree
## Films one of the speed feel moments in the test range, every frame and its
## sound, for a before-and-after video: the jet placed at the same spot,
## heading and speed in both builds and flown with the keyboard as Kish would.
## Works on this morning's build too (copy it into that checkout's wip/).
##
## DISPLAY=:99 godot --path . --fixed-fps 60 --script res://wip/speed_film_probe.gd -- moment out_dir
## Frames go to out_dir/frame_NNN.jpg, the sound to out_dir/sound.f32 (raw
## 32-bit float stereo at the mixer's rate, as the mixer makes it each frame)
## and a line per frame to out_dir/log.csv.
##
## Moments:
##   deck: about 90 m over the fields east of the airfield, past the 700 m
##     tower, 6 s.
##   canyon: down the western plateau's canyon, 400 m above its floor with
##     the walls either side, 5 s.
##   afterburner: from the new Air start, Shift held to full afterburner,
##     then hands off, 7 s.
##   cloud: through a low cloud puff at 1,400 m, 7.5 s.
##   break: a hard break turn over the fields: D rolls right into a steep
##     bank, S pulls full for 4 s, then A rolls level again, 7 s.

const SoundMixer = preload("res://game/test_range/sound_mixer.gd")

# Each moment: where, heading (degrees, 0 is north), speed on the HUD, how
# many frames, and the keys: [frame, action, true to press / false to let go].
const MOMENTS: Dictionary = {
	"deck": {"at": Vector3(2900.0, 220.0, 4800.0), "heading": 0.0, "kmh": 1440.0, "frames": 360, "keys": []},
	"canyon": {"at": Vector3(-5920.0, 550.0, 3300.0), "heading": 0.0, "kmh": 1300.0, "frames": 300, "keys": []},
	"afterburner": {"at": Vector3(2000.0, 450.0, 5000.0), "heading": 0.0, "kmh": 1440.0, "frames": 420,
		"keys": [[0, "throttle_up", true], [36, "throttle_up", false]]},
	"cloud": {"at": Vector3(4227.0, 1395.0, 2900.0), "heading": 0.0, "kmh": 1440.0, "frames": 450, "keys": []},
	"break": {"at": Vector3(2000.0, 700.0, 5000.0), "heading": 0.0, "kmh": 1440.0, "frames": 420, "keys": [
		[30, "roll_right", true], [52, "roll_right", false],
		[60, "pitch_up", true], [300, "pitch_up", false],
		[320, "roll_left", true], [342, "roll_left", false]]},
}


func _init() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var moment: Dictionary = MOMENTS[a[0]]
	var out: String = a[1]
	DirAccess.make_dir_recursive_absolute(out)
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	# Let the ground clutter finish before filming, where the build has it,
	# without letting the sim run: the workers build, this adds what's done.
	var waited: int = Time.get_ticks_msec()
	if scene.get("_clutter") != null:
		while scene._clutter.queued > 0:
			scene._clutter._process(0.0)
			OS.delay_msec(10)
	print("clutter ready after %.1f s" % ((Time.get_ticks_msec() - waited) / 1000.0))
	var jet: RefCounted = scene.world.jets[0]
	var heading: float = deg_to_rad(moment.heading)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var attitude: Quaternion = Quaternion(Vector3.UP, -heading) * scene._spawn_attitude(jet)
	jet.place(moment.at, forward * moment.kmh / 3.6, attitude)
	jet.core_spool = 0.85
	jet.measure(scene.world)
	scene.throttle_level = 0.8
	scene._cur_position = jet.position
	scene._prev_position = jet.position
	scene._cur_rotation = jet.orientation
	scene._prev_rotation = jet.orientation
	scene._chase_snap = true
	# The sound: the mixer makes exactly a frame's worth each frame here,
	# instead of whatever the sound card asks for.
	var mixer: Node = scene._sound
	mixer.set_process(false)
	var sound := FileAccess.open(out + "/sound.f32", FileAccess.WRITE)
	var log := FileAccess.open(out + "/log.csv", FileAccess.WRITE)
	log.store_line("frame,speed_kmh,altitude_m,above_ground_m,x,z,fov,g,crashed")
	var low: float = 1e9
	for f in moment.frames:
		for key in moment["keys"]:
			if key[0] == f:
				if key[2]:
					Input.action_press(key[1])
				else:
					Input.action_release(key[1])
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_jpg("%s/frame_%03d.jpg" % [out, f], 0.85)
		var still: Array = []
		for event in mixer._waiting:
			if event.arrives <= mixer._tick:
				mixer._voices.append(mixer._voice_for(event))
			else:
				still.append(event)
		mixer._waiting = still
		var samples: int = roundi((f + 1) * SoundMixer.RATE / 60.0) - roundi(f * SoundMixer.RATE / 60.0)
		for v in mixer._render(samples):
			sound.store_float(v.x)
			sound.store_float(v.y)
		var above: float = jet.position.y - scene.world.terrain.height_at(jet.position.x, jet.position.z)
		low = minf(low, above)
		log.store_line("%d,%.1f,%.1f,%.1f,%.1f,%.1f,%.2f,%.2f,%s" % [f, jet.velocity.length() * 3.6, jet.position.y, above,
			jet.position.x, jet.position.z, scene._camera.fov, jet.load_factor, str(jet.crashed or jet.killed)])
	for key in moment["keys"]:
		Input.action_release(key[1])
	sound.close()
	log.close()
	print("%s: %d frames to %s; lowest %.0f m above the ground; ends at %.0f km/h%s" % [a[0], moment.frames, out, low,
		jet.velocity.length() * 3.6, ", CRASHED" if jet.crashed or jet.killed else ""])
	quit()
