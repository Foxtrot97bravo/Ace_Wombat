## Control for the Stage 15 human-limits test: an AI pilot with no reaction
## time at all, reacting to each picture the tick its senses take it. The
## test must catch it reacting faster than its skill level allows.
extends "res://sim/pilots/ai/ai_pilot.gd"


func _init(world: RefCounted, slot: int, team_of: PackedInt32Array, radio: RefCounted, skill: RefCounted, setup: Dictionary = {}) -> void:
	super(world, slot, team_of, radio, skill, setup)
	brain.skill.reaction_ticks = 0
