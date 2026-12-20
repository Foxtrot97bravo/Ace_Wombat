## Control for the Stage 15 human-limits test: an AI pilot with a
## perfect-aim brain (perfect_aim_brain.gd), handed the world.
extends "res://sim/pilots/ai/ai_pilot.gd"

const PerfectAimBrain = preload("res://tests/controls/perfect_aim_brain.gd")


func _init(world: RefCounted, slot: int, team_of: PackedInt32Array, radio: RefCounted, skill: RefCounted, setup: Dictionary = {}) -> void:
	super(world, slot, team_of, radio, skill, setup)
	brain = PerfectAimBrain.new(skill, slot, team, setup)
	brain.cheat_world = world
