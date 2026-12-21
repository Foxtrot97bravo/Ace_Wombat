## Scratch (Operation Poseidon's wip/): each ground vehicle's steady speed on
## the level at sea level on each surface of its ground table, from its own
## next_speed at full throttle, for the vehicles data's note.
## Run: godot --headless --path . --script res://wip/surface_speed_probe.gd
extends SceneTree

const Vehicle = preload("res://sim/bodies/vehicle.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const DataFiles = preload("res://sim/data_files.gd")


func _initialize() -> void:
	var data: Dictionary = DataFiles.load_json("res://data/ground/vehicles.json")
	var controls: RefCounted = DriveInput.new()
	controls.throttle = 1.0
	for kind in ["tank", "anti_air_vehicle", "scout_car", "supply_truck"]:
		var v: RefCounted = Vehicle.new().configure(kind, data[kind])
		var line: Array = []
		for surface in ["road", "ground", "sand", "crater"]:
			var on: Dictionary = v.cover(surface)
			var speed: float = 0.0
			for i in 120 * 600:
				speed = v.next_speed(speed, controls, on, Vector3.UP, Vector3.FORWARD, 0.0, 1.0 / 120.0)
			line.append("%s %.0f km/h" % [surface, speed * 3.6])
		print("%s: %s" % [kind, ", ".join(line)])
	quit()
