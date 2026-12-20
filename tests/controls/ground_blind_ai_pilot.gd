## Control for the Stage 15 no-dumb-deaths test: an AI pilot with a
## ground-blind brain (ground_blind_brain.gd). The test must catch it flying
## into terrain nothing forced it into.
extends "res://sim/pilots/ai/ai_pilot.gd"

const GroundBlindBrain = preload("res://tests/controls/ground_blind_brain.gd")


func _init(world: RefCounted, slot: int, team_of: PackedInt32Array, radio: RefCounted, skill: RefCounted, setup: Dictionary = {}) -> void:
	super(world, slot, team_of, radio, skill, setup)
	brain = GroundBlindBrain.new(skill, slot, team, setup)
