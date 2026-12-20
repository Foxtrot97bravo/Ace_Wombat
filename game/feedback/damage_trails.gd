## Damage you can see. A hit wing streams fuel from its tank, and smoke once
## it's badly hit and burning; a hit engine or centre trails smoke. Each
## stream lays a puff from the hit part every few ticks for as long as the
## part is hit and the jet is flying. All of it is read from each part's
## structure in the sim, so a trail starts on the tick the hit lands and
## tells everyone who's hit and where. Reads the sim; changes nothing in it.
extends RefCounted

const Puffs = preload("res://game/feedback/puffs.gd")
const Hitboxes = preload("res://sim/world/hitboxes.gd")

enum Kind { FUEL, SMOKE }

var fuel: Dictionary = {}
var smoke: Dictionary = {}
## A part that has lost this share of its structure is burning: smoke, not fuel.
var burning_at: float = 0.6
var every_ticks: int = 2

## Every stream: {"jet", "part", "kind", "puffs", "open"}. A stream stays
## open while its part keeps the same kind of damage; when it changes (a
## wing starts to burn) a new one opens and the old one thins away.
var streams: Array = []
## jet * 4 + part -> the index in streams of the stream being laid.
var _open: Dictionary = {}


func configure(data: Dictionary) -> RefCounted:
	fuel = data.get("fuel", {})
	smoke = data.get("smoke", {})
	burning_at = float(data.get("burning_at_fraction_lost", burning_at))
	every_ticks = maxi(int(data.get("puff_every_ticks", every_ticks)), 1)
	return self


func reset() -> void:
	streams.clear()
	_open.clear()


## What a part trails now: -1 nothing, or a Kind.
func kind_of(jet: RefCounted, part: int) -> int:
	if jet.crashed or not jet.part_hit(part):
		return -1
	if part == Hitboxes.Part.LEFT_WING or part == Hitboxes.Part.RIGHT_WING:
		var lost: float = 1.0 - jet.structure[part] / jet.part_strength[part]
		return Kind.FUEL if lost < burning_at else Kind.SMOKE
	return Kind.SMOKE


## Where on the airframe (body m) a part's stream comes from: a wing's from
## its trailing edge, outboard; the engine's from the tail; the centre's from
## the top of the fuselage, ahead of the engine bay.
static func source(jet: RefCounted, part: int) -> Vector3:
	var boxes: RefCounted = jet.hitboxes
	match part:
		Hitboxes.Part.ENGINE:
			return boxes.fuselage_to
		Hitboxes.Part.CENTRE:
			var z: float = 0.5 * (boxes.fuselage_from.z + boxes.engine_from_z)
			return Vector3(0.0, boxes.radius * 0.7, z)
	var wing: int = part - Hitboxes.Part.LEFT_WING
	if wing < boxes.wing_centres.size():
		var centre: Vector3 = boxes.wing_centres[wing]
		var half: Vector3 = boxes.wing_halves[wing]
		return centre + Vector3(signf(centre.x) * half.x * 0.6, 0.0, half.z)
	return Vector3.ZERO


## After each tick.
func step(world: RefCounted) -> void:
	var tick: int = world.tick
	for j in world.jets.size():
		var jet: RefCounted = world.jets[j]
		for part in 4:
			var key: int = j * 4 + part
			var kind: int = kind_of(jet, part)
			var open: int = _open.get(key, -1)
			if open >= 0 and streams[open].kind != kind:
				streams[open].open = false
				_open.erase(key)
				open = -1
			if kind < 0 or tick % every_ticks != 0:
				continue
			if open < 0:
				var puffs: RefCounted = Puffs.new().configure(fuel if kind == Kind.FUEL else smoke)
				streams.append({"jet": j, "part": part, "kind": kind, "puffs": puffs, "open": true})
				open = streams.size() - 1
				_open[key] = open
			var at: Vector3 = jet.world_point(source(jet, part))
			streams[open].puffs.lay(at, tick, world.wind.layered_wind(at.y))
	# Closed streams that have thinned away go; the open ones keep their indices.
	var kept: Array = []
	for stream in streams:
		stream.puffs.drop_thinned(tick)
		if stream.open or not stream.puffs.thinned(tick):
			kept.append(stream)
	if kept.size() != streams.size():
		streams = kept
		_open.clear()
		for i in streams.size():
			if streams[i].open:
				_open[streams[i].jet * 4 + streams[i].part] = i
