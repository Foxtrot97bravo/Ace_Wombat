## Gun rounds in flight. Each carries its jet's velocity plus its gun's muzzle
## velocity, drops with gravity and slows with drag through the air it's in,
## wind and all. Every tick each one checks the whole path it moved against
## the ground, the structures and every jet's hitboxes, allowing for how each
## jet moved and turned during the tick, so nothing slips through at any
## speed. A round ends when it hits something, or bursts at the end of its
## flight time.
##
## Rounds live in packed arrays, in the order they were fired. Where the
## native module is loaded (native.gd), it flies them (rounds_stepper.cpp),
## giving this script's answers to the bit; checking a path against a jet's
## hitboxes and a jet taking a hit stay here, called back from it.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const GunType = preload("res://sim/bodies/gun_type.gd")
const Native = preload("res://sim/native.gd")

enum End { HIT, GROUND, SPENT }
## In a turning jet's frame a round's path curves. Each tick's path is cut into
## straight pieces that stray from the curve by no more than this (m), and the
## hitboxes are grown by as much, so no hit can slip between them.
const BEND: float = 0.001
const STATE_SIZE: int = 10
const SEA_LEVEL_DENSITY: float = 1.225

var ids := PackedInt64Array()
var shooters := PackedInt32Array()
var types := PackedInt32Array()
var ages := PackedInt32Array()  # ticks flown
var positions := PackedVector3Array()
var velocities := PackedVector3Array()
## How each round that ended in the last tick ended: {"id", "shooter", "how",
## "at", "share", "tick"}, and for hits "jet", "part" and "damage".
var ends: Array = []
## Whether they fly through the native module where it's loaded, over a
## terrain with its native walk. The native rounds test turns it off to fly
## them through this script alone.
var use_native: bool = true
var _stepper: Object = null


func count() -> int:
	return ids.size()


func add(id: int, shooter: int, type: int, at: Vector3, velocity: Vector3) -> void:
	ids.append(id)
	shooters.append(shooter)
	types.append(type)
	ages.append(0)
	positions.append(at)
	velocities.append(velocity)


