## The light fighter's model (art/light_fighter) against the physics. Its
## landmarks must be where the sim's airframe has them, its moving parts must
## travel as far and as long as the sim's, its rails and pylons must be where
## the sim fires and drops from, and the hitboxes must fit its shape. Posed
## from the sim, its wheels must sit on the runway where the physics puts them
## and its control surfaces must move the way the sim's do.
extends RefCounted

const JetFactory = preload("res://sim/jet_factory.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const JetModel = preload("res://game/models/jet_model.gd")
const Hitboxes = preload("res://sim/world/hitboxes.gd")
const BackwardSurfacesModel = preload("res://tests/controls/backward_surfaces_model.gd")
const StiffLegsModel = preload("res://tests/controls/stiff_legs_model.gd")

const STAGE: String = "Models: light fighter"
const TESTS: Array[String] = [
	"test_model_matches_the_physics",
	"test_parts_follow_the_sim",
	"test_hitboxes_fit_the_model",
]

const AIRFRAME: String = "light_fighter"
## The brief: the nose, tail, wingtips, fin tip, wheels and hook within about
## 10 cm; rails and pylons where the physics fires and drops from.
const LANDMARK_M: float = 0.10
const MOUNT_M: float = 0.01
## The gun ports flush with the nose's skin.
const PORT_M: float = 0.03
const TRIANGLES: Vector2i = Vector2i(30000, 50000)
const TEXTURE_SIZE: int = 2048
const REQUIRED: Array[String] = [
	"body", "canopy", "nozzle",
	"aileron_left", "aileron_right", "elevator_left", "elevator_right", "rudder",
	"gear_nose_leg_upper", "gear_nose_leg_lower", "gear_nose_wheel", "gear_nose_doors",
	"gear_main_left_leg_upper", "gear_main_left_leg_lower", "gear_main_left_wheel", "gear_main_left_doors",
	"gear_main_right_leg_upper", "gear_main_right_leg_lower", "gear_main_right_wheel", "gear_main_right_doors",
	"hook",
	"missile_rail_wingtip_left", "missile_rail_wingtip_right", "missile_rail_wing_left", "missile_rail_wing_right",
	"pylon_wing_left", "pylon_wing_right", "pylon_centreline",
]
## The sim's rails, in order, and the model's.
const RAILS: Array[String] = ["missile_rail_wingtip_left", "missile_rail_wingtip_right", "missile_rail_wing_left", "missile_rail_wing_right"]
const PYLONS: Dictionary = {"left wing": "pylon_wing_left", "right wing": "pylon_wing_right", "centreline": "pylon_centreline"}

## Parked on the runway: how long to let it settle, and how close each wheel
## must sit to the runway.
const SETTLE_TICKS: int = 360
const ON_THE_RUNWAY_M: float = 0.03
## Taxiing: how far, with how much rudder, and how close the nose wheel's
## turn and every wheel's roll must be to the sim's.
const TAXI_TICKS: int = 600
const STEER_DEG: float = 0.5
const ROLL_SHARE: float = 0.02
## Hitbox fit, measured on the model's triangles: the share of each part's
## skin area inside the hitboxes (grown 5 cm, sampled about every 4 cm), and
## how far past its skin each part's hitboxes may reach on average and at the
## 95th percentile (rays in 32 directions round each cut across the fuselage;
## a ray meets the skin where it crosses it or passes within 2 cm of it).
const GROW_M: float = 0.05
const SAMPLE_M: float = 0.04
const NEAR_M: float = 0.02
const RAYS: int = 32
const COVERED: Dictionary = {"fuselage": 0.99, "canopy": 0.95, "wings": 0.99}
const OVERSHOOT_MEAN_M: float = 0.10
const OVERSHOOT_P95_M: float = 0.25


# --- Landmarks, parts and travel ---

## The model against the sim's light fighter: every named part there, the
## landmarks within 10 cm, rails and pylons within 1 cm, the gear and hook
## animations as long as the sim's travel, the control limits the sim's, and
## the triangle and texture budget. Control: the same model against the heavy
## interceptor's numbers.
func test_model_matches_the_physics() -> Dictionary:
	var model: Node3D = JetModel.new()
	var built: bool = model.build(AIRFRAME)
	var jet: RefCounted = JetFactory.create(AIRFRAME)
	var problems: Array = _check_against(model, jet) if built else ["the model didn't load"]
	var control: Array = _check_against(model, JetFactory.create("heavy_interceptor")) if built else []
	var caught: bool = control.size() > 0
	var stats: Dictionary = _budget(model) if built else {"triangles": 0, "materials": 0, "textures": []}
	model.free()
	var passed: bool = built and problems.is_empty() and caught
	return {
		"name": "Model matches the physics",
		"passed": passed,
		"detail": "all %d named parts there; nose, tail, wingtips, fin tip, wheels (gear down) and hook (hook down) within %.0f cm of the sim's light fighter, rails and pylons within %.0f cm of where it fires and drops from (the centreline pylon where the model hangs it, 1.6 m under the centre of mass); the gun ports within %.0f cm of the nose's skin; gear down in %.1f s and hook down in %.1f s as the sim's travel; ailerons, elevators, rudder and nose wheel to the sim's limits; %d triangles, %d materials, textures %s%s; control: the same model against the heavy interceptor's numbers was off on %d checks, and %s" % [
			REQUIRED.size(), LANDMARK_M * 100.0, MOUNT_M * 100.0, PORT_M * 100.0, jet.gear_transit_time, jet.hook_transit_time,
			stats.triangles, stats.materials, ", ".join(stats.textures),
			"" if problems.is_empty() else "; WRONG: " + "; ".join(problems.slice(0, 6)),
			control.size(), "was caught" if caught else "was NOT caught"],
	}


## Everything that must agree between a model and a sim jet. Returns what
## doesn't, in words.
static func _check_against(model: Node3D, jet: RefCounted) -> Array:
	var problems: Array = []
	for name in REQUIRED:
		if not model.parts.has(name):
			problems.append("no %s" % name)
	if not problems.is_empty():
		return problems
	# Gear and hook fully out, nothing squeezed.
	var probe: RefCounted = JetFactory.create(AIRFRAME)
	probe.gear_position = 1.0
	probe.hook_position = 1.0
	model.pose(probe, Transform3D.IDENTITY)
	var root: Node3D = model.scene
	var body: PackedVector3Array = _points(model, ["body", "nozzle"])
	var fin: PackedVector3Array = _points(model, ["fin", "rudder"])
	var wings: PackedVector3Array = _points(model, ["wing_left", "wing_right", "aileron_left", "aileron_right"])
	var points: Array = jet.airframe_points
	_near(problems, "nose tip", _extreme(body, Vector3.FORWARD), points[0], LANDMARK_M)
	if absf(_extreme(body, Vector3.BACK).z - points[1].z) > LANDMARK_M:
		problems.append("tail %.2f m off" % absf(_extreme(body, Vector3.BACK).z - points[1].z))
	_near(problems, "left wingtip", _extreme(wings, Vector3.LEFT), points[2], LANDMARK_M)
	_near(problems, "right wingtip", _extreme(wings, Vector3.RIGHT), points[3], LANDMARK_M)
	_near(problems, "fin tip", _extreme(fin, Vector3.UP), points[4], LANDMARK_M)
	for strut in jet.gear:
		var wheel: String = JetModel.STRUTS.get(strut.name, "") + "_wheel"
		if not model.parts.has(wheel):
			problems.append("no wheel for the %s gear" % strut.name)
			continue
		var bottom: Vector3 = strut.attach + Vector3(0.0, -strut.stroke, 0.0)
		_near(problems, "%s wheel" % strut.name, _extreme(_points(model, [wheel]), Vector3.DOWN), bottom, LANDMARK_M)
	var hook: PackedVector3Array = _points(model, ["hook"])
	var pivot: Vector3 = _in_body(model.parts["hook"], root).origin
	_near(problems, "hook pivot", pivot, jet.hook_pivot, LANDMARK_M)
	var tip := pivot
	for p in hook:
		if p.distance_to(pivot) > tip.distance_to(pivot):
			tip = p
	_near(problems, "hook tip", tip, jet.hook_tip, LANDMARK_M)
	for i in mini(jet.missile_rails.size(), RAILS.size()):
		_near(problems, RAILS[i], _in_body(model.parts[RAILS[i]], root).origin, jet.missile_rails[i], MOUNT_M)
	for pylon in jet.pylons:
		var part: String = PYLONS.get(pylon.name, "")
		if part == "" or not model.parts.has(part):
			problems.append("no model pylon for the %s pylon" % pylon.name)
			continue
		_near(problems, part, _in_body(model.parts[part], root).origin, pylon.position, MOUNT_M)
	# The gun ports flush with the skin: along the line out from the jet's axis
	# through each port, the skin within PORT_M of it.
	var skin: PackedVector3Array = _triangles(model, ["body", "nozzle", "canopy"])
	for k in jet.gun_ports.size():
		var port: Vector3 = jet.gun_ports[k]
		var out := Vector2(port.x, port.y)
		var reach: float = _reach(_cut(skin, 2, port.z), 0, 1, Vector2.ZERO, out.normalized()) if out.length() > 0.0 else 0.0
		if absf(reach - out.length()) > PORT_M:
			problems.append("gun port %d %.2f m from the skin" % [k + 1, absf(reach - out.length())])
	# Travel and limits.
	if model._gear_down == null or absf(model._gear_down.length - jet.gear_transit_time) > 0.01:
		problems.append("gear_down isn't %.1f s" % jet.gear_transit_time)
	if model._hook_down == null or absf(model._hook_down.length - jet.hook_transit_time) > 0.01:
		problems.append("hook_down isn't %.1f s" % jet.hook_transit_time)
	var limits: Dictionary = {
		"aileron_left": jet.aileron_max, "aileron_right": jet.aileron_max,
		"elevator_left": jet.elevator_max, "elevator_right": jet.elevator_max, "rudder": jet.rudder_max,
	}
	for part in limits:
		var degrees: float = float(JetModel._extras(model.parts[part]).get("max_deflection_degrees", -1.0))
		if absf(degrees - rad_to_deg(limits[part])) > 0.01:
			problems.append("%s swings %.0f°, the sim %.0f°" % [part, degrees, rad_to_deg(limits[part])])
	var steering: float = float(JetModel._extras(model.parts["gear_nose_leg_lower"]).get("steering_degrees", -1.0))
	if absf(steering - rad_to_deg(jet.nose_steering_max)) > 0.01:
		problems.append("nose wheel steers %.0f°, the sim %.0f°" % [steering, rad_to_deg(jet.nose_steering_max)])
	for strut in jet.gear:
		var lower: String = JetModel.STRUTS.get(strut.name, "") + "_leg_lower"
		var leg: Node3D = model.parts.get(lower)
		var travel: float = float(JetModel._extras(leg).get("compression_travel_m", -1.0)) if leg != null else -1.0
		if absf(travel - strut.stroke) > 0.005:
			problems.append("%s leg squeezes %.2f m, the sim %.2f m" % [strut.name, travel, strut.stroke])
	return problems


static func _near(problems: Array, what: String, model_point: Vector3, sim_point: Vector3, within: float) -> void:
	var off: float = model_point.distance_to(sim_point)
	if off > within:
		problems.append("%s %.2f m off" % [what, off])


## Triangles, materials and texture sizes.
static func _budget(model: Node3D) -> Dictionary:
	var triangles: int = 0
	var materials: Dictionary = {}
	var textures: Dictionary = {}
	for name in model.parts:
		var mesh_node: MeshInstance3D = model.parts[name] as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		for s in mesh_node.mesh.get_surface_count():
			var arrays: Array = mesh_node.mesh.surface_get_arrays(s)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			triangles += indices.size() / 3 if indices.size() > 0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			var material: Material = mesh_node.mesh.surface_get_material(s)
			if material != null:
				materials[material] = true
				if material is StandardMaterial3D:
					for texture in [material.albedo_texture, material.normal_texture, material.roughness_texture]:
						if texture != null:
							textures["%d×%d" % [texture.get_width(), texture.get_height()]] = true
	return {"triangles": triangles, "materials": materials.size(), "textures": textures.keys()}


# --- Moving parts ---

## Posed from the sim: every control surface turns by the sim's angle and its
## trailing edge goes the way the sim's does (the left aileron down and the
## right one up for a right roll, both elevators up for nose up, the rudder
## right for nose right); parked on the runway, every wheel sits on it, its
## leg squeezed as far as the sim's strut; taxiing, the nose wheel turns as
## far as the sim steers it and every wheel rolls as far as the jet goes.
## Controls: a model with its surfaces turning the wrong way, and one whose
## legs never squeeze.
func test_parts_follow_the_sim() -> Dictionary:
	var real: Dictionary = _follow(JetModel)
	var backward: Dictionary = _follow(BackwardSurfacesModel)
	var stiff: Dictionary = _follow(StiffLegsModel)
	var caught_backward: bool = not backward.problems.is_empty()
	var caught_stiff: bool = not stiff.problems.is_empty()
	var passed: bool = real.problems.is_empty() and caught_backward and caught_stiff
	return {
		"name": "Parts follow the sim",
		"passed": passed,
		"detail": "all five control surfaces turned by the sim's angles (within %.2f°) the sim's way; parked on the runway every wheel sat within %.1f cm of it (the legs squeezed %s); taxiing %.0f m with right rudder, the nose wheel turned as far as the sim steered it (within %.2f°) and every wheel rolled as far as the jet went (within %.1f%%)%s; controls: surfaces turning the wrong way got %d wrong, and legs that never squeeze left the wheels %.0f cm in the runway, and %s" % [
			real.surface_error_deg, 100.0 * real.worst_wheel_m, real.squeezes, real.taxi_m, real.steer_error_deg,
			100.0 * real.roll_error, "" if real.problems.is_empty() else "; WRONG: " + "; ".join(real.problems.slice(0, 5)),
			backward.problems.size(), 100.0 * stiff.worst_wheel_m, "both were caught" if caught_backward and caught_stiff else "NOT both caught"],
	}


static func _follow(model_script: GDScript) -> Dictionary:
	var out: Dictionary = {"problems": [], "surface_error_deg": 0.0, "worst_wheel_m": 0.0, "squeezes": "",
		"taxi_m": 0.0, "steer_error_deg": 0.0, "roll_error": 0.0}
	var model: Node3D = model_script.new()
	if not model.build(AIRFRAME):
		out.problems.append("the model didn't load")
		return out
	var jet: RefCounted = JetFactory.create(AIRFRAME)
	var root: Node3D = model.scene
	# Control surfaces, one at a time, each way.
	var cases: Array = [
		["aileron", 1.0, "aileron_left", Vector3.DOWN], ["aileron", 1.0, "aileron_right", Vector3.UP],
		["elevator", 1.0, "elevator_left", Vector3.UP], ["elevator", 1.0, "elevator_right", Vector3.UP],
		["rudder", 1.0, "rudder", Vector3.RIGHT],
	]
	for c in cases:
		for direction in [1.0, -1.0]:
			jet.aileron = 0.0
			jet.elevator = 0.0
			jet.rudder = 0.0
			model.pose(jet, Transform3D.IDENTITY)
			var before: Transform3D = _in_body(model.parts[c[2]], root)
			var skin_before: PackedVector3Array = _points(model, [c[2]])
			var aftmost: int = 0
			for i in skin_before.size():
				if skin_before[i].z > skin_before[aftmost].z:
					aftmost = i
			var angle: float = 0.25 * direction
			jet.set(c[0], angle)
			model.pose(jet, Transform3D.IDENTITY)
			var after: Transform3D = _in_body(model.parts[c[2]], root)
			var skin_after: PackedVector3Array = _points(model, [c[2]])
			var centre_before: Vector3 = skin_before[aftmost]
			var centre_after: Vector3 = skin_after[aftmost]
			var turned: float = rad_to_deg((before.basis.get_rotation_quaternion().inverse() * after.basis.get_rotation_quaternion()).get_angle())
			var error: float = absf(turned - rad_to_deg(absf(angle)))
			out.surface_error_deg = maxf(out.surface_error_deg, error)
			var way: Vector3 = c[3] * direction
			if error > 0.05:
				out.problems.append("%s turned %.2f° for %.2f°" % [c[2], turned, rad_to_deg(absf(angle))])
			if (centre_after - centre_before).dot(way) <= 0.0:
				out.problems.append("%s went the wrong way for %s %+.2f" % [c[2], c[0], angle])
	jet.aileron = 0.0
	jet.elevator = 0.0
	jet.rudder = 0.0
	# Parked on the runway.
	var world: RefCounted = TestWorlds.airfield()
	var parked: RefCounted = JetFactory.create(AIRFRAME)
	world.add_jet(parked)
	var heading: Vector3 = world.structures.runway_heading
	var main: Dictionary = parked.gear[parked.gear.size() - 1]
	parked.place(world.structures.runway_threshold + heading * 60.0 + Vector3.UP * (main.stroke - main.attach.y),
		Vector3.ZERO, Quaternion(Vector3.UP, atan2(-heading.x, -heading.z)))
	parked.lower_gear()
	parked.core_spool = 0.0
	parked.measure(world)
	for k in SETTLE_TICKS:
		world.step([])
		model.advance(parked, world)
	model.pose(parked, Transform3D(Basis(parked.orientation), parked.position))
	var squeezes: PackedStringArray = []
	for strut in model._struts:
		squeezes.append("%s %.2f m" % [strut.name, strut.squeeze])
		var wheel: Node3D = strut.wheel
		var lowest: Vector3 = _extreme(_world_points(model, wheel), Vector3.DOWN)
		var ground: float = world.structures.surface_at(lowest.x, lowest.z, world.terrain)[0]
		var off: float = absf(lowest.y - ground)
		out.worst_wheel_m = maxf(out.worst_wheel_m, off)
		if off > ON_THE_RUNWAY_M:
			out.problems.append("the %s wheel is %.1f cm %s the runway" % [strut.name, 100.0 * off, "above" if lowest.y > ground else "in"])
	out.squeezes = ", ".join(squeezes)
	# Taxiing with right rudder: the nose wheel's turn and every wheel's roll.
	var input := SimInput.new()
	input.throttle = 0.35
	input.yaw = 0.6
	var start: Vector3 = parked.position
	var rolled: Dictionary = {}
	for strut in model._struts:
		rolled[strut.name] = 0.0
	var travelled: float = 0.0
	var wheel_travel: Dictionary = {}
	for strut in model._struts:
		wheel_travel[strut.name] = 0.0
	for k in TAXI_TICKS:
		var was: Vector3 = parked.position
		var last_roll: Dictionary = {}
		var last_at: Dictionary = {}
		model.pose(parked, Transform3D(Basis(parked.orientation), parked.position))
		for strut in model._struts:
			last_roll[strut.name] = strut.roll
			last_at[strut.name] = _wheel_centre(model, strut.wheel)
		world.step([input])
		model.advance(parked, world)
		model.pose(parked, Transform3D(Basis(parked.orientation), parked.position))
		travelled += (parked.position - was).length()
		for strut in model._struts:
			rolled[strut.name] += wrapf(strut.roll - last_roll[strut.name], -PI, PI)
			# How far the wheel's hub moved along the way the wheel points.
			var hub: Transform3D = model.transform * model.scene.transform * _in_body(strut.wheel, model.scene)
			var leg: Transform3D = model.transform * model.scene.transform * _in_body(strut.lower, model.scene)
			var pointing: Vector3 = (leg.basis * Vector3.FORWARD)
			pointing = Vector3(pointing.x, 0.0, pointing.z).normalized()
			wheel_travel[strut.name] += (hub.origin - last_at[strut.name]).dot(pointing)
	out.taxi_m = travelled
	for strut in model._struts:
		var expected: float = -wheel_travel[strut.name] / strut.radius
		var share: float = absf(rolled[strut.name] - expected) / absf(expected)
		out.roll_error = maxf(out.roll_error, share)
		if share > ROLL_SHARE:
			out.problems.append("the %s wheel rolled %.0f%% off" % [strut.name, 100.0 * share])
		if strut.steers:
			var lower: Node3D = strut.lower
			var rest_forward: Vector3 = model._rest[lower].basis * Vector3.FORWARD
			var now_forward: Vector3 = lower.transform.basis * Vector3.FORWARD
			var turned: float = rad_to_deg(atan2(now_forward.x, -now_forward.z) - atan2(rest_forward.x, -rest_forward.z))
			var error: float = absf(turned - rad_to_deg(parked.nose_steering()))
			out.steer_error_deg = error
			if error > STEER_DEG or absf(parked.nose_steering()) < deg_to_rad(1.0):
				out.problems.append("the nose wheel turned %.2f° for the sim's %.2f°" % [turned, rad_to_deg(parked.nose_steering())])
	if (parked.position - start).length() < 5.0:
		out.problems.append("the jet didn't taxi")
	model.free()
	return out


# --- Hitboxes ---

## The sim's hitboxes over the model: the share of the fuselage's, canopy's
## and wings' skin inside them, and how far past the skin they reach, round
## each fuselage section and along each wing's chord and thickness. Control:
## the hitboxes the light fighter had before the model, a capsule and two
## boxes.
func test_hitboxes_fit_the_model() -> Dictionary:
	var model: Node3D = JetModel.new()
	if not model.build(AIRFRAME):
		return {"name": "Hitboxes fit the model", "passed": false, "detail": "the model didn't load"}
	var jet: RefCounted = JetFactory.create(AIRFRAME)
	model.pose(jet, Transform3D.IDENTITY)
	var real: Dictionary = _fit(model, jet.hitboxes)
	var old := Hitboxes.new().configure({
		"fuselage_from_m": [0.0, 0.0, -6.9], "fuselage_to_m": [0.0, -0.1, 5.7], "fuselage_radius_m": 0.9,
		"engine_from_z_m": 2.0,
		"wings": [{"centre_m": [-3.25, -0.2, 1.8], "size_m": [4.5, 0.35, 3.2]}, {"centre_m": [3.25, -0.2, 1.8], "size_m": [4.5, 0.35, 3.2]}],
	})
	var control: Dictionary = _fit(model, old)
	model.free()
	var caught: bool = not control.problems.is_empty()
	var passed: bool = real.problems.is_empty() and caught
	return {
		"name": "Hitboxes fit the model",
		"passed": passed,
		"detail": "measured on the model's triangles: inside the hitboxes (grown %.0f cm) are %.1f%% of the fuselage's skin area, %.1f%% of the canopy's and %.1f%% of the wings' and ailerons' (limits %.0f%%, %.0f%% and %.0f%%); each part's hitboxes reach past its skin %.1f cm on average and %.1f cm at the 95th percentile (limits %.0f and %.0f cm), over %d rays round %d cuts across the fuselage and %d across the wings; the fin and tailplanes aren't hitboxes, as the damage model has no tail part%s; control: the hitboxes from before the model covered %.1f%% of the fuselage's skin and %.1f%% of the wings' and reached %.1f cm past the skin on average, and %s" % [
			GROW_M * 100.0, 100.0 * real.fuselage, 100.0 * real.canopy, 100.0 * real.wings,
			100.0 * COVERED.fuselage, 100.0 * COVERED.canopy, 100.0 * COVERED.wings,
			100.0 * real.mean, 100.0 * real.p95, 100.0 * OVERSHOOT_MEAN_M, 100.0 * OVERSHOOT_P95_M,
			real.rays, real.sections, real.stations, "" if real.problems.is_empty() else "; WRONG: " + "; ".join(real.problems),
			100.0 * control.fuselage, 100.0 * control.wings, 100.0 * control.mean, "was caught" if caught else "was NOT caught"],
	}


static func _fit(model: Node3D, boxes: RefCounted) -> Dictionary:
	var body: PackedVector3Array = _triangles(model, ["body", "nozzle"])
	var canopy: PackedVector3Array = _triangles(model, ["canopy"])
	var wings: PackedVector3Array = _triangles(model, ["wing_left", "wing_right", "aileron_left", "aileron_right"])
	var out: Dictionary = {"problems": [], "fuselage": _covered(boxes, body), "canopy": _covered(boxes, canopy),
		"wings": _covered(boxes, wings)}
	for part in COVERED:
		if out[part] < COVERED[part]:
			out.problems.append("%.1f%% of the %s's skin inside (needs %.0f%%)" % [100.0 * out[part], part, 100.0 * COVERED[part]])
	# Past the skin: each part's hitboxes against that part's skin, so a ray out
	# of the fuselage's side at the wing root isn't counted as overshooting
	# while it's inside the wing. Cut the fuselage across every 25 cm; from the
	# middle of each cut, in 32 directions round it, how much farther the
	# fuselage's hitboxes reach than the farthest skin the ray meets.
	var fuselage_boxes: RefCounted = _only(boxes, true, 0)
	var skin: PackedVector3Array = body + canopy
	var overshoot := PackedFloat64Array()
	var sections: int = 0
	var z: float = -7.4
	while z < 6.4:
		var cut: PackedVector3Array = _cut(skin, 2, z)
		if not cut.is_empty():
			sections += 1
			var low: float = INF
			var high: float = -INF
			for p in cut:
				low = minf(low, p.y)
				high = maxf(high, p.y)
			var middle := Vector2(0.0, 0.5 * (low + high))
			for k in RAYS:
				var angle: float = TAU * (float(k) + 0.5) / float(RAYS)
				var way := Vector2(sin(angle), cos(angle))
				var reach_skin: float = _reach(cut, 0, 1, middle, way)
				if reach_skin <= 0.0:
					continue
				var reach_box: float = 0.0
				while reach_box < 3.0 and fuselage_boxes.part_at(Vector3(way.x * reach_box, middle.y + way.y * reach_box, z)) >= 0:
					reach_box += 0.01
				overshoot.append(maxf(reach_box - reach_skin, 0.0))
		z += 0.25
	# Along each wing: cut it across the span every 25 cm, and how far its
	# hitbox reaches past the cut's leading edge, trailing edge and top.
	var stations: int = 0
	var x: float = 0.8
	while x < 5.4:
		for side in [-1.0, 1.0]:
			var cut: PackedVector3Array = _cut(wings, 0, side * x)
			if cut.size() < 4:
				continue
			stations += 1
			var wing_box: RefCounted = _only(boxes, false, int(side))
			var lead: float = INF
			var trail: float = -INF
			var top: float = -INF
			var bottom: float = INF
			for p in cut:
				lead = minf(lead, p.z)
				trail = maxf(trail, p.z)
				top = maxf(top, p.y)
				bottom = minf(bottom, p.y)
			var middle_y: float = 0.5 * (top + bottom)
			var middle_z: float = 0.5 * (lead + trail)
			var ahead: float = 0.0
			while ahead < 2.0 and wing_box.part_at(Vector3(side * x, middle_y, lead - ahead)) >= 0:
				ahead += 0.01
			var behind: float = 0.0
			while behind < 2.0 and wing_box.part_at(Vector3(side * x, middle_y, trail + behind)) >= 0:
				behind += 0.01
			var above: float = 0.0
			while above < 1.0 and wing_box.part_at(Vector3(side * x, top + above, middle_z)) >= 0:
				above += 0.01
			overshoot.append(ahead)
			overshoot.append(behind)
			overshoot.append(above)
		x += 0.25
	var sorted: Array = Array(overshoot)
	sorted.sort()
	var mean: float = 0.0
	for o in sorted:
		mean += o
	mean /= maxf(float(sorted.size()), 1.0)
	var p95: float = sorted[int(0.95 * (sorted.size() - 1))] if not sorted.is_empty() else 0.0
	out["mean"] = mean
	out["p95"] = p95
	out["sections"] = sections
	out["stations"] = stations
	out["rays"] = sorted.size()
	if mean > OVERSHOOT_MEAN_M:
		out.problems.append("they reach %.1f cm past the skin on average" % (100.0 * mean))
	if p95 > OVERSHOOT_P95_M:
		out.problems.append("they reach %.1f cm past the skin at the 95th percentile" % (100.0 * p95))
	return out


## The same hitboxes cut down to the fuselage's (fuselage true), or to the
## wing on one side (side −1 left, +1 right).
static func _only(boxes: RefCounted, fuselage: bool, side: int) -> RefCounted:
	var out: RefCounted = Hitboxes.new()
	out.engine_from_z = boxes.engine_from_z
	out.bound = boxes.bound
	if fuselage:
		out.capsules = boxes.capsules.duplicate()
		out.blocks = boxes.blocks.duplicate()
	else:
		for wing in boxes.wings:
			if signf(wing.root) == float(side):
				out.wings.append(wing)
	return out


## The share of a skin's area inside the hitboxes grown GROW_M: each triangle
## split into n² equal pieces about SAMPLE_M across, each counted at its centre.
static func _covered(boxes: RefCounted, tris: PackedVector3Array) -> float:
	var inside: float = 0.0
	var total: float = 0.0
	for i in range(0, tris.size(), 3):
		var a: Vector3 = tris[i]
		var ab: Vector3 = tris[i + 1] - a
		var ac: Vector3 = tris[i + 2] - a
		var area: float = 0.5 * ab.cross(ac).length()
		var n: int = maxi(1, ceili(sqrt(area) / SAMPLE_M))
		var piece: float = area / float(n * n)
		for u in n:
			for v in n - u:
				total += piece
				if boxes.part_at(a + ab * ((u + 1.0 / 3.0) / n) + ac * ((v + 1.0 / 3.0) / n), GROW_M) >= 0:
					inside += piece
				if u + v <= n - 2:
					total += piece
					if boxes.part_at(a + ab * ((u + 2.0 / 3.0) / n) + ac * ((v + 2.0 / 3.0) / n), GROW_M) >= 0:
						inside += piece
	return inside / total if total > 0.0 else 0.0


# --- Geometry ---

## A node's transform in the model's body axes (its scene root's frame).
static func _in_body(node: Node3D, root: Node3D) -> Transform3D:
	var t: Transform3D = node.transform
	var parent: Node = node.get_parent()
	while parent != null and parent != root:
		if parent is Node3D:
			t = (parent as Node3D).transform * t
		parent = parent.get_parent()
	return t


## Every vertex of the named parts, in body axes, as posed.
static func _points(model: Node3D, names: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for name in names:
		var node: MeshInstance3D = model.parts.get(name) as MeshInstance3D
		if node == null or node.mesh == null:
			continue
		var t: Transform3D = _in_body(node, model.scene)
		for s in node.mesh.get_surface_count():
			for v in node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				out.append(t * v)
	return out


## Every triangle of the named parts, in body axes, as posed: three corners
## one after another.
static func _triangles(model: Node3D, names: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for name in names:
		var node: MeshInstance3D = model.parts.get(name) as MeshInstance3D
		if node == null or node.mesh == null:
			continue
		var t: Transform3D = _in_body(node, model.scene)
		for s in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(s)
			var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			if index == null or (index as PackedInt32Array).is_empty():
				for v in corners:
					out.append(t * v)
			else:
				for k in (index as PackedInt32Array):
					out.append(t * corners[k])
	return out


## Where triangles cross the plane on which a point's `axis` coordinate is
## `value`: the two ends of each crossing, one after the other.
static func _cut(tris: PackedVector3Array, axis: int, value: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, tris.size(), 3):
		var d := Vector3(tris[i][axis] - value, tris[i + 1][axis] - value, tris[i + 2][axis] - value)
		var below: int = int(d.x < 0.0) + int(d.y < 0.0) + int(d.z < 0.0)
		if below == 0 or below == 3:
			continue
		for e in 3:
			var f: int = (e + 1) % 3
			if (d[e] < 0.0) != (d[f] < 0.0):
				out.append(tris[i + e] + (tris[i + f] - tris[i + e]) * (d[e] / (d[e] - d[f])))
	return out


## How far along a ray in a cut's plane (axes a and b of each point) the skin
## goes: the farthest the ray crosses a piece of the cut, or passes within
## NEAR_M of a piece's end (the mesh can leave hairline gaps at corners).
static func _reach(cut: PackedVector3Array, a: int, b: int, origin: Vector2, way: Vector2) -> float:
	var best: float = 0.0
	for i in range(0, cut.size(), 2):
		var p := Vector2(cut[i][a], cut[i][b]) - origin
		var q := Vector2(cut[i + 1][a], cut[i + 1][b]) - origin
		var along: float = p.dot(way)
		if along > best and absf(p.x * way.y - p.y * way.x) <= NEAR_M:
			best = along
		along = q.dot(way)
		if along > best and absf(q.x * way.y - q.y * way.x) <= NEAR_M:
			best = along
		var e: Vector2 = q - p
		var det: float = way.y * e.x - way.x * e.y
		if absf(det) <= 1e-12:
			continue
		var t: float = (p.y * e.x - p.x * e.y) / det
		var u: float = (way.x * p.y - way.y * p.x) / det
		if t > best and u >= 0.0 and u <= 1.0:
			best = t
	return best


## Where a wheel's hub is in world axes, as posed.
static func _wheel_centre(model: Node3D, wheel: Node3D) -> Vector3:
	return (model.transform * model.scene.transform * _in_body(wheel, model.scene)).origin


## Every vertex of a part, in world axes, as posed where the model is.
static func _world_points(model: Node3D, node: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node == null or mesh_node.mesh == null:
		return out
	var t: Transform3D = model.transform * model.scene.transform * _in_body(node, model.scene)
	for s in mesh_node.mesh.get_surface_count():
		for v in mesh_node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			out.append(t * v)
	return out


## The point farthest along a direction.
static func _extreme(points: PackedVector3Array, way: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var most: float = -INF
	for p in points:
		var d: float = p.dot(way)
		if d > most:
			most = d
			best = p
	return best
