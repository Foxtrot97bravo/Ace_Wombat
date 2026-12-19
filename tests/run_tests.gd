## Headless test runner. Runs every gate test, prints the results and writes
## reports/latest.md and reports/latest.json.
## Run: godot --headless --path . --script res://tests/run_tests.gd
extends SceneTree

const SUITES: Array = [
	preload("res://tests/stage0_foundation_test.gd"),
	preload("res://tests/stage1_air_and_terrain_test.gd"),
	preload("res://tests/stage2_flight_solver_test.gd"),
	preload("res://tests/stage3_controls_test.gd"),
	preload("res://tests/stage4_ground_handling_test.gd"),
]


## Optional: `-- --only <text>` runs only the tests whose stage or name holds
## that text, for quick checks while building. Gates always run everything.
func _initialize() -> void:
	var only: String = ""
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find("--only")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1]
	var results: Array = []
	var all_passed: bool = true
	for suite_script in SUITES:
		var suite: RefCounted = suite_script.new()
		for test_name in suite.TESTS:
			if only != "" and not (only in suite.STAGE or only in test_name):
				continue
			var started: int = Time.get_ticks_usec()
			var result: Dictionary = suite.call(test_name)
			result["seconds"] = (Time.get_ticks_usec() - started) / 1000000.0
			result["stage"] = suite.STAGE
			result["test"] = test_name
			results.append(result)
			all_passed = all_passed and bool(result.get("passed", false))
			print("%s  %s | %s: %s (%.2f s)" % [
				"PASS" if result.passed else "FAIL", suite.STAGE, result.name, result.detail, result.seconds])
	if only == "":
		_write_reports(results, all_passed)
	print("ALL PASSED" if all_passed else "SOME TESTS FAILED")
	quit(0 if all_passed else 1)


func _write_reports(results: Array, all_passed: bool) -> void:
	var stamp: String = Time.get_datetime_string_from_system(true) + " UTC"
	var engine: String = Engine.get_version_info().string
	var lines: PackedStringArray = [
		"# Ace Wombat gate report",
		"",
		"Run %s on Godot %s. Overall: %s." % [stamp, engine, "every test passed" if all_passed else "some tests failed"],
		"",
		"| Stage | Test | Result | Detail | Time |",
		"| --- | --- | --- | --- | --- |",
	]
	for r in results:
		lines.append("| %s | %s | %s | %s | %.2f s |" % [
			r.stage, r.name, "Pass" if r.passed else "Fail", r.detail, r.seconds])
	var dir: String = ProjectSettings.globalize_path("res://reports")
	DirAccess.make_dir_recursive_absolute(dir)
	var md := FileAccess.open(dir.path_join("latest.md"), FileAccess.WRITE)
	md.store_string("\n".join(lines) + "\n")
	var js := FileAccess.open(dir.path_join("latest.json"), FileAccess.WRITE)
	js.store_string(JSON.stringify({"run": stamp, "engine": engine, "all_passed": all_passed, "results": results}, "\t") + "\n")
