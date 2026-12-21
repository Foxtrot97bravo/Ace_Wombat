## Scratch (Operation Poseidon's wip/): a tank between two others on open
## ground is wrecked; does its smoke hide the far tank from the near one's
## crew, natively and in GDScript, and does the crew see it go up first?
## Run: godot --headless --path . --script res://wip/smoke_probe.gd
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Sight = preload("res://sim/pilots/sight.gd")


func _initialize() -> void:
	var world: RefCounted = TestWorlds.front_line()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var found: Array = []
	for attempt in 4000:
		var p := Vector2(rng.randf_range(-9000.0, 9000.0), rng.randf_range(-8000.0, 8000.0))
		var h: float = rng.randf_range(-PI, PI)
		var way := Vector2(sin(h), -cos(h))
		var spots: Array = [p, p + way * 300.0, p + way * 600.0]
		var ok: bool = true
		for s in spots:
			if world.structures.surface_at(s.x, s.y, world.terrain)[1] != "ground":
				ok = false
		if not ok:
			continue
		var heights: Array = []
		for s in spots:
			heights.append(world.terrain.height_at(s.x, s.y))
		var eyes := Vector3(p.x, heights[0] + 2.8, p.y)
		var far := Vector3(spots[2].x, heights[2] + 1.2, spots[2].y)
		if world.terrain.first_hit(eyes, far) >= 0.0 or absf(heights[1] - heights[0]) > 3.0 or absf(heights[2] - heights[0]) > 3.0:
			continue
		found = [spots, h]
		break
	if found.is_empty():
		print("no spot found")
		quit()
		return
	var spots: Array = found[0]
	var h: float = found[1]
	var near: int = world.add_vehicle("tank", spots[0].x, spots[0].y, h, 0)
	var middle: int = world.add_vehicle("tank", spots[1].x, spots[1].y, h, 1)
	var far: int = world.add_vehicle("tank", spots[2].x, spots[2].y, h, 1)
	world.jet_sides = []
	var numbers: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var crew: RefCounted = Sight.new().configure("tank", numbers)
	var gd_crew: RefCounted = Sight.new().configure("tank", numbers)
	var log: Array = []
	for t in 120 * 40:
		if t == 120 * 5:
			world.vehicles[middle].take_hit(1.0e6)
		crew.view = Sight.view_of(world)
		crew.look(world, world.vehicles[near], 0)
		gd_crew.view = null
		gd_crew.look(world, world.vehicles[near], 0)
		if t % 120 == 0 or (t > 600 and t < 600 + 240 and t % 24 == 0):
			var eyes: Vector3 = Sight.eyes_of(world.vehicles[near])
			var at: Vector3 = world.vehicles[far].exposed_centre()
			var through: float = world.sight_through(eyes, at, world.tick)
			var m: Dictionary = crew.contacts.get(Sight.vehicle_key(middle), {})
			var f: Dictionary = crew.contacts.get(Sight.vehicle_key(far), {})
			var gm: Dictionary = gd_crew.contacts.get(Sight.vehicle_key(middle), {})
			var gf: Dictionary = gd_crew.contacts.get(Sight.vehicle_key(far), {})
			log.append("%5.2f s: through %.4f; native middle %s far %s; gdscript middle %s far %s" % [
				t / 120.0, through, _state(m), _state(f), _state(gm), _state(gf)])
		world.step([], [])
	for line in log:
		print(line)
	print("columns %d: %s" % [world.wind.smoke.count(), str(world.wind.smoke.column(0)) if world.wind.smoke.count() > 0 else ""])
	quit()


static func _state(c: Dictionary) -> String:
	if c.is_empty():
		return "none"
	return "in sight" if c.in_sight else "remembered"
