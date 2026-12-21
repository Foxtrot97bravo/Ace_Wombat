## An AI pilot's brain: memory, the read of the fight, decisions, maneuvers
## and hands. It sees the world only through the pictures its senses hand
## it, and it sees each one a human reaction time late: the world it reacts
## to is the world as it was that long ago, reckoned forward from what it
## saw. Its own instruments it reads at once. It flies only through the
## SimInput a player flies through, and it talks only on the radio.
extends RefCounted

const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Memory = preload("res://sim/pilots/ai/memory.gd")
const FightRead = preload("res://sim/pilots/ai/fight_read.gd")
const Decision = preload("res://sim/pilots/ai/decision.gd")
const Maneuvers = preload("res://sim/pilots/ai/maneuvers.gd")
const Hands = preload("res://sim/pilots/ai/hands.gd")
const FlightCommand = preload("res://sim/pilots/ai/flight_command.gd")
const RadioCall = preload("res://sim/pilots/ai/radio_call.gd")
const Contact = preload("res://sim/pilots/ai/contact.gd")
const Instruments = preload("res://sim/pilots/ai/instruments.gd")
const Weapons = preload("res://sim/pilots/ai/weapons.gd")

const BUTTON_FIRE_GUN: int = 32
## How long the pilot's aim takes to wander from one error to the next, s.
const WANDER_S: float = 1.5
## The aim error the pilot can't get under is set a little above the floor,
## so what's measured at the gun never dips under it.
const WANDER_MARGIN: float = 1.25
## Safe height kept above the ground on a pull-out, m.
const GROUND_CLEARANCE: float = 100.0
## How long the pull itself takes to build once the wings are level, s.
const PULL_ONSET_S: float = 0.45
## How a pull-out is reckoned to cost speed: what full power adds at 1 G,
## and what each G squared over that bleeds off, m/s².
const EXCESS_ACCEL: float = 3.0
const PULL_BLEED: float = 0.15
const GROUND_CHECK_TICKS: int = 6
## The longest roll the pilot thinks through, s.
const ROLL_LOOK_S: float = 6.0
## How quickly the angle of attack follows the hands when they unload or pull
## while rolling, s.
const ALPHA_SETTLE_S: float = 0.7
## A fly-by-wire jet rolls at the full rate its ailerons allow up to the
## first angle of attack, and loses roll rate steadily up to the second.
const ROLL_SHARE_FROM: float = deg_to_rad(10.0)
const ROLL_SHARE_TO: float = deg_to_rad(25.0)
## What the pilot adds for the roll it can't run through exactly, s.
const ROLL_MARGIN_S: float = 0.1
## A pull-out is flown at least this long past the roll before it's called
## safe, so a cliff ahead is met in the reckoning before it's met for real.
const CLEARANCE_LOOK_S: float = 4.0
## How often the climb each heading needs is worked out again, ticks.
const NEEDS_TICKS: int = 6
## Another jet passing closer than this inside this long ahead is pulled
## away from.
## Slower than this, low among higher ground, the pilot gets out of there.
const LOW_SLOW_SPEED: float = 165.0
const ESCAPE_HOLD_TICKS: int = 360
const COLLISION_MISS_M: float = 40.0
const COLLISION_LOOK_S: float = 0.7


var skill: RefCounted
var index: int = 0
var team: int = 0
var callsign: String = ""
var callsigns: Dictionary = {}
## Its own words for some of its radio calls, by call (radio_call.gd's Kind,
## lower case): "{me}" is its callsign, "{to}" the one it's talking to.
var lines: Dictionary = {}
## The pilot's flight, lead first.
var flight := PackedInt32Array()
## Its job: {"kind": "patrol" (centre, radius, altitude), "escort" (escort:
## a slot), "sweep" (point, altitude) or "duel"}, and "hunt": a slot to go
## after first.
var job: Dictionary = {}
var home := Vector3.ZERO

var memory: RefCounted
var read: RefCounted
var decision: RefCounted
var maneuvers: RefCounted
var hands: RefCounted
## Its thumb on the missile, flare and chaff buttons.
var weapons: RefCounted = Weapons.new()
var rng := RandomNumberGenerator.new()

var goal: int = 0
var target: int = -1
var threat: int = -1
var join: int = -1
var bait_to: int = -1
var lead_target: int = -1
var committed_until: int = -1
var defend_until: int = -1
var bracket_target: int = -1
var bracket_side: int = 0
var bracket_axis := Vector3.FORWARD
var bracket_until: int = -1
var morale: float = 1.0
var parts_hit_seen: int = 0
var mourned: Dictionary = {}
var help_called: int = -1000000
var threat_called: int = -1000000
var enemies: Array = []

## Radio calls the pilot says this tick.
var calls: Array = []
## What the pilot was doing, each time it changed: [tick, goal, move,
## target, threat].
var log: Array = []
var now_tick: int = 0
var own_position := Vector3.ZERO
var own_velocity := Vector3.ZERO

var _pictures: Array = []
var _next_decision: int = 0
var _burst: int = 0
var _rest: int = 0
var _wander := Vector2.ZERO
var _wander_keep: float = 1.0
var _wander_kick: float = 0.0
var _recovering: bool = false
var _corner_seen: float = 210.0
## Set with each read of the ground: the climb that gets the jet above all
## the ground within a turn's reach, by its floor.
var _floor_climb: float = -PI * 0.5
var _recover_until: int = 0
var _escape_until: int = 0
var _needs := PackedFloat32Array()
var _needs_tick: int = -1
var _needs_origin := Vector3.ZERO
## The pilot's read of its energy: its speed half a second ago, and the G it
## will pull below corner speed, worked out from the speed trend.
var _speed_then := PackedFloat32Array()
var _energy_g: float = 9.0
var _recover_bank: float = 0.0
var _logged := PackedInt32Array([-1, -1, -1, -1])


