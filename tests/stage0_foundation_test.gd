## Stage 0 gate: the foundation every other stage is tested with.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const InputPatterns = preload("res://tests/input_patterns.gd")
const TickHistory = preload("res://sim/tick_history.gd")
const FixedStepDriver = preload("res://sim/fixed_step_driver.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const STAGE: String = "Stage 0: Foundation"
const TESTS: Array[String] = [
	"test_replay_is_identical",
	"test_frame_rate_does_not_change_the_flight",
	"test_rewind_is_exact",
	"test_headless_speed_budget",
]

## The Build plan's engineering budget: a 10-minute flight in under 12 seconds.
const SPEED_BUDGET_SECONDS: float = 12.0


## Flies a recording tick by tick and returns every state, starting at tick 0.
func _fly(recording: RefCounted) -> Array:
	var world: RefCounted = TestWorlds.jets(recording.jet_count)
	var states: Array = [world.snapshot()]
	for i in recording.tick_count():
		world.step_flat(recording.flat_at(i))
		states.append(world.snapshot())
	return states


func _count_matching(reference: Array, run: Array) -> int:
	var n: int = mini(reference.size(), run.size())
	for i in n:
		if reference[i] != run[i]:
			return i
	return n


## Gate: the same input recording, replayed 100 times, gives the same flight
## path to the last tick.
func test_replay_is_identical() -> Dictionary:
	var recording: RefCounted = InputPatterns.airborne_flight(2, 60 * SimConstants.TICK_RATE, 12345)
	var reference: Array = _fly(recording)
	var identical: int = 1
	var worst_divergence: int = reference.size()
	for run_index in 99:
		var run: Array = _fly(recording)
		var matching: int = _count_matching(reference, run)
		if matching == reference.size():
			identical += 1
		else:
			worst_divergence = mini(worst_divergence, matching)
	# Control: a different recording must diverge, or the comparison proves nothing.
	var other: Array = _fly(InputPatterns.airborne_flight(2, 60 * SimConstants.TICK_RATE, 54321))
	var control_diverged: bool = _count_matching(reference, other) < reference.size()
	var first: PackedFloat64Array = reference[0]
	var last: PackedFloat64Array = reference[reference.size() - 1]
	var flown: float = Vector3(last[1] - first[1], last[2] - first[2], last[3] - first[3]).length()
	var detail: String = "%d of 100 replays of a 60-second, two-jet flight matched to the last of %d ticks (lead jet flew %.1f km)" % [identical, reference.size() - 1, flown / 1000.0]
	if identical < 100:
		detail += "; first divergence at tick %d" % worst_divergence
	detail += "; control: a different recording %s" % ("diverged, as it must" if control_diverged else "did NOT diverge")
	return {"name": "Same recording, same flight, 100 times", "passed": identical == 100 and control_diverged and flown > 1000.0, "detail": detail}


## Gate: replayed at 30, 60 and 144 frames per second, a recording gives the
## same flight path.
func test_frame_rate_does_not_change_the_flight() -> Dictionary:
	var ticks: int = 30 * SimConstants.TICK_RATE
	var recording: RefCounted = InputPatterns.airborne_flight(2, ticks, 777)
	var reference: Array = _fly(recording)
	var zeros := PackedFloat32Array()
	zeros.resize(recording.width())
	var results: Array[String] = []
	var all_match: bool = true
	for fps in [30, 60, 144]:
		var world: RefCounted = TestWorlds.jets(2)
		var driver: RefCounted = FixedStepDriver.new(world)
		var states: Array = [world.snapshot()]
		var source := func(next_tick: int) -> PackedFloat32Array:
			if next_tick - 1 < ticks:
				return recording.flat_at(next_tick - 1)
			return zeros
		var collect := func(w: RefCounted, _inputs: PackedFloat32Array) -> void:
			if w.tick <= ticks:
				states.append(w.snapshot())
		while world.tick < ticks:
			driver.advance(1.0 / fps, source, collect)
		var matching: int = _count_matching(reference, states)
		var ok: bool = matching == reference.size()
		all_match = all_match and ok
		results.append("%d fps %s" % [fps, "matched every tick" if ok else "diverged at tick %d" % matching])
	return {"name": "Frame rate never changes the flight", "passed": all_match, "detail": ", ".join(results)}


## Gate: rewinding to any stored tick and re-simulating reproduces the next
## 120 stored ticks exactly.
func test_rewind_is_exact() -> Dictionary:
	var ticks: int = 20 * SimConstants.TICK_RATE
	var recording: RefCounted = InputPatterns.airborne_flight(2, ticks, 4242)
	var world: RefCounted = TestWorlds.jets(2)
	var history: RefCounted = TickHistory.new(1200)
	history.record(world.snapshot(), PackedFloat32Array())
	for i in ticks:
		var flat: PackedFloat32Array = recording.flat_at(i)
		world.step_flat(flat)
		history.record(world.snapshot(), flat)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var checks: int = 50
	var exact: int = 0
	for c in checks:
		var start: int = rng.randi_range(history.oldest_tick(), history.newest_tick() - 120)
		var probe: RefCounted = TestWorlds.jets(2)
		probe.restore(history.state_at(start))
		var ok: bool = true
		for k in range(1, 121):
			probe.step_flat(history.inputs_at(start + k))
			if probe.snapshot() != history.state_at(start + k):
				ok = false
				break
		if ok:
			exact += 1
	# Control: nudging one stick input by 0.001 must break the match.
	var start_c: int = history.newest_tick() - 240
	var nudged: RefCounted = TestWorlds.jets(2)
	nudged.restore(history.state_at(start_c))
	var caught: bool = false
	for k in range(1, 121):
		var flat: PackedFloat32Array = history.inputs_at(start_c + k).duplicate()
		if k == 1:
			flat[0] += 0.001
		nudged.step_flat(flat)
		if nudged.snapshot() != history.state_at(start_c + k):
			caught = true
			break
	return {
		"name": "Rewind and re-simulate is exact",
		"passed": exact == checks and caught,
		"detail": "%d of %d rewinds to random ticks re-simulated the next 120 ticks exactly; control: a 0.001 stick nudge %s" % [
			exact, checks, "was caught" if caught else "was NOT caught"],
	}


## Engineering budget: headless, a 10-minute scripted flight finishes in
## under 12 seconds, with tick history recording every tick.
func test_headless_speed_budget() -> Dictionary:
	var ticks: int = 10 * 60 * SimConstants.TICK_RATE
	var recording: RefCounted = InputPatterns.airborne_flight(1, ticks, 31337)
	var world: RefCounted = TestWorlds.jets(1)
	var history: RefCounted = TickHistory.new(600)
	var started: int = Time.get_ticks_usec()
	for i in ticks:
		var flat: PackedFloat32Array = recording.flat_at(i)
		world.step_flat(flat)
		history.record(world.snapshot(), flat)
	var seconds: float = (Time.get_ticks_usec() - started) / 1000000.0
	# The timing only counts if the jet flew the whole 10 minutes: a crashed
	# jet stops moving and would make the sim look faster than it is.
	var flew_it_all: bool = not world.jets[0].crashed
	return {
		"name": "Headless speed budget",
		"passed": seconds < SPEED_BUDGET_SECONDS and flew_it_all,
		"detail": "a 10-minute flight (%d ticks) ran in %.2f s; budget %.0f s; the jet %s" % [
			ticks, seconds, SPEED_BUDGET_SECONDS, "flew the whole 10 minutes" if flew_it_all else "CRASHED, so the timing doesn't count"],
	}
