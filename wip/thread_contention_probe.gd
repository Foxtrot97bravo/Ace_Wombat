## Scratch (Operation Poseidon's wip/): why the sim's GDScript doesn't run
## faster on threads. Two jobs, each run twice on one thread and then once on
## each of two worker threads: plain local math, and reading one shared
## Dictionary. Found on 2-core runs (Dec 2026): WorkerThreadPool's group tasks
## run on its low-priority threads unless asked for high priority, and with 2
## cores that's a single thread, so they gain nothing; at high priority the
## local math runs 1.85x faster, but the shared Dictionary runs 3.6x slower,
## every read bumping its reference count from both threads at once. The
## crews' looks and the vehicles' drive read the same world, vehicles and
## numbers from every thread, so they ran slower threaded (a fight: 10.0 ms a
## tick against 9.0 on one thread, the same answers). Threads pay only for
## work that shares no Godot containers or objects: native code.
## Run: godot --headless --path . --script res://wip/thread_contention_probe.gd
extends SceneTree

var shared: Dictionary = {"grip": 0.8}
var sums: Array = [0.0, 0.0]


func _initialize() -> void:
	var work := func(r: int) -> void:
		var s: float = 0.0
		for i in 2000000:
			s += sin(float(i) * 0.001)
		sums[r] = s
	var touch := func(r: int) -> void:
		var s: float = 0.0
		for i in 600000:
			var d: Dictionary = shared
			s += float(d["grip"])
		sums[r] = s
	for case in [["local math", work], ["one shared Dictionary", touch]]:
		var f: Callable = case[1]
		var t0: int = Time.get_ticks_usec()
		f.call(0)
		f.call(1)
		var serial: int = Time.get_ticks_usec() - t0
		var times: Array = []
		for high in [false, true]:
			t0 = Time.get_ticks_usec()
			var task: int = WorkerThreadPool.add_group_task(f, 2, -1, high)
			WorkerThreadPool.wait_for_group_task_completion(task)
			times.append(Time.get_ticks_usec() - t0)
		print("%s: one thread %.1f ms; two worker threads %.1f ms at low priority, %.1f ms at high" % [
			case[0], serial / 1000.0, times[0] / 1000.0, times[1] / 1000.0])
	quit()
