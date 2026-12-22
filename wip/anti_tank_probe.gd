## Scratch (Operation Poseidon's wip/): an infantry squad's anti-tank weapon,
## laid by the gunner as it lays a tank's gun (used as it is, from outside).
## A squad with a recoilless rifle or a one-shot launcher stands on level
## ground; a truck, scout car, anti-air vehicle or tank stands or crosses in
## front of it, side-on, at a range; or a tank comes at it head-on. Prints
## shots, hits, the damage the hits did and whether the target was wrecked.
## Run: godot --headless --path . --script res://wip/anti_tank_probe.gd -- [squad kind]
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const Gunner = preload("res://sim/pilots/gunner.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var kinds: Array = [args[0]] if args.size() > 0 else ["recoilless_squad", "launcher_squad"]
	for kind in kinds:
		print("== %s" % kind)
		for target in ["supply_truck", "scout_car", "anti_air_vehicle", "tank"]:
			for range_m in [100.0, 200.0, 300.0, 450.0, 600.0]:
				var line: String = "%-17s %4d m:" % [target, roundi(range_m)]
				for crossing in [0.0, 8.0]:
					line += "  " + _say(_duel(kind, target, range_m, crossing, false))
				print(line)
		for range_m in [100.0, 200.0, 300.0]:
			print("%-17s %4d m:  %s  %s" % ["tank head-on", roundi(range_m), _say(_duel(kind, "tank", range_m, 0.0, true)),
				_say(_duel(kind, "tank", range_m, 4.0, true))])
	quit()


static func _say(r: Dictionary) -> String:
	return "%s %d shots %d hits %3d dmg%s" % ["moving" if r.moving else "parked", r.shots, r.hits, roundi(r.damage),
		(" WRECKED %.1fs" % r.wrecked_s) if r.wrecked_s >= 0.0 else ""]


## One duel: the squad at the origin facing north; the target `range_m` north
## of it, side-on facing east and crossing at `crossing` m/s (from a little
## west, so it crosses the squad's front), or head-on coming at it.
static func _duel(kind: String, target_kind: String, range_m: float, crossing: float, head_on: bool) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(10.0)
	world.structures.configure({})
	var heading: float = PI if head_on else PI * 0.5
	var start_x: float = 0.0 if head_on else -crossing * 15.0
	var t: int = world.add_vehicle(target_kind, start_x, -range_m, heading, 1)
	var k: int = world.add_squad(kind, 0.0, 0.0, 0.0, 0)
	var squad: RefCounted = world.squads[k]
	var target: RefCounted = world.vehicles[t]
	var sight: RefCounted = Sight.new().configure(kind, DataFiles.load_json("res://data/ground/sights.json"))
	var gunner: RefCounted = Gunner.new()
	gunner.take_post(squad, sight, world.bomb_types[squad.shell_type], null, 1)
	var aim := DriveInput.new()
	var drive := DriveInput.new()
	var out: Dictionary = {"shots": 0, "hits": 0, "damage": 0.0, "wrecked_s": -1.0, "moving": crossing > 0.0}
	var start_structure: float = target.structure
	var in_flight: int = 0
	for tick in 40 * SimConstants.TICK_RATE:
		sight.look(world, squad, 0)
		gunner.control(world.tick, aim)
		drive.brake = 1.0
		drive.throttle = 0.0
		if crossing > 0.0:
			var error: float = crossing - target.speed
			drive.throttle = clampf(0.3 + 0.2 * error, 0.0, 1.0)
			drive.brake = 0.0
		var before: int = world.next_bomb_id
		world.step([], [drive], [aim])
		if world.next_bomb_id > before:
			out.shots += 1
			in_flight += 1
		for end in world.bomb_ends:
			if int(end.launcher) == world.squad_launcher(k):
				in_flight -= 1
				if int(end.get("vehicle", -1)) == t:
					out.hits += 1
		if target.wrecked and out.wrecked_s < 0.0:
			out.wrecked_s = tick / float(SimConstants.TICK_RATE)
		if (target.wrecked or squad.ammo == 0) and in_flight <= 0:
			break
	out.damage = start_structure - maxf(target.structure, 0.0)
	return out
