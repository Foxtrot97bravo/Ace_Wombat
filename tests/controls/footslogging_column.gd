## A control for the infantry test: a wave that leaves its squads on foot,
## no truck waiting for them in a chase and no wait for them before it drives
## on.
extends "res://sim/pilots/column.gd"


func _claim_seats(trucks_only: bool = false, nearest: bool = false) -> void:
	_claims = {}


func _waiting_for_squads() -> bool:
	return false
