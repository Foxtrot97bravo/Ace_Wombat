## Scratch (Operation Poseidon's wip/): the waves test's meetings one by one,
## printing each one's outcome.
## Run: godot --headless --path . --script res://wip/meetings_probe.gd -- [first] [count]
extends SceneTree

const WavesTest = preload("res://tests/front_line_waves_test.gd")
const Column = preload("res://sim/pilots/column.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var first: int = int(args[0]) if args.size() > 0 else 0
	var count: int = int(args[1]) if args.size() > 1 else 8
	for n in range(first, first + count):
		var t0: int = Time.get_ticks_msec()
		var m: Dictionary = WavesTest._meeting(n, Column)
		print("meeting %d (%.0f s real): %s" % [n, (Time.get_ticks_msec() - t0) / 1000.0, JSON.stringify(m)])
	quit()
