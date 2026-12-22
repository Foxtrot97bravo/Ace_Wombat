## Scratch (Operation Poseidon's wip/): a short run of the Breaking on hope
## gate's fights, a few of each kind, with a hope script, printing each
## fight's units (role, losses at the break and at the end, whether they
## fought on past 40%) and the summed results the gate reads.
## Run: godot --headless --path . --script res://wip/hope_short.gd -- [fights] [real|deaf|endless] [first]
extends SceneTree

const HopeTest = preload("res://tests/front_line_hope_test.gd")
const Column = preload("res://sim/pilots/column.gd")
const Hope = preload("res://sim/pilots/hope.gd")
const LossesOnlyHope = preload("res://tests/controls/losses_only_hope.gd")
const EndlessHope = preload("res://tests/controls/endless_hope.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if args.size() > 0 else 4
	var mode: String = args[1] if args.size() > 1 else "real"
	var first: int = int(args[2]) if args.size() > 2 else 0
	var script: GDScript = {"real": Hope, "deaf": LossesOnlyHope, "endless": EndlessHope}[mode]
	var started: int = Time.get_ticks_msec()
	for n in range(first, first + count):
		var t0: int = Time.get_ticks_msec()
		var fight: Dictionary = HopeTest._fight(n, script, Column)
		var parts: Array = []
		for unit in fight.units:
			parts.append("%s %d/%d at break %s end %d%s" % [["holds", "holds even", "comes on"][unit.role],
				unit.end, unit.strength, str(unit.at_break) if unit.broke else "-", unit.end,
				" FOUGHT ON" if unit.fought_on else ""])
		print("fight %d (%s): %.0f s fought, %.1f s to run | %s" % [n, "even" if n % 2 == 0 else "over",
			fight.seconds, (Time.get_ticks_msec() - t0) / 1000.0, "; ".join(parts)])
	print("%.0f s in all" % [(Time.get_ticks_msec() - started) / 1000.0])
	quit()