## Flies every round one tick. `from_positions` and `from_orientations`: where
## each jet was at the start of this tick (the jets have already moved).
func step(world: RefCounted, from_positions: PackedVector3Array, from_orientations: Array) -> void:
	ends.clear()
	if ids.is_empty():
		return
	var dt: float = SimConstants.DT
	var solid_top: float = maxf(world.terrain.max_height, world.structures.top())
	var calm: bool = world.wind.is_calm()
	var jets: Array = world.jets
	# Each jet's reach this tick, as a box: around its centre's path, grown by
	# how far its hitboxes reach (hit_on's quick check) and a centimetre more.
	# A round whose path stays outside the box can't touch the jet.
	var lows := PackedVector3Array()
	var highs := PackedVector3Array()
	lows.resize(jets.size())
	highs.resize(jets.size())
	for j in jets.size():
		var jet: RefCounted = jets[j]
		var reach: float = jet.hitboxes.bound + jet.center_of_mass.length() + BEND + 0.01
		var grow := Vector3(reach, reach, reach)
		lows[j] = from_positions[j].min(jet.position) - grow
		highs[j] = from_positions[j].max(jet.position) + grow
	if use_native and world.terrain.get("_walker") != null:
		if _stepper == null:
			_stepper = Native.rounds_stepper()
		if _stepper != null:
			_step_native(world, from_positions, from_orientations, lows, highs, solid_top, calm)
			return
	var keep: int = 0
	for i in ids.size():
		var type: RefCounted = world.gun_types[types[i]]
		var p0: Vector3 = positions[i]
		var wind: Vector3 = Vector3.ZERO if calm else world.wind.wind_at(p0, world.tick)
		var next: Array = GunType.flight_step(p0, velocities[i], wind,
			Atmosphere.density(p0.y) / SEA_LEVEL_DENSITY, type.drag_per_m, dt)
		var p1: Vector3 = next[0]
		var shooter: int = shooters[i]
		var first: float = INF
		var hit_jet: int = -1
		var hit_part: int = -1
		var lo: Vector3 = p0.min(p1)
		var hi: Vector3 = p0.max(p1)
		for j in jets.size():
			if j == shooter:
				continue
			var low: Vector3 = lows[j]
			var high: Vector3 = highs[j]
			if lo.x > high.x or hi.x < low.x or lo.y > high.y or hi.y < low.y or lo.z > high.z or hi.z < low.z:
				continue
			var jet: RefCounted = jets[j]
			if jet.crashed:
				continue
			var hit: Vector2 = hit_on(jet, p0, p1, from_positions[j], from_orientations[j])
			if hit.x >= 0.0 and hit.x < first:
				first = hit.x
				hit_jet = j
				hit_part = int(hit.y)
		if minf(p0.y, p1.y) <= solid_top:
			var ground: float = world._first_hit(p0, p1, 0.0)
			if ground >= 0.0 and ground < first:
				first = ground
				hit_jet = -1
		var end: Dictionary = {}
		if first <= 1.0:
			end = {"id": ids[i], "shooter": shooter, "at": p0.lerp(p1, first), "share": first, "tick": world.tick}
			if hit_jet >= 0:
				end["how"] = End.HIT
				end["jet"] = hit_jet
				end["part"] = hit_part
				end["damage"] = type.damage
				jets[hit_jet].take_hit(hit_part, type.damage)
			else:
				end["how"] = End.GROUND
		elif ages[i] + 1 >= type.lifetime_ticks:
			end = {"id": ids[i], "shooter": shooter, "how": End.SPENT, "at": p1, "share": 1.0, "tick": world.tick}
		if not end.is_empty():
			ends.append(end)
			continue
		ids[keep] = ids[i]
		shooters[keep] = shooter
		types[keep] = types[i]
		ages[keep] = ages[i] + 1
		positions[keep] = p1
		velocities[keep] = next[1]
		keep += 1
	_resize(keep)


## The same tick through the native module: this script works out each
## round's wind (wind_at may be any wind field's) and hands over the rounds,
## the gun types, the jets' boxes and the ground; the module calls back to
## check a path against a jet and for a jet to take a hit.
func _step_native(world: RefCounted, from_positions: PackedVector3Array, from_orientations: Array,
		lows: PackedVector3Array, highs: PackedVector3Array, solid_top: float, calm: bool) -> void:
	var drags := PackedFloat64Array()
	var lifetimes := PackedInt32Array()
	var damages: Array = []
	for type in world.gun_types:
		drags.append(type.drag_per_m)
		lifetimes.append(type.lifetime_ticks)
		damages.append(type.damage)
	var winds := PackedVector3Array()
	if not calm:
		winds.resize(ids.size())
		for i in ids.size():
			winds[i] = world.wind.wind_at(positions[i], world.tick)
	var structures: RefCounted = world.structures
	var carrier: Array = []
	if structures.has_carrier:
		carrier = [structures.deck_centre, structures.deck_right, structures.deck_forward, structures.deck_width,
			structures.deck_length, structures.hull_bottom]
	var jets: Array = world.jets
	var out: Array = _stepper.step([ids, shooters, types, ages, positions, velocities], [drags, lifetimes, damages],
		winds, lows, highs, world.terrain._walker, carrier, SimConstants.DT, solid_top, world.tick,
		func(j: int, p0: Vector3, p1: Vector3) -> Vector2:
			var jet: RefCounted = jets[j]
			if jet.crashed:
				return Vector2(-1.0, -1.0)
			return hit_on(jet, p0, p1, from_positions[j], from_orientations[j]),
		func(j: int, part: int, damage: Variant) -> void:
			jets[j].take_hit(part, damage))
	ids = out[0]
	shooters = out[1]
	types = out[2]
	ages = out[3]
	positions = out[4]
	velocities = out[5]
	ends.append_array(out[6])


