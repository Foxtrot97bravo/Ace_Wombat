## Scratch (Operation Poseidon's wip/): the columns test's bounding run,
## printing every front tank's move that the test counts as a bound: its
## pair, where it began and ended, its room behind the vehicle it follows at
## the end, and that vehicle's speed.
## Run: godot --headless --path . --script res://wip/bound_probe.gd
extends SceneTree

const ColumnsTest = preload("res://tests/front_line_columns_test.gd")
const Column = preload("res://sim/pilots/column.gd")


func _initialize() -> void:
	var made: Array = ColumnsTest._wave(Column)
	var world: RefCounted = made[0]
	var column: RefCounted = made[1]
	ColumnsTest._march(world, column, ColumnsTest.FORM_SECONDS * 120, func(tick: int) -> void: pass)
	var lead: int = column._first_alive(Column.Role.TANK)
	column.report_contact(column.drivers[lead].along + ColumnsTest.CONTACT_AHEAD_M)
	var moving: Dictionary = {}
	var started: Dictionary = {}
	var deployed_at: Array = [-1]
	var watch := func(tick: int) -> void:
		if column.deployed and deployed_at[0] < 0:
			deployed_at[0] = tick
		for p in column.pairs.size():
			var i: int = column.pairs[p].front
			var v: RefCounted = column.vehicles[i]
			var now: bool = v.speed > ColumnsTest.MOVING
			var was: bool = moving.get(i, now)
			if now and not was:
				started[i] = [column.drivers[i].along, tick]
			elif was and not now and started.has(i):
				var d: RefCounted = column.drivers[i]
				var moved: float = d.along - started[i][0]
				if absf(moved - 150.0) > 3.0:
					var room: float = INF
					var leader_speed: float = -1.0
					var leader_id: String = "none"
					if d.leader != null:
						room = d.leader_driver.along - d.along - (d.leader.half.z + v.half.z) - d.gap
						leader_speed = d.leader.speed
						leader_id = d.leader.id
					print("tick %d (%.1f s after contact): pair %d's front moved %.1f m from tick %d; behind %s %.2f m off its gap, that one at %.2f m/s, closed up %s, phase %d" % [
						tick, tick / 120.0, p, moved, started[i][1], leader_id, room, leader_speed, d.closed_up(v),
						column.pairs[p].phase])
			moving[i] = now
	ColumnsTest._march(world, column, ColumnsTest.BOUND_SECONDS * 120, watch)
	print("deployed %.1f s after contact" % [deployed_at[0] / 120.0])
	quit()
