## The read of the fight: for every enemy the pilot believes in, where it is
## and which way it points from the pilot's seat, who is offensive, defensive
## or neutral, how their energy compares, whose gun can reach whom, and how
## much of a threat it is. It's built only from the pilot's own instruments
## and beliefs, so it's wrong exactly where they are, and a pilot who
## misjudges energy reads it a little wrong on purpose.
extends RefCounted

const Contact = preload("res://sim/pilots/ai/contact.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

enum State { NEUTRAL, OFFENSIVE, DEFENSIVE }

## Inside this cone behind a jet's tail, with its nose within OFFENSIVE_NOSE
## of the other, a jet is in the offensive seat. Beyond FIGHT_M nobody is.
const SEAT: float = deg_to_rad(75.0)
const OFFENSIVE_NOSE: float = deg_to_rad(60.0)
const FIGHT_M: float = 8000.0
## A gun reaches out to about this far with the nose within GUN_CONE.
const GUN_M: float = 1500.0
const GUN_CONE: float = deg_to_rad(15.0)


class Enemy:
	extends RefCounted
	var id: int = -1
	var kind: int = 0
	var position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var acceleration := Vector3.ZERO
	var orientation := Quaternion.IDENTITY
	var has_orientation: bool = false
	var speed: float = 0.0
	var range: float = 0.0
	var closure: float = 0.0
	## Unit line from the pilot to it.
	var line := Vector3.FORWARD
	## The pilot's flight path off it, and the pilot's nose off it.
	var ata: float = 0.0
	var nose_off: float = 0.0
	## Its tail to the pilot (0: the pilot is dead astern of it), its nose
	## off the pilot, and the pilot's tail to it (0: it's dead astern).
	var aspect: float = 0.0
	var its_nose_off: float = 0.0
	var behind: float = PI
	var state: int = State.NEUTRAL
	## The pilot's energy height less its, as the pilot judges it, m.
	var energy_edge: float = 0.0
	var threat: float = 0.0
	var in_my_guns: bool = false
	var in_its_guns: bool = false
	var sure: float = 1.0
	var in_sight: bool = false
	var dead: bool = false
	## How fast it's turning, as the pilot reckons it, and how fast the line
	## of sight to it is swinging, rad/s.
	var turn_rate: float = 0.0
	var los_rate: float = 0.0
	## How much the pilot wants it as a target, once it's weighed them.
	var score: float = 0.0


## Every enemy the pilot believes in, read from where it sits now.
## `judgement` is this read's own error in judging energy (a fraction).
func assess(own: RefCounted, memory: RefCounted, my_team: int, now: int, judgement: float) -> Array:
	var out: Array = []
	var my_v: Vector3 = own.velocity
	var my_speed: float = maxf(my_v.length(), 1.0)
	var my_path: Vector3 = my_v / my_speed
	var my_nose: Vector3 = own.orientation * Vector3.FORWARD
	var my_energy: float = own.position.y + my_speed * my_speed / (2.0 * SimConstants.GRAVITY)
	for b in memory.beliefs.values():
		if b.team == my_team and b.kind == Contact.Kind.JET:
			continue
		if b.kind == Contact.Kind.JET and b.team < 0:
			continue
		var e := Enemy.new()
		e.id = b.id
		e.kind = b.kind
		e.dead = b.dead
		e.position = memory.where(b, now)
		e.velocity = memory.moving(b, now)
		e.acceleration = b.acceleration if memory.predicts_acceleration else Vector3.ZERO
		e.orientation = b.orientation
		e.has_orientation = b.has_orientation
		e.sure = memory.sure(b, now)
		e.in_sight = b.in_sight
		var rel: Vector3 = e.position - own.position
		e.range = maxf(rel.length(), 0.1)
		e.line = rel / e.range
		e.speed = maxf(e.velocity.length(), 1.0)
		var its_path: Vector3 = e.velocity / e.speed
		var its_nose: Vector3 = (b.orientation * Vector3.FORWARD) if b.has_orientation else its_path
		e.closure = -(e.velocity - my_v).dot(e.line)
		e.los_rate = rel.cross(e.velocity - my_v).length() / (e.range * e.range)
		e.ata = my_path.angle_to(e.line)
		e.nose_off = my_nose.angle_to(e.line)
		e.aspect = its_path.angle_to(e.line)
		e.its_nose_off = its_nose.angle_to(-e.line)
		e.behind = (-my_path).angle_to(e.line)
		var a_side: Vector3 = e.acceleration - e.acceleration.project(its_path)
		e.turn_rate = a_side.length() / e.speed
		var its_energy: float = e.position.y + e.speed * e.speed / (2.0 * SimConstants.GRAVITY)
		e.energy_edge = my_energy - its_energy * (1.0 + judgement)
		if e.kind == Contact.Kind.MISSILE:
			# A missile is a threat when it's coming at the pilot.
			e.threat = 1.0 if e.closure > 50.0 and e.range < 3000.0 and e.its_nose_off < 0.6 else 0.0
			out.append(e)
			continue
		if e.range < FIGHT_M:
			if e.aspect < SEAT and e.ata < OFFENSIVE_NOSE:
				e.state = State.OFFENSIVE
			elif e.behind < SEAT and e.its_nose_off < OFFENSIVE_NOSE:
				e.state = State.DEFENSIVE
		e.in_my_guns = e.range < GUN_M and e.nose_off < GUN_CONE
		e.in_its_guns = e.range < GUN_M and e.its_nose_off < GUN_CONE
		if e.dead:
			e.threat = 0.0
		elif e.in_its_guns:
			e.threat = 1.0
		elif e.state == State.DEFENSIVE:
			e.threat = 0.85 if e.range < 3000.0 else 0.5
		elif e.its_nose_off < 0.5 and e.range < 2500.0:
			# Its nose is on the pilot: worse with it behind the wings' line
			# than coming head-on.
			e.threat = 0.6 if e.behind < deg_to_rad(100.0) else 0.35
		else:
			e.threat = 0.25 * clampf(1.0 - e.range / 10000.0, 0.0, 1.0)
		e.threat *= clampf(e.sure * 1.25, 0.0, 1.0)
		out.append(e)
	return out
