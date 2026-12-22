## An infantry squad (res://data/ground/squads.json): one body for its men,
## with a head count, so a squad costs the tick about what a vehicle does
## (Kish, December 2026). It moves only through its own controls, a
## DriveInput as a vehicle's are (drive_input.gd): the throttle is its pace
## on foot (walking at half, running at full), the steering its turn, the
## turret and gun its anti-tank weapon's aim, and the buttons fire that
## weapon, take cover (its men go to ground where they stand), dig in (with
## cover held), spread out (open order; let go, they close up) and get off
## the vehicle it rides.
##
## On foot its men walk or run over the ground at their own pace, never a
## vehicle's: a slope changes it as a walker's (Tobler's hiking rule), ground
## steeper than its steepest it won't climb, and it never goes into the sea.
## Its men stand spread over a disc around its middle, wide in open order and
## tight in close order, and a blast kills the share of them inside its
## killing reach (casualties), less for men gone to ground and less again for
## men dug in. Its losses are whole men: what a blast's share leaves over a
## whole man is carried to the next, so the same blasts always kill the same
## men. A squad with no men left is wiped out (wrecked).
##
## Riding a vehicle (ride), its men sit bunched on it where it carries them,
## going where it goes. They get off only once it's slow; if it's wrecked
## under them, a share of them go with it and the rest are thrown off beside
## it; abandoned by its crew, they all get off. On foot beside a vehicle of
## their own side with a seat free (vehicle.gd), going no faster than they
## could get off it, they get on: the nearest such seat within board_m of
## their middle.
##
## A squad with an anti-tank weapon (gunnery.json, a shell gun) carries it as
## a vehicle carries its gun, with the same parts a gunner lays (gunner.gd):
## its turn from the squad's heading, its lift, its reload and its load. Its
## men fire it only on foot and standing still; the world sends the shell on
## its way, as a vehicle's.
##
## Where it is on the map is kept in 64-bit numbers (ground_x, ground_z), as
## a vehicle's: men move a few centimetres a tick.
extends RefCounted

const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const STATE_SIZE: int = 25
## Tobler's hiking rule: pace falls as e^(-3.5 |rise + 0.05|), here as a
## share of its pace on level ground.
const TOBLER_K: float = 3.5
const TOBLER_OFF: float = 0.05
## How far ahead its men read the slope, m.
const SLOPE_AHEAD_M: float = 2.0
## Below this a squad is standing still, m/s.
const STILL_M_S: float = 0.3
## Thrown off a wrecked vehicle, or getting off one, its men land this far
## beyond the vehicle's side, m.
const OFF_SIDE_M: float = 2.0

## Its kind and name in the data, and its numbers.
var id: String = ""
var name: String = ""
var men_full: int = 10
var walk_speed: float = 1.4
var run_speed: float = 3.3
var accel: float = 2.0
var turn_rate: float = PI * 0.5
var steepest: float = 0.6
var spread_open: float = 15.0
var spread_close: float = 4.0
var regroup: float = 1.5
var cover_s: float = 3.0
var cover_share: float = 0.25
var dig_s: float = 600.0
var dug_share: float = 0.1
var show_m: float = 2.0
var cover_show_share: float = 0.3
var eye_m: float = 1.6
var low_eye_m: float = 0.4
var get_off_speed: float = 3.0
var board_reach: float = 8.0
var wreck_share: float = 0.3
## Its side, from the world (sim_world.gd's add_squad): it gets on only its
## own side's vehicles.
var side: int = -1

