## A control for the Stage 13 gate, never used in the game: a telemetry card
## that reads the sim once a frame instead of once a tick, as a display at
## 60 frames a second would read a 120 tick sim: every other tick. The
## telemetry test must catch it.
extends "res://sim/telemetry.gd"

var _skip: bool = false


func record(world: RefCounted) -> void:
	_skip = not _skip
	if not _skip:
		super(world)
