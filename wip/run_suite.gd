## Scratch (Operation Poseidon's wip/): runs every test of one suite and
## prints the results, without touching reports/.
## Run: godot --headless --path . --script res://wip/run_suite.gd -- res://tests/<suite>.gd [test name]
extends SceneTree


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var suite: RefCounted = load(args[0]).new()
	var only: String = args[1] if args.size() > 1 else ""
	for test_name in suite.TESTS:
		if only != "" and not only in test_name:
			continue
		var started: int = Time.get_ticks_usec()
		var r: Dictionary = suite.call(test_name)
		print("%s  %s: %s (%.2f s)" % ["PASS" if r.passed else "FAIL", r.name, r.detail,
			(Time.get_ticks_usec() - started) / 1000000.0])
	quit()
