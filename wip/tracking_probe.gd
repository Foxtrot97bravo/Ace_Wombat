extends SceneTree
## Stage 15's human-limits tracking runs on their own (no batch of fights):
## the RMS aim error and the samples of the perfect-aim control and of the
## Ace over the six seeds. The test wants the control under the Ace's 4 mrad
## floor and the Ace at or over it with at least 600 samples.
const Stage15 = preload("res://tests/stage15_ai_pilots_test.gd")
const PerfectAimPilot = preload("res://tests/controls/perfect_aim_ai_pilot.gd")

func _init() -> void:
	for who in [["perfect aim", PerfectAimPilot], ["Ace", null]]:
		var sum: float = 0.0
		var n: int = 0
		var each := PackedStringArray()
		for k in 6:
			var r: Array = Stage15.tracking_task({"level": 2, "seed": k + 1, "script": who[1]})
			sum += r[0]
			n += r[1]
			each.append("%.1f" % (sqrt(r[0] / maxf(r[1], 1.0)) * 1000.0))
		print("%s: %.1f mrad RMS over %d samples (each seed: %s)" % [who[0], sqrt(sum / maxf(n, 1.0)) * 1000.0, n, ", ".join(each)])
	quit()
