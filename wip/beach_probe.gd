## Scratch (Operation Poseidon's wip/): the landing beach of the Front Line
## map, lane by lane: where the waterline is, how the sand rises from it and
## what surface the ground is, so the landing lanes and where waves come
## ashore can be checked against the ground.
## Run: godot --headless --path . --script res://wip/beach_probe.gd
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const DataFiles = preload("res://sim/data_files.gd")


func _initialize() -> void:
	var world: RefCounted = TestWorlds.front_line()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	print("beach ", map.front_line.beach, " carrier waters ", map.front_line.carrier_waters)
	var z: float = 300.0
	while z <= 2700.0:
		var shore: float = Fleet.waterline_x(world, z, -15000.0)
		var line: String = "z %5.0f: waterline x %8.1f;" % [z, shore]
		for up in [10.0, 25.0, 60.0, 150.0, 300.0]:
			var under: Array = world.structures.surface_at(shore + up, z, world.terrain)
			line += " +%3.0f m: %5.2f m %s" % [up, under[0], under[1]]
		print(line)
		z += 100.0
	var exit: Array = map.front_line.beach.exit
	print("exit ", exit, " height ", world.terrain.height_at(exit[0], exit[1]))
	quit()