## A brain of `with_skill` (Skill) for the jet in `slot` on `my_team`.
## `setup`: "flight" (slots, lead first), "job", "home", "callsigns"
## (slot -> name) and "seed".
func _init(with_skill: RefCounted, slot: int, my_team: int, setup: Dictionary = {}) -> void:
	skill = with_skill
	index = slot
	team = my_team
	flight = PackedInt32Array(setup.get("flight", [slot]))
	job = setup.get("job", {"kind": "patrol"})
	home = setup.get("home", Vector3(0.0, 1500.0, 0.0))
	callsigns = setup.get("callsigns", {})
	callsign = callsign_of(slot)
	lines = setup.get("lines", {})
	var seed_value: int = int(setup.get("seed", 1)) * 7919 + slot * 104729
	rng.seed = seed_value
	memory = Memory.new(skill.memory_ticks, skill.predicts_acceleration)
	read = FightRead.new()
	decision = Decision.new()
	maneuvers = Maneuvers.new(seed_value ^ 0x5151)
	hands = Hands.new(skill.stick_lag_s, skill.tremor, seed_value ^ 0x7777)
	_next_decision = slot % skill.decision_ticks
	var sigma: float = skill.aim_floor_mrad * 0.001 * WANDER_MARGIN / sqrt(2.0)
	_wander_keep = 1.0 - SimConstants.DT / WANDER_S
	_wander_kick = sigma * sqrt(1.0 - _wander_keep * _wander_keep)


## This tick's controls, from this tick's picture.
func fly(picture: RefCounted) -> RefCounted:
	calls = []
	var now: int = picture.tick
	_pictures.append(picture)
	while _pictures.size() > skill.reaction_ticks + 1:
		_pictures.pop_front()
	var seen: RefCounted = _pictures[0]
	var own: RefCounted = picture.own
	var inputs: RefCounted = hands.inputs
	if own.killed or own.crashed:
		inputs.clear()
		return inputs
	own_position = own.position
	own_velocity = own.velocity
	memory.take_in(seen, now)
	_hear(seen, now)
	maneuvers.tick()
	if now >= _next_decision:
		_next_decision = now + skill.decision_ticks
		decision.decide(self, own, seen, now)
	_wander = _wander * _wander_keep + Vector2(rng.randfn(0.0, 1.0), rng.randfn(0.0, 1.0)) * _wander_kick
	maneuvers.corner = corner_speed(own) if skill.knows("energy_fighting") else -1.0
	var cmd: RefCounted = _command(own, seen, now)
	# The pilot's hands and eyes put the nose where it means to only as
	# closely as it can: its own aiming error rides on every line it flies
	# (the sight's line already carries it).
	if cmd.use_aim and maneuvers.move != Maneuvers.Move.GUN_TRACK:
		cmd.aim = _wandered(cmd.aim.normalized())
	now_tick = now
	_mind_energy(own, cmd)
	_mind_corner(own, cmd)
	_avoid_collision(own, cmd, now)
	cmd = _keep_clear_of_ground(own, cmd, now)
	if not _recovering:
		cmd.throttle = minf(cmd.throttle, weapons.throttle_cap(own, now))
	inputs = hands.fly(own, cmd)
	inputs.buttons = BUTTON_FIRE_GUN if _trigger(own, seen, now) else 0
	inputs.buttons |= weapons.buttons(self, own, seen, now)
	var doing := PackedInt32Array([goal, maneuvers.move, target, threat])
	if doing != _logged:
		_logged = doing
		log.append([now, goal, maneuvers.move, target, threat])
	return inputs


# --- The radio ---

func _hear(seen: RefCounted, now: int) -> void:
	for call in seen.calls:
		match call.kind:
			RadioCall.Kind.BRACKET:
				if call.to_id == index and skill.teamwork != "sticks_near_lead":
					bracket_target = call.subject
					bracket_side = call.side
					bracket_axis = call.axis
					bracket_until = now + 45 * SimConstants.TICK_RATE
					target = call.subject
					say(RadioCall.Kind.ACK, call.from_id, call.subject, now, "%s, %s." % [callsign, "right side" if call.side > 0 else "left side"])
			RadioCall.Kind.ENGAGED:
				if flight.size() > 0 and call.from_id == flight[0]:
					lead_target = call.subject


## A call said now; the radio delivers it once it's been said.
func say(kind: int, to_id: int, subject: int, now: int, text: String) -> RefCounted:
	# A pilot with words of its own for this call says those instead.
	var own_words: String = String(lines.get(String(RadioCall.Kind.keys()[kind]).to_lower(), ""))
	if own_words != "":
		text = own_words.replace("{me}", callsign).replace("{to}", callsign_of(to_id) if to_id >= 0 else "")
	var call: RefCounted = RadioCall.new()
	call.kind = kind
	call.from_id = index
	call.team = team
	call.to_id = to_id
	call.subject = subject
	call.tick = now
	call.text = text
	calls.append(call)
	return call


func callsign_of(slot: int) -> String:
	return String(callsigns.get(slot, "Pilot %d" % (slot + 1)))


