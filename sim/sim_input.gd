## One tick of control input for one jet.
## Players, drones and AI pilots all fly through this one structure:
## there is no other way to move a jet.
extends RefCounted

const FIELDS: int = 5

## Stick back is positive (nose up), -1 to 1.
var pitch: float = 0.0
## Stick right is positive (right wing down), -1 to 1.
var roll: float = 0.0
## Right rudder is positive (nose right), -1 to 1.
var yaw: float = 0.0
## Engine command, 0 to 1.
var throttle: float = 0.0
## Button bitmask: release a store 1, brakes 2, gear 4, hook 8, fire a
## missile 16. Guns, flares and chaff arrive in later stages.
var buttons: int = 0


func clear() -> void:
	pitch = 0.0
	roll = 0.0
	yaw = 0.0
	throttle = 0.0
	buttons = 0


func clamp_ranges() -> void:
	pitch = clampf(pitch, -1.0, 1.0)
	roll = clampf(roll, -1.0, 1.0)
	yaw = clampf(yaw, -1.0, 1.0)
	throttle = clampf(throttle, 0.0, 1.0)


## Packs this input into 32-bit floats. The sim only ever reads packed
## inputs, so a live flight and its replay see exactly the same numbers.
func write_to(out: PackedFloat32Array, offset: int) -> void:
	out[offset] = pitch
	out[offset + 1] = roll
	out[offset + 2] = yaw
	out[offset + 3] = throttle
	out[offset + 4] = float(buttons)


func read_from(src: PackedFloat32Array, offset: int) -> void:
	pitch = src[offset]
	roll = src[offset + 1]
	yaw = src[offset + 2]
	throttle = src[offset + 3]
	buttons = int(src[offset + 4])
