## Tracers as the test range draws them: every round's path through each tick
## it flew, ending exactly where it ended. Read from sim state every tick, so
## a tracer always lies on its round's true path, drop and drag included.
extends RefCounted

## Round id -> the points its tracer runs through, oldest first.
var paths: Dictionary = {}
## Round id -> the tick it ended, for rounds that have.
var ended: Dictionary = {}


## Call once after every sim tick.
func update(world: RefCounted) -> void:
	var rounds: RefCounted = world.rounds
	for end in rounds.ends:
		if paths.has(end.id):
			var path: PackedVector3Array = paths[end.id]
			path.append(end.at)
			paths[end.id] = path
		ended[end.id] = end.tick
	for i in rounds.count():
		var id: int = rounds.ids[i]
		var path: PackedVector3Array = paths.get(id, PackedVector3Array())
		path.append(rounds.positions[i])
		paths[id] = path


## Drops tracers that ended before a tick.
func forget_before(tick: int) -> void:
	for id in ended.keys():
		if ended[id] < tick:
			paths.erase(id)
			ended.erase(id)


## How far a point is from a round's drawn tracer, m (INF with no tracer).
func distance_to(id: int, point: Vector3) -> float:
	var path: PackedVector3Array = paths.get(id, PackedVector3Array())
	var best: float = INF
	for k in range(1, path.size()):
		best = minf(best, point.distance_to(Geometry3D.get_closest_point_to_segment(point, path[k - 1], path[k])))
	return best