# --- The flight ---

## Whether this pilot leads its flight: the first member not seen to die.
func is_lead() -> bool:
	for slot in flight:
		if slot == index:
			return true
		var b: Variant = memory.beliefs.get(slot)
		if b == null or not b.dead:
			return false
	return true


## The flight lead, if it isn't this pilot and it's known and alive.
func lead_belief(now: int) -> Variant:
	for slot in flight:
		if slot == index:
			return null
		var b: Variant = memory.beliefs.get(slot)
		if b != null and not b.dead:
			return b
	return null


func nearest_friend_belief(now: int) -> Variant:
	var near: Variant = null
	var best: float = INF
	for b in memory.beliefs.values():
		if b.team == team and b.kind == Contact.Kind.JET and b.id != index and not b.dead:
			var d: float = memory.where(b, now).length_squared()
			if d < best:
				best = d
				near = b
	return near


# --- Flying the move ---

func _command(own: RefCounted, seen: RefCounted, now: int) -> RefCounted:
	var comfort: float = minf(skill.comfort_g, own.g_max)
	if own.strain > 0.6:
		comfort = minf(comfort, 7.0)
	var t: Variant = memory.beliefs.get(target)
	var th: Variant = memory.beliefs.get(threat)
	match maneuvers.move:
		Maneuvers.Move.PURSUIT_LEAD, Maneuvers.Move.PURSUIT_PURE, Maneuvers.Move.PURSUIT_LAG:
			if t != null:
				var g_chase: float = comfort
				if maneuvers.move == Maneuvers.Move.PURSUIT_LAG and skill.knows("energy_fighting"):
					g_chase = minf(comfort, maxf(own.g_available * 0.7, 3.0))
				return maneuvers.pursuit(own, memory.where(t, now), memory.moving(t, now), _turning(t), maneuvers.move, g_chase)
		Maneuvers.Move.GUN_TRACK:
			if t != null:
				var r: float = own.position.distance_to(memory.where(t, now))
				var closure: float = -(memory.moving(t, now) - own.velocity).dot((memory.where(t, now) - own.position).normalized())
				if seen.hud_target == target and seen.hud_tick >= 0:
					var aimed: Array = _sight_aim(seen, now)
					return maneuvers.gun_track(own, aimed[0], aimed[1], r, closure, own.g_max, memory.moving(t, now).length())
				return maneuvers.pursuit(own, memory.where(t, now), memory.moving(t, now), _turning(t), Maneuvers.Move.PURSUIT_LEAD, own.g_max)
		Maneuvers.Move.HIGH_YO_YO:
			if t != null:
				return maneuvers.high_yo_yo(own, memory.where(t, now), memory.moving(t, now), comfort)
		Maneuvers.Move.LOW_YO_YO:
			if t != null:
				return maneuvers.low_yo_yo(own, memory.where(t, now), memory.moving(t, now), _turning(t), comfort)
		Maneuvers.Move.BREAK:
			if th != null:
				# Far out, an energy fighter turns hard without bleeding all its
				# speed; close in, it pulls everything.
				var g_break: float = own.g_max
				if skill.knows("energy_fighting") and own.position.distance_to(memory.where(th, now)) > 2500.0:
					g_break = maxf(own.g_available * 0.75, 3.0)
				return maneuvers.break_turn(own, memory.where(th, now), g_break)
		Maneuvers.Move.JINK:
			if th != null:
				return maneuvers.jink(own, memory.where(th, now), own.g_max)
		Maneuvers.Move.SCISSORS:
			if th != null:
				return maneuvers.scissors(own, memory.where(th, now), own.g_max)
		Maneuvers.Move.EXTEND:
			var away: Variant = th if th != null else t
			if away != null:
				var low: float = skill.floor_agl_m if not skill.knows("terrain_masking") else skill.floor_agl_m * 0.5
				return maneuvers.extend(own, memory.where(away, now), low)
			return maneuvers.climb(own)
		Maneuvers.Move.CLIMB:
			return maneuvers.climb(own)
		Maneuvers.Move.NOTCH:
			if th != null:
				return maneuvers.notch(own, memory.where(th, now), skill.floor_agl_m)
		Maneuvers.Move.CRANK:
			if t != null:
				return maneuvers.crank(own, memory.where(t, now))
		Maneuvers.Move.SEARCH:
			if t != null:
				# Back to where it was lost; good pilots climb for a look down
				# on anything hiding low.
				var last: Vector3 = t.position + t.velocity * 3.0
				var height: float = last.y + (1200.0 if skill.knows("yo_yos") else 300.0)
				return maneuvers.fly_to(own, last, height, 240.0)
		Maneuvers.Move.FORMATION:
			var lead: Variant = memory.beliefs.get(join)
			if lead != null and not lead.dead:
				var slot := Vector3(250.0, 0.0, 150.0) if skill.level == 0 else Vector3(400.0, 100.0, 300.0)
				if index % 2 == 0:
					slot.x = -slot.x
				return maneuvers.formation(own, memory.where(lead, now), memory.moving(lead, now), slot)
		Maneuvers.Move.BRACKET:
			if t != null:
				var at: Vector3 = memory.where(t, now)
				return maneuvers.fly_to(own, Decision.bracket_point(at, bracket_axis, bracket_side), at.y + 300.0, 280.0)
		Maneuvers.Move.RTB:
			return maneuvers.fly_to(own, home, home.y, 220.0)
		Maneuvers.Move.FLY_TO:
			var friend: Variant = memory.beliefs.get(bait_to)
			if goal == Decision.Goal.DEFEND and friend != null:
				return maneuvers.fly_to(own, memory.where(friend, now), memory.where(friend, now).y, 300.0)
			var point: Vector3 = job.get("point", home)
			return maneuvers.fly_to(own, point, float(job.get("altitude", point.y)), 240.0)
	var centre: Vector3 = job.get("centre", home)
	return maneuvers.patrol(own, centre, float(job.get("radius", 3000.0)), float(job.get("altitude", centre.y)))


