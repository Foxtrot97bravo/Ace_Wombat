## Scratch (Operation Poseidon's wip/): bail-outs. Tanks on level ground worn
## down by bursts, one wrecked in one big hit, one with riders; prints who got
## out, where, whether the abandoned vehicles burn, and whether a replay from
## a snapshot and a rewind across the bail-out match.
## Run: godot --headless --path . --script res://wip/bail_probe.gd
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DriveInput = preload("res://sim/drive_input.gd")


func _initialize() -> void:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(10.0)
	world.structures.configure({})
	var worn: int = world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	var big: int = world.add_vehicle("tank", 200.0, 0.0, 0.0, 0)
	var ridden: int = world.add_vehicle("tank", 400.0, 0.0, 0.0, 0)
	var truck: int = world.add_vehicle("supply_truck", 600.0, 0.0, 0.0, 0)
	var riders: int = world.add_squad("rifle_squad", 400.0, 0.0, 0.0, 0)
	world.squad_ride(riders, ridden, world.vehicles[ridden].seats[0])
	var start: PackedFloat64Array = world.snapshot()
	var record: Array = []
	var hits: Dictionary = {60: [[worn, 200.0], [big, 700.0], [ridden, 450.0], [truck, 50.0]], 120: [[worn, 200.0], [truck, 30.0]],
		180: [[worn, 100.0]]}
	var at_bail: PackedFloat64Array
	for t in 600:
		if hits.has(t):
			for hit in hits[t]:
				world.vehicles[hit[0]].take_hit(hit[1])
			if t == 120:
				at_bail = world.snapshot()
		record.append(world.step([], [], []))
	for k in world.vehicles.size():
		var v: RefCounted = world.vehicles[k]
		print("vehicle %d (%s): structure %.0f of %.0f, wrecked %s, abandoned %s" % [k, v.id, v.structure, v.strength, v.wrecked, v.abandoned])
	for k in world.squads.size():
		var s: RefCounted = world.squads[k]
		var from: String = "" if s.crew_of == null else " out of vehicle %d" % world.vehicles.find(s.crew_of)
		print("squad %d (%s%s): %d men, riding %d, at (%.1f, %.1f)" % [k, s.id, from, s.men, s.riding, s.position.x, s.position.z])
	print("smoke columns: %d" % world.wind.smoke.count())
	var end: PackedFloat64Array = world.snapshot()
	# Replayed from the start, the same hits at the same ticks.
	world.restore(start)
	print("restored to the start: %d squads" % world.squads.size())
	for t in record.size():
		if hits.has(t):
			for hit in hits[t]:
				world.vehicles[hit[0]].take_hit(hit[1])
		world.step_flat(record[t])
	print("replayed: %s, %d squads" % ["exact" if world.snapshot() == end else "DIFFERENT", world.squads.size()])
	# Rewound to just before the truck's crew got out, and on again.
	world.restore(at_bail)
	print("rewound to 2 s: %d squads" % world.squads.size())
	for t in range(120, record.size()):
		if hits.has(t) and t != 120:
			for hit in hits[t]:
				world.vehicles[hit[0]].take_hit(hit[1])
		world.step_flat(record[t])
	print("on again from there: %s, %d squads" % ["exact" if world.snapshot() == end else "DIFFERENT", world.squads.size()])
	quit()
