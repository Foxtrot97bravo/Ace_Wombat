## Scratch (Operation Poseidon's wip/): whether the airbase radar's line to a
## jet at a height is clear, along a track west to east at z, and where the
## ground in the way is highest.
## Run: godot --headless --path . --script res://wip/radar_line_probe.gd -- [height m] [z]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var height: float = float(args[0]) if args.size() > 0 else 1500.0
	var z: float = float(args[1]) if args.size() > 1 else 300.0
	var world: RefCounted = TestWorlds.front_line()
	var antenna := Vector3(9000.0, world.terrain.height_at(9000.0, -800.0) + 8.0, -800.0)
	var line: String = ""
	var x: float = -16000.0
	while x <= 6000.0:
		var jet := Vector3(x, height, z)
		var hit: float = world.terrain.first_hit(antenna, jet)
		line += "%.0fkm:%s " % [x / 1000.0, "clear" if hit < 0.0 else "blocked"]
		x += 2000.0
	print("antenna at %s; %s" % [antenna, line])
	# The highest ground along the line to a jet 20 km west.
	var far := Vector3(-11000.0, height, z)
	var top: float = -INF
	var top_at := Vector3.ZERO
	for i in 200:
		var p: Vector3 = antenna.lerp(far, i / 200.0)
		var g: float = world.terrain.height_at(p.x, p.z)
		if g - p.y > top:
			top = g - p.y
			top_at = Vector3(p.x, g, p.z)
	print("along the line to (-11 km, %.0f m): the ground rises highest above it by %.0f m, at %s" % [height, top, top_at])
	quit()
