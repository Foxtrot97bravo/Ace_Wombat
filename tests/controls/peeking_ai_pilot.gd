## Control for the Stage 15 sensor-only audit: an AI pilot with a peeking
## brain (peeking_brain.gd), handed the world.
extends "res://sim/pilots/ai/ai_pilot.gd"

const PeekingBrain = preload("res://tests/controls/peeking_brain.gd")


func _init(world: RefCounted, slot: int, team_of: PackedInt32Array, radio: RefCounted, skill: RefCounted, setup: Dictionary = {}) -> void:
	super(world, slot, team_of, radio, skill, setup)
	brain = PeekingBrain.new(skill, slot, team, setup)
	brain.peek = world
