## Scratch (Operation Poseidon's wip/): one of the cover test's wave runs,
## printing every vehicle's role, distance off the road and cover at each
## point.
## Run: godot --headless --path . --script res://wip/cover_wave_probe.gd
extends SceneTree

const CoverTest = preload("res://tests/front_line_cover_test.gd")
const Column = preload("res://sim/pilots/column.gd")


func _initialize() -> void:
	var r: Dictionary = CoverTest._wave_run(Column)
	var names: Dictionary = {Column.Role.SCOUT: "scout", Column.Role.TANK: "tank", Column.Role.ANTI_AIR: "anti-air",
		Column.Role.TRUCK: "truck"}
	for i in r.roles.size():
		print("%2d %-8s set up %6.2f m %.3f (still %5.1f s) | driven %6.2f m %.3f | dug %6.2f m %.3f" % [i,
			names.get(r.roles[i], "?"), r.set_up_laterals[i], r.set_up_covered[i], r.set_up_stopped_s[i],
			r.driven_laterals[i], r.driven_covered[i], r.dug_laterals[i], r.dug_covered[i]])
	print(CoverTest._wave_ok(r)[1])
	quit()
