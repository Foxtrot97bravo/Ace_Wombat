extends SceneTree
## Starts a test range fight against each AI pilot level with you flying
## straight and level, and reports whether it shoots you down, how long that
## takes, and what the killcam says. Args: levels to fly (0 Rookie, 1
## Veteran, 2 Ace); default all three.

const MAX_S: float = 150.0


func _init() -> void:
	var levels: Array = []
	for a in OS.get_cmdline_user_args():
		levels.append(int(a))
	if levels.is_empty():
		levels = [0, 1, 2]
	for level in levels:
		await _fight(level)
	quit()


func _fight(level: int) -> void:
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene._fly_again(scene.Start.FIGHT_ROOKIE + level)
	scene.input_override = func(s: Node) -> void:
		s.player.pitch = 0.0
		s.player.roll = 0.0
		s.player.yaw = 0.0
		s.player.throttle = 0.8
	var world: RefCounted = scene.world
	var me: RefCounted = world.jets[0]
	var them: RefCounted = world.jets[scene._opponent_index]
	var closest: float = INF
	var flown: float = 0.0
	while flown < MAX_S and scene._killcam == null:
		scene._process(0.1)
		flown += 0.1
		closest = minf(closest, me.position.distance_to(them.position))
		if int(round(flown * 10.0)) % 100 == 0:
			print("  %3.0f s: range %5.0f m, you %3.0f m/s, it %3.0f m/s at %.1f G" % [flown, me.position.distance_to(them.position), me.velocity.length(), them.velocity.length(), them.load_factor])
	var line: String = "%s: " % scene.FIGHT_NAMES[level]
	if scene._killcam != null:
		line += "shot you down at %.1f s (death tick %d); killcam: %s" % [scene._death_tick * (1.0 / 120.0), scene._death_tick, scene._killcam_text().split("\n")[0]]
	else:
		line += "no kill in %.0f s; closest %.0f m; your structure %s; it is %s at %s" % [flown, closest, str(me.structure),
			"crashed" if them.crashed else "killed" if them.killed else "flying", str(them.position.round())]
		var log: Array = scene._opponent_pilot.brain.log if scene._opponent_pilot != null else []
		print("  its decisions (tick, goal, move, target, threat): ", str(log.slice(0, 12)))
	line += "; its jet visible: %s" % scene._opponent_visual.visible
	print(line)
	scene.queue_free()
	await process_frame
