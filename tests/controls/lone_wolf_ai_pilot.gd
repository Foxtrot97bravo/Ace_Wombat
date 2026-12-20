## Control for the Stage 15 teamwork test: an Ace that has never learned to
## bracket, so a pair of them each go for the target on their own. The test
## must see the difference.
extends "res://sim/pilots/ai/ai_pilot.gd"


func _init(world: RefCounted, slot: int, team_of: PackedInt32Array, radio: RefCounted, skill: RefCounted, setup: Dictionary = {}) -> void:
	super(world, slot, team_of, radio, skill, setup)
	var kept := PackedStringArray()
	for tactic in brain.skill.tactics:
		if tactic != "brackets":
			kept.append(tactic)
	brain.skill.tactics = kept
