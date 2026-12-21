extends SceneTree
## What the test range costs to run, headless: how many jets its world
## steps, and how much time a second of flying takes, for each start (1 Air,
## 7 a fight, 5 Rival Squadron), with the sim alone and with everything else
## the scene does each frame. At 1.0 s or more per second of flying, a
## machine this fast couldn't keep up and the sim would run in slow motion.

func _init() -> void:
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.input_override = func(s: Node) -> void:
		s.player.pitch = 0.0
		s.player.roll = 0.0
		s.player.yaw = 0.0
		s.player.throttle = 0.8
	var world: RefCounted = scene.world
	print("the world steps %d jets, %d trucks, %d vehicles" % [world.jets.size(), world.trucks.size(), world.vehicles.size()])
	for start in [scene.Start.AIR, scene.Start.FIGHT_ACE, scene.Start.SQUADRON]:
		scene._fly_again(start)
		for k in 5:
			scene._process(0.1)
		var t0: int = Time.get_ticks_usec()
		for k in 50:
			scene._process(0.1)
		var whole: float = (Time.get_ticks_usec() - t0) / 1e6 / 5.0
		var packed: PackedFloat32Array = scene._packed.duplicate()
		var t1: int = Time.get_ticks_usec()
		for k in 120 * 2:
			world.step_flat(packed)
		var sim: float = (Time.get_ticks_usec() - t1) / 1e6 / 2.0
		print("start %s: one second of flying takes %.3f s here (the sim's step alone %.3f s)" % [scene.Start.keys()[start], whole, sim])
	quit()
