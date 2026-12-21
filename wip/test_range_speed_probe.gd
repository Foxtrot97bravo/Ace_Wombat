extends SceneTree
## The Air start, flown hands off at a set throttle: the speed, height and
## climb over a minute, to see how quick the jet feels at 80% (full dry
## power) and in afterburner. Args: throttle (default 0.8).

func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var throttle: float = float(args[0]) if args.size() > 0 else 0.8
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.input_override = func(s: Node) -> void:
		s.player.pitch = 0.0
		s.player.roll = 0.0
		s.player.yaw = 0.0
		s.player.throttle = throttle
	scene._fly_again(scene.Start.AIR)
	var jet: RefCounted = scene.world.jets[0]
	for k in 61:
		if k >= 20 and k <= 32:
			var nearest: float = INF
			for j in range(1, scene.world.jets.size()):
				nearest = minf(nearest, jet.position.distance_to(scene.world.jets[j].position))
			print("   %3d s at %s  v %s  crashed %s killed %s frozen %s  structure %s  nearest jet %.0f m  tick %d" % [k, str(jet.position.round()), str(jet.velocity.round()), jet.crashed, jet.killed, scene.frozen, str(jet.structure), nearest, scene.world.tick])
		if k % 5 == 0:
			print("%3d s  %4.0f km/h  %4.0f m  climb %+4.0f m/s  spool %.2f  burner %.2f" % [k, jet.velocity.length() * 3.6, jet.position.y, jet.velocity.y, jet.core_spool, jet.afterburner])
		for f in 10:
			scene._process(0.1)
	quit()
