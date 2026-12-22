## A unit's hope (the True Star's Breaking). Troops break on hope, not on
## losses, and hope comes from what a crew can see and hear: everything it
## goes on here comes through its crews' sights (sight.gd), their eyes and
## their ears, and from its own members, which it knows without looking.
##
## Hope drops when the crews see more enemies than friends, when fire keeps
## landing on them that they can't answer, when one of their own goes up or
## the losses come fast, and when the enemy keeps coming whatever they throw
## back. It rises when they see their own jets hitting the enemy in front of
## them, when friends arrive, or when they see the other side break: each
## enemy vehicle they see running from them lifts it, once (Kish, December
## 2026), so a unit that sees its enemy break holds on through the last
## losses its shells still bring. Nothing else moves it, and it never comes
## back on its own. The unit breaks when its hope is gone, and whatever its
## hope once it has lost its share of its strength, drawn for each unit
## between the True Star's 30 and 40 percent. Broken, it stays broken.
##
## Fire it can answer is fire from a shooter one of its crews sees, within
## reach of one of its guns that could hurt it: shells hurt vehicles, gun
## rounds hurt jets. Its numbers are in res://data/ground/hope.json.
##
## An enemy moving away is running from it only once it has stopped
## fighting: one its crews saw fire on it within still_fighting_s, or one within
## with_firing_m of one in sight that they did, is pulling back with a unit
## still in the fight, not broken (Front Line piece 13). It also keeps count
## of the enemies its crews have seen go up, for whether it can still win
## (column.gd's pulling back). Once its unit pulls back in order, seeing more
## enemies than friends and the enemy coming on no longer drop its hope: it
## is already leaving them. Its losses and fire it can't answer still do,
## and if its hope goes it breaks.
##
## Its infantry count too (Front Line piece 12): a squad is one of its members
## as a vehicle is, its men looking and listening as a crew does, and each
## man counts as man_share of a vehicle, in its strength and its losses (a
## man lost drops its hope man_share as much as a vehicle going up). An enemy
## squad seen counts as one enemy, as a vehicle does, running from it or
## coming on. A crew that bails out of one of its vehicles (Front Line piece
## 13) joins it as a squad: the vehicle counts as lost, and men of the crew
## lost after count as men lost.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const Sight = preload("res://sim/pilots/sight.gd")

const LONG_AGO: int = -(1 << 40)

var numbers: Dictionary = {}
## Its hope: 1 full, 0 gone.
var hope: float = 1.0
## The share of its strength whose loss breaks it whatever its hope.
var break_share: float = 0.35
## Its strength when it formed, and how many of them it has lost: its
## vehicles, and its squads' men.
var strength: int = 0
var lost: int = 0
var men_full: int = 0
var men_lost: int = 0
## How much of a vehicle a man counts for.
var man_share: float = 0.0
var broken: bool = false
## When it broke (in the ticks update() counts) and how many it had lost by
## then.
var broke_tick: int = -1
var lost_at_break: int = 0

var _last_loss: int = LONG_AGO
var _last_shot: int = LONG_AGO
var _reloads := PackedInt32Array()
var _rounds := PackedInt32Array()
var _known_friends: Dictionary = {}
var _looked: bool = false
## The enemy vehicles its crews have seen running from it, once each.
var _seen_running: Dictionary = {}
## At its last look: the enemies its crews had in sight still fighting (not
## running from it), and its friends, its own living members and the friends
## they saw, a jet counting jet_weight. Whether it can still win (column.gd's
## pulling back) is whether those enemies are no more than its friends.
var seen_enemies: float = 0.0
var seen_friends: float = 0.0
## The enemy vehicles and squads its crews have seen go up, once each, and
## how many.
var killed: int = 0
var _seen_go_up: Dictionary = {}
## The tick of its update now (the unit's own count).
var _now: int = 0
## Whether its unit is pulling back in order (column.gd).
var pulling_back: bool = false
## The tick fire last landed where its crews heard it (column.gd throws smoke
## when it comes under fire setting up).
var last_fire_at: int = LONG_AGO
## The enemies its crews saw fire on it: contact key -> the tick their fire
## last landed on it; and where those in sight that did so within fired_s
## stood, as of its last update.
var _fired_on_it: Dictionary = {}
var _firing_at: Array = []


