## An AI pilot's thumb on the weapon buttons besides the gun: when it fires a
## missile, and when it drops flares and chaff. It decides from its own
## picture, a reaction time late like everything else it does, and presses
## the same buttons a player presses. The missiles and the decoys are the
## world's own and fly by their own rules: nothing here steers, seeks or
## decoys anything.
##
## Missiles: it fires at its target once the target sits inside its share of
## the seeker's view off the nose and inside its share of the missile's reach
## (the True Star's, about 2 km slow and low to 6 km fast and high, longer
## against a target coming at it, shorter against one running away), then
## waits before the next. Veterans and Aces hold fire while a friend is in
## the seeker's view; Aces hold a heat shot near the sun. A pressure shot is
## a missile at a target a friend is closing on, to make it defend while the
## friend gets in: a gun duelist fires no other kind, and an Ace takes one
## from further out than a shot meant to kill.
##
## Decoys: Rookies and Veterans press for them all the while they're warned
## of a missile, Veterans chaff as well as flares. Aces time theirs to the
## missile's last moments, by sight or by how long the lock tone has run, and
## come out of afterburner while they do, since a flare only beats a cooler
## tailpipe.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const Contact = preload("res://sim/pilots/ai/contact.gd")
const RadioCall = preload("res://sim/pilots/ai/radio_call.gd")

## The jet's buttons (jet.gd).
const BUTTON_FIRE_MISSILE: int = 16
const BUTTON_DROP_FLARE: int = 64
const BUTTON_DROP_CHAFF: int = 128
## Toward the sun as the pilot sees it in the sky (the test range's light),
## and how near it an Ace won't fire a heat shot.
const SUN := Vector3(0.321394, 0.766044, 0.55667)
const SUN_HOLD: float = 0.26
## A missile counts as coming once it closes faster than this, m/s.
const CLOSING_M_S: float = 50.0
## Warned of a missile in sight that will arrive within this long, s.
const WARNED_IMPACT_S: float = 6.0
## A friend this near a target, and nearer it than the pilot, makes a shot at
## it a pressure shot, m.
const PRESSURE_FRIEND_M: float = 2500.0

var _fired_tick: int = -1000000
var _launch_heard: int = -1000000
var _lock_since: int = -1
var _press_at: int = -1
var _burst_left: int = 0
var _burst_done: int = -1000000
var _burner_cut_until: int = -1
var _pressure: bool = false


## The buttons to press this tick besides the gun, for the pilot of `brain`
## flying with `own` (this tick's instruments) and seeing `seen` (the picture
## a reaction time old).
func buttons(brain: RefCounted, own: RefCounted, seen: RefCounted, now: int) -> int:
	var pressed: int = _decoys(brain.skill, seen, now)
	if _missile_shot(brain, own, now):
		_fired_tick = now
		pressed |= BUTTON_FIRE_MISSILE
		brain.say(RadioCall.Kind.MISSILE_AWAY, -1, brain.target, now,
			("%s, pressure shot, missile away." if _pressure else "%s, missile away.") % brain.callsign)
	return pressed


## A heat-seeker stays silent. The pilot is warned once the plume is in sight.
func _plume_seen(seen: RefCounted) -> bool:
	for c in seen.contacts:
		if c.kind == Contact.Kind.MISSILE:
			return true
	return false


## The most throttle to use now: an Ace dropping flares stays out of
## afterburner.
func throttle_cap(own: RefCounted, now: int) -> float:
	return own.military_detent - 0.02 if now < _burner_cut_until else 1.0


# --- Missiles ---

func _missile_shot(brain: RefCounted, own: RefCounted, now: int) -> bool:
	var skill: RefCounted = brain.skill
	if own.missile_seeker == "" or own.magazine <= 0 or own.reloading:
		return false
	if now - _fired_tick < skill.missile_hold_ticks:
		return false
	var t: Variant = brain.memory.beliefs.get(brain.target)
	if t == null or t.dead or not t.in_sight or t.team == brain.team or t.kind != Contact.Kind.JET:
		return false
	var numbers: Dictionary = skill.missile_numbers
	var to: Vector3 = brain.memory.where(t, now) - own.position
	var r: float = to.length()
	if r < float(numbers["min_m"]):
		return false
	var line: Vector3 = to / r
	_pressure = _friend_closing(brain, own.position + to, r, now)
	if skill.missile_use == "pressure" and not _pressure:
		return false
	var range_share: float = skill.missile_range_share
	var cone_share: float = skill.missile_cone_share
	if _pressure and skill.knows("brackets"):
		range_share = 1.0
		cone_share = maxf(cone_share, 0.8)
	var closure: float = -(brain.memory.moving(t, now) - own.velocity).dot(line)
	if r > reach(own, closure, numbers) * range_share:
		return false
	var nose: Vector3 = own.orientation * Vector3.FORWARD
	if nose.angle_to(line) > own.missile_cone * cone_share:
		return false
	if skill.missile_minds_friends:
		for b in brain.memory.beliefs.values():
			if b.kind != Contact.Kind.JET or b.dead or b.team != brain.team or b.id == brain.index:
				continue
			var to_friend: Vector3 = brain.memory.where(b, now) - own.position
			if to_friend.length() < r * 1.5 and nose.angle_to(to_friend) < own.missile_cone:
				return false
	if skill.missile_minds_sun and own.missile_seeker == "heat" and line.angle_to(SUN) < SUN_HOLD:
		return false
	return true


