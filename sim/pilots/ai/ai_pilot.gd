## An AI pilot at the controls of one jet: its senses, bolted to the jet and
## the only part of it that looks at the world, and its brain, which sees
## only the pictures the senses hand it and flies only through the SimInput
## a player flies through. What it says goes out on its team's radio. The
## match runs it like any other input source, and the tick history records
## what it did, so a replay re-flies its inputs, not the pilot.
extends RefCounted

const Senses = preload("res://sim/pilots/ai/senses.gd")
const Brain = preload("res://sim/pilots/ai/brain.gd")

var senses: RefCounted
var brain: RefCounted
var index: int = 0
var team: int = 0
var _radio: RefCounted


## An AI pilot of `skill` (Skill) flying the jet in `slot` of `world`.
## `team_of` gives every slot's side; `radio` is the match's radio (or null);
## `setup` is the brain's (see Brain).
func _init(world: RefCounted, slot: int, team_of: PackedInt32Array, radio: RefCounted, skill: RefCounted, setup: Dictionary = {}) -> void:
	index = slot
	team = team_of[slot]
	_radio = radio
	senses = Senses.new(world, slot, team_of, radio, skill.eyes)
	brain = Brain.new(skill, slot, team, setup)


## This tick's controls. Call once per tick, before the world steps.
func fly() -> RefCounted:
	var picture: RefCounted = senses.look()
	var inputs: RefCounted = brain.fly(picture)
	if _radio != null:
		for call in brain.calls:
			_radio.say(call, picture.tick)
	return inputs