## Its state. Men still standing, and the share of a man its blasts have
## killed beyond whole men.
var men: int = 10
var debt: float = 0.0
var wrecked: bool = false
var position := Vector3.ZERO
var ground_x: float = 0.0
var ground_z: float = 0.0
var heading: float = 0.0
## Its pace along its heading, m/s.
var speed: float = 0.0
## How far its men stand from its middle, m.
var spread: float = 4.0
## How far into cover (0 to 1) and how far dug in (0 to 1) its men are.
var covered: float = 0.0
var dug: float = 0.0
## The vehicle it rides (its index in the world's vehicles), or -1 on foot,
## and where on it, in the vehicle's own axes from its base; and that
## vehicle itself, or null (the world sets it again on a restore).
var riding: int = -1
var seat := Vector3.ZERO
var carrier: RefCounted = null
## For a crew that bailed out (the crew kind), the vehicle it got out of.
var crew_of: RefCounted = null
var was_position := Vector3.ZERO

## Its anti-tank weapon, as gunner.gd lays a vehicle's gun.
var has_gun: bool = false
var gun: Dictionary = {}
var fires_shells: bool = false
var shell_type: int = -1
var traverse_rate: float = 0.0
var elevate_rate: float = 0.0
var lowest: float = 0.0
var highest: float = 0.0
var pivot: float = 0.0
var barrel: float = 0.0
var reload_ticks: int = 0
var turret: float = 0.0
var gun_pitch: float = 0.0
var reload_left: int = 0
var ammo: int = -1
var load_full: int = -1
var shells_to_fire: int = 0
var rounds_to_fire: int = 0
## Its rifles and machine guns fire no rounds yet (GROK.md): the count a
## unit's hope watches for fire thrown back stays at 0.
var rounds_fired: int = 0
## The shoulder-fired anti-air missile it also carries, every few waves one
## squad (the True Star; columns.json's anti_air_missile), or "" for none.
## Firing it, its lock and when to fire are missile work (GROK.md).
var anti_air_missile: String = ""

var controls := DriveInput.new()


## Sets it up as a squad of a kind, from its data ("like" another kind takes
## that kind's numbers).
func configure(kind: String, data: Dictionary, catalog: Dictionary = {}) -> RefCounted:
	id = kind
	name = String(data.get("name", kind))
	var numbers: Dictionary = data
	if data.has("like"):
		numbers = catalog[data.like].duplicate()
		numbers.merge(data, true)
	men_full = int(numbers.men)
	walk_speed = float(numbers.walk_kmh) / 3.6
	run_speed = float(numbers.run_kmh) / 3.6
	accel = float(numbers.accel_m_s2)
	turn_rate = deg_to_rad(float(numbers.turn_dps))
	steepest = float(numbers.steepest)
	spread_open = float(numbers.spread_m)
	spread_close = float(numbers.bunched_m)
	regroup = float(numbers.regroup_m_s)
	cover_s = float(numbers.cover_s)
	cover_share = float(numbers.cover_share)
	dig_s = float(numbers.dig_s)
	dug_share = float(numbers.dug_share)
	show_m = float(numbers.show_m)
	cover_show_share = float(numbers.cover_show_share)
	eye_m = float(numbers.eye_m)
	low_eye_m = float(numbers.low_eye_m)
	get_off_speed = float(numbers.get_off_m_s)
	board_reach = float(numbers.board_m)
	wreck_share = float(numbers.wreck_share)
	men = men_full
	spread = spread_close
	return self


## Gives it an anti-tank weapon: a shell gun of gunnery.json's, firing the
## world's shell type `type_index`.
func arm(numbers: Dictionary, type_index: int) -> void:
	has_gun = true
	gun = numbers
	fires_shells = true
	shell_type = type_index
	reload_ticks = roundi(float(numbers.reload_s) * SimConstants.TICK_RATE)
	load_full = int(numbers.get("load", -1))
	ammo = load_full
	traverse_rate = deg_to_rad(float(numbers.traverse_dps))
	elevate_rate = deg_to_rad(float(numbers.elevate_dps))
	lowest = deg_to_rad(float(numbers.lowest_deg))
	highest = deg_to_rad(float(numbers.highest_deg))
	pivot = float(numbers.pivot_m)
	barrel = float(numbers.barrel_m)


