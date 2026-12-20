## Control for the Stage 15 psychic-reactions test: an AI pilot flying on
## x-ray senses (xray_senses.gd).
extends "res://sim/pilots/ai/ai_pilot.gd"

const XRaySenses = preload("res://tests/controls/xray_senses.gd")


func _init(world: RefCounted, slot: int, team_of: PackedInt32Array, radio: RefCounted, skill: RefCounted, setup: Dictionary = {}) -> void:
	super(world, slot, team_of, radio, skill, setup)
	senses = XRaySenses.new(world, slot, team_of, radio, skill.eyes)
