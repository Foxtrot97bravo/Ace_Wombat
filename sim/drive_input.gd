## One tick of driving controls for one ground vehicle: the throttle, the
## steering, the brakes and buttons. Every vehicle drives only through this,
## its AI driver too: there is no other way to move one. Like SimInput, it's
## packed into the sim's 32-bit inputs, so a live drive and its replay see
## exactly the same numbers.
extends RefCounted

const FIELDS: int = 4

## Forward is positive, -1 (full reverse) to 1.
var throttle: float = 0.0
## Right is positive (turns clockwise seen from above), -1 to 1.
var steer: float = 0.0
## 0 to 1.
var brake: float = 0.0
## Button bitmask, for the gunnery that comes later.
var buttons: int = 0


func clear() -> void:
	throttle = 0.0
	steer = 0.0
	brake = 0.0
	buttons = 0


func clamp_ranges() -> void:
	throttle = clampf(throttle, -1.0, 1.0)
	steer = clampf(steer, -1.0, 1.0)
	brake = clampf(brake, 0.0, 1.0)


func write_to(out: PackedFloat32Array, offset: int) -> void:
	out[offset] = throttle
	out[offset + 1] = steer
	out[offset + 2] = brake
	out[offset + 3] = float(buttons)


func read_from(src: PackedFloat32Array, offset: int) -> void:
	throttle = src[offset]
	steer = src[offset + 1]
	brake = src[offset + 2]
	buttons = int(src[offset + 3])