## Stands it on foot on the ground at a point, facing a heading, its men in
## close order and in the open.
func place(world: RefCounted, x: float, z: float, toward: float) -> void:
	ground_x = x
	ground_z = z
	heading = toward
	speed = 0.0
	spread = spread_close
	covered = 0.0
	dug = 0.0
	riding = -1
	carrier = null
	position = Vector3(x, world.structures.surface_at(x, z, world.terrain)[0], z)
	was_position = position


## Puts it on a vehicle (its index in the world's vehicles), at a seat in the
## vehicle's own axes from its base.
func ride(world: RefCounted, vehicle_index: int, at_seat: Vector3) -> void:
	riding = vehicle_index
	carrier = world.vehicles[vehicle_index]
	seat = at_seat
	speed = 0.0
	covered = 0.0
	dug = 0.0
	spread = spread_close
	_follow(world.vehicles[riding])
	was_position = position


func orientation() -> Quaternion:
	return Quaternion(Vector3.UP, -heading)


func forward() -> Vector3:
	return Vector3(sin(heading), 0.0, -cos(heading))


func velocity() -> Vector3:
	return forward() * speed


## Its men's middle, half a man up: where fire landing near them is
## measured from.
func centre() -> Vector3:
	return position + Vector3(0.0, 0.9, 0.0)


## Where its men's eyes are, middling: standing, or kept low in cover.
func eyes() -> Vector3:
	return position + Vector3(0.0, lerpf(eye_m, low_eye_m, covered), 0.0)


## How long a thing it shows to an enemy's eyes, m: standing, or gone to
## ground.
func shows() -> float:
	return show_m * lerpf(1.0, cover_show_share, covered)


## The share of its men a blast would kill that it does kill: all in the
## open, cover_share gone to ground, dug_share dug in.
func exposure() -> float:
	return lerpf(lerpf(1.0, cover_share, covered), dug_share, dug)


## The weapon's pivot and the way it points, in the world: the men's
## shoulders and their aim, turned from the squad's heading.
func gun_pivot() -> Vector3:
	return position + Vector3(0.0, pivot, 0.0)


func gun_line() -> Vector3:
	return orientation() * Vector3(sin(turret) * cos(gun_pitch), sin(gun_pitch), -cos(turret) * cos(gun_pitch))


func muzzle() -> Vector3:
	return gun_pivot() + gun_line() * barrel


## How many of its men a blast bursting at `at`, killing men in the open
## within `reach` m of it, would kill, as a share of a man: its men spread
## evenly over their disc, the ones inside the reach (over the ground, less
## as the burst is higher above them), times its exposure.
func casualties(at: Vector3, reach: float) -> float:
	if wrecked or men <= 0:
		return 0.0
	var rise: float = at.y - position.y
	if absf(rise) >= reach:
		return 0.0
	var ground_reach: float = sqrt(reach * reach - rise * rise)
	var d: float = Vector2(at.x - position.x, at.z - position.z).length()
	return float(men) * disc_share(d, spread, ground_reach) * exposure()


## The share of a disc of radius `r` that a disc of radius `reach`, its
## middle `d` away, covers.
static func disc_share(d: float, r: float, reach: float) -> float:
	r = maxf(r, 0.5)
	if d >= r + reach:
		return 0.0
	if d <= absf(r - reach):
		return 1.0 if reach >= r else (reach * reach) / (r * r)
	var a: float = r * r * acos(clampf((d * d + r * r - reach * reach) / (2.0 * d * r), -1.0, 1.0))
	var b: float = reach * reach * acos(clampf((d * d + reach * reach - r * r) / (2.0 * d * reach), -1.0, 1.0))
	var c: float = 0.5 * sqrt(maxf((-d + r + reach) * (d + r - reach) * (d - r + reach) * (d + r + reach), 0.0))
	return (a + b - c) / (PI * r * r)


