## A missile's blast: what it hands each part of every jet near the burst, by
## how far that part is from it, in the True Star's zones. The part a missile
## touches takes the direct hit; every part within the heavy zone takes heavy
## shrapnel; every part out to the fuse's outer edge takes a glancing rattle;
## past that, nothing. An unarmed missile that strikes a jet (a dud) only
## knocks the part it struck. The numbers are game numbers, in
## res://data/missiles/blasts.json; the damage goes through the jet's take_hit,
## like a round's.
extends RefCounted

const DataFiles = preload("res://sim/data_files.gd")
const BLASTS_FILE: String = "res://data/missiles/blasts.json"

static var _catalog: Dictionary = {}


## The zones for a missile type: {"direct_hit", "heavy_within_m", "heavy",
## "glancing", "dud"}, the type's own if it has them, else the default.
static func zones(type_id: String) -> Dictionary:
	if _catalog.is_empty():
		_catalog = DataFiles.load_json(BLASTS_FILE)
	return _catalog.get(type_id, _catalog["default"])


## A missile went off (end.how FUSE) or struck a jet unarmed (HIT) this tick,
## at end.at, end.share of the way through it. Each jet stood, at that moment,
## part way from where it began the tick (from_positions, from_orientations)
## to where it is now. Hands each part its damage and returns what it handed
## out: {jet index: PackedFloat64Array of damage per part (Hitboxes.Part
## order)}. The jet that fired the missile is never hurt by it.
static func burst(world: RefCounted, missile: RefCounted, end: Dictionary, from_positions: PackedVector3Array,
		from_orientations: Array, dud: bool) -> Dictionary:
	var z: Dictionary = zones(missile.type.id)
	var edge: float = missile.type.fuse_radius
	var heavy_within: float = float(z.heavy_within_m)
	var handed: Dictionary = {}
	for j in world.jets.size():
		var jet: RefCounted = world.jets[j]
		if j == missile.launcher or jet.crashed:
			continue
		if dud and j != end.jet:
			continue
		var place: Vector3 = from_positions[j].lerp(jet.position, end.share)
		var turn: Quaternion = (from_orientations[j] as Quaternion).slerp(jet.orientation, end.share)
		# Quick check: is the burst anywhere near this jet?
		if (end.at - place).length() > jet.hitboxes.bound + jet.center_of_mass.length() + edge:
			continue
		var d: PackedFloat64Array = jet.hitboxes.part_distances(turn.inverse() * (end.at - place) + jet.center_of_mass)
		var given := PackedFloat64Array()
		var any: bool = false
		for part in d.size():
			var amount: float = 0.0
			if j == end.jet and part == end.part and end.miss <= 0.0:
				amount = float(z.dud) if dud else float(z.direct_hit)
			elif dud:
				amount = 0.0
			elif d[part] <= heavy_within:
				amount = float(z.heavy)
			elif d[part] <= edge:
				amount = float(z.glancing)
			given.append(amount)
			if amount > 0.0:
				any = true
				jet.take_hit(part, amount)
		if any:
			handed[j] = given
	return handed
