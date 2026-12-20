## The radio: a channel each team's pilots talk on. A call is heard by the
## caller's team once it's been said, which takes call_s. Every call is kept
## in the log, so replays can play the chatter and tests can read it.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

var call_ticks: int = 120
var log: Array = []
var _due: Dictionary = {}  # tick -> calls finishing then


func _init(call_s: float = 1.0) -> void:
	call_ticks = maxi(int(round(call_s * SimConstants.TICK_RATE)), 1)


## A call said at tick `now`. The radio keeps its own copy, stamped with
## when it's said and when it's heard.
func say(said: RefCounted, now: int) -> void:
	var call: RefCounted = _copy(said)
	call.tick = now
	call.heard_tick = now + call_ticks
	log.append(call)
	if not _due.has(call.heard_tick):
		_due[call.heard_tick] = []
	_due[call.heard_tick].append(call)


## The calls a pilot of `team` in slot `listener` hears finish at `now`:
## each listener gets its own copy, so nobody can change what another hears.
func heard(team: int, listener: int, now: int) -> Array:
	var out: Array = []
	for call in _due.get(now, []):
		if call.team == team and call.from_id != listener and (call.to_id < 0 or call.to_id == listener):
			out.append(_copy(call))
	return out


## Calls heard before `now` will never be asked for again.
func forget_before(now: int) -> void:
	for t in _due.keys():
		if t < now:
			_due.erase(t)


static func _copy(call: RefCounted) -> RefCounted:
	var c: RefCounted = call.get_script().new()
	for p in ["kind", "from_id", "team", "to_id", "tick", "heard_tick", "subject", "subject_team", "position", "velocity", "seen_tick", "side", "axis", "text"]:
		c.set(p, call.get(p))
	return c
