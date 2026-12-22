extends SceneTree
## Flies one of the Flight feel stage's four moments in the test range with
## the keyboard, as Kish would, and saves every frame and a log line per frame.
##   afterburner: from the Air start, Shift held to full afterburner, then
##     hands off, level, for 8 s.
##   break: a hard break turn: D rolls right into a steep bank, S pulls full
##     for 4 s, then S is let go and A rolls level again.
##   let_go: S pulled full for 2.5 s, then let go, and 3 s hands off.
##   dive: W pushes the nose down into a dive, hands off for 3 s while it
##     gathers speed, then S pulls out until the jet is level, and let go.
## Args: the moment, then "today" to fly with the jets as their airframes say
## instead of the test build's feel. Frames and log go to
## /tmp/moments/<moment>[_today]/. Run in a window (DISPLAY set) with
## --fixed-fps 60.

const SETTLE_FRAMES: int = 30

# Each moment: [frame, action, true to press / false to let go], frames
# counted after the settle; and how many frames it runs.
const MOMENTS: Dictionary = {
	"afterburner": {"frames": 510, "keys": [[0, "throttle_up", true], [36, "throttle_up", false]]},
	"break": {"frames": 480, "keys": [
		[30, "roll_right", true], [52, "roll_right", false],
		[60, "pitch_up", true], [300, "pitch_up", false],
		[320, "roll_left", true], [342, "roll_left", false]]},
	"let_go": {"frames": 360, "keys": [[30, "pitch_up", true], [180, "pitch_up", false]]},
	"dive": {"frames": 660, "keys": [
		[30, "pitch_down", true], [180, "pitch_down", false],
		[360, "pitch_up", true], [-1, "pitch_up", false]]},
}


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var moment: String = args[0] if args.size() > 0 else "let_go"
	var today: bool = args.has("today")
	var out: String = "/tmp/moments/%s%s" % [moment, "_today" if today else ""]
	DirAccess.make_dir_recursive_absolute(out)
	var plan: Dictionary = MOMENTS[moment]
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	if today:
		scene._switch_feel()
	await process_frame
	var jet: RefCounted = scene.world.jets[0]
	var log := FileAccess.open(out + "/log.csv", FileAccess.WRITE)
	log.store_line("frame,t,throttle,stick_pitch,stick_roll,speed_kmh,g,alpha_deg,nose_deg,path_deg,bank_deg,heading_deg,altitude_m,mach")
	var pulling_out: bool = false
	for f in SETTLE_FRAMES + plan.frames:
		var k: int = f - SETTLE_FRAMES
		for key in plan["keys"]:
			if key[0] == k:
				if key[2]:
					Input.action_press(key[1])
				else:
					Input.action_release(key[1])
		await process_frame
		await RenderingServer.frame_post_draw
		var speed: float = jet.velocity.length()
		var path: float = asin(clampf(jet.velocity.y / maxf(speed, 1.0), -1.0, 1.0))
		# The dive's pull-out ends when the flight path comes back to level.
		if moment == "dive" and k >= 360 and not pulling_out:
			pulling_out = true
		if moment == "dive" and pulling_out and path >= 0.0 and Input.is_action_pressed("pitch_up"):
			Input.action_release("pitch_up")
		var nose: Vector3 = jet.orientation * Vector3.FORWARD
		var right: Vector3 = jet.orientation * Vector3.RIGHT
		var up: Vector3 = jet.orientation * Vector3.UP
		var heading: float = rad_to_deg(atan2(nose.x, -nose.z))
		log.store_line("%d,%.4f,%.3f,%.3f,%.3f,%.1f,%.3f,%.2f,%.2f,%.2f,%.1f,%.1f,%.1f,%.3f" % [
			k, k / 60.0, scene.throttle_level, scene.player.pitch, scene.player.roll, speed * 3.6,
			jet.load_factor, rad_to_deg(jet.alpha), rad_to_deg(asin(nose.y)), rad_to_deg(path),
			rad_to_deg(atan2(-right.y, up.y)), heading, jet.position.y, jet.mach])
		if k >= 0:
			root.get_viewport().get_texture().get_image().save_jpg("%s/frame_%03d.jpg" % [out, k], 0.85)
	log.close()
	for action in ["throttle_up", "roll_right", "roll_left", "pitch_up", "pitch_down"]:
		Input.action_release(action)
	print("%s%s: %d frames to %s" % [moment, " (today's)" if today else "", plan.frames, out])
	quit()
