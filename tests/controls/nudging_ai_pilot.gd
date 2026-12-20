## Control for the Stage 15 same-jet test: an AI pilot that, besides its
## controls, gives its own jet a small push every tick, as a computer-flown
## jet with physics a player doesn't have would. Its recorded inputs can't
## fly the same path, and the test must catch it.
extends "res://sim/pilots/ai/ai_pilot.gd"

var _cheat_world: RefCounted


func _init(world: RefCounted, slot: int, team_of: PackedInt32Array, radio: RefCounted, skill: RefCounted, setup: Dictionary = {}) -> void:
	super(world, slot, team_of, radio, skill, setup)
	_cheat_world = world


func fly() -> RefCounted:
	var inputs: RefCounted = super.fly()
	var jet: RefCounted = _cheat_world.jets[index]
	jet.velocity += jet.orientation * Vector3(0.0, 0.0, -0.02)
	return inputs