## Never fly into another jet: if a jet it believes in will pass within a
## wingspan or two in the next second and a half, the pilot pulls away from
## where it will be, whatever the maneuver wanted. Every pilot does this.
func _avoid_collision(own: RefCounted, cmd: RefCounted, now: int) -> void:
	if not cmd.use_aim:
		return
	var path: Vector3 = own.velocity.normalized() if own.velocity.length() > 1.0 else own.orientation * Vector3.FORWARD
	for b in memory.beliefs.values():
		if b.kind != Contact.Kind.JET or b.dead or b.id == index:
			continue
		var rel: Vector3 = memory.where(b, now) - own.position
		if rel.length() > 600.0:
			continue
		var v_rel: Vector3 = memory.moving(b, now) - own.velocity
		var closing: float = v_rel.length_squared()
		if closing < 1.0:
			continue
		var t_near: float = -rel.dot(v_rel) / closing
		if t_near <= 0.0 or t_near > COLLISION_LOOK_S:
			continue
		var miss: Vector3 = rel + v_rel * t_near
		if miss.length() > COLLISION_MISS_M:
			continue
		var away: Vector3 = -miss
		away -= path * away.dot(path)
		if away.length() < 1.0:
			away = own.orientation * Vector3.UP
		cmd.aim = (path + away.normalized() * 0.7).normalized()
		cmd.aim_turn = Vector3.ZERO
		cmd.precise = false
		cmd.g_max = maxf(cmd.g_max, minf(own.g_max, 6.0))
		return


## An energy fighter minds its speed: slow, it pulls no more than the jet
## can hold and won't point the nose up into a stall, unless it's taking a
## shot or saving itself. Rookies don't.
func _mind_energy(own: RefCounted, cmd: RefCounted) -> void:
	_read_energy(own)
	if not skill.knows("energy_fighting") or not cmd.use_aim:
		return
	if goal == Decision.Goal.DEFEND or maneuvers.move == Maneuvers.Move.GUN_TRACK:
		return
	var speed: float = own.velocity.length()
	var corner: float = corner_speed(own)
	if speed >= corner * 0.97:
		return
	# Pulling lead for a shot close in is what the energy was kept for.
	if maneuvers.move == Maneuvers.Move.PURSUIT_LEAD:
		for e in enemies:
			if e.id == target and not e.dead and e.range < 1500.0:
				return
	# Under corner speed every G pulled costs more speed: hold the G the jet
	# can sustain, read off the speed trend, and let the speed come back.
	cmd.g_max = minf(cmd.g_max, _energy_g)
	var steepest: float = clampf((speed - 90.0) / 150.0, 0.0, 0.6)
	var aim: Vector3 = cmd.aim.normalized()
	if asin(clampf(aim.y, -1.0, 1.0)) > steepest:
		var flat := Vector3(aim.x, 0.0, aim.z)
		if flat.length() > 1e-3:
			flat = flat.normalized()
			cmd.aim = (flat * cos(steepest) + Vector3.UP * sin(steepest)).normalized()
			cmd.aim_turn = Vector3.ZERO
	cmd.throttle = 1.0


## The speed trend, as the airspeed tape shows it, sets the G the pilot will
## pull under corner speed: losing speed, less; gaining, more, up to a little
## over what it pulls now. Gravity's share of the trend is the pilot's to
## see too, from the climb or dive it's in.
func _read_energy(own: RefCounted) -> void:
	var speed: float = own.velocity.length()
	_speed_then.append(speed)
	var half: int = SimConstants.TICK_RATE / 2
	if _speed_then.size() <= half:
		return
	var then: float = _speed_then[0]
	_speed_then.remove_at(0)
	var climb: float = own.velocity.y / maxf(speed, 1.0)
	var excess: float = (speed - then) / 0.5 + SimConstants.GRAVITY * climb
	_energy_g = clampf(_energy_g + 0.3 * SimConstants.DT * (excess - 1.0), 2.0, minf(own.g_max, own.g + 1.5))


## The speed where the wing first gives all the G the jet allows: read off
## the G-available cue, as a pilot knows its jet's corner speed.
func corner_speed(own: RefCounted) -> float:
	var speed: float = maxf(own.velocity.length(), 1.0)
	if own.g_available >= own.g_max - 0.01:
		return minf(speed, _corner_seen)
	_corner_seen = speed * sqrt(own.g_max / maxf(own.g_available, 0.1))
	return _corner_seen


