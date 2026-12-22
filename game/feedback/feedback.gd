## What the sim's state sounds and looks like, worked out tick by tick from
## the sim alone. Nothing here runs on a clock of its own: the same flight,
## live or replayed, at any frame rate, gives the same sounds on the same
## ticks and leaves the same smoke. The game plays and draws what this finds;
## nothing here touches the sim.
##
## Each tick it finds:
## - one-off sounds (events), each for one jet's pilot, with the tick it
##   reaches them: a missile's snap as it just misses, a Mach cone's boom, the
##   clang of a round hitting, the rattle of fragments, and the blast of a
##   missile's fuse, carried at the speed of sound;
## - what each pilot hears all the time (cockpits): wind roar that follows
##   airspeed and angle of attack, the buffet near the stall, the engine, the
##   gun, the pilot straining under G and the G-suit, and the jets nearby;
## - what everyone sees: missile smoke trails and damage trails.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const Rounds = preload("res://sim/bodies/rounds.gd")
const MissileSmoke = preload("res://game/feedback/missile_smoke.gd")
const DamageTrails = preload("res://game/feedback/damage_trails.gd")
const NearMisses = preload("res://game/feedback/near_misses.gd")
const MachCones = preload("res://game/feedback/mach_cones.gd")

const FEEDBACK_FILE: String = "res://data/feedback/feedback.json"

enum Kind { SNAP, BOOM, CLANG, RATTLE, BLAST, CLOUD }
const KIND_NAMES: Array[String] = ["snap", "boom", "clang", "rattle", "blast", "cloud"]

## A missile's blast is heard this far away, m.
const HEAR_BLASTS_M: float = 20000.0
## Other jets' engines are heard this far away, m; the nearest few of them.
const HEAR_JETS_M: float = 3000.0
const HEARD_JETS: int = 3
## The gun counts as firing until this many ticks after its last round left.
const GUN_HELD_TICKS: int = 12
## The pilot's strain breathing: one breath every this many seconds, relaxed
## to the hardest pull.
const BREATH_RELAXED_S: float = 4.0
const BREATH_STRAINED_S: float = 2.2
## The G-suit's hiss: how much a rise in G fills it, and how fast it fades.
const HISS_PER_G: float = 0.25
const HISS_FADE_PER_S: float = 2.0

var smoke: RefCounted = MissileSmoke.new()
var damage: RefCounted = DamageTrails.new()
var near_misses: RefCounted = NearMisses.new()
var cones: RefCounted = MachCones.new()

## This tick's one-off sounds: {"kind", "tick", "arrives", "jet" (whose pilot
## hears it), ...}.
var events: Array = []
## Per jet, what its pilot hears all the time, as of this tick.
var cockpits: Array = []

var roar_full_q: float = 60000.0
var buffet_onset: float = 0.7
var buffet_full_q: float = 25000.0

var _stall_alpha: Dictionary = {}  # airframe id -> alpha of the most lift, deg
var _structure: Array = []  # per jet, its parts' structure at the end of the last tick
var _rounds_fired := PackedInt32Array()
var _last_round := PackedInt32Array()
var _g := PackedFloat64Array()
var _breath := PackedFloat64Array()
var _hiss := PackedFloat64Array()
var _in_cloud := PackedByteArray()  # per jet, 1 while it's inside cloud


func configure(data: Dictionary = {}) -> RefCounted:
	if data.is_empty():
		data = DataFiles.load_json(FEEDBACK_FILE)
	smoke.configure(data.get("missile_smoke", {}))
	damage.configure(data.get("damage_trails", {}))
	near_misses.configure(float(data.get("near_miss_snap_m", 10.0)))
	var cockpit: Dictionary = data.get("cockpit", {})
	roar_full_q = float(cockpit.get("roar_full_q_pa", roar_full_q))
	buffet_onset = float(cockpit.get("buffet_onset_fraction", buffet_onset))
	buffet_full_q = float(cockpit.get("buffet_full_q_pa", buffet_full_q))
	return self


func reset() -> void:
	smoke.reset()
	damage.reset()
	near_misses.reset()
	cones.reset()
	events.clear()
	cockpits.clear()
	_structure.clear()
	_rounds_fired.clear()
	_last_round.clear()
	_g.clear()
	_breath.clear()
	_hiss.clear()


## A first look at a world, hearing and laying nothing: when this starts
## watching it, after launches made from outside a tick, or after a restore.
func observe(world: RefCounted) -> void:
	events.clear()
	smoke.observe(world)
	near_misses.observe(world)
	cones.observe(world)
	_fit(world)
	for j in world.jets.size():
		var jet: RefCounted = world.jets[j]
		_structure[j] = jet.structure.duplicate()
		_rounds_fired[j] = jet.rounds_fired
		_g[j] = jet.load_factor
		_in_cloud[j] = 1 if _inside_cloud(world, jet) else 0
	_cockpits(world, false)


