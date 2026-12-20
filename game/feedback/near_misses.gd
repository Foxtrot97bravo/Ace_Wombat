## The snap of a near miss: a missile that passes inside the near-miss range
## of a jet without its fuse firing. Each tick, for every missile and every
## jet, the closest the two came is found inside the tick, from where each
## was at its start and end (where the missile ended, if it ended this tick),
## so a pass between ticks is never missed, however fast. A pass is done when
## the two stop closing; if the closest point was inside the range and the
## missile didn't fuse that tick, that jet's pilot hears the snap. A missile
## leaving its own jet's rail isn't a pass: the launcher hears its missile's
## snap only once it has been out beyond the range. Reads the sim; changes
## nothing in it.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")

var range_m: float = 10.0

## This tick's snaps: {"tick", "missile", "jet", "distance", "at", "closing_m_s", "mach"}.
var snaps: Array = []

## Missile id -> where it was at the end of the last tick.
var _missile_at: Dictionary = {}
## Where each jet was at the end of the last tick.
var _jet_at := PackedVector3Array()
## missile id * 256 + jet -> true while the two were closing at the end of
## the last tick.
var _closing: Dictionary = {}
## missile id * 256 + launcher -> true once the missile has been out beyond
## the range from its launcher.
var _clear: Dictionary = {}


func configure(near_miss_m: float) -> RefCounted:
	range_m = near_miss_m
	return self


func reset() -> void:
	snaps.clear()
	_missile_at.clear()
	_jet_at.clear()
	_closing.clear()
	_clear.clear()


## A first look, finding no passes: after a restore, or when this starts
## watching a world that's already flying.
func observe(world: RefCounted) -> void:
	_jet_at.resize(world.jets.size())
	for j in world.jets.size():
		_jet_at[j] = world.jets[j].position
	for missile in world.missiles:
		_missile_at[missile.id] = missile.position


## After each tick.
func step(world: RefCounted) -> void:
	snaps.clear()
	var jets: Array = world.jets
	if _jet_at.size() != jets.size():
		var was: int = _jet_at.size()
		_jet_at.resize(jets.size())
		for j in range(was, jets.size()):
			_jet_at[j] = jets[j].position
	for missile in world.missiles:
		_check(world, missile, missile.position, 1.0, -1)
	for end in world.missile_ends:
		_check(world, end.missile, end.at, end.share, end.how)
		_forget(end.id, jets.size())
	for j in jets.size():
		_jet_at[j] = jets[j].position


## `how`: how the missile's flight ended this tick, or -1 if it flies on.
func _check(world: RefCounted, missile: RefCounted, to: Vector3, share: float, how: int) -> void:
	var fused: bool = how == Missile.End.FUSE
	var jets: Array = world.jets
	var id: int = missile.id
	if not _missile_at.has(id):
		# First seen: it came off a rail at the end of the last tick.
		_missile_at[id] = to
		for j in jets.size():
			if not jets[j].crashed:
				_closing[id * 256 + j] = (to - jets[j].position).dot(missile.velocity - jets[j].velocity) < 0.0
		return
	var from: Vector3 = _missile_at[id]
	_missile_at[id] = to
	for j in jets.size():
		var jet: RefCounted = jets[j]
		var key: int = id * 256 + j
		if jet.crashed:
			_closing.erase(key)
			continue
		var jet_from: Vector3 = _jet_at[j]
		var jet_to: Vector3 = jet_from.lerp(jet.position, share)
		var r0: Vector3 = from - jet_from
		var r1: Vector3 = to - jet_to
		var d: Vector3 = r1 - r0
		var s0: float = r0.dot(d)
		var s1: float = r1.dot(d)
		var was_closing: bool = _closing.get(key, false)
		_closing[key] = s1 < 0.0
		var launcher: bool = j == missile.launcher
		var clear: bool = _clear.has(key)
		if launcher and not clear and r1.length() > range_m:
			_clear[key] = true
		# The pass is done this tick if the two were closing (at the end of the
		# last tick, or as this one began) and have stopped by its end, or the
		# missile's fuse fired: it fires at the closest point.
		if not (was_closing or s0 < 0.0) or (s1 < 0.0 and not fused):
			continue
		var span: float = d.length_squared()
		var t: float = 0.0 if span == 0.0 or s0 >= 0.0 else clampf(-s0 / span, 0.0, 1.0)
		var miss: float = (r0 + d * t).length()
		if miss > range_m or (fused and _fuse_silences()) or (launcher and not clear):
			continue
		var at: Vector3 = from.lerp(to, t)
		var air_speed: float = (missile.velocity - world.wind.layered_wind(at.y)).length()
		snaps.append({
			"tick": world.tick, "missile": id, "jet": j, "distance": miss, "at": at,
			"closing_m_s": d.length() / maxf(share * SimConstants.DT, 1e-9),
			"mach": air_speed / Atmosphere.speed_of_sound(at.y),
		})


## A missile whose fuse fired doesn't snap past: it bursts.
func _fuse_silences() -> bool:
	return true


func _forget(id: int, jet_count: int) -> void:
	_missile_at.erase(id)
	for j in jet_count:
		_closing.erase(id * 256 + j)
		_clear.erase(id * 256 + j)
