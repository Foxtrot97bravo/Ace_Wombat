## A control for the Front Line mess test, never used in the game: a column
## whose drivers never see the wrecks on their way, so they drive on at one
## until it stops them. The wrecks test must catch it.
extends "res://sim/pilots/column.gd"


func look(world: RefCounted) -> void:
	super.look(world)
	for driver in drivers:
		driver.world = null
