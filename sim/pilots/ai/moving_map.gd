## The jet's moving map: the height of the ground or deck anywhere on the
## map, the same map every player has on screen. Terrain and structures
## never move, and the map holds nothing else: no jets, no weapons, no
## weather. It's the one thing in an AI pilot's picture it can look things
## up in, and all it answers is how high the ground is.
extends RefCounted

var _terrain: RefCounted
var _structures: RefCounted


func _init(terrain: RefCounted, structures: RefCounted) -> void:
	_terrain = terrain
	_structures = structures


## The ground's height at a point on the map, m.
func ground(x: float, z: float) -> float:
	return float(_structures.surface_at(x, z, _terrain)[0])
