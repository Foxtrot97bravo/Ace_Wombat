extends SceneTree
## Starts each of the test range's AI fights (7, 8, 9) and flies it for a
## minute with the player's jet hands off at 80% throttle, headless, and
## prints where the AI jet went: how low it got over the ground, whether it
## or you hit anything, and how close it came to you. For checking a change
## to where the fights start.
##   godot --headless --path . --script res://wip/fight_start_probe.gd

const SECONDS: float = 60.0


func _init() -> void:
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.input_override = func(s: Node) -> void:
		s.player.pitch = 0.0
		s.player.roll = 0.0
		s.player.yaw = 0.0
		s.player.throttle = 0.8
	for level in 3:
		scene._fly_again(scene.Start.FIGHT_ROOKIE + level)
		var me: RefCounted = scene.world.jets[0]
		var ai: RefCounted = scene.world.jets[scene._ai_index]
		var low_ai: float = 1e9
		var low_me: float = 1e9
		var nearest: float = 1e9
		var high_ai: float = 0.0
		var t: float = 0.0
		while t < SECONDS:
			scene._process(0.1)
			t += 0.1
			low_ai = minf(low_ai, ai.position.y - scene.world.terrain.height_at(ai.position.x, ai.position.z))
			low_me = minf(low_me, me.position.y - scene.world.terrain.height_at(me.position.x, me.position.z))
			high_ai = maxf(high_ai, ai.position.y)
			nearest = minf(nearest, ai.position.distance_to(me.position))
			if me.crashed or me.killed or ai.crashed or ai.killed:
				break
		print("%s: %.0f s; AI lowest %.0f m over the ground, highest %.0f m up, nearest you %.0f m; you lowest %.0f m%s%s%s%s" % [
			["Rookie", "Veteran", "Ace"][level], t, low_ai, high_ai, nearest, low_me,
			", AI CRASHED" if ai.crashed else "", ", AI shot down" if ai.killed else "",
			", you CRASHED" if me.crashed else "", ", you shot down" if me.killed else ""])
	quit()
