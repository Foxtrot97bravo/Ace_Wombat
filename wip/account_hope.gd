## Scratch (Operation Poseidon's wip/): tracing hope that prints its account
## of what moved it whenever its unit breaks, whichever unit it is, and every
## 5 s from when `watch_from` (a tick of its own count) on.
extends "res://wip/tracing_hope.gd"

var watch_from: int = 1 << 40


func update(tick: int, members: Array, sights: Array, looked: bool) -> bool:
	var was_broken: bool = broken
	var broke: bool = super.update(tick, members, sights, looked)
	if (broke and not was_broken) or (tick >= watch_from and (tick - watch_from) % 600 == 0 and not was_broken):
		print("  unit %d at %.1f s%s: %d lost, hope %.2f: losses %.2f, unanswered %.2f (%d heard, %d answered), outnumbered+friends %.2f, coming %.2f, cheers %.2f" % [
			unit_number, tick / 120.0, " BROKE" if broke else "", lost, hope, account.losses, account.unanswered, heard_count,
			answered_count, account.look - account.coming, account.coming, account.cheers])
	return broke
