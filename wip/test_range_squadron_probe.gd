extends SceneTree
## Starts a Rival Squadron match in the test range with you flying straight
## and level, and reports the match as it goes: the screen's match line and
## radio calls, who went down, the winner, and how fast it runs.

const MAX_S: float = 300.0


func _init() -> void:
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene._fly_again(scene.Start.SQUADRON)
	scene.input_override = func(s: Node) -> void:
		s.player.pitch = 0.0
		s.player.roll = 0.0
		s.player.yaw = 0.0
		s.player.throttle = 0.8
	var flown: float = 0.0
	var started: int = Time.get_ticks_msec()
	var printed_radio: bool = false
	while flown < MAX_S and scene._squadron.winner() < 0:
		scene._process(0.1)
		flown += 0.1
		if not printed_radio and scene._radio_lines().size() > 4:
			print("radio at %.0f s:\n  %s" % [flown, "\n  ".join(scene._radio_lines())])
			printed_radio = true
		if scene.frozen and scene._killcam != null:
			print("killcam at %.0f s: %s" % [flown, scene._killcam_text().split("\n")[0]])
			# Let the match go on without you, as after a fly-again would not.
			scene.frozen = false
			scene._killcam = null
			scene._death_tick = 1 << 30
	var wall: float = (Time.get_ticks_msec() - started) / 1000.0
	var lines := PackedStringArray()
	for e in scene._squadron.log:
		lines.append("%.0f s %s (%s%s)" % [e[0] / 120.0, scene._squadron.callsigns[e[1]], e[3], ", " + scene._squadron.callsigns.get(e[2], "?") if e[2] >= 0 else ""])
	print("%s after %.0f s of match in %.1f s of wall time (%.1f times real time)" % [scene._mode_line(), flown, wall, flown / maxf(wall, 0.001)])
	print("went down: " + "; ".join(lines))
	quit()
