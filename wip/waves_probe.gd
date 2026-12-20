## Scratch (Operation Poseidon's wip/): runs a few of the waves test's
## meetings and prints how each went and what it cost.
## Run: godot --headless --path . --script res://wip/waves_probe.gd -- <first> <count> [real|endless|spent]
extends SceneTree

const WavesTest = preload("res://tests/front_line_waves_test.gd")
const Column = preload("res://sim/pilots/column.gd")
const EndlessFightColumn = preload("res://tests/controls/endless_fight_column.gd")
const AlwaysSpentColumn = preload("res://tests/controls/always_spent_column.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var first: int = int(args[0]) if args.size() > 0 else 0
	var count: int = int(args[1]) if args.size() > 1 else 2
	var mode: String = args[2] if args.size() > 2 else "real"
	var script: GDScript = {"real": Column, "endless": EndlessFightColumn, "spent": AlwaysSpentColumn}[mode]
	for n in range(first, first + count):
		var started: int = Time.get_ticks_usec()
		var m: Dictionary = WavesTest._meeting(n, script)
		print("meeting %d (%s): %.1f s wall: %s" % [n, "even" if n % 2 == 0 else "lopsided", (Time.get_ticks_usec() - started) / 1000000.0, m])
	quit()
