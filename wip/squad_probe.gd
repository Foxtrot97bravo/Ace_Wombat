## Scratch (Operation Poseidon's wip/): a squad on foot and riding, through
## the world. Prints its pace walking and running on the level, up and down
## slopes and against a slope too steep; where it stops at the sea; when it
## gets off a tank that's slowing and where it lands; whether a replay from a
## snapshot matches to the bit; and how many men a heavy bomb kills in a
## squad bunched in the open against one spread out in cover.
## Run: godot --headless --path . --script res://wip/squad_probe.gd
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")


func _initialize() -> void:
	_pace()
	_sea()
	_ride_and_replay()
	_blast()
	quit()


## A ramp rising `slope` m per m northward (toward -z), or level for 0; sea
## north of a line if given.
static func _ramp(slope: float, sea_north_of: float = -INF, base: float = 300.0) -> RefCounted:
	var terrain: RefCounted = Terrain.new()
	terrain.cells_x = 1
	terrain.cells_z = 40
	terrain.cell_size = 50.0
	terrain.origin_x = -1000.0
	terrain.origin_z = -1000.0
	terrain.heights = PackedFloat32Array()
	for j in terrain.cells_z + 1:
		var z: float = terrain.origin_z + j * terrain.cell_size
		var h: float = base - slope * z
		if z < sea_north_of:
			h = 0.0
		terrain.heights.append(h)
		terrain.heights.append(h)
	terrain._setup()
	return terrain


static func _world(terrain: RefCounted) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = terrain
	world.structures.configure({})
	return world


static func _walking(throttle: float, buttons: int = 0) -> RefCounted:
	var drive := DriveInput.new()
	drive.throttle = throttle
	drive.buttons = buttons
	return drive


## Walks a squad north (heading 0 is -z) at a throttle for some seconds and
## gives its pace at the end, m/s.
static func _pace_on(slope: float, throttle: float, heading: float = 0.0, seconds: float = 20.0) -> float:
	var world: RefCounted = _world(_ramp(slope))
	var k: int = world.add_squad("rifle_squad", 0.0, 0.0, heading, 0)
	var drive: RefCounted = _walking(throttle)
	for t in int(seconds * SimConstants.TICK_RATE):
		world.step([], [], [drive])
	var squad: RefCounted = world.squads[k]
	return squad.speed


func _pace() -> void:
	print("Walking level: %.3f m/s (%.2f km/h)" % [_pace_on(0.0, 0.5), _pace_on(0.0, 0.5) * 3.6])
	print("Running level: %.3f m/s (%.2f km/h)" % [_pace_on(0.0, 1.0), _pace_on(0.0, 1.0) * 3.6])
	for slope in [0.05, 0.1, 0.2, 0.4, 0.55, 0.65]:
		print("Walking up %d%%: %.3f m/s; down: %.3f m/s" % [roundi(slope * 100.0), _pace_on(slope, 0.5),
			_pace_on(slope, 0.5, PI)])
	print("Walking down 5%%: %.3f m/s" % _pace_on(-0.05, 0.5))
	print("Running up 10%%: %.3f m/s" % _pace_on(0.1, 1.0))


func _sea() -> void:
	# Low land 2 m up for z >= -200, and the sea north of it from the next row
	# (z -250), the shore where the ground falls to half a metre: walk north.
	var terrain: RefCounted = _ramp(0.0, -200.0, 2.0)
	var world: RefCounted = _world(terrain)
	var k: int = world.add_squad("rifle_squad", 0.0, 0.0, 0.0, 0)
	var drive: RefCounted = _walking(1.0)
	var in_sea: int = 0
	for t in 240 * SimConstants.TICK_RATE:
		world.step([], [], [drive])
		var squad: RefCounted = world.squads[k]
		if world.structures.surface_at(squad.position.x, squad.position.z, world.terrain)[1] == "sea":
			in_sea += 1
	var squad: RefCounted = world.squads[k]
	print("Sea: stopped at z %.1f (the shore at z %.1f), speed %.2f, ticks in the sea %d"
		% [squad.position.z, -200.0 - 50.0 * (1.5 / 2.0), squad.speed, in_sea])