## After each tick.
func step(world: RefCounted) -> void:
	events.clear()
	_fit(world)
	smoke.step(world)
	damage.step(world)
	near_misses.step(world)
	cones.step(world)
	var tick: int = world.tick
	for snap in near_misses.snaps:
		var heard: Dictionary = snap.duplicate()
		heard["kind"] = Kind.SNAP
		heard["arrives"] = tick + _travel_ticks(snap.distance, world.jets[snap.jet].position.y)
		events.append(heard)
	for boom in cones.booms:
		var heard: Dictionary = boom.duplicate()
		heard["kind"] = Kind.BOOM
		heard["arrives"] = tick
		events.append(heard)
	_hits(world)
	_blasts(world)
	_clouds(world)
	_cockpits(world, true)


## A jet going into or out of cloud: the rush of punching through, heard by
## its own pilot, louder the faster it goes (the speed the jet feels).
func _clouds(world: RefCounted) -> void:
	for j in world.jets.size():
		var jet: RefCounted = world.jets[j]
		var inside: int = 1 if _inside_cloud(world, jet) else 0
		if inside != _in_cloud[j]:
			_in_cloud[j] = inside
			if not (jet.crashed or jet.killed):
				events.append({"kind": Kind.CLOUD, "tick": world.tick, "arrives": world.tick, "jet": j,
					"into": inside == 1, "speed": jet.airspeed / jet.speed_ratio})


static func _inside_cloud(world: RefCounted, jet: RefCounted) -> bool:
	return world.wind.visibility_at(jet.position, world.tick) < world.wind.clear_visibility


## Ticks for sound to cross a distance, at the speed of sound at a height.
static func _travel_ticks(distance: float, altitude: float) -> int:
	return ceili(distance / Atmosphere.speed_of_sound(altitude) / SimConstants.DT - 1e-9)


## Every round that hit a jet this tick clangs for that jet's pilot; any
## structure a part lost that no round explains came from fragments, and
## rattles.
func _hits(world: RefCounted) -> void:
	var tick: int = world.tick
	var from_rounds: Dictionary = {}
	for end in world.rounds.ends:
		if end.how != Rounds.End.HIT:
			continue
		events.append({
			"kind": Kind.CLANG, "tick": tick, "arrives": tick, "jet": end.jet, "part": end.part,
			"at": end.at, "damage": end.damage, "shooter": end.shooter, "round": end.id,
		})
		var key: int = end.jet * 4 + end.part
		from_rounds[key] = from_rounds.get(key, 0.0) + float(end.damage)
	for j in world.jets.size():
		var jet: RefCounted = world.jets[j]
		var before: PackedFloat64Array = _structure[j]
		for part in jet.structure.size():
			var lost: float = before[part] - jet.structure[part]
			var unexplained: float = lost - minf(from_rounds.get(j * 4 + part, 0.0), lost)
			if unexplained > 1e-9:
				events.append({"kind": Kind.RATTLE, "tick": tick, "arrives": tick, "jet": j, "part": part, "amount": unexplained})
		_structure[j] = jet.structure.duplicate()


## A missile's fuse firing is heard by every pilot in range, as its sound
## reaches them.
func _blasts(world: RefCounted) -> void:
	var tick: int = world.tick
	for end in world.missile_ends:
		if end.how != Missile.End.FUSE:
			continue
		for j in world.jets.size():
			var jet: RefCounted = world.jets[j]
			if jet.crashed:
				continue
			var distance: float = jet.position.distance_to(end.at)
			if distance > HEAR_BLASTS_M:
				continue
			events.append({
				"kind": Kind.BLAST, "tick": tick, "arrives": tick + _travel_ticks(distance, jet.position.y),
				"jet": j, "at": end.at, "distance": distance, "missile": end.id, "fused_on": end.jet,
			})


