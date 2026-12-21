extends SceneTree
## The test range's frame rate and sim speed readout: 3 s flown as fast as
## this machine draws, then 3 s with every frame held up 180 ms (about 5
## frames a second, below the 10 the sim needs to keep up). Prints what the
## readout says each second and saves a picture of each half to /tmp/speed/.
## Run in a window with DISPLAY set.

const OUT: String = "/tmp/speed"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.input_override = func(s: Node) -> void:
		s.player.pitch = 0.0
		s.player.roll = 0.0
		s.player.yaw = 0.0
		s.player.throttle = 0.8
	for half in [["fast", 0], ["held_up", 180]]:
		var started: int = Time.get_ticks_msec()
		var next_print: int = started + 1000
		var first_tick: int = scene.world.tick
		while Time.get_ticks_msec() - started < 3000:
			await process_frame
			if half[1] > 0:
				OS.delay_msec(half[1])
			if Time.get_ticks_msec() >= next_print:
				next_print += 1000
				print("%s: %d frames a second, the readout's sim speed %d%%" % [half[0], roundi(Engine.get_frames_per_second()), roundi(scene._sim_speed * 100.0)])
		var real: float = (Time.get_ticks_msec() - started) / 1000.0
		print("%s: %.1f s of sim in %.1f s of real time (%d%%)" % [half[0], (scene.world.tick - first_tick) / 120.0, real, roundi((scene.world.tick - first_tick) / 120.0 / real * 100.0)])
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, half[0]])
	quit()