## Takes losses worth `share` of a man: whole men now, what's over carried.
## Returns the men lost.
func lose(share: float) -> int:
	if wrecked or share <= 0.0:
		return 0
	debt += share
	var gone: int = mini(int(floor(debt + 1e-9)), men)
	debt -= gone
	men -= gone
	if men <= 0:
		men = 0
		wrecked = true
		speed = 0.0
	return gone


## One tick, from its packed controls.
func drive(flat: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	was_position = position
	shells_to_fire = 0
	rounds_to_fire = 0
	if reload_left > 0:
		reload_left -= 1
	if wrecked:
		speed = 0.0
		return
	controls.read_from(flat, offset)
	controls.clamp_ranges()
	if riding >= 0:
		var carrier: RefCounted = world.vehicles[riding]
		if carrier.wrecked:
			# Wrecked under them, some go with it; abandoned, they get off.
			if not carrier.get("abandoned"):
				lose(float(men) * wreck_share)
			_get_off(world, carrier)
		elif controls.buttons & DriveInput.GET_OFF and carrier.speed <= get_off_speed:
			_get_off(world, carrier)
		else:
			_follow(carrier)
			return
	elif controls.buttons & DriveInput.GET_ON and _board(world):
		return
	_walk(world, dt)
	_aim_and_fire(dt)


## Riding: its men sit where the vehicle carries them, going where it goes.
func _follow(carrier: RefCounted) -> void:
	heading = carrier.heading
	position = carrier.position + carrier.orientation() * seat
	ground_x = position.x
	ground_z = position.z
	speed = carrier.speed


## Getting on: the nearest free seat within board_reach of its middle, on a
## vehicle of its own side going no faster than it could get off. Returns
## whether it got on.
func _board(world: RefCounted) -> bool:
	var best: int = -1
	var best_seat := Vector3.ZERO
	var nearest: float = board_reach * board_reach
	for v in world.vehicles.size():
		var vehicle: RefCounted = world.vehicles[v]
		if world.vehicle_sides[v] != side or vehicle.wrecked or vehicle.seats.is_empty() \
				or absf(vehicle.speed) > get_off_speed:
			continue
		var far: float = vehicle.half.length() + board_reach
		if Vector2(vehicle.position.x - position.x, vehicle.position.z - position.z).length_squared() > far * far:
			continue
		for seat in vehicle.seats:
			var at: Vector3 = vehicle.position + vehicle.orientation() * seat
			var d: float = Vector2(at.x - position.x, at.z - position.z).length_squared()
			if d <= nearest and not _taken(world, v, seat):
				nearest = d
				best = v
				best_seat = seat
	if best < 0:
		return false
	ride(world, best, best_seat)
	return true


## Whether another squad rides vehicle v at that seat.
func _taken(world: RefCounted, v: int, seat: Vector3) -> bool:
	for other in world.squads:
		if other != self and other.riding == v and other.seat == seat and not other.wrecked:
			return true
	return false


## Off the vehicle onto the ground beside it, on the side it sat, in close
## order and in the open.
func _get_off(world: RefCounted, carrier: RefCounted) -> void:
	var side: float = 1.0 if seat.x >= 0.0 else -1.0
	var right := Vector3(cos(carrier.heading), 0.0, sin(carrier.heading))
	var at: Vector3 = carrier.position + right * side * (carrier.half.x + OFF_SIDE_M)
	riding = -1
	if world.structures.surface_at(at.x, at.z, world.terrain)[1] == "sea":
		at = carrier.position
	place(world, at.x, at.z, carrier.heading)


## On foot: turns, keeps its pace over the ground, takes or leaves cover and
## opens or closes its order.
func _walk(world: RefCounted, dt: float) -> void:
	heading = wrapf(heading + controls.steer * turn_rate * dt, -PI, PI)
	var pace: float = absf(controls.throttle)
	var wanted: float = walk_speed * pace * 2.0 if pace <= 0.5 else lerpf(walk_speed, run_speed, (pace - 0.5) * 2.0)
	wanted *= signf(controls.throttle) if controls.throttle != 0.0 else 0.0
	# The slope ahead, the way it's going.
	var way: Vector3 = forward() * (1.0 if wanted >= 0.0 else -1.0)
	var here: float = position.y
	var ahead_at := Vector2(ground_x + way.x * SLOPE_AHEAD_M, ground_z + way.z * SLOPE_AHEAD_M)
	var ahead: Array = world.structures.surface_at(ahead_at.x, ahead_at.y, world.terrain)
	var rise: float = (float(ahead[0]) - here) / SLOPE_AHEAD_M
	if rise > steepest or ahead[1] == "sea":
		wanted = 0.0
	else:
		wanted *= exp(-TOBLER_K * absf(rise + TOBLER_OFF)) / exp(-TOBLER_K * TOBLER_OFF)
	speed = move_toward(speed, wanted, accel * dt)
	if speed != 0.0:
		var x: float = ground_x + forward().x * speed * dt
		var z: float = ground_z + forward().z * speed * dt
		var under: Array = world.structures.surface_at(x, z, world.terrain)
		if under[1] == "sea":
			speed = 0.0
		else:
			ground_x = x
			ground_z = z
			position = Vector3(x, float(under[0]), z)
	# Cover: its men go to ground standing still with cover held, dig in
	# with it and dig held, and leave both once they move.
	if absf(speed) > STILL_M_S or not (controls.buttons & DriveInput.COVER):
		covered = 0.0
		dug = 0.0
	else:
		covered = minf(covered + dt / cover_s, 1.0)
		if covered >= 1.0 and controls.buttons & DriveInput.DIG:
			dug = minf(dug + dt / dig_s, 1.0)
	var order: float = spread_open if controls.buttons & DriveInput.SPREAD else spread_close
	spread = move_toward(spread, order, regroup * dt)


## Its weapon: turned and lifted no faster than its men can, within its
## limits, and fired on foot standing still, loaded.
func _aim_and_fire(dt: float) -> void:
	if not has_gun:
		return
	turret = wrapf(turret + controls.traverse * traverse_rate * dt, -PI, PI)
	gun_pitch = clampf(gun_pitch + controls.elevate * elevate_rate * dt, lowest, highest)
	if controls.buttons & DriveInput.FIRE and reload_left == 0 and ammo != 0 and absf(speed) <= STILL_M_S:
		shells_to_fire = 1
		reload_left = reload_ticks
		if ammo > 0:
			ammo -= 1


func write_state(out: PackedFloat64Array) -> void:
	for value in [float(men), debt, 1.0 if wrecked else 0.0, position.x, position.y, position.z, ground_x, ground_z,
			heading, speed, spread, covered, dug, float(riding), seat.x, seat.y, seat.z, was_position.x,
			was_position.y, was_position.z, turret, gun_pitch, float(reload_left), float(ammo), 0.0]:
		out.append(value)


func read_state(src: PackedFloat64Array, offset: int) -> int:
	men = int(src[offset])
	debt = src[offset + 1]
	wrecked = src[offset + 2] != 0.0
	position = Vector3(src[offset + 3], src[offset + 4], src[offset + 5])
	ground_x = src[offset + 6]
	ground_z = src[offset + 7]
	heading = src[offset + 8]
	speed = src[offset + 9]
	spread = src[offset + 10]
	covered = src[offset + 11]
	dug = src[offset + 12]
	riding = int(src[offset + 13])
	seat = Vector3(src[offset + 14], src[offset + 15], src[offset + 16])
	was_position = Vector3(src[offset + 17], src[offset + 18], src[offset + 19])
	turret = src[offset + 20]
	gun_pitch = src[offset + 21]
	reload_left = int(src[offset + 22])
	ammo = int(src[offset + 23])
	return offset + STATE_SIZE
