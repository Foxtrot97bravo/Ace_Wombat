## Scratch (Operation Poseidon's wip/): hope that keeps account of what moved
## it, for the probe. It prints the holder's account when it breaks.
extends "res://sim/pilots/hope.gd"

var unit_number: int = 0
var account: Dictionary = {"losses": 0.0, "unanswered": 0.0, "cheers": 0.0, "look": 0.0, "coming": 0.0}
var heard_count: int = 0
var answered_count: int = 0


func configure(hope_numbers: Dictionary, unit_seed: int, members: Array) -> RefCounted:
	unit_number = (unit_seed - 1) % 4
	return super.configure(hope_numbers, unit_seed, members)


func update(tick: int, members: Array, sights: Array, looked: bool) -> bool:
	var broke: bool = super.update(tick, members, sights, looked)
	if broke and unit_number == 0:
		print("  holder broke at %.1f s with %d lost, hope %.2f: losses %.2f, unanswered %.2f (%d heard, %d answered), outnumbered+friends %.2f, coming %.2f, cheers %.2f" % [
			tick / 120.0, lost, hope, account.losses, account.unanswered, heard_count, answered_count, account.look - account.coming,
			account.coming, account.cheers])
	return broke


func _count_losses(tick: int, members: Array) -> void:
	var was: float = hope
	super._count_losses(tick, members)
	account.losses += hope - was


func _hear(landed: Dictionary, members: Array, seen: Dictionary) -> void:
	var was: float = hope
	for heard in landed.values():
		heard_count += 1
		if answers(heard, members, seen):
			answered_count += 1
	super._hear(landed, members, seen)
	account.unanswered += hope - was


func _cheer(members: Array, sights: Array) -> void:
	var was: float = hope
	super._cheer(members, sights)
	account.cheers += hope - was


func _look(tick: int, members: Array, sights: Array, seen: Dictionary) -> void:
	var was: float = hope
	super._look(tick, members, sights, seen)
	account.look += hope - was


func _coming_on(members: Array, seen: Dictionary, dt: float) -> void:
	var was: float = hope
	super._coming_on(members, seen, dt)
	account.coming += hope - was
