## Scratch (Operation Poseidon's wip/): the Breaking on hope gate on fewer
## fights, the real hope and both controls, printing what the gate reads and
## whether each part would pass.
## Run: godot --headless --path . --script res://wip/hope_gate_short.gd -- [fights] [control fights]
extends SceneTree

const HopeTest = preload("res://tests/front_line_hope_test.gd")
const Column = preload("res://sim/pilots/column.gd")
const Hope = preload("res://sim/pilots/hope.gd")
const LossesOnlyHope = preload("res://tests/controls/losses_only_hope.gd")
const EndlessHope = preload("res://tests/controls/endless_hope.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if args.size() > 0 else 10
	var controls: int = int(args[1]) if args.size() > 1 else 4
	var t0: int = Time.get_ticks_msec()
	var r: Dictionary = HopeTest._fights(count, Hope, Column)
	print("real (%.0f s wall): %s" % [(Time.get_ticks_msec() - t0) / 1000.0, str(r)])
	print("  holds %s, breaks sooner %s, dies after %s" % [HopeTest._holds(r), HopeTest._breaks_sooner(r), HopeTest._dies_after(r)])
	t0 = Time.get_ticks_msec()
	var deaf: Dictionary = HopeTest._fights(controls, LossesOnlyHope, Column)
	print("deaf (%.0f s wall): %s" % [(Time.get_ticks_msec() - t0) / 1000.0, str(deaf)])
	print("  caught: breaks sooner %s, dies after %s" % [not HopeTest._breaks_sooner(deaf), not HopeTest._dies_after(deaf)])
	t0 = Time.get_ticks_msec()
	var endless: Dictionary = HopeTest._fights(controls, EndlessHope, Column)
	print("endless (%.0f s wall): %s" % [(Time.get_ticks_msec() - t0) / 1000.0, str(endless)])
	print("  caught: fought on %d" % [endless.fought_on])
	quit()