## What each pilot hears all the time, from their own jet's state this tick.
## `advance`: a tick went by, so the breathing and the suit move on.
func _cockpits(world: RefCounted, advance: bool) -> void:
	var tick: int = world.tick
	var dt: float = SimConstants.DT if advance else 0.0
	for j in world.jets.size():
		var jet: RefCounted = world.jets[j]
		var alive: bool = not jet.crashed
		if advance and jet.rounds_fired > _rounds_fired[j]:
			_last_round[j] = tick
		_rounds_fired[j] = jet.rounds_fired
		var g: float = jet.load_factor if alive else 1.0
		var strain: float = jet.pilot.strain() if alive else 0.0
		_breath[j] = fposmod(_breath[j] + dt / lerpf(BREATH_RELAXED_S, BREATH_STRAINED_S, strain), 1.0)
		_hiss[j] = minf(_faded_hiss(_hiss[j], dt) + maxf(g - _g[j], 0.0) * HISS_PER_G, 1.0)
		_g[j] = g
		var stall: float = _stall_alpha_of(jet)
		var alpha_deg: float = rad_to_deg(jet.wing_alpha)
		var buffet: float = smoothstep(buffet_onset * stall, stall, alpha_deg) * clampf(jet.dynamic_pressure / buffet_full_q, 0.0, 1.0)
		var firing: bool = alive and _last_round[j] >= 0 and tick - _last_round[j] < GUN_HELD_TICKS
		cockpits[j] = {
			"alive": alive,
			"roar": clampf(jet.dynamic_pressure / roar_full_q, 0.0, 2.0) if alive else 0.0,
			# The speed the jet feels, not the flight feel's scaled-up one, so
			# the wind's hiss follows how hard the air works on the jet.
			"airspeed": jet.airspeed / jet.speed_ratio if alive else 0.0,
			"mach": jet.mach if alive else 0.0,
			"buffet": buffet if alive else 0.0,
			"core": jet.core_spool if alive and not jet.killed else 0.0,
			"burner": jet.afterburner if alive and not jet.killed else 0.0,
			"gun_rate": world.gun_types[jet.gun_type].rate if firing and jet.gun_type >= 0 else 0.0,
			"g": g,
			"strain": strain,
			"breath": _breath[j],
			"hiss": _hiss[j] if alive else 0.0,
			"others": _others(world, j) if alive else [],
		}


## The G-suit's hiss after this much time without more G coming on.
func _faded_hiss(level: float, seconds: float) -> float:
	return maxf(level - HISS_FADE_PER_S * seconds, 0.0)


## The nearest jets this pilot can hear: how far, the Doppler shift of their
## engines through the air, and whether their sound has reached here at all
## (a jet faster than sound is heard only inside its Mach cone).
func _others(world: RefCounted, j: int) -> Array:
	var listener: RefCounted = world.jets[j]
	var heard: Array = []
	for k in world.jets.size():
		var source: RefCounted = world.jets[k]
		if k == j or source.crashed:
			continue
		var r: Vector3 = listener.position - source.position
		var distance: float = r.length()
		if distance > HEAR_JETS_M or distance <= 0.0:
			continue
		var u: Vector3 = r / distance
		var c: float = Atmosphere.speed_of_sound(0.5 * (listener.position.y + source.position.y))
		var from_source: float = c - (source.velocity - source.wind).dot(u)
		var to_listener: float = c - (listener.velocity - listener.wind).dot(u)
		var audible: bool = source.mach <= 1.0 or MachCones.inside_cone(source, listener.position)
		var pitch: float = clampf(to_listener / from_source, 0.3, 3.0) if from_source > 0.05 * c else 3.0
		heard.append({
			"jet": k, "distance": distance, "pitch": pitch, "audible": audible,
			"core": 0.0 if source.killed else source.core_spool,
			"burner": 0.0 if source.killed else source.afterburner,
		})
	heard.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	return heard.slice(0, HEARD_JETS)


## The angle of attack of a jet's most lift, deg: the buffet builds toward it.
func _stall_alpha_of(jet: RefCounted) -> float:
	if _stall_alpha.has(jet.airframe_id):
		return _stall_alpha[jet.airframe_id]
	var best: float = 0.0
	var most: float = -INF
	var a: float = 0.0
	while a <= 60.0:
		var cl: float = jet.lift.at(a)
		if cl > most:
			most = cl
			best = a
		a += 0.5
	_stall_alpha[jet.airframe_id] = best
	return best


## Keeps the per-jet arrays as long as the world's list of jets.
func _fit(world: RefCounted) -> void:
	var count: int = world.jets.size()
	var was: int = cockpits.size()
	if was == count:
		return
	cockpits.resize(count)
	_structure.resize(count)
	_rounds_fired.resize(count)
	_last_round.resize(count)
	_g.resize(count)
	_breath.resize(count)
	_hiss.resize(count)
	_in_cloud.resize(count)
	for j in range(was, count):
		var jet: RefCounted = world.jets[j]
		cockpits[j] = {}
		_structure[j] = jet.structure.duplicate()
		_rounds_fired[j] = jet.rounds_fired
		_last_round[j] = -1
		_g[j] = jet.load_factor
		_breath[j] = 0.0
		_hiss[j] = 0.0
		_in_cloud[j] = 1 if _inside_cloud(world, jet) else 0