## A tank drives off with a squad riding on its right, then brakes; the squad
## holds its get-off button from when the tank starts braking.
func _ride_and_replay() -> void:
	var world: RefCounted = _world(_ramp(0.0))
	var v: int = world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	var k: int = world.add_squad("rifle_squad", 0.0, 0.0, 0.0, 0)
	var tank: RefCounted = world.vehicles[v]
	world.squad_ride(k, v, Vector3(1.0, 2.0 * tank.half.y, 0.5))
	var start: PackedFloat64Array = world.snapshot()
	var go := DriveInput.new()
	go.throttle = 1.0
	var stop := DriveInput.new()
	stop.brake = 1.0
	var off: RefCounted = _walking(0.0, DriveInput.GET_OFF)
	var sit: RefCounted = _walking(0.0)
	var record: Array = []
	var got_off_at: float = -1.0
	var got_off_speed: float = -1.0
	var top: float = 0.0
	for t in 40 * SimConstants.TICK_RATE:
		var drive: RefCounted = go if t < 20 * SimConstants.TICK_RATE else stop
		var was_riding: bool = world.squads[k].riding >= 0
		var tank_speed: float = tank.speed
		record.append(world.step([], [drive], [off if drive == stop else sit]))
		top = maxf(top, tank.speed)
		if was_riding and world.squads[k].riding < 0 and got_off_at < 0.0:
			got_off_at = t / float(SimConstants.TICK_RATE)
			got_off_speed = tank_speed
	var squad: RefCounted = world.squads[k]
	var right := Vector3(cos(tank.heading), 0.0, sin(tank.heading))
	var beside: float = (squad.position - tank.position).dot(right)
	print("Ride: tank's top %.2f m/s; got off at %.2f s with the tank at %.2f m/s; now %.2f m to its right, %.2f m along"
		% [top, got_off_at, got_off_speed, beside, (squad.position - tank.position).dot(tank.orientation() * Vector3.FORWARD)])
	var end: PackedFloat64Array = world.snapshot()
	world.restore(start)
	for flat in record:
		world.step_flat(flat)
	var again: PackedFloat64Array = world.snapshot()
	print("Replay: %s (%d values)" % ["exact" if again == end else "DIFFERENT", end.size()])


## Two squads far apart: one bunched in the open, one spread out and gone to
## ground. A heavy bomb on each, at its middle and then 30 m off.
func _blast() -> void:
	for off_m in [0.0, 20.0, 30.0, 45.0]:
		var world: RefCounted = _world(_ramp(0.0))
		var bunched: int = world.add_squad("rifle_squad", 0.0, 0.0, 0.0, 0)
		var spread: int = world.add_squad("rifle_squad", 2000.0, 0.0, 0.0, 0)
		var settle: RefCounted = _walking(0.0, DriveInput.COVER | DriveInput.SPREAD)
		for t in 30 * SimConstants.TICK_RATE:
			world.step([], [], [null, settle])
		var heavy: int = world.bomb_type_index("heavy_bomb")
		for k in [bunched, spread]:
			var squad: RefCounted = world.squads[k]
			world.drop_bomb(heavy, -1, squad.position + Vector3(off_m, 60.0, 0.0), Vector3(0.0, -100.0, 0.0))
		var killed: Array = [0, 0]
		for t in 3 * SimConstants.TICK_RATE:
			world.step([], [], [null, settle])
			for end in world.bomb_ends:
				var squads: Dictionary = end.damage.get("squads", {})
				for k in squads:
					killed[k] += int(squads[k])
		print("Heavy bomb %d m off: bunched in the open lost %d of 10 (spread %.1f m); spread in cover lost %d of 10 (spread %.1f m, covered %.2f)"
			% [off_m, killed[0], world.squads[0].spread, killed[1], world.squads[1].spread, world.squads[1].covered])
