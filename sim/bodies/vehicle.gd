## A ground vehicle that drives: a tank, an anti-air vehicle, a scout car or a
## supply truck (res://data/ground/vehicles.json). It moves only through its
## own controls (drive_input.gd), read from the sim's packed inputs.
##
## Its engine pushes it along the ground with the power that reaches its
## tracks or wheels, never more than its gears or the grip allow. Rolling
## resistance, which depends on the surface and grows with speed, the slope
## and the air hold it back. So its speed on any road, slope or ground is
## wherever those balance: nothing caps it. The brakes and rolling resistance
## also hold it still, against anything up to their size: a parked vehicle
## stays put on a slope its brakes can hold.
##
## It sits on the ground, tilted with it, and steers like its kind: tracked
## vehicles pivot on the spot and wheeled ones turn their front wheels, both
## only as tightly as the grip holds at speed.
##
## It's a truck drone's box (truck.gd), which bombs, rockets and blasts
## already strike and wreck, now with an engine and a driver's controls. A
## wreck stops where it is. One that drives into the sea floods and is
## wrecked.
##
## A vehicle with a gun (res://data/ground/gunnery.json) turns its turret
## and lifts its gun through its controls too, each no faster than it can,
## within the gun's limits. Fired, a gun that fires shells sends one from its
## muzzle along the gun line at its muzzle velocity, plus the vehicle's own,
## and then reloads; one that fires rounds fires them at its rate while the
## button is held, from each barrel in turn. The world sends them on their
## way once the tick's step is done. A gun carries a load (its kind's in the
## gunnery data); with none left it doesn't fire. A supply truck carries a
## stock of shells and rounds to top others up (the world hands them over,
## sim/world/resupply.gd).
##
## It takes cover as real crews do (res://data/ground/cover.json). Stopped
## with its cover control held, on ground or sand, it settles hull-down: the
## lower part of its box goes behind the earth, a berm in front and to the
## sides, open at the rear where its crew drives in and out. Also told to dig
## in, it digs deeper. It keeps its cover while its hull sits still, and once
## the hull moves, it has left it. A path that meets its box below the earth's
## line, through the front or a side, meets the earth instead (strikes_earth),
## and a blast is measured to the part above the earth (exposed_half).
##
## Where it is on the map is kept in 64-bit numbers (ground_x, ground_z): a
## slow vehicle moves only a few centimetres a tick, and adding that to a
## 32-bit position kilometres from the middle of the map would round away
## up to a percent of its travel. Its position follows them.
extends "res://sim/bodies/truck.gd"