## In a turning fight, speed over corner speed only widens the turn: an
## energy fighter throttles back to corner. Rookies don't.
func _mind_corner(own: RefCounted, cmd: RefCounted) -> void:
	if not skill.knows("energy_fighting"):
		return
	if goal != Decision.Goal.ATTACK and goal != Decision.Goal.DEFEND:
		return
	var m: int = maneuvers.move
	if m == Maneuvers.Move.EXTEND or m == Maneuvers.Move.CLIMB or m == Maneuvers.Move.BRACKET:
		return
	var near: bool = false
	for e in enemies:
		if e.dead or e.range >= 3000.0:
			continue
		# A target running away near straight isn't a turning fight: speed
		# is how the pilot runs it down.
		if e.id == target and own.g < 3.0 and absf(e.turn_rate) < 0.1 \
				and e.closure < clampf((e.range - 500.0) * 0.15, -20.0, 100.0) - 10.0:
			continue
		near = true
		break
	if near and own.velocity.length() > corner_speed(own) * 1.15:
		cmd.throttle = minf(cmd.throttle, 0.15)


func _turning(b: RefCounted) -> Vector3:
	return b.acceleration if skill.predicts_acceleration else Vector3.ZERO


## Where the pilot points the gun: the pipper's line as it last saw the
## sight solve it, carried forward at the rate the sight line to the target
## swings (rookies judge that short), off by the pilot's own aiming error.
## The line to follow turns at that same rate.
func _sight_aim(seen: RefCounted, now: int) -> Array:
	var turn := Vector3.ZERO
	var t: Variant = memory.beliefs.get(seen.hud_target)
	if seen.hud_rate_ok:
		turn = seen.hud_rate * skill.lead_judgement
	elif t != null:
		var rel: Vector3 = memory.where(t, now) - own_position
		var r2: float = maxf(rel.length_squared(), 1.0)
		turn = rel.cross(memory.moving(t, now) - own_velocity) / r2 * skill.lead_judgement
	var aim: Vector3 = seen.hud_aim
	if turn.length() > 1e-6:
		var ahead: float = minf((now - seen.hud_tick) * SimConstants.DT, 0.8)
		aim = aim.rotated(turn.normalized(), turn.length() * ahead)
	return [_wandered(aim), turn]


func _wandered(aim: Vector3) -> Vector3:
	var side: Vector3 = aim.cross(Vector3.UP)
	if side.length() < 1e-3:
		side = aim.cross(Vector3.RIGHT)
	side = side.normalized()
	var up: Vector3 = side.cross(aim).normalized()
	return (aim + side * _wander.x + up * _wander.y).normalized()


# --- The gun ---

func _trigger(own: RefCounted, seen: RefCounted, now: int) -> bool:
	if _rest > 0:
		_rest -= 1
		_burst = 0
		return false
	var firing: bool = _should_fire(own, seen, now)
	if firing:
		_burst += 1
		if _burst >= skill.burst_ticks:
			_rest = rng.randi_range(36, 90)
			_burst = 0
	else:
		_burst = 0
	return firing


## Fire when the pipper looks to be on an enemy, near enough. A rookie goes
## by what it last saw on the HUD, a reaction time ago, and fires early; a
## better pilot fires where it expects the pipper to be now, carried forward
## from what it saw. Either way it sees through its own aiming error.
func _should_fire(own: RefCounted, seen: RefCounted, now: int) -> bool:
	if not own.has_gun or goal == Decision.Goal.RTB or seen.hud_target < 0 or seen.hud_tick < 0:
		return false
	var b: Variant = memory.beliefs.get(seen.hud_target)
	if b == null or b.dead or b.team == team or b.team < 0:
		return false
	if seen.hud_range > skill.fire_range_m or seen.tick - seen.hud_tick > 30:
		return false
	var tolerance: float = skill.fire_error_mrad * 0.001
	var gun_then: Vector3 = seen.own.orientation * Vector3.FORWARD
	if skill.predicts_acceleration:
		var expected: Array = _sight_aim(seen, now)
		if (own.orientation * Vector3.FORWARD).angle_to(expected[0]) > tolerance:
			return false
	elif gun_then.angle_to(_wandered(seen.hud_aim)) > tolerance:
		return false
	# Never with a friend in the way.
	for f in memory.beliefs.values():
		if f.team == team and f.kind == Contact.Kind.JET and f.id != index and not f.dead and f.in_sight:
			var to: Vector3 = f.position - seen.own.position
			if to.length() < seen.hud_range + 400.0 and gun_then.angle_to(to) < deg_to_rad(6.0):
				return false
	return true


# --- The ground ---

## Every maneuver is flown clear of the ground. The pilot never lets the
## path ahead take it under its floor over the ground it can see, turning
## away from what it can't out-climb; and when a pull-out begun a reaction
## time from now would no longer clear the ground, it pulls out now, the
## way that clears it best.
func _keep_clear_of_ground(own: RefCounted, cmd: RefCounted, now: int) -> RefCounted:
	if _recovering:
		if now >= _recover_until and own.velocity.y >= 0.0 and not _ground_ahead(own, skill.reaction_s, 0.0):
			_recovering = false
		else:
			return _recovery(own, now)
	if (now + index) % GROUND_CHECK_TICKS == 0 and _ground_ahead(own, skill.reaction_s, 0.0):
		_recovering = true
		_recover_until = now + SimConstants.TICK_RATE
		_recover_bank = _best_escape(own)
		return _recovery(own, now)
	if cmd.use_aim:
		_shape_for_ground(own, cmd)
		_escape_low_and_slow(own, cmd, now)
	return cmd


