extends SceneTree
## Flies Stage 15 batch fights with AI missile and decoy use in, and reports
## per skill level: missiles fired, flare and chaff presses, kills, crashes
## (and whether forced), and each fork's verdict (how the pilot could know,
## and how fast it answered). Args: first seed, number of fights.

const S15 = preload("res://tests/stage15_ai_pilots_test.gd")
const AIFights = preload("res://tests/ai_fights.gd")
const SimInput = preload("res://sim/sim_input.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var first: int = int(args[0]) if args.size() > 0 else 1
	var count: int = int(args[1]) if args.size() > 1 else 30
	S15._warm()
	var per_level: Array = [{}, {}, {}]
	var early: Array = []
	var margins: Array = [[], [], []]
	for seed in range(first, first + count):
		var item: Dictionary = S15.batch_fight(seed)
		var setup: RefCounted = item["setup"]
		var record: Dictionary = AIFights.fly(setup)
		var skills: Array = record["skills"]
		var n: int = (record["team_of"] as PackedInt32Array).size()
		var inputs: PackedFloat32Array = record["inputs"]
		var width: int = n * SimInput.FIELDS
		for j in n:
			if skills[j] == null:
				continue
			var tally: Dictionary = per_level[skills[j].level]
			var before: int = 0
			for t in record["ticks"]:
				var b: int = int(inputs[t * width + j * SimInput.FIELDS + 4])
				for bit in [16, 64, 128]:
					if b & bit and not before & bit:
						tally[bit] = tally.get(bit, 0) + 1
				before = b
			tally["pilots"] = tally.get("pilots", 0) + 1
		for k in record["kills"]:
			var by: int = k[2]
			if by >= 0 and skills[by] != null:
				per_level[skills[by].level]["kills"] = per_level[skills[by].level].get("kills", 0) + 1
		for c in record["crashes"]:
			if skills[c[1]] != null:
				var key: String = "forced crashes" if AIFights.forced(record, c) else "UNFORCED crashes"
				per_level[skills[c[1]].level][key] = per_level[skills[c[1]].level].get(key, 0) + 1
		if setup.fork_slot >= 0 and skills[setup.observer] != null:
			var c: Dictionary = AIFights.fly(setup, true, record)["compare"]
			var level: int = skills[setup.observer].level
			if int(c["parted"]) >= 0 and (int(c["could_know"]) < 0 or int(c["parted"]) < int(c["could_know"])):
				early.append("fight %d (%s): parted %d, could know %d (%s)" % [seed, item["kind"], c["parted"], c["could_know"], c["how"]])
			elif int(c["parted"]) >= 0 and int(c["could_know"]) >= 0 and c["how"] != "its own jet moved":
				margins[level].append([int(c["parted"]) - int(c["could_know"]), seed, c["how"]])
	for level in 3:
		var m: Array = margins[level]
		m.sort_custom(func(a, b): return a[0] < b[0])
		print("%s: %s; quickest answers %s" % [["Rookie", "Veteran", "Ace"][level],
			str(per_level[level]).replace("16:", "missiles:").replace("64:", "flares:").replace("128:", "chaff:"),
			str(m.slice(0, 3))])
	print("answered before they could know: %d %s" % [early.size(), str(early.slice(0, 5))])
	quit()