## Gives a unit of these members its hope, from the hope numbers, its break
## share drawn from its own seed.
func configure(hope_numbers: Dictionary, unit_seed: int, members: Array) -> RefCounted:
	numbers = hope_numbers
	hope = float(numbers.start)
	var draw := RandomNumberGenerator.new()
	draw.seed = unit_seed
	break_share = lerpf(float(numbers.break_least), float(numbers.break_most), draw.randf())
	man_share = float(numbers.get("man_share", 0.0))
	strength = 0
	men_full = 0
	for member in members:
		if "men_full" in member:
			men_full += int(member.men_full)
		else:
			strength += 1
	_reloads.resize(members.size())
	_rounds.resize(members.size())
	for i in members.size():
		_reloads[i] = members[i].reload_left
		_rounds[i] = members[i].rounds_fired
	return self


## The share of its strength it has lost.
func share_lost() -> float:
	return _weight_lost() / maxf(_weight(), 1.0)


## Its strength and its losses in vehicles, a man counting man_share of one.
func _weight() -> float:
	return float(strength) + man_share * float(men_full)


func _weight_lost() -> float:
	return float(lost) + man_share * float(men_lost)


## What it has lost, and its strength, in vehicles, a man counting man_share
## of one.
func weight_lost() -> float:
	return _weight_lost()


func weight() -> float:
	return _weight()


## Whether its crews have seen the enemy keyed `key` running from it.
func ran(key: String) -> bool:
	return _seen_running.has(key)


## Whether its crews saw the enemy keyed `key` fire on it within
## still_fighting_s (or fired_s, without one) of tick `tick`.
func fired_lately(key: String, tick: int) -> bool:
	var within: float = float(numbers.get("still_fighting_s", numbers.fired_s))
	return tick - int(_fired_on_it.get(key, LONG_AGO)) <= roundi(within * SimConstants.TICK_RATE)


## Whether an enemy its crews see (keyed `key`, at `at`) is still in the
## fight, as of its last update: they saw it fire on it within still_fighting_s, or
## it is within with_firing_m of one in sight that they did, its unit still
## fighting even where it doesn't fire itself.
func still_fighting(key: String, at: Vector3) -> bool:
	if fired_lately(key, _now):
		return true
	var near: float = float(numbers.get("with_firing_m", 0.0))
	for p in _firing_at:
		if Vector3(p).distance_to(at) <= near:
			return true
	return false


## Takes in this tick's news from its members and its crews' sights (which
## have just listened, and looked if `looked`), at tick `tick` of the unit's
## own count. Returns whether it broke this tick.
func update(tick: int, members: Array, sights: Array, looked: bool) -> bool:
	if broken:
		for sight in sights:
			sight.heard.clear()
			sight.cheered.clear()
			sight.gone_up.clear()
		return false
	_now = tick
	_count_losses(tick, members)
	_count_shots(tick, members)
	_count_gone_up(sights)
	var landed: Dictionary = _take_heard(members, sights)
	if not landed.is_empty():
		last_fire_at = tick
	var seen: Dictionary = {}
	if looked or not landed.is_empty():
		seen = _enemies_in_sight(members, sights)
	for heard in landed.values():
		if heard.by != "" and seen.has(heard.by):
			_fired_on_it[heard.by] = tick
	if looked or not landed.is_empty():
		_firing_at = []
		for key in seen:
			if fired_lately(key, tick):
				_firing_at.append(seen[key].at)
	_hear(landed, members, seen)
	_cheer(members, sights)
	if looked:
		_look(tick, members, sights, seen)
	hope = clampf(hope, 0.0, 1.0)
	if hope <= 0.0 or _weight_lost() >= break_share * _weight() - 1e-6:
		broken = true
		broke_tick = tick
		lost_at_break = lost
		return true
	return false


