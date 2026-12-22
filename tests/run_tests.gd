## Headless test runner. Runs every gate test, prints the results and writes
## reports/latest.md and reports/latest.json. The tests that need pixels run
## in a window of their own (run_visual_tests.gd), started from here, and
## their results join the rest.
## Run: godot --headless --path . --script res://tests/run_tests.gd
extends SceneTree

const VISUAL_RUNNER: String = "res://tests/run_visual_tests.gd"
const VISUAL_REPORT: String = "res://reports/visual.json"
const VISUAL_STAGES: Array[String] = ["Stage 5: Pilot G", "Test range"]

const SUITES: Array = [
	preload("res://tests/stage0_foundation_test.gd"),
	preload("res://tests/stage1_air_and_terrain_test.gd"),
	preload("res://tests/native_test.gd"),
	preload("res://tests/stage2_flight_solver_test.gd"),
	preload("res://tests/stage3_controls_test.gd"),
	preload("res://tests/stage4_ground_handling_test.gd"),
	preload("res://tests/stage5_pilot_g_test.gd"),
	preload("res://tests/stage6_drone_pilots_test.gd"),
	preload("res://tests/stage7_missiles_test.gd"),
	preload("res://tests/stage8_guidance_test.gd"),
	preload("res://tests/stage9_countermeasures_test.gd"),
	preload("res://tests/stage10_collision_and_damage_test.gd"),
	preload("res://tests/stage10_fuses_test.gd"),
	preload("res://tests/stage10_bombs_test.gd"),
	preload("res://tests/stage10_rockets_test.gd"),
	preload("res://tests/stage10_strikes_test.gd"),
	preload("res://tests/stage11_guns_test.gd"),
	preload("res://tests/stage12_weather_test.gd"),
	preload("res://tests/stage13_killcam_test.gd"),
	preload("res://tests/stage14_sound_test.gd"),
	preload("res://tests/stage15_ai_pilots_test.gd"),
	preload("res://tests/rival_squadron_test.gd"),
	preload("res://tests/model_light_fighter_test.gd"),
	preload("res://tests/front_line_map_test.gd"),
	preload("res://tests/front_line_vehicles_test.gd"),
	preload("res://tests/front_line_vehicle_strikes_test.gd"),
	preload("res://tests/front_line_columns_test.gd"),
	preload("res://tests/front_line_sights_test.gd"),
	preload("res://tests/front_line_gunnery_test.gd"),
	preload("res://tests/front_line_hope_test.gd"),
	preload("res://tests/front_line_waves_test.gd"),
	preload("res://tests/front_line_cover_test.gd"),
	preload("res://tests/front_line_ammunition_test.gd"),
	preload("res://tests/front_line_tickets_test.gd"),
	preload("res://tests/front_line_ships_test.gd"),
	preload("res://tests/front_line_helmsmen_test.gd"),
	preload("res://tests/front_line_fleet_test.gd"),
	preload("res://tests/front_line_landings_test.gd"),
	preload("res://tests/front_line_supply_test.gd"),
	preload("res://tests/front_line_naval_gunfire_test.gd"),
	preload("res://tests/front_line_bases_test.gd"),
	preload("res://tests/front_line_mess_test.gd"),
	preload("res://tests/front_line_infantry_test.gd"),
	preload("res://tests/front_line_pull_back_test.gd"),
	preload("res://tests/front_line_pull_back_gate_test.gd"),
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
			var raw: Variant = suite.call(test_name)
			var result: Dictionary
			if raw is Dictionary and raw.has("passed") and raw.has("name") and raw.has("detail"):
				result = raw
			else:
				result = {
					"name": test_name,
					"passed": false,
					"detail": "the test stopped before it returned a result",
				}
			result["seconds"] = (Time.get_ticks_usec() - started) / 1000000.0
			result["stage"] = suite.STAGE
			result["test"] = test_name
			results.append(result)
			all_passed = all_passed and bool(result.get("passed", false))
			print("%s  %s | %s: %s (%.2f s)" % [
				"PASS" if result.passed else "FAIL", suite.STAGE, result.name, result.detail, result.seconds])
	var run_visual: bool = only == "" or "visual" in only.to_lower()
	for stage in VISUAL_STAGES:
		run_visual = run_visual or only in stage
	if run_visual:
		for result in _visual_tests():
			results.append(result)
			all_passed = all_passed and bool(result.get("passed", false))
			print("%s  %s | %s: %s (%.2f s)" % [
				"PASS" if result.passed else "FAIL", result.stage, result.name, result.detail, result.seconds])
	if only == "":
		_write_reports(results, all_passed)
	print("ALL PASSED" if all_passed else "SOME TESTS FAILED")
	quit(0 if all_passed else 1)


## Runs the visual tests in a window of their own and reads back their results.
func _visual_tests() -> Array:
	var report: String = ProjectSettings.globalize_path(VISUAL_REPORT)
	if FileAccess.file_exists(report):
		DirAccess.remove_absolute(report)
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--rendering-driver", "opengl3",
		"--resolution", "1280x720", "--script", VISUAL_RUNNER])
	var output: Array = []
	OS.execute(OS.get_executable_path(), args, output, true)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(report)) if FileAccess.file_exists(report) else null
	if parsed is Dictionary and parsed.has("results"):
		return parsed["results"]
	return [{"stage": "Visual tests", "test": "visual", "name": "Visual tests ran", "passed": false, "seconds": 0.0,
		"detail": "the visual tests couldn't open a window to draw in, so they didn't run: on a machine with no screen, start an X server such as Xvfb and set DISPLAY (their output ends: %s)" % str(output).right(200)}]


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
