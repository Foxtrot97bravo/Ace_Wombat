## An AI pilot's senses: the only part of an AI pilot that looks at the world.
## Every tick they build a Picture of what the pilot's eyes, radar, avionics
## and radio give it, by the True Star's rules, and nothing more:
##
## - Eyes see a fighter out to about 5 km in clear air (a missile to 1.5 km,
##   and a missile's bright plume, while its motor burns, as far as a fighter),
##   and a vehicle that far for every 10 m of its length. Cloud and smoke on
##   the sight line shorten that by the share of light that gets through, and
##   looking into the sun cuts it to a quarter. Terrain hides everything
##   behind it, and buildings hide what's on the ground behind them. The canopy hides what's below the nose and below
##   the rails, and the seat and tail hide dead astern. Under G the vignette
##   closes the view toward the nose, and new contacts take longer to notice.
##   Once in sight, a contact is kept out to a little further.
## - The radar shows what the jet's search radar shows (search_radar.gd).
## - The avionics give their lock and launch warnings, and the damage lights.
## - The radio gives what wingmen called, once they've finished saying it.
## - The gunsight ranges on what's ahead of the nose, as on a player's HUD.
## - The ground ahead comes from the jet's moving map, the same map every
##   player has on screen, so cloud never hides a ridge; the radar
##   altimeter reads the height straight down.
##
## The senses copy numbers out of the world into the picture. They never hand
## the pilot a body, and they never change the world.
extends RefCounted