## Every member gone up since last time drops its hope, and every man lost
## man_share as much; one that comes soon after the last, more.
func _count_losses(tick: int, members: Array) -> void:
	var now: int = 0
	var men_now: int = 0
	for member in members:
		if "men_full" in member:
			men_now += int(member.men_full) - int(member.men)
		elif member.wrecked:
			now += 1
	var fast: int = roundi(float(numbers.fast_s) * SimConstants.TICK_RATE)
	while lost < now:
		lost += 1
		hope -= float(numbers.loss_drop)
		if tick - _last_loss <= fast:
			hope -= float(numbers.fast_drop)
		_last_loss = tick
	if men_now > men_lost:
		var gone: float = man_share * float(men_now - men_lost)
		hope -= float(numbers.loss_drop) * gone
		if tick - _last_loss <= fast:
			hope -= float(numbers.fast_drop) * gone
		men_lost = men_now
		_last_loss = tick


## Every enemy its crews saw go up since last time, once each.
func _count_gone_up(sights: Array) -> void:
	for sight in sights:
		for key in sight.gone_up:
			if not _seen_go_up.has(key):
				_seen_go_up[key] = true
				killed += 1
		sight.gone_up.clear()


## When it last threw fire back: a gun reloading after a shell, or rounds
## gone out. Members that joined since (crews that bailed out, sim_world.gd)
## are watched from now.
func _count_shots(tick: int, members: Array) -> void:
	for i in range(_reloads.size(), members.size()):
		_reloads.append(members[i].reload_left)
		_rounds.append(members[i].rounds_fired)
	for i in members.size():
		var member: RefCounted = members[i]
		if member.reload_left > _reloads[i] or member.rounds_fired > _rounds[i]:
			_last_shot = tick
		_reloads[i] = member.reload_left
		_rounds[i] = member.rounds_fired


## What its living crews have heard land since last time, once each, at the
## nearest any of them heard it.
func _take_heard(members: Array, sights: Array) -> Dictionary:
	var landed: Dictionary = {}
	for i in sights.size():
		var sight: RefCounted = sights[i]
		if sight.heard.is_empty():
			continue
		if not members[i].wrecked:
			for heard in sight.heard:
				var was: Dictionary = landed.get(heard.key, {})
				if was.is_empty() or float(heard.d) < float(was.d):
					landed[heard.key] = heard
		sight.heard.clear()
	return landed


## The enemies its living crews have spotted and have in sight, wrecks left
## out: key -> the freshest contact.
static func _enemies_in_sight(members: Array, sights: Array) -> Dictionary:
	var seen: Dictionary = {}
	for i in members.size():
		if members[i].wrecked:
			continue
		var contacts: Dictionary = sights[i].contacts
		for key in contacts:
			var contact: Dictionary = contacts[key]
			if not contact.in_sight or not contact.get("spotted", false) or contact.get("wrecked", false):
				continue
			if not seen.has(key) or int(contact.tick) > int(seen[key].tick):
				seen[key] = contact
	return seen


## Fire landing on it that it can't answer drops its hope, the more the
## nearer it lands.
func _hear(landed: Dictionary, members: Array, seen: Dictionary) -> void:
	var near: float = float(numbers.near_m)
	for heard in landed.values():
		var weight: float = maxf(0.0, 1.0 - float(heard.d) / near)
		if heard.kind == "round":
			weight *= float(numbers.round_share)
		if not answers(heard, members, seen):
			hope -= float(numbers.unanswered_drop) * weight


## Whether it can answer fire that landed: its shooter is one its crews see,
## within reach of one of its guns that could hurt it and has something left
## to fire.
static func answers(heard: Dictionary, members: Array, seen: Dictionary) -> bool:
	if heard.by == "" or not seen.has(heard.by):
		return false
	var at: Vector3 = seen[heard.by].at
	for member in members:
		if member.wrecked or not member.has_gun or member.ammo == 0:
			continue
		var hurts: bool = member.fires_shells if heard.by_kind == "vehicle" else not member.fires_shells
		if hurts and member.position.distance_to(at) <= float(member.gun.reach_m):
			return true
	return false