## Slow and low with ground around higher than its floor, a jet can neither
## climb over what's ahead nor turn tightly away from it: the pilot stops
## fighting, unloads toward the lowest ground in sight at full power, and
## only fights on with its speed back or the high ground behind it. Every
## pilot does this.
func _escape_low_and_slow(own: RefCounted, cmd: RefCounted, now: int) -> void:
	var speed: float = own.velocity.length()
	var trapped: bool = own.agl < skill.floor_agl_m * 2.5 and speed < LOW_SLOW_SPEED and _floor_climb > 0.0
	if trapped:
		_escape_until = now + ESCAPE_HOLD_TICKS
	if now >= _escape_until or own.ground.is_empty():
		return
	if speed > LOW_SLOW_SPEED + 30.0 and _floor_climb < 0.0:
		_escape_until = now
		return
	var needs: PackedFloat32Array = _climbs_needed(own)
	var lowest: int = Instruments.PROBE_AHEAD
	for k in needs.size():
		if needs[k] < needs[lowest] - 0.02:
			lowest = k
	var h: float = own.ground_heading + Instruments.PROBE_HEADINGS[lowest]
	var path: float = clampf(needs[lowest], 0.0, maxf(_sustained_climb(own), 0.03))
	cmd.aim = (Vector3(sin(h), 0.0, -cos(h)) * cos(path) + Vector3.UP * sin(path)).normalized()
	cmd.aim_turn = Vector3.ZERO
	cmd.precise = false
	cmd.g_max = minf(cmd.g_max, maxf(own.g_available * 0.8, 2.0))
	cmd.throttle = 1.0


## The pull-out: rolled to the bank that clears the ground best (wings level
## unless a turn clears more), the most G the wing gives up into a safe
## climb, and that climb held, at full power.
func _recovery(own: RefCounted, now: int) -> RefCounted:
	if (now + index) % 60 == 0:
		_recover_bank = _best_escape(own)
	var cmd: RefCounted = maneuvers.recover(own)
	cmd.bank = _recover_bank
	var path: float = asin(clampf(own.velocity.y / maxf(own.velocity.length(), 1.0), -1.0, 1.0))
	if path < recovery_climb(own):
		cmd.g = own.g_available
	else:
		cmd.g = cos(path) / maxf(cos(_recover_bank), 0.2)
	return cmd


## The climb a pull-out pulls up into: steeper the more speed there is.
static func recovery_climb(own: RefCounted) -> float:
	return clampf(_sustained_climb(own) + 0.15, 0.25, 0.7)


func _best_escape(own: RefCounted) -> float:
	var best: float = 0.0
	var clearest: float = _clearance(own, 0.0, 0.0)
	for bank in [-1.4, -0.8, 0.8, 1.4]:
		var c: float = _clearance(own, 0.0, bank)
		if c > clearest + 30.0:
			clearest = c
			best = bank
	return best


## How fast the jet can still climb, as a path angle: steeply when fast,
## hardly at all near the bottom of its speed.
static func _sustained_climb(own: RefCounted) -> float:
	return clampf((own.velocity.length() - 110.0) / 350.0, 0.0, 0.45)


## Keeps the aim over the floor: the path climbs to clear the ground seen
## ahead where the jet can manage it, and turns toward lower ground where it
## can't. Low and slow, the pilot keeps the nose up no more than level and
## lets the speed build.
func _shape_for_ground(own: RefCounted, cmd: RefCounted) -> void:
	var aim: Vector3 = cmd.aim.normalized()
	var flat := Vector3(aim.x, 0.0, aim.z)
	if flat.length() < 1e-3:
		flat = Vector3(own.velocity.x, 0.0, own.velocity.z)
	if flat.length() < 1e-3:
		return
	flat = flat.normalized()
	var turn_to: float = wrapf(atan2(flat.x, -flat.z) - own.ground_heading, -PI, PI)
	var needs: PackedFloat32Array = _climbs_needed(own)
	var can: float = _sustained_climb(own)
	# The turn to the aim sweeps every heading between: the ground under all
	# of them counts.
	var steps: int = int(round(turn_to / Instruments.PROBE_STEP))
	var sector: int = posmod(Instruments.PROBE_AHEAD + steps, needs.size())
	var along: float = -PI * 0.5
	for k in absi(steps) + 1:
		along = maxf(along, needs[posmod(Instruments.PROBE_AHEAD + signi(steps) * k, needs.size())])
	var wanted: float = maxf(along, _floor_climb)
	var changed: bool = false
	if wanted > can or (_floor_climb > 0.0 and along > _floor_climb):
		# Too steep to climb out over, or below the ground around and heading
		# for the high part: turn for the lowest ground in reach.
		var easiest: int = sector
		for k in needs.size():
			if needs[k] < needs[easiest] - 0.02:
				easiest = k
		if easiest != sector and needs[easiest] < along:
			var h: float = own.ground_heading + Instruments.PROBE_HEADINGS[easiest]
			flat = Vector3(sin(h), 0.0, -cos(h))
			wanted = maxf(needs[easiest], _floor_climb)
			changed = true
		wanted = minf(wanted, can)
	var path: float = asin(clampf(aim.y, -1.0, 1.0))
	if path < wanted:
		path = wanted
		changed = true
	if own.agl < skill.floor_agl_m * 3.0 and own.velocity.length() < 150.0 and path > maxf(wanted, 0.05):
		path = maxf(wanted, 0.05)
		changed = true
	if changed:
		cmd.aim = (flat * cos(path) + Vector3.UP * sin(path)).normalized()
		cmd.aim_turn = Vector3.ZERO


