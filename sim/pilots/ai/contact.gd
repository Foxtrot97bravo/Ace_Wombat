## One thing an AI pilot's senses picked up: a copy of what its eyes, its
## radar or a wingman's call gave it, never the body itself. Its numbers are
## what the pilot could read off what it saw at that moment.
extends RefCounted

enum Kind { JET, MISSILE }

## Where it came from: any of these, added together.
const EYES: int = 1
const RADAR: int = 2
const RADIO: int = 4

## Its track: a jet's slot in the match, or a missile's id plus MISSILE_IDS.
const MISSILE_IDS: int = 1000000

var id: int = -1
var kind: int = Kind.JET
## Its side, from IFF on radar or a look at it by eye; -1 if not known.
var team: int = -1
var position := Vector3.ZERO
var velocity := Vector3.ZERO
## Which way it's pointing: only eyes see that.
var orientation := Quaternion.IDENTITY
var has_orientation: bool = false
## Seen burning or falling: a kill.
var dead: bool = false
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
	out.sources = c.sources
	out.seen_tick = c.seen_tick
	return out
