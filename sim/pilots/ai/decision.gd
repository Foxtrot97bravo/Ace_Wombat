## An AI pilot's decisions, re-checked about five times a second: it scores
## its goals by its temperament and the fight (attack, defend, rebuild
## energy, cover a wingman, do its job, search, go home, get out), picks one,
## and picks the tactic and maneuver that serve it. Its skill decides which
## tactics it knows; its temperament, which it prefers. It decides from the
## brain's memory and read of the fight, never from anything else.
extends RefCounted

const Maneuvers = preload("res://sim/pilots/ai/maneuvers.gd")
const FightRead = preload("res://sim/pilots/ai/fight_read.gd")
const RadioCall = preload("res://sim/pilots/ai/radio_call.gd")
const Contact = preload("res://sim/pilots/ai/contact.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

enum Goal { JOB, ATTACK, DEFEND, REBUILD, COVER, SEARCH, RTB, DISENGAGE, REGROUP }
const GOAL_NAMES: Array[String] = ["job", "attack", "defend", "rebuild energy", "cover", "search", "head home", "disengage", "regroup"]

## A contact a flight member is told about again only after this long, s.
const CALL_AGAIN_S: float = 20.0
const THREAT_CALL_AGAIN_S: float = 3.0
## A bracket: each attacker goes for a point this far to its side of the
## target, and turns in when the target sits between them this wide.
const BRACKET_SIDE_M: float = 3000.0
const BRACKET_TURN_IN: float = deg_to_rad(110.0)

## Decides this moment's goal, target and move for `brain`, from what it
## believes now. Says any radio calls the decision brings.
func decide(brain: RefCounted, own: RefCounted, seen: RefCounted, now: int) -> void:
	var skill: RefCounted = brain.skill
	var judgement: float = brain.rng.randfn(0.0, skill.misjudge)
	var enemies: Array = brain.read.assess(own, brain.memory, brain.team, now, judgement)
	brain.enemies = enemies
	var friends: Array = _friends(brain, now)
	_update_morale(brain, own, enemies, friends, now)
	_radio_contacts(brain, enemies, friends, now)

	var live: Array = enemies.filter(func(e): return not e.dead)
	var top_threat: RefCounted = null
	for e in live:
		if top_threat == null or e.threat > top_threat.threat:
			top_threat = e
	var danger: float = top_threat.threat if top_threat != null else 0.0
	# Nose to nose on a head-on pass, a gun on the pilot is also its own gun
	# on the other jet: a pilot who knows the fight takes the shot.
	var head_on: bool = top_threat != null and skill.level > 0 and top_threat.behind > deg_to_rad(120.0) \
		and top_threat.nose_off < deg_to_rad(25.0) and top_threat.range < 2000.0
	if head_on:
		danger = minf(danger, 0.3)
	if seen.own.launch_warning or _plume_seen(seen):
		danger = maxf(danger, 0.9)
	var reckless: bool = brain.morale < 0.35 and skill.low_morale == "reckless"
	var caution: float = 0.0 if reckless else skill.caution
	var aggression: float = 1.0 if reckless else skill.aggression

	# What each goal is worth now.
	var scores: Dictionary = {}
	scores[Goal.DEFEND] = danger * (0.62 + 0.4 * caution) + (0.25 if top_threat != null and top_threat.in_its_guns else 0.0)
	if reckless and not (top_threat != null and top_threat.in_its_guns):
		scores[Goal.DEFEND] *= 0.4
	var best: RefCounted = _best_target(brain, live, friends, now, aggression)
	scores[Goal.ATTACK] = 0.0 if best == null else best.score
	var speed: float = own.velocity.length()
	scores[Goal.REBUILD] = 0.0
	if skill.knows("energy_fighting") and danger < 0.6:
		var near: RefCounted = _nearest(live)
		var corner: float = brain.corner_speed(own)
		if speed < corner * 0.75:
			scores[Goal.REBUILD] = 0.3 + (corner * 0.75 - speed) / 150.0 + 0.3 * skill.energy_patience
		elif best != null and best.energy_edge < -600.0 and best.state != FightRead.State.OFFENSIVE and best.range > 2500.0:
			scores[Goal.REBUILD] = 0.6 * skill.energy_patience
		# Never with a shot to be had, and rarely with the other jet close.
		if best != null and best.state == FightRead.State.OFFENSIVE and best.range < 3000.0:
			scores[Goal.REBUILD] *= 0.3
		elif near != null and near.range < 2500.0:
			scores[Goal.REBUILD] *= 0.6
	var covering: Array = _friend_in_trouble(brain, live, friends)
	scores[Goal.COVER] = 0.0
	if not covering.is_empty() and skill.teamwork != "sticks_near_lead":
		scores[Goal.COVER] = 0.45 + 0.5 * skill.loyalty
	scores[Goal.JOB] = 0.3
	scores[Goal.RTB] = 0.0
	var worst_part: float = 1.0
	for left in own.structure_left:
		worst_part = minf(worst_part, left)
	if own.parts_hit >= 2 or worst_part < 0.35:
		scores[Goal.RTB] = 0.75 * (1.0 - 0.3 * aggression)
	scores[Goal.SEARCH] = 0.0
	var lost: Variant = brain.memory.beliefs.get(brain.target)
	if lost != null and not lost.in_sight and not lost.dead and lost.team != brain.team and live.filter(func(e): return e.in_sight).is_empty():
		scores[Goal.SEARCH] = 0.45 * aggression + 0.1
	scores[Goal.DISENGAGE] = 0.0
	var outnumbered: bool = _outnumbered(live, friends)
	if brain.morale < 0.35 and skill.low_morale == "bug_out":
		scores[Goal.DISENGAGE] = 0.8
	elif outnumbered and brain.morale < 0.6:
		scores[Goal.DISENGAGE] = 0.5 + 0.3 * caution
	scores[Goal.REGROUP] = 0.0
	if brain.morale < 0.35 and skill.low_morale == "regroup" and not friends.is_empty():
		scores[Goal.REGROUP] = 0.7

	# A pilot committed to an attack stays on it a while, even when it
	# shouldn't: rookies commit hardest. A gun on it still makes it break.
	var goal: int = Goal.JOB
	var top: float = -1.0
	for g in scores:
		if scores[g] > top:
			top = scores[g]
			goal = g
	# A jet on its tail with its nose on, close in, is answered first,
	# whatever else is going on: only a reckless pilot keeps attacking.
	var on_tail: bool = top_threat != null and top_threat.state == FightRead.State.DEFENSIVE and top_threat.range < 2500.0 + 1500.0 * caution
	if on_tail and not reckless:
		goal = Goal.DEFEND
	elif brain.goal == Goal.ATTACK and now < brain.committed_until and brain.memory.beliefs.has(brain.target):
		var held: Variant = brain.memory.beliefs[brain.target]
		if not held.dead and goal != Goal.DEFEND:
			goal = Goal.ATTACK
			best = _enemy(enemies, brain.target)
		elif goal == Goal.DEFEND and danger < 0.95:
			goal = Goal.ATTACK
			best = _enemy(enemies, brain.target)
	elif brain.goal == Goal.DEFEND and now < brain.defend_until and danger > 0.3:
		# A break, once started, is flown a moment before it's rethought.
		goal = Goal.DEFEND
	elif scores.get(brain.goal, 0.0) > top - 0.08 and brain.goal != Goal.JOB:
		goal = brain.goal
	if goal == Goal.ATTACK and best == null:
		goal = Goal.JOB
	if goal == Goal.COVER and covering.is_empty():
		goal = Goal.JOB

	var was: int = brain.goal
	brain.goal = goal
	if goal == Goal.DEFEND and was != Goal.DEFEND:
		brain.defend_until = now + int(skill.commit_ticks * 0.3)
	match goal:
		Goal.DEFEND:
			_defend(brain, own, top_threat, seen, now)
		Goal.ATTACK:
			_attack(brain, own, best, friends, now, was, seen)
		Goal.COVER:
			var attacker: RefCounted = covering[1]
			if brain.target != attacker.id:
				brain.say(RadioCall.Kind.COVERING, covering[0], attacker.id, now, "%s, I've got your bandit!" % brain.callsign_of(covering[0]))
			_attack(brain, own, attacker, friends, now, was, seen)
		Goal.REBUILD:
			var behind: RefCounted = _nearest(live)
			if behind != null and behind.range < 6000.0:
				brain.threat = behind.id
				brain.maneuvers.start(Maneuvers.Move.EXTEND)
			else:
				brain.maneuvers.start(Maneuvers.Move.CLIMB)
		Goal.SEARCH:
			brain.maneuvers.start(Maneuvers.Move.SEARCH)
		Goal.RTB:
			if was != Goal.RTB:
				brain.say(RadioCall.Kind.RTB, -1, -1, now, "%s is hit, heading home." % brain.callsign)
			brain.maneuvers.start(Maneuvers.Move.RTB)
		Goal.DISENGAGE:
			var near: RefCounted = _nearest(live)
			brain.threat = near.id if near != null else -1
			if was != Goal.DISENGAGE:
				brain.say(RadioCall.Kind.BUG_OUT, -1, -1, now, "%s bugging out!" % brain.callsign)
			brain.maneuvers.start(Maneuvers.Move.EXTEND)
		Goal.REGROUP:
			if was != Goal.REGROUP:
				brain.say(RadioCall.Kind.REGROUP, -1, -1, now, "%s regrouping on you." % brain.callsign)
			brain.join = _nearest_friend(friends)
			brain.maneuvers.start(Maneuvers.Move.FORMATION)
		_:
			_job(brain, own, friends, now)
	if goal != Goal.DEFEND and skill.teamwork != "sticks_near_lead" and outnumbered and now - brain.help_called > 15 * SimConstants.TICK_RATE:
		brain.help_called = now
		brain.say(RadioCall.Kind.NEED_HELP, -1, -1, now, "%s, outnumbered, need help!" % brain.callsign)


# --- Goals into moves ---

func _defend(brain: RefCounted, own: RefCounted, threat: RefCounted, seen: RefCounted, now: int) -> void:
	var skill: RefCounted = brain.skill
	var move: int = Maneuvers.Move.BREAK
	if threat == null:
		move = Maneuvers.Move.BREAK
	elif threat.kind == Contact.Kind.MISSILE or ((seen.own.launch_warning or _plume_seen(seen)) and not threat.in_its_guns):
		move = Maneuvers.Move.NOTCH if skill.knows("notching") and threat.range > 2500.0 else Maneuvers.Move.BREAK
	elif threat.in_its_guns and threat.range < 600.0 and threat.its_nose_off < 0.12:
		# A gun that's really tracking, close in: jink, or break if that's
		# all it knows. Further out, the break itself spoils the shot.
		move = Maneuvers.Move.JINK if skill.knows("jinks") else Maneuvers.Move.BREAK
	elif threat.in_its_guns and skill.level == 0:
		move = Maneuvers.Move.BREAK
	elif threat.range < 700.0 and threat.behind > deg_to_rad(55.0) and skill.knows("scissors") and own.velocity.length() < brain.corner_speed(own) * 1.1:
		# It's come up alongside, overshooting: turn into it and slow, and
		# make it fly out in front.
		move = Maneuvers.Move.SCISSORS
	elif threat.range > 3000.0 and skill.knows("energy_fighting") and own.velocity.length() > threat.speed + 20.0 and threat.its_nose_off > 0.35:
		# Far out and not pointing yet: run and rebuild.
		move = Maneuvers.Move.EXTEND
	if threat != null:
		brain.threat = threat.id
	var breaking: bool = move == Maneuvers.Move.BREAK or move == Maneuvers.Move.JINK
	if breaking and brain.maneuvers.move != Maneuvers.Move.BREAK and brain.maneuvers.move != Maneuvers.Move.JINK and threat != null:
		var right: Vector3 = own.orientation * Vector3.RIGHT
		brain.say(RadioCall.Kind.BREAKING, -1, threat.id, now, "%s breaking %s!" % [brain.callsign, "right" if threat.line.dot(right) >= 0.0 else "left"])
	if skill.knows("baiting") and threat != null and not threat.in_its_guns and move == Maneuvers.Move.BREAK:
		# Drag the attacker toward a wingman, who can take the shot.
		var friend: Variant = brain.nearest_friend_belief(now)
		if friend != null and own.position.distance_to(brain.memory.where(friend, now)) < 6000.0:
			brain.bait_to = friend.id
			move = Maneuvers.Move.FLY_TO
	brain.maneuvers.start(move)


func _attack(brain: RefCounted, own: RefCounted, e: RefCounted, friends: Array, now: int, was: int, seen: RefCounted = null) -> void:
	var skill: RefCounted = brain.skill
	if e == null:
		return
	if brain.target != e.id or was != Goal.ATTACK:
		brain.committed_until = now + int(skill.commit_ticks * (0.5 + skill.aggression))
		brain.say(RadioCall.Kind.ENGAGED, -1, e.id, now, "%s engaged!" % brain.callsign)
		if brain.target != e.id:
			brain.bracket_until = -1
	brain.target = e.id
	var move: int = Maneuvers.Move.PURSUIT_LEAD
	var knows_bfm: bool = skill.knows("yo_yos")
	# A tracking shot from behind; or from further round if this jet can out-
	# turn it, as a slow or stalled target can be out-turned.
	var my_speed: float = maxf(own.velocity.length(), 50.0)
	var my_turn: float = SimConstants.GRAVITY * sqrt(maxf(own.g_available * own.g_available - 1.0, 0.0)) / my_speed
	# What its wing can give at its speed: the same jet as this one, as far
	# as the pilot can tell by looking at it.
	var its_g: float = minf(own.g_max, own.g_available * (e.speed * e.speed) / (my_speed * my_speed))
	var its_turn: float = SimConstants.GRAVITY * sqrt(maxf(its_g * its_g - 1.0, 0.0)) / maxf(e.speed, 50.0)
	var out_turns: bool = my_turn > maxf(its_turn, e.turn_rate) * 1.1 + 0.02
	var trackable: bool = e.range < skill.fire_range_m * 1.25 and e.nose_off < deg_to_rad(20.0) and e.closure < 150.0 \
		and (e.aspect < deg_to_rad(65.0) or (out_turns and e.aspect < deg_to_rad(120.0) and e.range < 900.0))
	# A pilot who knows the fight only works for a shot its turn can make:
	# the pipper has to be coming onto the target, not running away from it.
	if trackable and knows_bfm and seen != null and seen.hud_target == e.id and seen.hud_tick >= 0:
		var aimed: Array = brain._sight_aim(seen, now)
		var aim_off: float = (own.orientation * Vector3.FORWARD).angle_to(aimed[0])
		var needed: float = (aimed[1] as Vector3).length() + aim_off * 0.8
		trackable = aim_off < 0.03 or my_turn > needed * 1.05
	# Nose to nose: a pilot who knows the fight puts the pipper on it for the
	# pass's shot rather than just pointing.
	if knows_bfm and e.aspect > deg_to_rad(130.0) and e.nose_off < deg_to_rad(15.0) and e.range < skill.fire_range_m * 1.25 and e.range > 250.0:
		trackable = true
	if trackable:
		move = Maneuvers.Move.GUN_TRACK
	elif brain.bracket_until > now and brain.bracket_target == e.id:
		move = Maneuvers.Move.BRACKET
		if _bracket_closed(brain, own, e, now):
			brain.bracket_until = -1
			move = Maneuvers.Move.PURSUIT_LEAD
	elif skill.knows("brackets") and brain.is_lead() and e.range > 3500.0 and e.range < 14000.0 and _wingman_free(brain, friends):
		_call_bracket(brain, own, e, now)
		move = Maneuvers.Move.BRACKET
	elif skill.temperament == "boom_and_zoom" and e.energy_edge < 300.0 and e.range > 3000.0 and e.state != FightRead.State.OFFENSIVE:
		move = Maneuvers.Move.CLIMB
	elif skill.temperament == "boom_and_zoom" and e.range < 1500.0 and e.ata > deg_to_rad(100.0):
		brain.threat = e.id
		move = Maneuvers.Move.EXTEND
	elif skill.temperament == "missile_sniper" and skill.knows("cranking") and e.range < skill.range_m * 0.4 \
			and e.state != FightRead.State.OFFENSIVE and e.its_nose_off < 0.8:
		move = Maneuvers.Move.CRANK
	elif e.range > 6000.0 and not (e.aspect > deg_to_rad(130.0) and e.closure > 150.0):
		move = Maneuvers.Move.PURSUIT_LEAD if skill.level > 0 else Maneuvers.Move.PURSUIT_PURE
	elif knows_bfm and e.range < 450.0 and e.closure > 10.0 and e.aspect < deg_to_rad(110.0):
		# Too close to track: pull up out of plane and drop back behind it.
		move = Maneuvers.Move.HIGH_YO_YO
	elif knows_bfm and e.aspect < deg_to_rad(90.0) and e.range < 900.0 and e.closure > 60.0 and e.los_rate > my_turn * 0.8:
		# Closing fast on a jet turning harder than this one can follow: hang
		# back on its tail rather than fly past it.
		move = Maneuvers.Move.PURSUIT_LAG
	elif knows_bfm and e.aspect < deg_to_rad(60.0) and e.range > 1500.0 and e.range < 3000.0 and e.closure < 0.0 and e.turn_rate > 0.15:
		# Falling behind a jet turning away: drop the nose inside its turn to
		# cut across and close.
		move = Maneuvers.Move.LOW_YO_YO
	else:
		# Point at it: lead when it's near, straight at it when not. Every
		# pilot fights for the angle that brings its gun to bear.
		move = Maneuvers.Move.PURSUIT_LEAD if e.range < 2000.0 else Maneuvers.Move.PURSUIT_PURE
	brain.maneuvers.start(move)


func _job(brain: RefCounted, own: RefCounted, friends: Array, now: int) -> void:
	var lead: Variant = brain.lead_belief(now)
	if lead != null and not brain.is_lead():
		brain.join = lead.id
		brain.maneuvers.start(Maneuvers.Move.FORMATION)
		return
	match String(brain.job.get("kind", "patrol")):
		"escort":
			brain.join = int(brain.job.get("escort", -1))
			if brain.memory.beliefs.has(brain.join):
				brain.maneuvers.start(Maneuvers.Move.FORMATION)
			else:
				brain.maneuvers.start(Maneuvers.Move.PATROL)
		"sweep":
			brain.maneuvers.start(Maneuvers.Move.FLY_TO)
		_:
			brain.maneuvers.start(Maneuvers.Move.PATROL)


# --- Picking targets ---

func _best_target(brain: RefCounted, live: Array, friends: Array, now: int, aggression: float) -> RefCounted:
	var skill: RefCounted = brain.skill
	var lead_target: int = brain.lead_target
	var hunted: int = int(brain.job.get("hunt", -1))
	var best: RefCounted = null
	var best_score: float = 0.0
	for e in live:
		if e.kind != Contact.Kind.JET:
			continue
		var seat: float = 1.0 if e.state == FightRead.State.OFFENSIVE else (0.6 if e.state == FightRead.State.NEUTRAL else 0.35)
		var near: float = clampf(1.0 - e.range / 16000.0, 0.0, 1.0)
		var s: float = aggression * (0.45 + 0.55 * seat) * (0.35 + 0.65 * near) * (0.4 + 0.6 * e.sure)
		if e.id == brain.target:
			s += 0.12
		if e.id == lead_target:
			s += 0.3 if skill.teamwork == "sticks_near_lead" else 0.1
		if e.id == hunted:
			s += 0.3
		if skill.temperament == "boom_and_zoom" and e.energy_edge < 0.0:
			s *= 1.0 - 0.4 * skill.energy_patience
		if s > best_score:
			best_score = s
			best = e
	if best != null:
		best.score = best_score + 0.15
	return best


func _enemy(enemies: Array, id: int) -> RefCounted:
	for e in enemies:
		if e.id == id:
			return e
	return null


func _nearest(live: Array) -> RefCounted:
	var near: RefCounted = null
	for e in live:
		if e.kind == Contact.Kind.JET and (near == null or e.range < near.range):
			near = e
	return near


# --- The flight ---

## The pilot's own side it can see or has heard of: [slot, where, moving].
func _friends(brain: RefCounted, now: int) -> Array:
	var out: Array = []
	for b in brain.memory.beliefs.values():
		if b.team == brain.team and b.kind == Contact.Kind.JET and not b.dead and b.id != brain.index:
			out.append([b.id, brain.memory.where(b, now), brain.memory.moving(b, now)])
	return out


func _nearest_friend(friends: Array) -> int:
	return int(friends[0][0]) if not friends.is_empty() else -1


## A friend with an enemy on its tail: [friend slot, the enemy].
func _friend_in_trouble(brain: RefCounted, live: Array, friends: Array) -> Array:
	var worst: Array = []
	var closest: float = 3500.0
	for f in friends:
		var at: Vector3 = f[1]
		var moving: Vector3 = f[2]
		var path: Vector3 = moving.normalized() if moving.length() > 1.0 else Vector3.FORWARD
		for e in live:
			if e.kind != Contact.Kind.JET:
				continue
			var rel: Vector3 = e.position - at
			var d: float = rel.length()
			if d > closest:
				continue
			var its_path: Vector3 = e.velocity.normalized() if e.velocity.length() > 1.0 else Vector3.FORWARD
			if (-path).angle_to(rel) < deg_to_rad(70.0) and its_path.angle_to(-rel) < deg_to_rad(60.0):
				closest = d
				worst = [int(f[0]), e]
	return worst


func _outnumbered(live: Array, friends: Array) -> bool:
	var against: int = 0
	for e in live:
		if e.kind == Contact.Kind.JET and e.range < 8000.0:
			against += 1
	return against >= friends.size() + 3


func _wingman_free(brain: RefCounted, friends: Array) -> bool:
	for f in friends:
		if brain.flight.has(int(f[0])) and int(f[0]) != brain.index:
			return true
	return false


# --- Brackets ---

func _call_bracket(brain: RefCounted, own: RefCounted, e: RefCounted, now: int) -> void:
	if brain.bracket_until > now and brain.bracket_target == e.id:
		return
	var axis: Vector3 = e.position - own.position
	axis.y = 0.0
	axis = axis.normalized() if axis.length() > 1.0 else Vector3.FORWARD
	var wing: int = -1
	for slot in brain.flight:
		if slot != brain.index:
			wing = slot
			break
	if wing < 0:
		return
	var wing_belief: Variant = brain.memory.beliefs.get(wing)
	# Each takes the side it's already on, so neither crosses the other.
	var right: Vector3 = axis.cross(Vector3.UP).normalized()
	var my_side: int = -1
	if wing_belief != null:
		my_side = -1 if (brain.memory.where(wing_belief, now) - own.position).dot(right) > 0.0 else 1
	brain.bracket_target = e.id
	brain.bracket_side = my_side
	brain.bracket_axis = axis
	brain.bracket_until = now + 45 * SimConstants.TICK_RATE
	var call: RefCounted = brain.say(RadioCall.Kind.BRACKET, wing, e.id, now, "Bracket, go! %s, take the %s." % [brain.callsign_of(wing), "right" if my_side < 0 else "left"])
	call.side = -my_side
	call.axis = axis
	call.position = e.position
	call.velocity = e.velocity


## The bracket is done once the target sits between the pair, wide enough,
## or the attacker is close: then each turns in.
func _bracket_closed(brain: RefCounted, own: RefCounted, e: RefCounted, now: int) -> bool:
	if e.range < 2800.0:
		return true
	for slot in brain.flight:
		if slot == brain.index:
			continue
		var w: Variant = brain.memory.beliefs.get(slot)
		if w == null:
			continue
		var a: Vector3 = own.position - e.position
		var b: Vector3 = brain.memory.where(w, now) - e.position
		a.y = 0.0
		b.y = 0.0
		if a.length() > 1.0 and b.length() > 1.0 and a.angle_to(b) > BRACKET_TURN_IN:
			return true
	return false


## The flank point a bracketing attacker goes for.
static func bracket_point(target: Vector3, axis: Vector3, side: int) -> Vector3:
	var right: Vector3 = axis.cross(Vector3.UP).normalized()
	return target + right * (BRACKET_SIDE_M * side) - axis * 800.0


# --- Morale and calls ---

func _update_morale(brain: RefCounted, own: RefCounted, enemies: Array, friends: Array, now: int) -> void:
	if own.parts_hit > brain.parts_hit_seen:
		brain.morale -= 0.15 * (own.parts_hit - brain.parts_hit_seen)
		brain.parts_hit_seen = own.parts_hit
	for b in brain.memory.beliefs.values():
		if b.dead and b.team == brain.team and not brain.mourned.has(b.id):
			brain.mourned[b.id] = true
			if brain.flight.size() > 0 and b.id == brain.flight[0] and b.id != brain.index:
				brain.morale -= 0.5
				brain.say(RadioCall.Kind.LEAD_DOWN, -1, b.id, now, "Lead's down! Lead's down!")
			else:
				brain.morale -= 0.2
		if b.dead and b.team != brain.team and b.team >= 0 and not brain.mourned.has(b.id):
			brain.mourned[b.id] = true
			if b.id == brain.target:
				brain.morale += 0.3
				brain.say(RadioCall.Kind.SPLASH, -1, b.id, now, "Splash one!")
	if _outnumbered(enemies.filter(func(e): return not e.dead), friends):
		brain.morale -= 0.004
	brain.morale = clampf(brain.morale + 0.002, 0.0, 1.0)


## Call the contacts and threats the flight should know about. Rookies are
## too busy to.
func _radio_contacts(brain: RefCounted, enemies: Array, friends: Array, now: int) -> void:
	if brain.skill.teamwork == "sticks_near_lead" or brain.flight.size() < 2:
		return
	for e in enemies:
		if e.dead or e.kind != Contact.Kind.JET or not e.in_sight:
			continue
		var b: Variant = brain.memory.beliefs.get(e.id)
		if b == null or b.sources & (Contact.EYES | Contact.RADAR) == 0:
			continue
		if b.called_tick < 0 or now - b.called_tick > int(CALL_AGAIN_S * SimConstants.TICK_RATE):
			b.called_tick = now
			var call: RefCounted = brain.say(RadioCall.Kind.CONTACT, -1, e.id, now, "Tally, bandit, %d km." % int(round(e.range / 1000.0)))
			call.position = b.position
			call.velocity = b.velocity
			call.seen_tick = b.seen_tick
			call.subject_team = b.team
	var trouble: Array = _friend_in_trouble(brain, enemies.filter(func(e): return not e.dead), friends)
	if not trouble.is_empty() and now - brain.threat_called > int(THREAT_CALL_AGAIN_S * SimConstants.TICK_RATE):
		var b: Variant = brain.memory.beliefs.get(trouble[1].id)
		if b != null and b.sources & (Contact.EYES | Contact.RADAR) != 0:
			brain.threat_called = now
			var call: RefCounted = brain.say(RadioCall.Kind.THREAT, int(trouble[0]), trouble[1].id, now, "%s, bandit on your six, break!" % brain.callsign_of(int(trouble[0])))
			call.position = b.position
			call.velocity = b.velocity
			call.seen_tick = b.seen_tick
			call.subject_team = b.team


## A heat-seeker stays silent. The pilot treats a plume in sight as the warning.
func _plume_seen(seen: RefCounted) -> bool:
	for c in seen.contacts:
		if c.kind == Contact.Kind.MISSILE:
			return true
	return false

