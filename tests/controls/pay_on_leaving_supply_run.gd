## A control for the supply tests: a supply run that pays its tickets the
## moment it leaves, whether or not its supply ship gets through.
extends "res://sim/pilots/supply_run.gd"


func update(world: RefCounted) -> int:
	var before: int = runs
	var brought: int = super.update(world)
	if runs > before:
		return int(numbers.tickets)
	return 0 if brought > 0 else brought