## Where a round's path this tick, p0 to p1, first meets a jet's hitboxes:
## Vector2(fraction of the tick, part), or (-1, -1). The jet moved from
## (from_position, from_orientation) to where it is now during the same tick,
## in a straight line at a steady turn rate, so in its own frame the round's
## path is a gentle curve: cut into enough straight pieces that none strays
## from it by more than BEND.
static func hit_on(jet: RefCounted, p0: Vector3, p1: Vector3, from_position: Vector3, from_orientation: Quaternion) -> Vector2:
	var com: Vector3 = jet.center_of_mass
	var reach: float = jet.hitboxes.bound + com.length() + BEND
	# Quick check: does the path ever come within reach of the jet's centre?
	var r0: Vector3 = p0 - from_position
	var closing: Vector3 = (p1 - jet.position) - r0
	var span: float = closing.length_squared()
	var s: float = 0.0 if span == 0.0 else clampf(-r0.dot(closing) / span, 0.0, 1.0)
	if (r0 + closing * s).length() > reach:
		return Vector2(-1.0, -1.0)
	# How far a piece strays from the curve: at most (turn² × the round's
	# farthest distance from the jet's centre + 2 × turn × its travel past the
	# jet) / 8 per piece², so enough pieces keep it inside BEND.
	# The turn's angle from the rotation's vector part, sin(angle / 2): the
	# quaternions' dot product rounds to 1 for slow turns in 32-bit floats.
	var rel: Quaternion = from_orientation.inverse() * jet.orientation
	var turn: float = 2.0 * asin(clampf(Vector3(rel.x, rel.y, rel.z).length(), 0.0, 1.0))
	var far: float = maxf(r0.length(), (p1 - jet.position).length())
	var pieces: int = clampi(ceili(sqrt((turn * turn * far + 2.0 * turn * closing.length()) / (8.0 * BEND))), 1, 64)
	var before: Vector3 = from_orientation.inverse() * r0 + com
	for k in range(1, pieces + 1):
		var f: float = float(k) / pieces
		var place: Vector3 = from_position.lerp(jet.position, f)
		var turned: Quaternion = from_orientation.slerp(jet.orientation, f)
		var after: Vector3 = turned.inverse() * (p0.lerp(p1, f) - place) + com
		var hit: Vector2 = jet.hitboxes.first_hit(before, after, BEND)
		if hit.x >= 0.0:
			return Vector2((k - 1 + hit.x) / pieces, hit.y)
		before = after
	return Vector2(-1.0, -1.0)


func clear() -> void:
	_resize(0)
	ends.clear()


func write_state(out: PackedFloat64Array) -> void:
	var n: int = ids.size()
	var base: int = out.size()
	out.resize(base + 1 + n * STATE_SIZE)
	out[base] = float(n)
	for i in n:
		var o: int = base + 1 + i * STATE_SIZE
		var p: Vector3 = positions[i]
		var v: Vector3 = velocities[i]
		out[o] = float(ids[i])
		out[o + 1] = float(shooters[i])
		out[o + 2] = float(types[i])
		out[o + 3] = float(ages[i])
		out[o + 4] = p.x
		out[o + 5] = p.y
		out[o + 6] = p.z
		out[o + 7] = v.x
		out[o + 8] = v.y
		out[o + 9] = v.z


func read_state(src: PackedFloat64Array, offset: int) -> int:
	var n: int = int(src[offset])
	offset += 1
	_resize(n)
	for i in n:
		var o: int = offset + i * STATE_SIZE
		ids[i] = int(src[o])
		shooters[i] = int(src[o + 1])
		types[i] = int(src[o + 2])
		ages[i] = int(src[o + 3])
		positions[i] = Vector3(src[o + 4], src[o + 5], src[o + 6])
		velocities[i] = Vector3(src[o + 7], src[o + 8], src[o + 9])
	ends.clear()
	return offset + n * STATE_SIZE


func _resize(n: int) -> void:
	ids.resize(n)
	shooters.resize(n)
	types.resize(n)
	ages.resize(n)
	positions.resize(n)
	velocities.resize(n)