const Picture = preload("res://sim/pilots/ai/picture.gd")
const Contact = preload("res://sim/pilots/ai/contact.gd")
const Instruments = preload("res://sim/pilots/ai/instruments.gd")
const SearchRadar = preload("res://sim/avionics/search_radar.gd")
const Gunsight = preload("res://sim/bodies/gunsight.gd")
const MovingMap = preload("res://sim/pilots/ai/moving_map.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

## Toward the sun: the test range's directional light, 50° up in the
## south-south-east (test_range.gd turns it by (-50°, 30°, 0°)).
const SUN := Vector3(0.321394, 0.766044, 0.55667)
## How often the eyes sweep the sky and the radar refreshes its picture, and
## how often the gunsight solves, in ticks. Between sweeps the contacts in
## sight are followed as they move.
const SCAN_TICKS: int = 6
const GROUND_TICKS: int = 24
## How often the eyes look over the ground for vehicles and trucks, in ticks.
const GROUND_UNITS_TICKS: int = 24
const HUD_TICKS: int = 12

var _world: RefCounted
var _index: int = 0
var _team_of := PackedInt32Array()
var _radio: RefCounted
var _radar: RefCounted
var _phase: int = 0
var _fighter_m: float = 5000.0
var _missile_m: float = 1500.0
var _keep: float = 1.2
var _sun_cos: float = 0.966
var _sun_factor: float = 0.25
var _below_nose: float = 0.21
var _below_side: float = 0.7
var _below_tail: float = 0.14
var _dead_astern: float = 0.21
var _tunnel: float = 0.52
var _notice_ticks: float = 24.0
## How far the eyes see a ground unit for each metre of its length.
var _ground_per_m: float = 500.0
## What the last sweep found: contact id -> sources.
var _found: Dictionary = {}
## What each contact found looked like at the sweep that found it: between
## sweeps the pilot has that, not a fresher look.
var _seen: Dictionary = {}
## When each contact came into sight, for noticing under G.
var _sight_since: Dictionary = {}
## What the last look over the ground found (id -> true), and each unit as it
## looked then.
var _ground_found: Dictionary = {}
var _ground_seen: Dictionary = {}
var _ground := PackedFloat32Array()
var _ground_heading: float = 0.0
var _ground_origin := Vector3.ZERO
var _hud_target: int = -1
var _hud_aim := Vector3.ZERO
var _hud_time: float = 0.0
var _hud_tick: int = -1
var _hud_range: float = 0.0
var _hud_rate := Vector3.ZERO
var _hud_rate_ok: bool = false
var _lift_at_limit: float = 1.0
var _map: RefCounted


## Senses for the jet in slot `index`. `team_of` gives each slot's side, as
## IFF does; `eyes` is the eyes' numbers from ai_pilots.json.
func _init(world: RefCounted, index: int, team_of: PackedInt32Array, radio: RefCounted, eyes: Dictionary) -> void:
	_world = world
	_index = index
	_team_of = team_of
	_radio = radio
	_radar = SearchRadar.fitted(world.jets[index].airframe_id)
	_phase = index % SCAN_TICKS
	_fighter_m = float(eyes.get("fighter_m", _fighter_m))
	_missile_m = float(eyes.get("missile_m", _missile_m))
	_keep = float(eyes.get("keep_factor", _keep))
	_sun_cos = cos(deg_to_rad(float(eyes.get("sun_cone_deg", 15.0))))
	_sun_factor = float(eyes.get("sun_factor", _sun_factor))
	_below_nose = deg_to_rad(float(eyes.get("below_nose_deg", 12.0)))
	_below_side = deg_to_rad(float(eyes.get("below_side_deg", 40.0)))
	_below_tail = deg_to_rad(float(eyes.get("below_tail_deg", 8.0)))
	_dead_astern = deg_to_rad(float(eyes.get("dead_astern_deg", 12.0)))
	_tunnel = deg_to_rad(float(eyes.get("tunnel_deg", 30.0)))
	_notice_ticks = float(eyes.get("g_notice_s", 0.2)) * SimConstants.TICK_RATE
	_ground_per_m = _fighter_m / float(eyes.get("ground_length_m", 10.0))
	var jet: RefCounted = world.jets[index]
	_lift_at_limit = jet.lift.at(rad_to_deg(jet.fbw_alpha_limit))
	_map = MovingMap.new(world.terrain, world.structures)


## This tick's picture. Call once per tick, before the world steps.
func look() -> RefCounted:
	var now: int = _world.tick
	var jet: RefCounted = _world.jets[_index]
	var picture: RefCounted = Picture.new()
	picture.tick = now
	if (now + _phase) % SCAN_TICKS == 0 or _ground.is_empty():
		_sweep(jet, now)
	if (now + _phase) % GROUND_TICKS == 0 or _ground.is_empty():
		_look_at_ground(jet, now)
	if (now + _phase) % GROUND_UNITS_TICKS == 0:
		_sweep_ground(jet, now)
	picture.own = _instruments(jet, now)
	for id in _seen:
		picture.contacts.append(Contact.copy_of(_seen[id]))
	for id in _ground_seen:
		picture.ground.append(Contact.copy_of(_ground_seen[id]))
	if _radio != null:
		picture.calls = _radio.heard(_team_of[_index], _index, now)
	# The sight is read at each sweep, on what that sweep found: it shows
	# the pilot nothing its own look at the sky didn't.
	if (now + _phase) % SCAN_TICKS == 0:
		_aim_sight(jet, now)
	picture.hud_target = _hud_target
	picture.hud_aim = _hud_aim
	picture.hud_time = _hud_time
	picture.hud_tick = _hud_tick
	picture.hud_range = _hud_range
	picture.hud_rate = _hud_rate
	picture.hud_rate_ok = _hud_rate_ok
	return picture


## One sweep of the sky: what the eyes and the radar can see now.
func _sweep(jet: RefCounted, now: int) -> void:
	var found: Dictionary = {}
	if jet.crashed:
		_found = found
		_seen = {}
		return
	var eye: Vector3 = jet.position
	var back: Quaternion = jet.orientation.inverse()
	var nose: Vector3 = jet.orientation * Vector3.FORWARD
	var vignette: float = jet.pilot.vignette()
	var notice: float = _notice_ticks * jet.pilot.strain()
	for j in _world.jets.size():
		if j == _index:
			continue
		var other: RefCounted = _world.jets[j]
		if other.crashed:
			continue
		var sources: int = 0
		if _eyes_see(eye, back, other.position, _fighter_m, _found.has(j), now, vignette):
			sources |= Contact.EYES
		if _radar.shows(_world.terrain, eye, nose, other.position):
			sources |= Contact.RADAR
		if sources != 0:
			found[j] = sources
	for missile in _world.missiles:
		var id: int = Contact.MISSILE_IDS + int(missile.id)
		# A burning motor's plume is spotted as far as a fighter. Once it
		# coasts, only the missile itself is seen, and only close in.
		var spot_m: float = _fighter_m if missile.burning() else _missile_m
		if _eyes_see(eye, back, missile.position, spot_m, _found.has(id), now, vignette):
			found[id] = Contact.EYES
	# Noticing takes longer under G: a contact the eyes alone have only just
	# picked up joins the picture once it has stayed in sight that long.
	var since: Dictionary = {}
	for id in found:
		since[id] = _sight_since.get(id, now)
	_sight_since = since
	if notice > 0.0:
		for id in found.keys():
			if found[id] == Contact.EYES and not _found.has(id) and now - int(since[id]) < notice:
				found.erase(id)
	_found = found
	_seen = {}
	for id in _found:
		var contact: RefCounted = _contact(int(id), int(_found[id]))
		if contact != null:
			_seen[id] = contact


## One look over the ground: the vehicles and trucks the eyes can see now.
func _sweep_ground(jet: RefCounted, now: int) -> void:
	var found: Dictionary = {}
	_ground_seen = {}
	if jet.crashed:
		_ground_found = found
		return
	var eye: Vector3 = jet.position
	var back: Quaternion = jet.orientation.inverse()
	var vignette: float = jet.pilot.vignette()
	for i in _world.vehicles.size():
		if _sees_unit(eye, back, _world.vehicles[i], _ground_found.has(Contact.VEHICLE_IDS + i), now, vignette):
			found[Contact.VEHICLE_IDS + i] = true
	for i in _world.trucks.size():
		if _sees_unit(eye, back, _world.trucks[i], _ground_found.has(Contact.TRUCK_IDS + i), now, vignette):
			found[Contact.TRUCK_IDS + i] = true
	_ground_found = found
	for id in found:
		_ground_seen[id] = _ground_contact(int(id))


## Whether the eyes see a ground unit: by its length, at the top of its box,
## with nothing built in the way.
func _sees_unit(eye: Vector3, back: Quaternion, unit: RefCounted, in_sight: bool, now: int, vignette: float) -> bool:
	var spot: float = _ground_per_m * 2.0 * maxf(unit.half.z, unit.half.x)
	var point: Vector3 = unit.centre() + Vector3.UP * unit.half.y * 0.9
	var reach: float = spot * (_keep if in_sight else 1.0)
	if eye.distance_squared_to(point) > reach * reach:
		return false
	if not _eyes_see(eye, back, point, spot, in_sight, now, vignette):
		return false
	return _world.structures.first_hit(eye, point, 0.0) < 0.0


## A ground unit as the last look saw it.
func _ground_contact(id: int) -> RefCounted:
	var c: RefCounted = Contact.new()
	c.id = id
	c.kind = Contact.Kind.GROUND
	c.sources = Contact.EYES
	c.seen_tick = _world.tick
	var unit: RefCounted
	if id >= Contact.TRUCK_IDS:
		unit = _world.trucks[id - Contact.TRUCK_IDS]
	else:
		var i: int = id - Contact.VEHICLE_IDS
		unit = _world.vehicles[i]
		c.team = _world.vehicle_sides[i] if i < _world.vehicle_sides.size() else -1
		c.velocity = unit.orientation() * Vector3.FORWARD * unit.speed
	c.what = unit.id
	c.position = unit.centre()
	c.orientation = unit.orientation()
	c.has_orientation = true
	c.dead = unit.wrecked
	return c


## Whether the pilot's eyes, at `eye` and turned by `back` into the cockpit's
## axes, can see something at `point` whose clear-air spotting range is
## `spot_m`.
func _eyes_see(eye: Vector3, back: Quaternion, point: Vector3, spot_m: float, in_sight: bool, now: int, vignette: float) -> bool:
	var to: Vector3 = point - eye
	var d: float = to.length()
	var reach: float = spot_m * (_keep if in_sight else 1.0)
	if d > reach or d < 1.0:
		return false
	var line: Vector3 = to / d
	if not _in_view(back * line, vignette):
		return false
	if line.dot(SUN) > _sun_cos:
		reach *= _sun_factor
	if d > reach:
		return false
	reach *= _world.wind.sight(eye, point, now)
	if d > reach:
		return false
	return _world.terrain.line_of_sight(eye, point)


## Whether a direction in the cockpit's axes (x right, y up, -z ahead) is in
## view: above the nose, the rails and the spine, clear of the seat and tail,
## and inside the vignette.
func _in_view(local: Vector3, vignette: float) -> bool:
	var up: float = asin(clampf(local.y, -1.0, 1.0))
	var round_from_nose: float = absf(atan2(local.x, -local.z))
	var lowest: float
	if round_from_nose < 0.5235988:
		lowest = _below_nose
	elif round_from_nose < 1.5707963:
		lowest = lerpf(_below_nose, _below_side, (round_from_nose - 0.5235988) / 1.0471976)
	elif round_from_nose < 2.6179939:
		lowest = lerpf(_below_side, _below_tail, (round_from_nose - 1.5707963) / 1.0471976)
	else:
		lowest = _below_tail
	if up < -lowest:
		return false
	if round_from_nose > PI - _dead_astern and up < _dead_astern:
		return false
	if vignette > 0.0:
		var cone: float = lerpf(PI, _tunnel, vignette)
		if acos(clampf(-local.z, -1.0, 1.0)) > cone:
			return false
	return true


## A contact from the last sweep, where it is now.
func _contact(id: int, sources: int) -> RefCounted:
	var c: RefCounted = Contact.new()
	c.id = id
	c.sources = sources
	c.seen_tick = _world.tick
	if id >= Contact.MISSILE_IDS:
		var missile: RefCounted = null
		for m in _world.missiles:
			if Contact.MISSILE_IDS + int(m.id) == id:
				missile = m
				break
		if missile == null:
			return null
		c.kind = Contact.Kind.MISSILE
		c.position = missile.position
		c.velocity = missile.velocity
		return c
	var jet: RefCounted = _world.jets[id]
	if jet.crashed:
		return null
	c.kind = Contact.Kind.JET
	c.team = _team_of[id] if id < _team_of.size() else -1
	c.position = jet.position
	c.velocity = jet.velocity
	c.dead = jet.killed
	if sources & Contact.EYES:
		c.orientation = jet.orientation
		c.has_orientation = true
	return c


func _instruments(jet: RefCounted, now: int) -> RefCounted:
	var o: RefCounted = Instruments.new()
	o.tick = now
	o.position = jet.position
	o.velocity = jet.velocity
	o.orientation = jet.orientation
	o.angular_velocity = jet.angular_velocity
	o.airspeed = jet.airspeed
	o.mach = jet.mach
	o.agl = jet.position.y - float(_world.structures.surface_at(jet.position.x, jet.position.z, _world.terrain)[0])
	o.g = jet.load_factor
	o.alpha = jet.alpha
	o.core_spool = jet.core_spool
	o.afterburner = jet.afterburner
	o.g_max = jet.fbw_g_max
	o.g_available = minf(jet.fbw_g_max, jet.dynamic_pressure * jet.wing_area * _lift_at_limit * jet.lift_mach.at(jet.mach) / (jet.mass * SimConstants.GRAVITY))
	o.g_min = jet.fbw_g_min
	o.roll_rate_max = jet.fbw_roll_rate_max
	# How the jet rolls at this speed: the ailerons' full throw (less where the
	# air loads won't let them reach it) holds a roll rate that grows with
	# speed, up to the fly-by-wire's limit; and the fly-by-wire builds a roll
	# only as fast as the rudder can swing the nose to follow it.
	var q: float = jet.dynamic_pressure
	var aileron_reach: float = jet.aileron_max if q <= jet.aileron_force_limit_q else jet.aileron_max * jet.aileron_force_limit_q / q
	var rudder_reach: float = jet.rudder_max if q <= jet.rudder_force_limit_q else jet.rudder_max * jet.rudder_force_limit_q / q
	var power: float = jet._roll_power
	o.roll_rate_available = minf(jet.fbw_roll_rate_max * power, aileron_reach * jet.roll_per_aileron * power * 2.0 * maxf(jet.airspeed, 30.0) / maxf(-jet.roll_damping * jet.span, 1e-3))
	o.roll_accel_max = q * jet.wing_area * jet.span * jet.roll_per_aileron * aileron_reach * power / maxf(jet.inertia.z.z, 1.0)
	o.roll_build = 0.5 * q * jet.wing_area * jet.span * jet.yaw_per_rudder * rudder_reach / maxf(jet.inertia.y.y, 1.0)
	o.roll_cap_tan = 2.0 * o.roll_build * jet.fbw_yaw_stop_s
	o.sideslip_per_pedal = jet.fbw_sideslip_per_pedal
	o.vignette = jet.pilot.vignette()
	o.strain = jet.pilot.strain()
	var left := PackedFloat32Array()
	var hit: int = 0
	for part in jet.structure.size():
		left.append(jet.structure[part] / maxf(jet.part_strength[part], 1.0))
		if jet.part_hit(part):
			hit += 1
	o.structure_left = left
	o.parts_hit = hit
	o.killed = jet.killed
	o.crashed = jet.crashed
	o.lock_warning = jet.lock_warning
	o.launch_warning = jet.launch_warning
	o.magazine = jet.magazine
	o.reloading = jet.reload_ticks > 0
	o.has_gun = jet.gun_type >= 0
	if jet.missile_type >= 0 and jet.missile_type < _world.missile_types.size():
		var missile_type: RefCounted = _world.missile_types[jet.missile_type]
		o.missile_seeker = missile_type.seeker
		o.missile_cone = acos(clampf(missile_type.seeker_cone_cos, -1.0, 1.0))
	o.military_detent = jet.military_detent
	o.ground = _ground
	o.map = _map
	o.ground_heading = _ground_heading
	o.ground_origin = _ground_origin
	return o


## The ground ahead, off the moving map.
func _look_at_ground(jet: RefCounted, now: int) -> void:
	var v: Vector3 = jet.velocity
	var heading: float
	if Vector2(v.x, v.z).length() > 1.0:
		heading = atan2(v.x, -v.z)
	else:
		var nose: Vector3 = jet.orientation * Vector3.FORWARD
		heading = atan2(nose.x, -nose.z)
	_ground_heading = heading
	_ground_origin = jet.position
	var ground := PackedFloat32Array()
	for off in Instruments.PROBE_HEADINGS:
		var along := Vector3(sin(heading + off), 0.0, -cos(heading + off))
		for d in Instruments.PROBE_DISTANCES:
			var p: Vector3 = jet.position + along * d
			ground.append(_map.ground(p.x, p.z))
	_ground = ground


## The gunsight: it ranges on the nearest jet ahead of the nose that the
## pilot's eyes or radar have (the sight's own radar can't see through
## terrain either), and solves the lead a few times a second.
func _aim_sight(jet: RefCounted, now: int) -> void:
	if jet.crashed or jet.gun_type < 0:
		_hud_target = -1
		return
	var target: int = Gunsight.target_for(_world, _index, _found) if not _found.is_empty() else -1
	if target != _hud_target or (now + _phase) % HUD_TICKS == 0:
		var warm: Dictionary = {}
		var before := Vector3.ZERO
		var before_tick: int = -1
		if target == _hud_target and _hud_tick >= 0:
			warm = {"aim": _hud_aim, "time": _hud_time}
			before = _hud_aim
			before_tick = _hud_tick
		_hud_target = target
		_hud_tick = -1
		_hud_rate = Vector3.ZERO
		_hud_rate_ok = false
		if target >= 0:
			var solved: Dictionary = Gunsight.solve(_world, jet, _world.jets[target], true, warm)
			if solved["valid"]:
				_hud_aim = solved["aim"]
				_hud_time = solved["time"]
				_hud_tick = now
				_hud_range = jet.position.distance_to(_world.jets[target].position)
				# The pipper's drift since the last solution.
				if before_tick >= 0 and now > before_tick:
					var axis: Vector3 = before.cross(_hud_aim)
					if axis.length() > 1e-9:
						_hud_rate = axis.normalized() * (before.angle_to(_hud_aim) / ((now - before_tick) * SimConstants.DT))
					_hud_rate_ok = true
