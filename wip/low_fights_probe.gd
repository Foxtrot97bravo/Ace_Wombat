extends SceneTree
## Flies the Stage 15 batch's low-level fights (and, with "all", every kind)
## for the first N seeds and counts the jets that hit the ground, forced or
## not. Args: N (default 60), "all".

const S15 = preload("res://tests/stage15_ai_pilots_test.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(args[0]) if args.size() > 0 and args[0].is_valid_int() else 60
	var every: bool = "all" in args
	var items: Array = []
	for seed in range(1, S15.FIGHTS + 1):
		var item: Dictionary = S15.batch_fight(seed)
		if every or item["kind"] == "low":
			items.append(item)
		if items.size() >= n:
			break
	var started: int = Time.get_ticks_msec()
	var fights: Array = S15.parallel(items, S15.fly_fight)
	var crashes: int = 0
	var unforced := PackedStringArray()
	for f in fights:
		for c in f["crashes"]:
			crashes += 1
			if not c[3]:
				unforced.append("seed %d (%s) at %.1f s" % [f["seed"], f["kind"], c[0] / 120.0])
	print("%d fights: %d jets hit the ground, %d unforced%s; %.0f s" % [fights.size(), crashes, unforced.size(), (": " + "; ".join(unforced)) if not unforced.is_empty() else "", (Time.get_ticks_msec() - started) / 1000.0])
	quit()
