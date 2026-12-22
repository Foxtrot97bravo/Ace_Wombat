extends SceneTree
## Starts each of the test range's AI fights (7, 8, 9) in a fresh range, with
## your jet flown by an AI pilot of the same level through the same controls
## you'd use, and flies it for up to two minutes, headless. Prints how low
## each jet got over the ground and how the fight ended. For checking a change
## to where the fights start: nobody should fly into the ground.
##   godot --headless --path . --script res://wip/fight_start_probe.gd [fights per level]

const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const SECONDS: float = 120.0
const NAMES: Array = ["Rookie", "Veteran", "Ace"]


func _init() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var runs: int = int(a[0]) if a.size() > 0 else 1
	var ground_hits: int = 0
	for level in 3:
		for run in runs:
			var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
			root.add_child(scene)
			await process_frame
			for k in run:
				scene._fights += 1
			scene._fly_again(scene.Start.FIGHT_ROOKIE + level)
			var world: RefCounted = scene.world
			var team_of := PackedInt32Array()
			for j in world.jets.size():
				team_of.append(0 if j == 0 else 1)
			var mine: RefCounted = AIPilot.new(world, 0, team_of, null, Skill.make(level, scene.FIGHT_TEMPERAMENT, scene._ai_data), {
				"flight": PackedInt32Array([0]),
				"job": {"kind": "patrol", "centre": scene.FIGHT_AT, "radius": 3000.0, "altitude": scene.FIGHT_AT.y},
				"seed": 100 + run, "home": scene.SPAWN_POSITION})
			scene.input_override = func(s: Node) -> void:
				var given: RefCounted = mine.fly()
				s.player.pitch = given.pitch
				s.player.roll = given.roll
				s.player.yaw = given.yaw
				s.player.throttle = given.throttle
				s.player.buttons = given.buttons
			var me: RefCounted = world.jets[0]
			var ai: RefCounted = world.jets[scene._ai_index]
			var low_ai: float = 1e9
			var low_me: float = 1e9
			var t: float = 0.0
			while t < SECONDS:
				scene._process(1.0 / 120.0)
				t += 1.0 / 120.0
				low_ai = minf(low_ai, ai.position.y - world.terrain.height_at(ai.position.x, ai.position.z))
				low_me = minf(low_me, me.position.y - world.terrain.height_at(me.position.x, me.position.z))
				if me.crashed or me.killed or ai.crashed or ai.killed:
					break
			if me.crashed or ai.crashed:
				ground_hits += 1
			var ended: String = "still fighting"
			if ai.crashed:
				ended = "the AI flew into the ground"
			elif me.crashed:
				ended = "your jet flew into the ground"
			elif ai.killed:
				ended = "the AI was shot down"
			elif me.killed:
				ended = "your jet was shot down"
			print("%s fight %d: %.0f s, %s; lowest over the ground: AI %.0f m, yours %.0f m" % [NAMES[level], run + 1, t, ended, low_ai, low_me])
			scene.queue_free()
			await process_frame
	print("fights that ended in the ground: %d of %d" % [ground_hits, 3 * runs])
	quit()
