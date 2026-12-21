## The native module (native/): the sim's hottest loops in C++, each giving its
## GDScript version's answers to the bit. It loads the module itself, so
## headless runs need no editor import step; where there is no library for
## the platform, the GDScript versions run instead.
extends RefCounted

const EXTENSION: String = "res://native/ace_wombat_native.gdextension"

static var _tried: bool = false
## changes()' answers: script -> {method -> bool}.
static var _changed: Dictionary = {}


## Whether the module is loaded, loading it the first time it is asked.
static func loaded() -> bool:
	if ClassDB.class_exists("TerrainWalker"):
		return true
	if not _tried:
		_tried = true
		if FileAccess.file_exists(EXTENSION):
			GDExtensionManager.load_extension(EXTENSION)
	return ClassDB.class_exists("TerrainWalker")


## A native terrain walker, or null without the module.
static func terrain_walker() -> Object:
	return ClassDB.instantiate("TerrainWalker") if loaded() else null


## A native stepper for gun rounds (rounds.gd), or null without the module
## or in a build of it from before it had one.
static func rounds_stepper() -> Object:
	return ClassDB.instantiate("RoundsStepper") if loaded() and ClassDB.class_exists("RoundsStepper") else null


## A native looker for crews' looks (sight.gd), or null without the module or
## in a build of it from before it had one.
static func sight_looker() -> Object:
	return ClassDB.instantiate("SightLooker") if loaded() and ClassDB.class_exists("SightLooker") else null


## Native surfaces for what lies under a point (structures.gd), or null
## without the module or in a build of it from before it had them.
static func ground_surfaces() -> Object:
	return ClassDB.instantiate("GroundSurfaces") if loaded() and ClassDB.class_exists("GroundSurfaces") else null


## A native drive for a ground vehicle's tick on the ground (vehicle.gd), or
## null without the module or in a build of it from before it had one.
static func vehicle_drive() -> Object:
	return ClassDB.instantiate("VehicleDrive") if loaded() and ClassDB.class_exists("VehicleDrive") else null


## A native follower for road drivers' controls (road_driver.gd), or null
## without the module or in a build of it from before it had one.
static func route_follower() -> Object:
	return ClassDB.instantiate("RouteFollower") if loaded() and ClassDB.class_exists("RouteFollower") else null


## Whether a script, or one it extends, changes a method its first base has
## (it's listed more than once): such an object's work stays in GDScript,
## since the native code does what the base script does. Worked out once a
## script and method.
static func changes(script: Script, method: String) -> bool:
	if not _changed.has(script):
		_changed[script] = {}
	var known: Dictionary = _changed[script]
	if not known.has(method):
		var count: int = 0
		for m in script.get_script_method_list():
			if m.name == method:
				count += 1
		known[method] = count > 1
	return known[method]
