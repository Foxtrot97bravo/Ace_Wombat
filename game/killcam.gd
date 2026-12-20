## The 3-second killcam. When a jet dies, it flies the last 3 s again from
## tick history in a world of its own (the same inputs give exactly the same
## flight), finds what killed it and frames it:
## - a gun pass: from behind the shooter, looking down its line of fire at
##   the jet it hit;
## - a missile: chasing the missile down its intercept curve to where it
##   fused, and how far from the jet;
## - the ground: from behind the jet, looking past it at the ground it hit,
##   with whoever was chasing it.
extends RefCounted

const Rounds = preload("res://sim/bodies/rounds.gd")
const Missile = preload("res://sim/bodies/missile.gd")

enum Cause { GUN, MISSILE, TERRAIN, UNKNOWN }
const CAUSE_NAMES: Array[String] = ["gun pass", "missile", "the ground", "unknown"]
const TICKS: int = 360
## The jet chasing one that hit the ground: the nearest live one within this.
const CHASE_M: float = 3000.0
## Where the camera sits: this far back from what it follows (m), and up.
const GUN_BACK_M: float = 25.0
const MISSILE_BACK_M: float = 30.0
const GROUND_BACK_M: float = 60.0
const CAMERA_UP_M: float = 6.0

var victim: int = -1
var death_tick: int = -1
var cause: int = Cause.UNKNOWN
## The shooter, the missile's launcher, or the jet chasing one that hit the ground.
var killer: int = -1
## One per tick, oldest first: {"tick", "jets": Array of Transform3D,
## "rounds": PackedVector3Array, "round_ids", "missiles": {id: position}}.
var frames: Array = []
## A gun pass: the killer's hits on the victim, {"tick", "at", "part"}.
var hits: Array = []
## A missile: its id, its path (the intercept curve), where it fused and how
## far that was from the victim's centre.
var missile_id: int = -1
var missile_path := PackedVector3Array()
var fuse_at := Vector3.ZERO
var fuse_distance: float = -1.0
## The ground: where the jet hit it.
var impact := Vector3.ZERO
## The camera for each frame: [where it is, the point it looks at].
var camera: Array = []
## For each frame: has the killing missile left its rail yet?
var _launched_by: Array = []


## Builds the killcam for the jet `victim_index` that died on tick `death`.
## `make_world` returns a fresh world with the same jets as the one the
## history was recorded in.
func build(history: RefCounted, make_world: Callable, victim_index: int, death: int) -> RefCounted:
	victim = victim_index
	death_tick = death
	var start: int = maxi(history.oldest_tick(), death - TICKS)
	var world: RefCounted = make_world.call()
	world.restore(history.state_at(start))
	var killed_by_round: int = -1
	var killed_by_missile: Dictionary = {}
	for t in range(start + 1, death + 1):
		var was_killed: bool = world.jets[victim].killed
		world.step_flat(history.inputs_at(t))
		var frame: Dictionary = {"tick": world.tick, "jets": [], "rounds": world.rounds.positions.duplicate(),
			"round_ids": world.rounds.ids.duplicate(), "missiles": {}}
		for jet in world.jets:
			frame.jets.append(Transform3D(Basis(jet.orientation), jet.position))
		for missile in world.missiles:
			frame.missiles[missile.id] = missile.position
		frames.append(frame)
		for end in world.rounds.ends:
			if end.how == Rounds.End.HIT and end.jet == victim:
				hits.append({"tick": world.tick, "at": end.at, "part": end.part, "shooter": end.shooter})
				if world.tick == death and not was_killed:
					killed_by_round = end.shooter
		for end in world.missile_ends:
			if end.how == Missile.End.FUSE and end.jet == victim and world.tick == death:
				killed_by_missile = end
	var dead: RefCounted = world.jets[victim]
	if killed_by_round >= 0:
		cause = Cause.GUN
		killer = killed_by_round
		var theirs: Array = []
		for hit in hits:
			if hit.shooter == killer:
				theirs.append(hit)
		hits = theirs
	elif not killed_by_missile.is_empty():
		cause = Cause.MISSILE
		killer = killed_by_missile.launcher
		missile_id = killed_by_missile.id
		fuse_at = killed_by_missile.at
		fuse_distance = killed_by_missile.miss
		for frame in frames:
			if frame.missiles.has(missile_id):
				missile_path.append(frame.missiles[missile_id])
		missile_path.append(fuse_at)
	elif dead.crashed:
		cause = Cause.TERRAIN
		impact = dead.position
		var nearest: float = CHASE_M
		for j in world.jets.size():
			var other: RefCounted = world.jets[j]
			if j != victim and not other.crashed and not other.killed and other.position.distance_to(impact) < nearest:
				nearest = other.position.distance_to(impact)
				killer = j
	_frame()
	return self


## Places the camera for every frame so the cause and the victim are both in
## front of it.
func _frame() -> void:
	camera = []
	_launched_by = []
	var launched_at: int = -1
	for k in frames.size():
		var frame: Dictionary = frames[k]
		_launched_by.append(launched_at >= 0 or frame.missiles.has(missile_id))
		var target: Vector3 = frame.jets[victim].origin
		var from: Vector3 = target
		var back: float = GUN_BACK_M
		match cause:
			Cause.GUN:
				from = frame.jets[killer].origin
			Cause.MISSILE:
				if frame.missiles.has(missile_id):
					from = frame.missiles[missile_id]
					back = MISSILE_BACK_M
					launched_at = k
				elif launched_at < 0:
					from = frame.jets[killer].origin
				else:
					from = fuse_at
					back = MISSILE_BACK_M
			Cause.TERRAIN:
				# Behind the jet, looking past it at the ground it hits.
				from = target
				target = impact
				back = GROUND_BACK_M
		var line: Vector3 = (from - target)
		var away: Vector3 = line.normalized() if line.length() > 1.0 else -(frame.jets[victim].basis * Vector3.FORWARD)
		camera.append([from + away * back + Vector3.UP * CAMERA_UP_M, target])


## The points that must be in view for the cause to read in a frame: the
## victim, and the shooter, the missile (or its launcher before launch) or
## the ground the jet hits.
func cause_points(k: int) -> Array:
	var frame: Dictionary = frames[k]
	var points: Array = [frame.jets[victim].origin]
	match cause:
		Cause.GUN:
			points.append(frame.jets[killer].origin)
		Cause.MISSILE:
			if frame.missiles.has(missile_id):
				points.append(frame.missiles[missile_id])
			elif not _launched_by[k]:
				points.append(frame.jets[killer].origin)
			else:
				points.append(fuse_at)
		Cause.TERRAIN:
			points.append(impact)
	return points


## What killed the jet, in a line.
func caption(names: Array) -> String:
	var by: String = String(names[killer]) if killer >= 0 and killer < names.size() else "nobody"
	match cause:
		Cause.GUN:
			return "Shot down by %s: a gun pass, %d hits" % [by, hits.size()]
		Cause.MISSILE:
			return "Shot down by %s's missile: it fused %.1f m away" % [by, fuse_distance]
		Cause.TERRAIN:
			return "Hit the ground%s" % (" with %s on your tail" % by if killer >= 0 else "")
	return "Down"
