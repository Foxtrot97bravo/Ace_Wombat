extends SceneTree
## Flies the test range the way Kish did: from the Air start, hold S (pull)
## for 2.5 s, let go, and fly on hands off. Every frame is logged to
## /tmp/keypull/log.csv (stick, G, angle of attack, the nose's and the flight
## path's angle above the horizon, pitch rate, and the camera's pitch) and a
## picture is saved every 6 frames around the let-go to /tmp/keypull/.
## Run in a window (DISPLAY set) with --fixed-fps 60, so a frame is 1/60 s.
## Args: how long to pull in seconds (default 2.5), then any of "w" to push
## instead, "turn" to roll right (D) for 0.4 s first and pull in the bank, and
## "nose" for the old camera that followed the nose; each run with any of
## these writes to its own folder, such as /tmp/keypull_w/ or
## /tmp/keypull_turn_nose/.

const OUT_BASE: String = "/tmp/keypull"
const LEVEL_FRAMES: int = 60
const AFTER_FRAMES: int = 270


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var OUT: String = OUT_BASE + ("_" + "_".join(args.slice(1)) if args.size() > 1 else "")
	DirAccess.make_dir_recursive_absolute(OUT)
	var hold_s: float = float(args[0]) if args.size() > 0 else 2.5
	var action: String = "pitch_down" if args.has("w") else "pitch_up"
	var turn: bool = args.has("turn")
	var hold_frames: int = roundi(hold_s * 60.0)
	var release_frame: int = LEVEL_FRAMES + hold_frames
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	root.add_child(scene)
	scene.chase_follows_path = not args.has("nose")
	await process_frame
	await process_frame
	var jet: RefCounted = scene.world.jets[0]
	var log := FileAccess.open(OUT + "/log.csv", FileAccess.WRITE)
	log.store_line("frame,t,stick,g,alpha_deg,nose_deg,path_deg,pitch_rate_deg_s,camera_deg,nose_off_camera_deg,speed_kmh,altitude_m")
	for f in release_frame + AFTER_FRAMES:
		if turn and f == LEVEL_FRAMES - 24:
			Input.action_press("roll_right")
		if turn and f == LEVEL_FRAMES:
			Input.action_release("roll_right")
		if f == LEVEL_FRAMES:
			Input.action_press(action)
		if f == release_frame:
			Input.action_release(action)
		await process_frame
		await RenderingServer.frame_post_draw
		var nose: Vector3 = jet.orientation * Vector3.FORWARD
		var speed: float = jet.velocity.length()
		var look: Vector3 = -scene._camera.global_transform.basis.z
		var off: Vector3 = Basis((scene._chase_rotation.inverse() * jet.orientation).normalized()).get_euler()
		log.store_line("%d,%.4f,%.3f,%.3f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.1f,%.1f" % [
			f, (f - release_frame) / 60.0, scene.player.pitch, jet.load_factor, rad_to_deg(jet.alpha),
			rad_to_deg(asin(nose.y)), rad_to_deg(asin(jet.velocity.y / maxf(speed, 1.0))),
			rad_to_deg(jet.angular_velocity.x), rad_to_deg(asin(look.y)), rad_to_deg(off.x),
			speed * 3.6, jet.position.y])
		var around_release: bool = f >= release_frame - 30 and f <= release_frame + 150 and (f - release_frame) % 6 == 0
		var during_pull: bool = f >= LEVEL_FRAMES and f < release_frame - 30 and (f - LEVEL_FRAMES) % 15 == 0
		if around_release or during_pull or f == LEVEL_FRAMES - 1:
			root.get_viewport().get_texture().get_image().save_png("%s/frame_%03d.png" % [OUT, f])
	log.close()
	print("pulled %.1f s, let go at frame %d" % [hold_s, release_frame])
	quit()