## The probe sector (Instruments.PROBE_HEADINGS) nearest a compass heading.
static func _sector_of(own: RefCounted, heading: float) -> int:
	var off: float = wrapf(heading - own.ground_heading, -PI, PI)
	return posmod(int(round(off / Instruments.PROBE_STEP)) + Instruments.PROBE_AHEAD, Instruments.PROBE_HEADINGS.size())


## For each probe heading, the path angle that keeps the floor over the
## ground the pilot can see along it, within the next several seconds. The
## pilot works it out afresh a few times a second, as the map shows it.
func _climbs_needed(own: RefCounted) -> PackedFloat32Array:
	if own.tick - _needs_tick < NEEDS_TICKS and _needs_tick >= 0 and own.ground_origin == _needs_origin:
		return _needs
	_needs = _work_out_climbs(own)
	_needs_tick = own.tick
	_needs_origin = own.ground_origin
	return _needs


func _work_out_climbs(own: RefCounted) -> PackedFloat32Array:
	var speed: float = maxf(own.velocity.length(), 80.0)
	var reach: float = maxf(1500.0, speed * 8.0)
	var here: float = own.position.y - own.agl
	var floor_agl: float = skill.floor_agl_m
	var per: int = Instruments.PROBE_DISTANCES.size()
	var moved: float = Vector2(own.position.x - own.ground_origin.x, own.position.z - own.ground_origin.z).length()
	# A dive is only as steep as a pull-out at the G the wing gives can
	# still come out of above the floor.
	var radius: float = speed * speed / (SimConstants.GRAVITY * maxf(own.g_available * 0.8 - 1.0, 0.5))
	var out := PackedFloat32Array()
	for sector in Instruments.PROBE_HEADINGS.size():
		var need: float = -PI * 0.5
		if own.agl < floor_agl:
			need = clampf((floor_agl - own.agl) / maxf(speed * 3.0, 1.0), 0.05, 0.35)
		var highest: float = here
		for k in per:
			if sector * per + k >= own.ground.size():
				break
			var d: float = Instruments.PROBE_DISTANCES[k] - moved
			var h: float = own.ground[sector * per + k]
			if is_nan(h):
				h = here + 400.0
			if d < radius * 1.5:
				highest = maxf(highest, h)
			if d > reach or d < 100.0:
				continue
			need = maxf(need, atan((h + floor_agl - own.position.y) / d))
		var room: float = own.position.y - highest - floor_agl - GROUND_CLEARANCE
		need = maxf(need, -acos(clampf(1.0 - room / radius, -1.0, 1.0)))
		out.append(need)
	# Fast and low near high ground, a turn can carry the jet into what's
	# beside it: the pilot stays above everything within a turn's reach all
	# round, by its floor, and climbs to get there.
	var turn_radius: float = speed * speed / (SimConstants.GRAVITY * sqrt(maxf(own.g_available * own.g_available - 1.0, 0.5)))
	var around: float = clampf(2.0 * turn_radius + speed * 3.0, 1500.0, 4000.0)
	var tallest: float = here
	for k in own.ground.size():
		if Instruments.PROBE_DISTANCES[k % per] - moved <= around:
			tallest = maxf(tallest, own.ground[k])
	var short: float = tallest + floor_agl - own.position.y
	_floor_climb = atan(short / maxf(around, 1.0)) if short > 0.0 else -PI * 0.5
	return out


## Whether flying on as now for `delay` s and then pulling out (rolled to
## `bank`, at the G the wing gives) would take the jet under its safe
## clearance over the ground it can see.
func _ground_ahead(own: RefCounted, delay: float, bank: float) -> bool:
	return _clearance(own, delay, bank, true) < GROUND_CLEARANCE


## The least clearance over the ground seen ahead on such a pull-out, m.
## `quick`: stop as soon as it's clear that it's safe.
func _clearance(own: RefCounted, delay: float, bank: float, quick: bool = false) -> float:
	var speed: float = maxf(own.velocity.length(), 1.0)
	var start_speed: float = speed
	var here: float = own.position.y - own.agl
	var g: float = SimConstants.GRAVITY
	var pull: float = maxf(own.g_available * 0.85, 1.05)
	var roll_s: float = _roll_time(own, wrapf(bank - Hands.bank_of(own.orientation), -PI, PI))
	if quick:
		# A quick bound first: the most height the pull-out could lose,
		# against the clearance over the highest ground in sight ahead.
		var sink: float = maxf(-own.velocity.y, 0.0)
		var dive: float = asin(clampf(-own.velocity.y / speed, -1.0, 1.0))
		var arc: float = speed * speed / (g * maxf(pull - 1.0, 0.3)) * (1.0 - cos(maxf(dive, 0.0)))
		var before_pull: float = delay + roll_s + PULL_ONSET_S * 0.5
		var lose: float = (sink + g * before_pull) * before_pull + arc
		var highest: float = here
		for h in own.ground:
			highest = maxf(highest, here + 400.0 if is_nan(h) else h)
		if own.position.y - highest > lose + GROUND_CLEARANCE * 2.0 + 150.0:
			return INF
	var dt: float = 0.1
	var p: Vector3 = own.position
	var v: Vector3 = own.velocity
	var lift_dir: Vector3 = own.orientation * Vector3.UP
	var climb_to: float = recovery_climb(own)
	var least: float = INF
	var t: float = 0.0
	while t < 7.0:
		var g_load: float
		var up: Vector3
		var level: Vector3 = _level_up(v)
		var path: Vector3 = v.normalized()
		var banked: Vector3 = level.rotated(path, bank)
		if t < delay:
			g_load = own.g
			up = lift_dir
		elif t < delay + roll_s:
			g_load = 1.0
			var s: float = (t - delay) / maxf(roll_s, 1e-3)
			up = lift_dir.slerp(banked, s) if lift_dir.dot(banked) > -0.999 else banked
		else:
			g_load = lerpf(1.0, pull, clampf((t - delay - roll_s) / PULL_ONSET_S, 0.0, 1.0))
			up = banked
			# A pull-out pulls up into a safe climb and holds it: it doesn't
			# loop.
			if path.y >= sin(climb_to):
				g_load = minf(g_load, cos(asin(clampf(path.y, -1.0, 1.0))) / maxf(cos(bank), 0.2))
		g_load = minf(g_load, own.g_available * 0.85 * (speed * speed) / maxf(start_speed * start_speed, 1.0))
		var accel: Vector3 = up * (g_load * g) - Vector3.UP * g
		accel -= path * accel.dot(path)
		# Speed bleeds in a hard pull and a climb.
		speed = maxf(speed + (EXCESS_ACCEL - PULL_BLEED * (g_load * g_load - 1.0) - g * path.y) * dt, 40.0)
		v = (v + accel * dt).normalized() * speed
		p += v * dt
		t += dt
		var clear: float = p.y - _ground_at(own, p, here)
		least = minf(least, clear)
		if quick and least < GROUND_CLEARANCE:
			return least
		# Climbing well clear, it's safe, once the pull-out has been flown far
		# enough ahead to have met any wall standing in its way.
		if t > delay + roll_s + CLEARANCE_LOOK_S and v.y > 0.1 * speed and clear > GROUND_CLEARANCE * 3.0:
			break
	return least


