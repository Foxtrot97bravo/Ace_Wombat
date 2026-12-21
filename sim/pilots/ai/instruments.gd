## What an AI pilot reads off its own jet and the ground it can see: the
## flight instruments, the warnings, the damage lights and the pilot's own
## body. A copy, taken by the senses: the pilot never holds the jet.
extends RefCounted

## Where the jet's moving map is read for the ground: every 30° round from
## the flight path (from 150° left to dead astern), at set distances.
const PROBE_HEADINGS: Array[float] = [-2.6179939, -2.0943951, -1.5707963, -1.0471976, -0.5235988, 0.0, 0.5235988, 1.0471976, 1.5707963, 2.0943951, 2.6179939, 3.1415927]
const PROBE_DISTANCES: Array[float] = [300.0, 600.0, 1000.0, 1500.0, 2200.0, 3000.0, 4000.0]
const PROBE_STEP: float = 0.5235988
## The index of the heading straight down the flight path.
const PROBE_AHEAD: int = 5

var tick: int = 0
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var orientation := Quaternion.IDENTITY
## Body rates, rad/s, Godot body axes.
var angular_velocity := Vector3.ZERO
var airspeed: float = 0.0
var mach: float = 0.0
## Height above the ground or deck straight below: the radar altimeter.
var agl: float = 0.0
var g: float = 1.0
var alpha: float = 0.0
var core_spool: float = 0.0
var afterburner: float = 0.0

## The jet's handbook numbers: what the fly-by-wire lets the stick ask for.
var g_max: float = 9.0
var g_min: float = -3.0
## The G the wing can give at this speed before the fly-by-wire's angle of
## attack limit: what a "G available" cue on the HUD shows.
var g_available: float = 9.0
var roll_rate_max: float = 4.0
## How the jet rolls at this speed, as its pilot knows it: the roll rate the
## ailerons can hold (rad/s), the fastest a roll can build or stop on the
## ailerons alone (rad/s²), and how fast it builds with the rudder following
## it (rad/s² at an angle of attack whose tangent is 1: at a higher angle of
## attack a roll builds and stops slower, as roll_build / tan(alpha)).
var roll_rate_available: float = 4.0
var roll_accel_max: float = 30.0
var roll_build: float = 1.5
## At an angle of attack, the fly-by-wire lets a roll run no faster than
## roll_cap_tan / tan(alpha) (rad/s), so the rudder can stop the yaw that
## goes with it.
var roll_cap_tan: float = 100.0
var sideslip_per_pedal: float = 0.14

## The pilot's body: how deep the G vignette is and how hard it's straining.
var vignette: float = 0.0
var strain: float = 0.0

## Damage lights: the share of structure left in each part (centre, engine,
## left wing, right wing), and how many count as hit.
var structure_left := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
var parts_hit: int = 0
var killed: bool = false
var crashed: bool = false

## Warnings the avionics give.
var lock_warning: bool = false
var launch_warning: bool = false

var magazine: int = 0
var reloading: bool = false
var has_gun: bool = false
## The missile the jet carries, as its pilot knows it from the handbook: its
## seeker ("heat", "radar", or "" for no missile) and how far off its nose
## the seeker looks, rad.
var missile_seeker: String = ""
var missile_cone: float = 0.0
## Where the throttle's afterburner detent sits.
var military_detent: float = 0.8

## The ground ahead off the moving map, sampled along headings off the
## flight path at set distances (PROBE_HEADINGS by PROBE_DISTANCES, heading
## by heading).
var ground := PackedFloat32Array()
## The moving map itself, to look up the ground anywhere.
var map: RefCounted
## Where and on what compass heading the probes were laid out (radians).
var ground_origin := Vector3.ZERO
var ground_heading: float = 0.0
