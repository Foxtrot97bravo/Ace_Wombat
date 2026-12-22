## One tick of controls for one ground vehicle, or an infantry squad: the
## throttle, the steering, the brakes, the turret's turn and the gun's lift,
## and buttons. Every
## vehicle drives and fights only through this, its AI driver and gunner too:
## there is no other way to move one or its gun. Like SimInput, it's packed
## into the sim's 32-bit inputs, so a live drive and its replay see exactly
## the same numbers.
extends RefCounted

const FIELDS: int = 6
## Buttons: fire the gun; take cover where it stands (hull-down, once
## stopped); and dig in deeper (with cover held).
const FIRE: int = 1
const COVER: int = 2
const DIG: int = 4
## A squad's own buttons (squad.gd): spread its men out in open order (let
## go, they close up), get off the vehicle it rides, and get on the one it
## stands beside.
const SPREAD: int = 8
const GET_OFF: int = 16
const GET_ON: int = 32
## A vehicle's: throw a salvo of smoke grenades where its turret points, once
## each time it's pressed (vehicle.gd).
const SMOKE: int = 64

## Forward is positive, -1 (full reverse) to 1.
var throttle: float = 0.0
## Right is positive (turns clockwise seen from above), -1 to 1.
var steer: float = 0.0
## 0 to 1.
var brake: float = 0.0
## The turret's turn, right positive, and the gun's lift, up positive, each
## -1 to 1 of its fastest.
var traverse: float = 0.0
var elevate: float = 0.0
## Button bitmask: FIRE, COVER, DIG and SMOKE, and a squad's SPREAD,
## GET_OFF and GET_ON.
var buttons: int = 0


func clear() -> void:
	throttle = 0.0
	steer = 0.0
	brake = 0.0
	traverse = 0.0
	elevate = 0.0
	buttons = 0


func clamp_ranges() -> void:
	throttle = clampf(throttle, -1.0, 1.0)
	steer = clampf(steer, -1.0, 1.0)
	brake = clampf(brake, 0.0, 1.0)
	traverse = clampf(traverse, -1.0, 1.0)
	elevate = clampf(elevate, -1.0, 1.0)


func write_to(out: PackedFloat32Array, offset: int) -> void:
	out[offset] = throttle
	out[offset + 1] = steer
	out[offset + 2] = brake
	out[offset + 3] = traverse
	out[offset + 4] = elevate
	out[offset + 5] = float(buttons)


func read_from(src: PackedFloat32Array, offset: int) -> void:
	throttle = src[offset]
	steer = src[offset + 1]
	brake = src[offset + 2]
	traverse = src[offset + 3]
	elevate = src[offset + 4]
	buttons = int(src[offset + 5])
