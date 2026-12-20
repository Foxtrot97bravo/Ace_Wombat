## What a maneuver asks of the pilot's hands for this tick: either a line to
## point the nose along (and how fast that line is turning), or a bank and a
## G to hold; with the G it may pull, the throttle, and the rudder.
extends RefCounted

## Point the nose along `aim` (a world direction), turning with it at
## `aim_turn` (a world rotation vector, rad/s). Otherwise hold `bank` (rad)
## at `g`.
var use_aim: bool = true
var aim := Vector3.FORWARD
var aim_turn := Vector3.ZERO
var bank: float = 0.0
var g: float = 1.0
## The G the hands may pull, either way.
var g_max: float = 9.0
var g_min: float = -1.0
var throttle: float = 1.0
var yaw: float = 0.0
## Gun tracking: fine corrections, with the rudder.
var precise: bool = false
## How hard to close the gap to the aim, per second.
var pull: float = 1.6
