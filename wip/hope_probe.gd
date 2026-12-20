## Scratch (Operation Poseidon's wip/): times a few of the Breaking on hope
## test's fights and prints what happened in each.
## Run: godot --headless --path . --script res://wip/hope_probe.gd -- <first> <count> [real|deaf|capless|standing]
extends SceneTree

const HopeTest = preload("res://tests/front_line_hope_test.gd")
const Hope = preload("res://sim/pilots/hope.gd")
const Column = preload("res://sim/pilots/column.gd")
const TracingHope = preload("res://wip/tracing_hope.gd")
const LossesOnlyHope = preload("res://tests/controls/losses_only_hope.gd")
const CaplessHope = preload("res://tests/controls/capless_hope.gd")
const StandingColumn = preload("res://tests/controls/standing_column.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var first: int = int(args[0]) if args.size() > 0 else 0
	var count: int = int(args[1]) if args.size() > 1 else 2
	var mode: String = args[2] if args.size() > 2 else "real"
	var hope_script: GDScript = {"real": TracingHope, "deaf": LossesOnlyHope, "capless": CaplessHope, "standing": TracingHope}[mode]
	var column_script: GDScript = StandingColumn if mode == "standing" else Column
	for n in range(first, first + count):
		var started: int = Time.get_ticks_usec()
		var fight: Dictionary = HopeTest._fight(n, hope_script, column_script)
		var wall: float = (Time.get_ticks_usec() - started) / 1000000.0
		var line: String = "fight %d (%s): %.0f s fought in %.1f s wall:" % [n, "even" if n % 2 == 0 else "overwhelming", fight.seconds, wall]
		for unit in fight.units:
			line += " [role %d broke %s at %d end %d fought_on %s]" % [unit.role, unit.broke, unit.at_break, unit.end, unit.fought_on]
		print(line)
	quit()
