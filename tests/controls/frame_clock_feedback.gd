## Control for "no separate timers": the G-suit's hiss fades on the frame's
## time, as the test range's first G sound did, instead of on sim ticks. The
## same flight then hisses differently at different frame rates. The timer
## test must catch it.
extends "res://game/feedback/feedback.gd"


func _faded_hiss(level: float, _seconds: float) -> float:
	return level


## Called once a frame with the frame's time.
func frame(delta: float) -> void:
	for j in _hiss.size():
		_hiss[j] = maxf(_hiss[j] - HISS_FADE_PER_S * delta, 0.0)
