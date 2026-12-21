## A control for the Front Line mess test, never used in the game: wrecks
## that burn with smoke anyone can see through, so a burning wreck hides
## nothing behind it. The smoke test must catch it.
extends "res://sim/air/smoke.gd"


func through(_a: Vector3, _b: Vector3, _tick: int) -> float:
	return 1.0