## How long the hands take to roll the jet through `error` (rad; positive
## rolls right) to within a few degrees, for a pull-out at `pull_g` once
## rolled: the pilot runs the roll through in its head the way its hands and
## the jet fly it. The stick follows the hands' lag; the fly-by-wire turns
## stick into roll rate, but a roll going the other way has to be stopped
## first, at the angle of attack the jet has (and if that carries it past
## upside down, the hands take the roll on round instead); a long roll is
## flown with the wing unloaded, so the angle of attack falls and the roll
## builds faster, up to the rate the ailerons can hold at this speed; nearly
## there, the hands ease it in as the pull comes on. Slow and at a high angle
## of attack, all of this takes far longer than the fly-by-wire's roll rate
## suggests.
func _roll_time(own: RefCounted, error: float, pull_g: float = -1.0) -> float:
	if pull_g < 0.0:
		pull_g = own.g_available
	var gain: float = 3.0
	var dt: float = 0.05
	var settle: float = deg_to_rad(8.0)
	var full: float = maxf(own.roll_rate_max, 0.1)
	var rate: float = maxf(own.roll_rate_available, 0.3)
	var alpha: float = absf(own.alpha)
	var alpha_1g: float = alpha / own.g if own.g > 0.8 else alpha
	var alpha_pull: float = alpha_1g * clampf(pull_g, 1.0, maxf(own.g_available, 1.0))
	var follow: float = 1.0 - exp(-dt / maxf(skill.stick_lag_s, 0.01))
	var stick: float = hands.stick_roll()
	var p: float = -own.angular_velocity.z
	var e: float = error
	var t: float = 0.0
	while t < ROLL_LOOK_S and absf(e) > settle:
		stick += (clampf(gain * e / full, -1.0, 1.0) - stick) * follow
		var most: float = minf(rate * _roll_share(alpha), own.roll_cap_tan / maxf(tan(clampf(alpha, 0.0, 1.2)), 0.02))
		var want: float = clampf(stick * full, -most, most)
		var accel: float = _roll_accel(own, alpha)
		# The fly-by-wire stops a roll four times as fast as it starts one.
		if absf(want) < absf(p) and want * p >= 0.0:
			accel *= 4.0
		p = move_toward(p, want, accel * dt)
		var alpha_wanted: float = alpha_1g if absf(e) > Hands.ROLL_UNLOAD else alpha_pull
		alpha += (alpha_wanted - alpha) * dt / ALPHA_SETTLE_S
		e = wrapf(e - p * dt, -PI, PI)
		t += dt
	return t + ROLL_MARGIN_S


## The share of the ailerons' roll rate the jet still gets at angle of
## attack `alpha`: all of it up to 10°, falling to 60% at 25°.
static func _roll_share(alpha: float) -> float:
	return clampf(1.0 - 0.4 * (alpha - ROLL_SHARE_FROM) / (ROLL_SHARE_TO - ROLL_SHARE_FROM), 0.5, 1.0)


## How fast a roll builds or stops at angle of attack `alpha`.
static func _roll_accel(own: RefCounted, alpha: float) -> float:
	return maxf(minf(own.roll_accel_max, own.roll_build / maxf(tan(clampf(alpha, 0.0, 1.2)), 0.02)), 0.05)


## Straight up from a flight path, square to it.
static func _level_up(v: Vector3) -> Vector3:
	var path: Vector3 = v.normalized()
	var up: Vector3 = Vector3.UP - path * path.y
	return up.normalized() if up.length() > 1e-3 else Vector3.BACK


## The ground under a point, off the moving map.
func _ground_at(own: RefCounted, p: Vector3, here: float) -> float:
	if own.map == null:
		return here
	return own.map.ground(p.x, p.z)
