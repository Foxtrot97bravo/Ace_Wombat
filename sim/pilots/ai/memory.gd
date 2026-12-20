## An AI pilot's memory: a belief about every contact it has seen or been
## told about. A belief holds where the contact was when last seen or called,
## how it was moving, and when. Out of sight, the pilot reckons where it has
## gone from that, and it can be wrong: a contact that turned after it was
## lost isn't where the pilot thinks. Beliefs fade, and are forgotten.
extends RefCounted

const Contact = preload("res://sim/pilots/ai/contact.gd")
const RadioCall = preload("res://sim/pilots/ai/radio_call.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

## How long a belief stays fully trusted after it was last seen, s.
const SURE_S: float = 6.0
## Reckoning a turn forward stops after this long: past it, a pilot guesses
## the contact carried straight on.
const TURN_S: float = 2.0


class Belief:
	extends RefCounted
	var id: int = -1
	var kind: int = 0
	var team: int = -1
	var dead: bool = false
	var position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var acceleration := Vector3.ZERO
	var orientation := Quaternion.IDENTITY
	var has_orientation: bool = false
	## When it was last where this says, and how that was known.
	var seen_tick: int = 0
	var sources: int = 0
	## When it was first known, and whether the pilot's own eyes or radar
	## have it in the picture being looked at.
	var first_tick: int = 0
	var in_sight: bool = false
	## The last time this pilot called it on the radio, or -1.
	var called_tick: int = -1


var beliefs: Dictionary = {}
var forget_ticks: int = 1800
var predicts_acceleration: bool = true


func _init(forget_after_ticks: int = 1800, predicts: bool = true) -> void:
	forget_ticks = forget_after_ticks
	predicts_acceleration = predicts


## Takes in a picture: what the senses showed and what the radio said.
func take_in(picture: RefCounted, now: int) -> void:
	for id in beliefs:
		beliefs[id].in_sight = false
	for c in picture.contacts:
		var b: Belief = beliefs.get(c.id)
		if b == null:
			b = Belief.new()
			b.id = c.id
			b.first_tick = c.seen_tick
			beliefs[c.id] = b
		elif c.seen_tick > b.seen_tick and b.sources & (Contact.EYES | Contact.RADAR) != 0:
			# Its turn, from how its motion changed since it was last seen.
			var dt: float = (c.seen_tick - b.seen_tick) * SimConstants.DT
			if dt <= 0.25:
				var turn: Vector3 = (c.velocity - b.velocity) / dt
				b.acceleration = b.acceleration.lerp(turn, clampf(dt * 8.0, 0.05, 1.0))
			else:
				b.acceleration = Vector3.ZERO
		b.kind = c.kind
		b.team = c.team
		b.dead = c.dead
		b.position = c.position
		b.velocity = c.velocity
		if c.has_orientation:
			b.orientation = c.orientation
			b.has_orientation = true
		b.seen_tick = c.seen_tick
		b.sources = c.sources
		b.in_sight = true
	for call in picture.calls:
		if call.subject < 0 or not (call.kind == RadioCall.Kind.CONTACT or call.kind == RadioCall.Kind.THREAT):
			continue
		var b: Belief = beliefs.get(call.subject)
		if b != null and b.seen_tick >= call.seen_tick:
			continue
		if b == null:
			b = Belief.new()
			b.id = call.subject
			b.first_tick = call.heard_tick
			beliefs[call.subject] = b
		b.kind = Contact.Kind.JET
		b.position = call.position
		b.velocity = call.velocity
		b.acceleration = Vector3.ZERO
		b.seen_tick = call.seen_tick
		b.sources = Contact.RADIO
		b.team = call.subject_team
	if now % 12 == 0:
		var gone: Array = []
		for id in beliefs:
			var b: Belief = beliefs[id]
			var age: int = now - b.seen_tick
			if age > forget_ticks or (b.dead and age > 2 * SimConstants.TICK_RATE) or (b.kind == Contact.Kind.MISSILE and age > SimConstants.TICK_RATE):
				gone.append(id)
		for id in gone:
			beliefs.erase(id)


## Where the pilot reckons a contact is at `now`.
func where(b: Belief, now: int) -> Vector3:
	var dt: float = (now - b.seen_tick) * SimConstants.DT
	var p: Vector3 = b.position + b.velocity * dt
	if predicts_acceleration:
		var t: float = minf(dt, TURN_S)
		p += b.acceleration * (0.5 * t * t) + b.acceleration * t * (dt - t)
	return p


## How the pilot reckons it's moving at `now`.
func moving(b: Belief, now: int) -> Vector3:
	if not predicts_acceleration:
		return b.velocity
	var t: float = minf((now - b.seen_tick) * SimConstants.DT, TURN_S)
	return b.velocity + b.acceleration * t


## How sure the pilot is of it: 1 when just seen, fading after.
func sure(b: Belief, now: int) -> float:
	return exp(-(now - b.seen_tick) * SimConstants.DT / SURE_S)
