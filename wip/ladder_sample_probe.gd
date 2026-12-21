extends SceneTree
## Flies a few of the Stage 15 skill ladder's duels (on two threads) and
## prints each outcome: a quick look at the ladder after an AI change, not
## the gate. Args: duels per pairing (default 4).

const S15 = preload("res://tests/stage15_ai_pilots_test.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var per: int = int(args[0]) if args.size() > 0 else 4
	S15._warm()
	var items: Array = []
	for pair in [[2, 1], [1, 0]]:
		for k in per:
			items.append({"high": pair[0], "low": pair[1], "seed": k + 1})
	var results: Array = S15.parallel(items, S15.ladder_duel)
	for r in results:
		print("%d over %d, seed %s: %s, kills %d, damage %.0f dealt to %.0f taken" % [r["high"], r["low"], str(r.get("seed", "?")), r["outcome"], r["kills"], r["dealt"], r["taken"]])
	quit()
