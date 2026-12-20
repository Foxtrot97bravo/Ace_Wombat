## Control for the near-miss snap: it never asks whether the fuse fired, so a
## missile that bursts beside a jet snaps as if it had missed. The near-miss
## test must catch it.
extends "res://game/feedback/near_misses.gd"


func _fuse_silences() -> bool:
	return false