## Whether a friend is closing on the target at `at` (`r` from the pilot):
## alive, within PRESSURE_FRIEND_M of it and nearer it than the pilot.
func _friend_closing(brain: RefCounted, at: Vector3, r: float, now: int) -> bool:
	for b in brain.memory.beliefs.values():
		if b.kind != Contact.Kind.JET or b.dead or b.team != brain.team or b.id == brain.index:
			continue
		var d: float = brain.memory.where(b, now).distance_to(at)
		if d < PRESSURE_FRIEND_M and d < r:
			return true
	return false


## How far the jet's missile reaches, as its pilot reckons it: the True
## Star's 2 km slow and low to 6 km fast and high, by the jet's speed and
## height alike, longer against a target closing on it and shorter against
## one running away.
static func reach(own: RefCounted, closure: float, numbers: Dictionary) -> float:
	var fast: float = clampf((own.velocity.length() - float(numbers["slow_m_s"])) / (float(numbers["fast_m_s"]) - float(numbers["slow_m_s"])), 0.0, 1.0)
	var high: float = clampf((own.position.y - float(numbers["low_m"])) / (float(numbers["high_m"]) - float(numbers["low_m"])), 0.0, 1.0)
	var base: float = lerpf(float(numbers["range_slow_low_m"]), float(numbers["range_fast_high_m"]), 0.5 * (fast + high))
	return base * clampf(0.8 + closure / 1000.0, float(numbers["reach_low"]), float(numbers["reach_high"]))


# --- Flares and chaff ---

func _decoys(skill: RefCounted, seen: RefCounted, now: int) -> int:
	var numbers: Dictionary = skill.missile_numbers
	if seen.own.launch_warning or _plume_seen(seen):
		_launch_heard = seen.tick
	if seen.own.lock_warning:
		if _lock_since < 0:
			_lock_since = seen.tick
	else:
		_lock_since = -1
	# The soonest a missile in sight will arrive, as the pilot sees it closing.
	var impact_s: float = INF
	for c in seen.contacts:
		if c.kind != Contact.Kind.MISSILE:
			continue
		var to_me: Vector3 = seen.own.position - c.position
		var r: float = to_me.length()
		var closing: float = (c.velocity - seen.own.velocity).dot(to_me / maxf(r, 1.0))
		if closing > CLOSING_M_S:
			impact_s = minf(impact_s, r / closing)
	if skill.knows("timed_flares"):
		var lock_s: float = (seen.tick - _lock_since) * SimConstants.DT if _lock_since >= 0 else -1.0
		var due: bool = impact_s < float(numbers["timed_impact_s"]) \
			or (impact_s == INF and lock_s > float(numbers["timed_lock_s"]))
		if due and _burst_left <= 0 and (now - _burst_done) * SimConstants.DT > float(numbers["burst_rest_s"]):
			_burst_left = int(numbers["burst"])
			_press_at = now
			_burner_cut_until = now + int(float(numbers["burner_cut_s"]) * SimConstants.TICK_RATE)
		if _burst_left > 0 and now >= _press_at:
			_burst_left -= 1
			_press_at = now + skill.decoy_every_ticks
			if _burst_left == 0:
				_burst_done = now
			return BUTTON_DROP_FLARE | BUTTON_DROP_CHAFF
		return 0
	if not skill.knows("flares"):
		return 0
	var warned: bool = _lock_since >= 0 or impact_s < WARNED_IMPACT_S \
		or (seen.tick - _launch_heard) * SimConstants.DT < float(numbers["launch_heard_s"])
	if not warned or now < _press_at:
		return 0
	_press_at = now + skill.decoy_every_ticks
	# A Veteran knows radar missiles too: chaff with every flare.
	return BUTTON_DROP_FLARE | (BUTTON_DROP_CHAFF if skill.knows("notching") else 0)
