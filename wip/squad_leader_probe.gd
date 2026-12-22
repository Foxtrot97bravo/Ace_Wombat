## Scratch (Operation Poseidon's wip/): a squad leader taking his squad to
## points on level ground at a walk and a run (how long, how near it stops,
## whether it overshoots), then off a tank, away from it, and back on it with
## the get-on button.
## Run: godot --headless --path . --script res://wip/squad_leader_probe.gd
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const SquadLeader = preload("res://sim/pilots/squad_leader.gd")


func _initialize() -> void:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(10.0)
	world.structures.configure({})
	var v: int = world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	var k: int = world.add_squad("rifle_squad", 0.0, 0.0, 0.0, 0)
	var tank: RefCounted = world.vehicles[v]
	world.squad_ride(k, v, tank.seats[0])
	var squad: RefCounted = world.squads[k]
	var leader: RefCounted = SquadLeader.new().lead(squad)
	var hold := DriveInput.new()
	hold.brake = 1.0
	# Off the tank.
	leader.held = DriveInput.GET_OFF
	world.step([], [hold], [leader.control()])
	print("Got off: riding %d, at (%.1f, %.1f)" % [squad.riding, squad.position.x, squad.position.z])
	leader.held = 0
	for leg in [[70.0, -70.0, false], [70.0, -170.0, true], [-30.0, -20.0, true], [5.0, 2.0, false]]:
		leader.go_to(leg[0], leg[1], leg[2])
		var t: int = 0
		var top: float = 0.0
		var nearest: float = INF
		while not leader.there() and t < 300 * SimConstants.TICK_RATE:
			world.step([], [hold], [leader.control()])
			top = maxf(top, squad.speed)
			nearest = minf(nearest, leader.distance_left())
			t += 1
		var settle: int = 0
		while squad.speed > 0.0 and settle < 10 * SimConstants.TICK_RATE:
			world.step([], [hold], [leader.control()])
			settle += 1
		print("To (%.0f, %.0f) %s: %.1f s, top %.2f m/s, stopped %.2f m from it after %.2f s more" % [leg[0], leg[1],
			"running" if leg[2] else "walking", t / 120.0, top, leader.distance_left(), settle / 120.0])
	leader.held = DriveInput.GET_ON
	leader.stay()
	world.step([], [hold], [leader.control()])
	print("Get on beside the tank: riding %d (seat %s), %.1f m from its seat" % [squad.riding, squad.seat,
		Vector2(squad.position.x, squad.position.z).distance_to(Vector2((tank.position + tank.orientation() * tank.seats[0]).x,
			(tank.position + tank.orientation() * tank.seats[0]).z))])
	quit()
