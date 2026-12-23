## Scratch (Operation Poseidon's wip/): fights the Pulling back pays gate's
## fights ahead of the gate, job k of 2, keeping each record where the gate
## reads it back (tests/front_line_pull_back_gate_test.gd's fight()), so two
## jobs fill it on two cores and a restart loses one fight at most.
## Run: godot --headless --path . --script res://wip/gate_fill.gd -- <job 0 or 1> [reverse]
## ("reverse" works through the job's fights from the last, to help a job
## still running finish from the other end; a fight already kept is read
## back, not fought.)
extends SceneTree

const Gate = preload("res://tests/front_line_pull_back_gate_test.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const HopeOnlyColumn = preload("res://tests/controls/hope_only_column.gd")
const LateColumn = preload("res://tests/controls/late_column.gd")
const SmokelessColumn = preload("res://tests/controls/smokeless_column.gd")
const ApartBaseCommand = preload("res://tests/controls/apart_base_command.gd")
const ChargingJoinBaseCommand = preload("res://tests/controls/charging_join_base_command.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var job: int = int(args[0]) if args.size() > 0 else 0
	print("key %s" % Gate.source_key())
	var work: Array = []
	for n in Gate.PAIRS:
		work.append([n, Column, BaseCommand, false])
	for n in Gate.HOLD_TWO_FIGHTS:
		work.append([n, HopeOnlyColumn, BaseCommand, true])
	for n in Gate.HOLD_THREE_FIGHTS:
		work.append([n, LateColumn, BaseCommand, true])
		work.append([n, SmokelessColumn, BaseCommand, true])
	for n in Gate.ATTACK_FIGHTS:
		work.append([n, Column, ApartBaseCommand, true])
		work.append([n, Column, ChargingJoinBaseCommand, true])
	# Shared out between the two jobs by how long each fight takes, the
	# longest first (holding against three takes about 400 s twinned, an
	# attack 170, holding against two 45; a control fights only its decider).
	var cost: Array = []
	for i in work.size():
		var n: int = work[i][0]
		var deciding_only: bool = work[i][3]
		var c: float = 170.0 if n % 2 == 0 else (400.0 if n % 4 == 3 else 45.0)
		cost.append(c * (0.5 if deciding_only else 1.0))
	var by_cost: Array = range(work.size())
	by_cost.sort_custom(func(a: int, b: int) -> bool: return cost[a] > cost[b] or (cost[a] == cost[b] and a < b))
	var load: Array = [0.0, 0.0]
	var job_of: Dictionary = {}
	for i in by_cost:
		var j: int = 0 if load[0] <= load[1] else 1
		job_of[i] = j
		load[j] += cost[i]
	var order: Array = by_cost.duplicate()
	if args.size() > 1 and args[1] == "reverse":
		order.reverse()
	for i in order:
		if job_of[i] != job:
			continue
		var item: Array = work[i]
		var t0: int = Time.get_ticks_msec()
		var d: Dictionary = Gate.fight(item[0], false, item[1], item[2])
		var line: String = "%d %s %s decides: pulled %.1f broke %.1f won %.1f joined %.1f kept %s" % [item[0],
				item[1].resource_path.get_file(), item[2].resource_path.get_file(), d.pulled_s, d.broke_s, d.won_s,
				d.joined_s, d.kept]
		if d.pulled_s >= 0.0 and not item[3]:
			var h: Dictionary = Gate.fight(item[0], true, item[1], item[2])
			line += " | held: broke %.1f won %.1f kept %s" % [h.broke_s, h.won_s, h.kept]
		print("%s (%.0f s)" % [line, (Time.get_ticks_msec() - t0) / 1000.0])
	print("job %d done" % job)
	quit()
