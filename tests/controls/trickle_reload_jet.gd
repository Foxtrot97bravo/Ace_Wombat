## A control for the Stage 7 gate, never used in the game: a jet whose
## magazine tops itself up one missile at a time, 3 s each, whenever it isn't
## full, and never locks when it's emptied. Emptying it leaves no real reload
## window; the magazine test must catch it.
extends "res://sim/bodies/jet.gd"


func _reload_tick() -> void:
	if magazine >= magazine_size:
		reload_ticks = 0
		return
	if reload_ticks <= 0:
		reload_ticks = roundi(missile_reload_time * SimConstants.TICK_RATE)
	reload_ticks -= 1
	if reload_ticks == 0:
		magazine += 1


func _fire_missile() -> void:
	if magazine <= 0 or missile_type < 0 or missile_rails.is_empty():
		return
	magazine -= 1
	launch_rail = next_rail
	next_rail = (next_rail + 1) % missile_rails.size()