## Its own jets hitting the enemy in front of it raise its hope, once a
## burst or round however many crews saw it.
func _cheer(members: Array, sights: Array) -> void:
	var cheered: Dictionary = {}
	for i in sights.size():
		var sight: RefCounted = sights[i]
		if sight.cheered.is_empty():
			continue
		if not members[i].wrecked:
			for strike in sight.cheered:
				cheered[strike.key] = strike
		sight.cheered.clear()
	for strike in cheered.values():
		hope += float(numbers.strike_rise) * (float(numbers.round_share) if strike.kind == "round" else 1.0)


## What the crews make of what they see at a look: how many enemies against
## friends, friends arriving, and the enemy coming on through their fire.
func _look(tick: int, members: Array, sights: Array, seen: Dictionary) -> void:
	var dt: float = Sight.LOOK_TICKS * SimConstants.DT
	var jet_weight: float = float(numbers.jet_weight)
	var enemies: float = 0.0
	for contact in seen.values():
		enemies += jet_weight if contact.kind == "jet" else 1.0
	var friends: float = 0.0
	var outside: Dictionary = {}
	for i in members.size():
		if members[i].wrecked:
			continue
		friends += 1.0
		for key in sights[i].friends:
			outside[key] = sights[i].friends[key]
	for key in outside:
		var weight: float = jet_weight if outside[key].kind == "jet" else 1.0
		friends += weight
		if not _known_friends.has(key):
			_known_friends[key] = true
			if _looked:
				hope += float(numbers.friend_rise) * weight
	_looked = true
	_see_runners(members, seen)
	seen_friends = friends
	seen_enemies = 0.0
	for key in seen:
		var contact: Dictionary = seen[key]
		if contact.kind == "jet" or not _running(key, contact, members):
			seen_enemies += jet_weight if contact.kind == "jet" else 1.0
	if pulling_back:
		return
	if friends > 0.0 and enemies > friends:
		hope -= float(numbers.outnumbered_per_s) * minf(enemies / friends - 1.0, float(numbers.outnumbered_most)) * dt
	if tick - _last_shot <= roundi(float(numbers.fired_s) * SimConstants.TICK_RATE):
		_coming_on(members, seen, dt)


## Seeing the other side break: each enemy vehicle or squad its crews see
## running from it, moving away from the nearest of its living members faster
## than running_m_s, lifts its hope by rout_rise, once.
func _see_runners(members: Array, seen: Dictionary) -> void:
	for key in seen:
		var contact: Dictionary = seen[key]
		if (contact.kind != "vehicle" and contact.kind != "squad") or _seen_running.has(key):
			continue
		if _running(key, contact, members):
			_seen_running[key] = true
			hope += float(numbers.rout_rise)


## Whether an enemy vehicle or squad its crews see (keyed `key`) is running
## from it: moving away from the nearest of its living members faster than
## running_m_s, and not still fighting (one that is pulls back).
func _running(key: String, contact: Dictionary, members: Array) -> bool:
	if still_fighting(key, contact.at):
		return false
	var fast: float = float(numbers.get("running_m_s", INF))
	var from := Vector3.ZERO
	var best: float = INF
	for member in members:
		if member.wrecked:
			continue
		var d: float = member.position.distance_to(contact.at)
		if d < best:
			best = d
			from = member.position
	if best == INF:
		return false
	var away: Vector3 = contact.at - from
	away.y = 0.0
	if away.length() < 1.0:
		return false
	return Vector3(contact.heading).dot(away.normalized()) > fast


## The nearest enemy vehicle or squad it sees, coming on while it fires back.
func _coming_on(members: Array, seen: Dictionary, dt: float) -> void:
	var nearest: Dictionary = {}
	var from := Vector3.ZERO
	var best: float = INF
	for contact in seen.values():
		if contact.kind != "vehicle" and contact.kind != "squad":
			continue
		for member in members:
			if member.wrecked:
				continue
			var d: float = member.position.distance_to(contact.at)
			if d < best:
				best = d
				nearest = contact
				from = member.position
	if nearest.is_empty():
		return
	var toward: Vector3 = from - nearest.at
	toward.y = 0.0
	if toward.length() < 1.0:
		return
	var closing: float = Vector3(nearest.heading).dot(toward.normalized())
	if closing > float(numbers.coming_m_s):
		hope -= float(numbers.coming_per_km) * closing * dt / 1000.0
