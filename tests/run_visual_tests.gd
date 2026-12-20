## Runs the gate tests that need pixels, in a window, and writes their
## results to reports/visual.json for the main runner. The main runner starts
## this itself; on a machine with no screen, give it one (an X server such
## as Xvfb, with DISPLAY set).
extends SceneTree

const SUITES: Array = [
	preload("res://tests/stage5_visual_test.gd"),
	preload("res://tests/test_range_weapons_test.gd"),
]
const REPORT: String = "res://reports/visual.json"
const LIMIT_S: float = 240.0


func _initialize() -> void:
	_run()
	# A test that hangs must not hang the gate.
	create_timer(LIMIT_S).timeout.connect(func() -> void:
		_write([{"stage": "Visual tests", "test": "timeout", "name": "Visual tests finished", "passed": false,
			"detail": "the visual tests didn't finish within %d s" % int(LIMIT_S), "seconds": LIMIT_S}])
		quit(1))


func _run() -> void:
	var results: Array = []
	if DisplayServer.get_name() == "headless":
		results.append({"stage": "Visual tests", "test": "display", "name": "Visual tests have a screen", "passed": false,
			"detail": "the visual tests need a window to draw in, and this run has none: on a machine with no screen, start an X server such as Xvfb and set DISPLAY", "seconds": 0.0})
		_write(results)
		quit(1)
		return
	await process_frame
	for suite_script in SUITES:
		var suite: RefCounted = suite_script.new()
		var started: int = Time.get_ticks_usec()
		var suite_results: Array = await suite.run(self)
		var seconds: float = (Time.get_ticks_usec() - started) / 1000000.0
		for r in suite_results:
			r["stage"] = suite.STAGE
			r["test"] = r.get("test", r.name)
			r["seconds"] = seconds / suite_results.size()
			results.append(r)
	_write(results)
	var all_passed: bool = true
	for r in results:
		all_passed = all_passed and bool(r.passed)
	quit(0 if all_passed else 1)


func _write(results: Array) -> void:
	var file := FileAccess.open(REPORT, FileAccess.WRITE)
	file.store_string(JSON.stringify({"results": results}, "\t") + "\n")
