## One thing an AI pilot's senses picked up: a copy of what its eyes, its
## radar or a wingman's call gave it, never the body itself. Its numbers are
## what the pilot could read off what it saw at that moment.
extends RefCounted

enum Kind { JET, MISSILE, GROUND }

## Where it came from: any of these, added together.
const EYES: int = 1
const RADAR: int = 2
const RADIO: int = 4

## Its track: a jet's slot in the match, a missile's id plus MISSILE_IDS, or
## a ground unit's number plus VEHICLE_IDS (a vehicle that drives) or
## TRUCK_IDS (a parked truck).
const MISSILE_IDS: int = 1000000
const VEHICLE_IDS: int = 2000000
const TRUCK_IDS: int = 3000000

var id: int = -1
var kind: int = Kind.JET
## Its side, from IFF on radar or a look at it by eye; -1 if not known.
var team: int = -1
var position := Vector3.ZERO
var velocity := Vector3.ZERO
## Which way it's pointing: only eyes see that.
var orientation := Quaternion.IDENTITY
var has_orientation: bool = false
## Seen burning or falling: a kill. On the ground, a wreck.
var dead: bool = false
## What a ground unit is, as the eyes make it out: its kind's name (a tank,
## an anti-air vehicle, a truck). Empty for anything in the air.
var what: String = ""
var sources: int = 0
## When it was where this says. For a radio call, when the caller saw it.
var seen_tick: int = 0


## A fresh contact with the same contents, for a picture of its own.
static func copy_of(c: RefCounted) -> RefCounted:
	var out: RefCounted = new()
	out.id = c.id
	out.kind = c.kind
	out.team = c.team
	out.position = c.position
	out.velocity = c.velocity
	out.orientation = c.orientation
	out.has_orientation = c.has_orientation
	out.dead = c.dead
	out.what = c.what
	out.sources = c.sources
	out.seen_tick = c.seen_tick
	return out