const DriveInput = preload("res://sim/drive_input.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const VEHICLE_STATE_SIZE: int = 21
## Below this speed (m/s), the engine's push is worked out as if moving this
## fast, so power over speed stays finite; the gears' limit takes over there
## anyway.
const CREEP: float = 0.01

var mass: float = 1.0
## Power reaching the tracks or wheels, W.
var power: float = 0.0
var tractive_share: float = 0.5
var reverse_share: float = 0.3
## Drag coefficient times frontal area, m².
var drag_area: float = 1.0
## Rolling resistance added per m/s of speed.
var rolling_per_ms: float = 0.0
var tracked: bool = true
## Tracked: the fastest pivot, rad/s. Wheeled: the wheelbase, m, and the
## front wheels' furthest turn, radians.
var pivot_rate: float = 0.5
var wheelbase: float = 3.0
var steer_max: float = 0.5
## Surface name -> {"rolling", "grip"}.
var ground_table: Dictionary = {}

## m/s along the way it faces: forward positive, reverse negative.
var speed: float = 0.0
## Where it is, in 64-bit numbers.
var ground_x: float = 0.0
var ground_z: float = 0.0
## Where it was and how it was turned when this tick began, so whatever
## strikes it this tick meets its box as it moved.
var was_position := Vector3.ZERO
var was_orientation := Quaternion.IDENTITY

## The gun, if it has one: its numbers, and whether it fires shells or rounds.
var has_gun: bool = false
var gun: Dictionary = {}
var fires_shells: bool = false
## Its shell's place in the world's bomb_types, or its rounds' in gun_types.
var shell_type: int = -1
var gun_type: int = -1
var traverse_rate: float = 0.0
var elevate_rate: float = 0.0
var lowest: float = 0.0
var highest: float = 0.0
var pivot: float = 0.0
var barrel: float = 0.0
var reload_ticks: int = 0
var round_rate: float = 0.0
## The turret's turn from the hull's front (radians, clockwise from above),
## the gun's lift (radians), ticks until the gun is loaded again, the rounds
## its rate owes, and how many rounds it has fired.
var turret: float = 0.0
var gun_pitch: float = 0.0
var reload_left: int = 0
var round_debt: float = 0.0
var rounds_fired: int = 0
## Shells or rounds left for its gun, and how many it holds full; -1 for a gun
## with no load set, which never runs dry. A supply truck's stock to hand out.
var ammo: int = -1
var load_full: int = -1
var stock_shells: int = 0
var stock_rounds: int = 0
## Shots fired this tick, for the world to send out after its step.
var shells_to_fire: int = 0
var rounds_to_fire: int = 0
## The ground's upward normal under it.
var up := Vector3.UP
var controls := DriveInput.new()
## The share of its height behind the earth: 0 in the open, hull_down_share
## hull-down, up to dug_in_share dug in. Its cover numbers, or none (then it
## takes no cover).
var covered: float = 0.0
var cover_numbers: Dictionary = {}


func configure(vehicle_id: String, data: Dictionary) -> RefCounted:
	super.configure(vehicle_id, data)
	mass = float(data["mass_kg"])
	power = float(data["engine_kw"]) * 1000.0 * float(data["drivetrain_efficiency"])
	tractive_share = float(data["tractive_share"])
	reverse_share = float(data["reverse_share"])
	drag_area = float(data["drag_area_m2"])
	rolling_per_ms = float(data["rolling_per_ms"])
	tracked = bool(data["tracked"])
	if tracked:
		pivot_rate = deg_to_rad(float(data["pivot_turn_dps"]))
	else:
		wheelbase = float(data["wheelbase_m"])
		steer_max = deg_to_rad(float(data["steer_max_deg"]))
	ground_table = data["ground"]
	speed = 0.0
	return self


## Gives it its gun, from its kind's numbers in the gunnery data, and the
## place of its shell type or gun type in the world's lists.
func arm(numbers: Dictionary, type_index: int) -> void:
	has_gun = true
	gun = numbers
	fires_shells = numbers.has("shell")
	if fires_shells:
		shell_type = type_index
		reload_ticks = roundi(float(numbers.reload_s) * SimConstants.TICK_RATE)
	else:
		gun_type = type_index
		round_rate = float(numbers.rounds.rounds_per_s)
	load_full = int(numbers.get("load", -1))
	ammo = load_full
	traverse_rate = deg_to_rad(float(numbers.traverse_dps))
	elevate_rate = deg_to_rad(float(numbers.elevate_dps))
	lowest = deg_to_rad(float(numbers.lowest_deg))
	highest = deg_to_rad(float(numbers.highest_deg))
	pivot = float(numbers.pivot_m)
	barrel = float(numbers.barrel_m)


## The way the gun points, in the world.
func gun_line() -> Vector3:
	return orientation() * Vector3(sin(turret) * cos(gun_pitch), sin(gun_pitch), -cos(turret) * cos(gun_pitch))


## The turret's pivot, and the gun's muzzle, in the world.
func gun_pivot() -> Vector3:
	return position + orientation() * Vector3(0.0, pivot, 0.0)


func muzzle() -> Vector3:
	return gun_pivot() + gun_line() * barrel


## Parks it whole and still, on the ground at a point, facing a heading.
func place(world: RefCounted, x: float, z: float, toward: float) -> void:
	var under: Array = world.structures.surface_at(x, z, world.terrain)
	park(Vector3(x, under[0], z), toward)
	ground_x = x
	ground_z = z
	speed = 0.0
	up = _normal(world, x, z, under[1])
	was_position = position
	was_orientation = orientation()


## Its heading turned to lie on the ground under it.
func orientation() -> Quaternion:
	var ahead: Vector3 = _ahead(up)
	var right: Vector3 = ahead.cross(up).normalized()
	return Basis(right, up, -ahead).get_rotation_quaternion()


## The middle of its box: half its height up from the ground, along its own
## up.
func centre() -> Vector3:
	return position + orientation() * Vector3(0.0, half.y, 0.0)


## Where a straight path from a to b this tick first enters its box, with the
## box moving as it did this tick: a is measured from where the box began the
## tick, b from where it ended it. The fraction of the way, or -1.
func first_hit(a: Vector3, b: Vector3) -> float:
	return enters(local_at(a, 0.0), local(b))


## A world point in the box's own axes, from its middle, as the box stood
## `share` of the way through this tick.
func local_at(point: Vector3, share: float) -> Vector3:
	var turn: Quaternion = was_orientation.slerp(orientation(), share)
	var middle: Vector3 = was_position.lerp(position, share) + turn * Vector3(0.0, half.y, 0.0)
	return turn.inverse() * (point - middle)


## The point of its box nearest a world point, as the box stood `share` of
## the way through this tick.
func nearest_point_at(point: Vector3, share: float) -> Vector3:
	var turn: Quaternion = was_orientation.slerp(orientation(), share)
	var middle: Vector3 = was_position.lerp(position, share) + turn * Vector3(0.0, half.y, 0.0)
	var p: Vector3 = turn.inverse() * (point - middle)
	return middle + turn * Vector3(clampf(p.x, -half.x, half.x), clampf(p.y, -half.y, half.y), clampf(p.z, -half.z, half.z))


## The way it faces, level (its heading is radians from north, -z,
## clockwise from above).
func level_ahead() -> Vector3:
	return Vector3(sin(heading), 0.0, -cos(heading))


## Its velocity, along the ground.
func velocity() -> Vector3:
	return _ahead(up) * speed


## The part of its box above the earth: its half extents, a world point in
## that part's own axes, from its middle, as it stood `share` of the way
## through this tick, and its middle now.
func exposed_half() -> Vector3:
	return Vector3(half.x, half.y * (1.0 - covered), half.z)


func exposed_local_at(point: Vector3, share: float) -> Vector3:
	return local_at(point, share) - Vector3(0.0, half.y * covered, 0.0)


func exposed_centre() -> Vector3:
	return position + orientation() * Vector3(0.0, half.y * (1.0 + covered), 0.0)


## Whether a path from a to b that first enters its box `t` of the way along
## (first_hit) meets the earth around it, not the vehicle: it entered below
## the earth's line through the front or a side. The rear is open.
func strikes_earth(a: Vector3, b: Vector3, t: float) -> bool:
	if covered <= 0.0:
		return false
	var start: Vector3 = local_at(a, 0.0)
	var end: Vector3 = local(b)
	var at: Vector3 = start.lerp(end, t)
	if at.y >= half.y * (2.0 * covered - 1.0):
		return false
	# Local +z is its rear.
	return not (at.z >= half.z - 1e-3 and end.z < start.z)


## Settles into cover, digs deeper, or leaves it, by its controls and how its
## hull moved this tick: moving faster than moving_m_s, or turning its ends
## that fast, it has left its cover.
func _take_cover(surface: String, turn: float, dt: float) -> void:
	if cover_numbers.is_empty():
		return
	var still: float = float(cover_numbers.moving_m_s)
	if absf(speed) > still or absf(turn) * half.z > still:
		covered = 0.0
		return
	if not (controls.buttons & DriveInput.COVER) or not cover_numbers.cover_on.has(surface):
		return
	var hull_down: float = float(cover_numbers.hull_down_share)
	if covered < hull_down:
		covered = minf(covered + hull_down / float(cover_numbers.hull_down_s) * dt, hull_down)
	elif controls.buttons & DriveInput.DIG:
		var deepest: float = float(cover_numbers.dug_in_share)
		covered = minf(covered + (deepest - hull_down) / float(cover_numbers.dig_in_s) * dt, deepest)


## The rolling resistance and grip of a surface for this vehicle. Surfaces it
## has no numbers for drive like open ground.
func cover(surface: String) -> Dictionary:
	return ground_table[surface] if ground_table.has(surface) else ground_table["ground"]


## Drives one tick on the controls at `offset` in the packed inputs.
func drive(flat: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	was_position = position
	was_orientation = orientation()
	if wrecked:
		speed = 0.0
		return
	controls.read_from(flat, offset)
	controls.clamp_ranges()
	if has_gun:
		_work_gun(dt)
	var under: Array = world.structures.surface_at(ground_x, ground_z, world.terrain)
	if under[1] == "sea":
		_flood()
		return
	var on: Dictionary = cover(under[1])
	var normal: Vector3 = _normal(world, ground_x, ground_z, under[1])
	var ahead: Vector3 = _ahead(normal)
	speed = next_speed(speed, controls, on, normal, ahead, under[0], dt)
	var turn: float = turn_rate(controls.steer, speed, on, normal)
	heading = wrapf(heading + turn * dt, -PI, PI)
	_take_cover(under[1], turn, dt)
	# It moves along the ground, and sits on it. Standing still, the ground
	# under it is the ground it started the tick on.
	var from_x: float = ground_x
	var from_z: float = ground_z
	ground_x += ahead.x * speed * dt
	ground_z += ahead.z * speed * dt
	var after: Array = under
	var after_up: Vector3 = normal
	if ground_x != from_x or ground_z != from_z:
		after = world.structures.surface_at(ground_x, ground_z, world.terrain)
		after_up = _normal(world, ground_x, ground_z, after[1])
	position = Vector3(ground_x, after[0], ground_z)
	up = after_up
	if after[1] == "sea":
		_flood()


## The forces along the ground, N, at a speed: [what pushes it either way
## (the engine, the slope's pull and the air), what holds against motion
## (rolling resistance and the brakes)].
func forces(at_speed: float, input: RefCounted, on: Dictionary, normal: Vector3, ahead: Vector3, height: float) -> Vector2:
	var weight: float = mass * SimConstants.GRAVITY
	var pressing: float = weight * normal.y
	var grip: float = float(on["grip"]) * pressing
	var most: float = minf(tractive_share * weight, grip)
	var push: float = 0.0
	if input.throttle > 0.0:
		push = input.throttle * minf(power / maxf(absf(at_speed), CREEP), most)
	elif input.throttle < 0.0:
		push = input.throttle * minf(reverse_share * power / maxf(absf(at_speed), CREEP), most)
	var air: float = 0.5 * Atmosphere.density(height) * drag_area * at_speed * absf(at_speed)
	var free: float = push - weight * ahead.y - air
	var hold: float = (float(on["rolling"]) + rolling_per_ms * absf(at_speed)) * pressing + input.brake * grip
	return Vector2(free, hold)


## The speed a tick later. Rolling resistance and the brakes act against
## motion. Standing still, they hold it against anything up to their size;
## moving, they slow it to a stop and no further: whether it then moves off
## the other way is the next tick's business.
func next_speed(v: float, input: RefCounted, on: Dictionary, normal: Vector3, ahead: Vector3, height: float, dt: float) -> float:
	var f: Vector2 = forces(v, input, on, normal, ahead, height)
	if v == 0.0:
		if absf(f.x) <= f.y:
			return 0.0
		return (f.x - signf(f.x) * f.y) / mass * dt
	var next: float = v + (f.x - signf(v) * f.y) / mass * dt
	if signf(next) != signf(v):
		return 0.0
	return next


## How fast it turns, rad/s clockwise from above. Tracked vehicles turn at
## the steering's share of their pivot rate, wheeled ones follow their front
## wheels; either way no faster than the grip holds sideways at this speed.
func turn_rate(steer: float, at_speed: float, on: Dictionary, normal: Vector3) -> float:
	var sideways: float = float(on["grip"]) * SimConstants.GRAVITY * normal.y
	if tracked:
		return steer * minf(pivot_rate, sideways / maxf(absf(at_speed), CREEP))
	var curve: float = tan(steer * steer_max) / wheelbase
	if at_speed * at_speed * absf(curve) > sideways:
		curve = signf(curve) * sideways / (at_speed * at_speed)
	return at_speed * curve


## The way it faces, laid along the ground under it.
func _ahead(normal: Vector3) -> Vector3:
	var level: Vector3 = level_ahead()
	return (level - normal * level.dot(normal)).normalized()


func _normal(world: RefCounted, x: float, z: float, surface: String) -> Vector3:
	if surface == "deck":
		return Vector3.UP
	return world.terrain.normal_at(x, z)


## Turns the turret and lifts the gun as the controls ask, no faster than
## they can, and fires as the fire button asks.
func _work_gun(dt: float) -> void:
	turret = wrapf(turret + controls.traverse * traverse_rate * dt, -PI, PI)
	gun_pitch = clampf(gun_pitch + controls.elevate * elevate_rate * dt, lowest, highest)
	var firing: bool = controls.buttons & DriveInput.FIRE != 0
	if fires_shells:
		if reload_left > 0:
			reload_left -= 1
		if reload_left == 0 and firing and ammo != 0:
			shells_to_fire = 1
			reload_left = reload_ticks
			if ammo > 0:
				ammo -= 1
	else:
		if firing and ammo != 0:
			round_debt += round_rate * dt
			rounds_to_fire = int(floor(round_debt))
			round_debt -= rounds_to_fire
			if ammo > 0:
				rounds_to_fire = mini(rounds_to_fire, ammo)
				ammo -= rounds_to_fire
		else:
			round_debt = 0.0


func _flood() -> void:
	speed = 0.0
	structure = 0.0
	wrecked = true


func write_state(out: PackedFloat64Array) -> void:
	super.write_state(out)
	for value in [speed, up.x, up.y, up.z, ground_x, ground_z, turret, gun_pitch, float(reload_left), round_debt,
			float(rounds_fired), covered, float(ammo), float(stock_shells), float(stock_rounds)]:
		out.append(value)


func read_state(src: PackedFloat64Array, offset: int) -> int:
	offset = super.read_state(src, offset)
	speed = src[offset]
	up = Vector3(src[offset + 1], src[offset + 2], src[offset + 3])
	ground_x = src[offset + 4]
	ground_z = src[offset + 5]
	turret = src[offset + 6]
	gun_pitch = src[offset + 7]
	reload_left = int(src[offset + 8])
	round_debt = src[offset + 9]
	rounds_fired = int(src[offset + 10])
	covered = src[offset + 11]
	ammo = int(src[offset + 12])
	stock_shells = int(src[offset + 13])
	stock_rounds = int(src[offset + 14])
	return offset + VEHICLE_STATE_SIZE - STATE_SIZE
