## The telemetry card: each jet's sortie, kept tick by tick from sim state.
## Shots fired against hits (gun rounds and missiles), average engagement
## speed, the most G pulled and the closest near miss.
##
## Call record(world) after every tick: every number comes from every tick,
## never from samples. A jet's sortie runs from start (or its restart) until
## it's killed or crashes.
##
## - Engagement speed: the jet's average airspeed over the ticks another live
##   jet is within ENGAGED_M of it.
## - Near miss: the closest any other jet's missile came to it (centre to
##   centre, closest point of approach within each tick) without fusing on it.
extends RefCounted

const Missile = preload("res://sim/bodies/missile.gd")
const Rounds = preload("res://sim/bodies/rounds.gd")

const ENGAGED_M: float = 5000.0

## One card per jet: {"rounds", "round_hits", "missiles", "missile_hits",
## "engaged_ticks", "engaged_speed_sum", "max_g", "ticks", "alive"}.
var cards: Array = []
## Closest pass so far, per missile and jet: "id:jet" -> metres. Pairs whose
## missile fused on that jet are hits, not misses, and are dropped.
var _passes: Dictionary = {}
var _fused_on: Dictionary = {}
var _launched: Dictionary = {}
var _missile_from: Dictionary = {}
var _jet_from := PackedVector3Array()


func start(world: RefCounted) -> void:
	cards = []
	_passes = {}
	_fused_on = {}
	_launched = {}
	_missile_from = {}
	_jet_from = PackedVector3Array()
	for i in world.jets.size():
		cards.append(_blank())
		_jet_from.append(world.jets[i].position)
	for missile in world.missiles:
		_launched[missile.id] = true
		_missile_from[missile.id] = missile.position


## A jet starts a new sortie (it flew again).
func restart(world: RefCounted, index: int) -> void:
	cards[index] = _blank()
	_jet_from[index] = world.jets[index].position
	for key in _passes.keys():
		if String(key).ends_with(":%d" % index):
			_passes.erase(key)


func record(world: RefCounted) -> void:
	var jets: Array = world.jets
	# Shots: rounds that left a gun this tick, missiles seen for the first time.
	for i in world.rounds.count():
		if world.rounds.ages[i] == 0:
			_count(world.rounds.shooters[i], "rounds")
	for missile in world.missiles:
		if not _launched.has(missile.id):
			_launched[missile.id] = true
			_count(missile.launcher, "missiles")
	# Hits.
	for end in world.rounds.ends:
		if end.how == Rounds.End.HIT and end.jet != end.shooter:
			_count(end.shooter, "round_hits")
	for end in world.missile_ends:
		if end.how == Missile.End.FUSE and end.jet >= 0 and end.jet != end.launcher:
			_count(end.launcher, "missile_hits")
			_fused_on["%d:%d" % [end.id, end.jet]] = true
			_passes.erase("%d:%d" % [end.id, end.jet])
	# Near misses: each other jet's missile against each live jet, at its
	# closest point of approach this tick.
	var ended: Dictionary = {}
	for end in world.missile_ends:
		ended[end.id] = end
	var paths: Array = []
	for missile in world.missiles:
		paths.append([missile.id, missile.launcher, missile.position, 1.0])
	for id in ended:
		paths.append([id, ended[id].launcher, ended[id].at, ended[id].share])
	for path in paths:
		var id: int = path[0]
		if not _missile_from.has(id):
			_missile_from[id] = path[2]
			continue
		var from: Vector3 = _missile_from[id]
		for j in jets.size():
			if j == path[1] or not cards[j].alive or _fused_on.has("%d:%d" % [id, j]):
				continue
			var share: float = path[3]
			var r0: Vector3 = from - _jet_from[j]
			var closing: Vector3 = (path[2] - _jet_from[j].lerp(jets[j].position, share)) - r0
			var span: float = closing.length_squared()
			var t: float = 0.0 if span == 0.0 else clampf(-r0.dot(closing) / span, 0.0, 1.0)
			var miss: float = (r0 + closing * t).length()
			var key: String = "%d:%d" % [id, j]
			_passes[key] = minf(_passes.get(key, INF), miss)
		_missile_from[id] = path[2]
	for id in ended:
		_missile_from.erase(id)
	# G, speed and engagement, for every jet still flying its sortie.
	for i in jets.size():
		var jet: RefCounted = jets[i]
		var card: Dictionary = cards[i]
		if card.alive:
			card.ticks += 1
			card.max_g = maxf(card.max_g, jet.load_factor)
			for j in jets.size():
				if j != i and not jets[j].crashed and not jets[j].killed and jet.position.distance_to(jets[j].position) <= ENGAGED_M:
					card.engaged_ticks += 1
					card.engaged_speed_sum += jet.airspeed
					break
			if jet.killed or jet.crashed:
				card.alive = false
		_jet_from[i] = jet.position


## The card as it reads: {"rounds", "round_hits", "missiles", "missile_hits",
## "engagement_speed_kmh" (0 if never engaged), "max_g", "near_miss_m" (INF
## if no missile came near)}.
func card(index: int) -> Dictionary:
	var c: Dictionary = cards[index]
	var near: float = INF
	var suffix: String = ":%d" % index
	for key in _passes:
		if String(key).ends_with(suffix):
			near = minf(near, _passes[key])
	return {
		"rounds": c.rounds, "round_hits": c.round_hits, "missiles": c.missiles, "missile_hits": c.missile_hits,
		"engagement_speed_kmh": c.engaged_speed_sum / c.engaged_ticks * 3.6 if c.engaged_ticks > 0 else 0.0,
		"engaged_s": c.engaged_ticks / 120.0, "max_g": c.max_g, "near_miss_m": near,
	}


## Counts a shot or a hit for a jet. A round or missile fired before its jet
## went down still counts if it hits afterwards.
func _count(index: int, field: String) -> void:
	if index >= 0 and index < cards.size():
		cards[index][field] += 1


static func _blank() -> Dictionary:
	return {"rounds": 0, "round_hits": 0, "missiles": 0, "missile_hits": 0, "engaged_ticks": 0,
		"engaged_speed_sum": 0.0, "max_g": -INF, "ticks": 0, "alive": true}
