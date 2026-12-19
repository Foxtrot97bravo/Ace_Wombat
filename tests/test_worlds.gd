## Standard worlds for gate tests. Every test builds its world here, so when a
## later stage replaces a body (Stage 2 swaps in the flight solver), every
## earlier test reruns against the new body automatically.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")


## A world with `count` jets of the default airframe, spaced 500 m apart at
## 3,000 m, flying north at 200 m/s.
static func jets(count: int) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	for i in count:
		var jet: RefCounted = JetFactory.create()
		jet.place(Vector3(i * 500.0, 3000.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
		world.add_jet(jet)
	return world
