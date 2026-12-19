## A jet: a six-degrees-of-freedom rigid body flying through the air.
##
## Everything comes from forces. Lift, drag and side force come from the
## airframe's angle-of-attack, sideslip and Mach curves; moments come from its
## stability, damping and control-surface curves; thrust comes from an engine
## that spools and loses power with altitude; gravity pulls on the centre of
## mass. Ordnance on pylons adds mass, drag and rotational inertia, and moves
## the centre of mass, so a lopsided load pulls the jet.
##
## Axes. Godot's body axes are +X right, +Y up, -Z forward. The aerodynamics
## use the usual aircraft axes (x forward, y right, z down), so a reader can
## check every sign against a textbook. Angles in the data files are degrees;
## inside, radians.
##
## The stick moves the control surfaces through rate-limited actuators. With
## assists on (the default), a fly-by-wire computer reads the stick as a G and
## roll-rate request and flies the surfaces for the pilot: it limits angle of
## attack, trims itself, coordinates turns and recovers stalls. It only ever
## moves the same surfaces, so it can't add energy or performance. Hardcore
## switches it off: the stick moves the surfaces directly, and the angle of
## attack is the pilot's job.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const Table = preload("res://sim/math/table.gd")

## SimInput.buttons: release the next store, in pylon order.
const BUTTON_RELEASE_STORE: int = 1
const BASE_STATE_SIZE: int = 28
const SEA_LEVEL_DENSITY: float = 1.225
const FBW_ALPHA_SLEW: float = deg_to_rad(45.0)  # rad/s

# --- Airframe: set by configure() from a data file ---
var airframe_id: String = ""
var display_name: String = ""
var empty_mass: float = 10000.0
var airframe_inertia := Vector3(50000.0, 60000.0, 10000.0)  # about pitch (x), yaw (y), roll (z)
var wing_area: float = 30.0
var span: float = 10.0
var chord: float = 3.0
var terrain_clearance: float = 1.5

var lift := Table.new()  # alpha (deg) -> lift coefficient
var lift_mach := Table.new()  # Mach -> lift factor
var drag_zero_lift := Table.new()  # Mach -> zero-lift drag coefficient
var drag_alpha := Table.new()  # alpha (deg) -> drag from angle of attack
var drag_alpha_mach := Table.new()  # Mach -> factor on drag from angle of attack
var pitch_static := Table.new()  # alpha (deg) -> pitching moment coefficient
var pitch_static_mach := Table.new()  # Mach -> factor on pitch stability
var yaw_stability := Table.new()  # alpha (deg) -> Cn per radian of sideslip
var roll_stability := Table.new()  # alpha (deg) -> Cl per radian of sideslip
var side_force_per_rad: float = -1.0
var pitch_damping: float = -6.0
var roll_damping: float = -0.4
var roll_from_yaw_rate: float = 0.15
var yaw_damping: float = -0.25
var yaw_from_roll_rate: float = -0.02
var pitch_per_elevator: float = 0.9
var roll_per_aileron: float = 0.12
var yaw_per_rudder: float = 0.03
var yaw_per_aileron: float = -0.008
var roll_per_rudder: float = -0.005
var side_force_per_rudder: float = -0.1

var elevator_max: float = deg_to_rad(25.0)
var aileron_max: float = deg_to_rad(22.0)
var rudder_max: float = deg_to_rad(30.0)
var elevator_rate: float = deg_to_rad(90.0)
var aileron_rate: float = deg_to_rad(250.0)
var rudder_rate: float = deg_to_rad(120.0)
## Above these dynamic pressures (Pa), the actuators can't push a surface to
## its full travel: the most it reaches falls as q_limit / q.
var elevator_force_limit_q: float = 9000.0
var aileron_force_limit_q: float = 25000.0
var rudder_force_limit_q: float = 20000.0

var thrust_idle: float = 3000.0
var thrust_military: float = 60000.0
var thrust_afterburner: float = 100000.0
var dry_density_exponent: float = 0.75
var afterburner_density_exponent: float = 0.8
var dry_ram := Table.new()  # Mach -> dry thrust factor
var afterburner_ram := Table.new()  # Mach -> afterburner thrust factor
var military_detent: float = 0.8  # throttle above this is afterburner
var spool_up_time: float = 2.4  # s, idle to military
var spool_down_time: float = 1.6  # s, military to idle
var afterburner_light_time: float = 0.6  # s, military to full afterburner
var afterburner_cut_time: float = 0.3  # s

# Fly-by-wire limits.
var fbw_g_max: float = 9.0
var fbw_g_min: float = -3.0
var fbw_alpha_limit: float = deg_to_rad(25.0)
var fbw_alpha_negative_limit: float = deg_to_rad(-12.0)
var fbw_roll_rate_max: float = deg_to_rad(240.0)
var fbw_sideslip_per_pedal: float = deg_to_rad(8.0)

## Pylons: position in Godot body axes (m) and a name.
var pylons: Array = []
## Store types: name -> {"mass_kg", "drag_area_m2", "drag_mach" Table}.
var store_types: Dictionary = {}
var _store_names: Array = []

# --- State: everything a snapshot holds ---
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var orientation := Quaternion.IDENTITY
var angular_velocity := Vector3.ZERO  # rad/s in Godot body axes
var elevator: float = 0.0  # rad, positive pitches the nose up
var aileron: float = 0.0  # rad, positive rolls right
var rudder: float = 0.0  # rad, positive yaws the nose right
var core_spool: float = 0.0  # 0 idle to 1 military
var afterburner: float = 0.0  # 0 off to 1 full
var loads := PackedInt32Array()  # store type index per pylon, -1 empty
var previous_buttons: int = 0
var crashed: bool = false
## Assists on: the fly-by-wire flies the surfaces. Off: Hardcore.
var assists: bool = true
var fbw_trim: float = 0.0  # the computer's G trim: a fraction on the load it asks for
var fbw_last_alpha: float = 0.0
var fbw_alpha_command: float = 0.0  # rad, slewed toward what the stick asks
var fbw_roll_command: float = 0.0  # rad/s, slewed so the rudder can keep up

# --- Derived from the loads ---
var mass: float = 10000.0
var center_of_mass := Vector3.ZERO
var inertia := Basis.IDENTITY
var inertia_inverse := Basis.IDENTITY

# --- Telemetry: the last force evaluation, for instruments and tests ---
var alpha: float = 0.0
var beta: float = 0.0
var mach: float = 0.0
var airspeed: float = 0.0
var dynamic_pressure: float = 0.0
var load_factor: float = 1.0
var lift_coefficient: float = 0.0
var thrust: float = 0.0
## What the stick (or the fly-by-wire) asked of the surfaces this tick, in
## radians: elevator, aileron, rudder, before the actuators.
var surface_commands := Vector3.ZERO

# Per-tick air, set before integrating.
var _wind := Vector3.ZERO
var _density: float = SEA_LEVEL_DENSITY
var _sound: float = 340.0
var _telemetry: bool = false


func configure(data: Dictionary, stores: Dictionary) -> void:
	airframe_id = data.get("id", "")
	display_name = data.get("name", airframe_id)
	empty_mass = float(data["mass_kg"])
	var inertia_data: Array = data["inertia_kg_m2"]
	airframe_inertia = Vector3(float(inertia_data[0]), float(inertia_data[1]), float(inertia_data[2]))
	wing_area = float(data["wing_area_m2"])
	span = float(data["span_m"])
	chord = float(data["chord_m"])
	terrain_clearance = float(data.get("terrain_clearance_m", terrain_clearance))

	var aero: Dictionary = data["aero"]
	lift = Table.new().build(aero["lift"], 0.5)
	lift_mach = Table.new().build(aero["lift_mach"], 0.01)
	drag_zero_lift = Table.new().build(aero["drag_zero_lift"], 0.01)
	drag_alpha = Table.new().build(aero["drag_alpha"], 0.5)
	drag_alpha_mach = Table.new().build(aero["drag_alpha_mach"], 0.01)
	pitch_static = Table.new().build(aero["pitch_static"], 0.5)
	pitch_static_mach = Table.new().build(aero["pitch_static_mach"], 0.01)
	yaw_stability = Table.new().build(aero["yaw_stability"], 0.5)
	roll_stability = Table.new().build(aero["roll_stability"], 0.5)
	side_force_per_rad = float(aero["side_force_per_rad"])
	pitch_damping = float(aero["pitch_damping"])
	roll_damping = float(aero["roll_damping"])
	roll_from_yaw_rate = float(aero["roll_from_yaw_rate"])
	yaw_damping = float(aero["yaw_damping"])
	yaw_from_roll_rate = float(aero["yaw_from_roll_rate"])
	pitch_per_elevator = float(aero["pitch_per_elevator"])
	roll_per_aileron = float(aero["roll_per_aileron"])
	yaw_per_rudder = float(aero["yaw_per_rudder"])
	yaw_per_aileron = float(aero["yaw_per_aileron"])
	roll_per_rudder = float(aero["roll_per_rudder"])
	side_force_per_rudder = float(aero["side_force_per_rudder"])

	var controls: Dictionary = data["controls"]
	elevator_max = deg_to_rad(float(controls["elevator_max_deg"]))
	aileron_max = deg_to_rad(float(controls["aileron_max_deg"]))
	rudder_max = deg_to_rad(float(controls["rudder_max_deg"]))
	elevator_rate = deg_to_rad(float(controls["elevator_rate_deg_s"]))
	aileron_rate = deg_to_rad(float(controls["aileron_rate_deg_s"]))
	rudder_rate = deg_to_rad(float(controls["rudder_rate_deg_s"]))
	elevator_force_limit_q = float(controls["elevator_force_limit_q_pa"])
	aileron_force_limit_q = float(controls["aileron_force_limit_q_pa"])
	rudder_force_limit_q = float(controls["rudder_force_limit_q_pa"])

	var engine: Dictionary = data["engine"]
	thrust_idle = float(engine["thrust_idle_n"])
	thrust_military = float(engine["thrust_military_n"])
	thrust_afterburner = float(engine["thrust_afterburner_n"])
	dry_density_exponent = float(engine["dry_density_exponent"])
	afterburner_density_exponent = float(engine["afterburner_density_exponent"])
	dry_ram = Table.new().build(engine["dry_ram"], 0.01)
	afterburner_ram = Table.new().build(engine["afterburner_ram"], 0.01)
	military_detent = float(engine["military_detent"])
	spool_up_time = float(engine["spool_up_s"])
	spool_down_time = float(engine["spool_down_s"])
	afterburner_light_time = float(engine["afterburner_light_s"])
	afterburner_cut_time = float(engine["afterburner_cut_s"])

	var fbw: Dictionary = data["fly_by_wire"]
	fbw_g_max = float(fbw["g_max"])
	fbw_g_min = float(fbw["g_min"])
	fbw_alpha_limit = deg_to_rad(float(fbw["alpha_limit_deg"]))
	fbw_alpha_negative_limit = deg_to_rad(float(fbw["alpha_negative_limit_deg"]))
	fbw_roll_rate_max = deg_to_rad(float(fbw["roll_rate_max_deg_s"]))
	fbw_sideslip_per_pedal = deg_to_rad(float(fbw["sideslip_per_pedal_deg"]))

	pylons = []
	for p in data.get("pylons", []):
		var at: Array = p["position_m"]
		pylons.append({"name": p["name"], "position": Vector3(float(at[0]), float(at[1]), float(at[2]))})
	store_types = {}
	_store_names = []
	for store_name in stores:
		var s: Dictionary = stores[store_name]
		store_types[store_name] = {
			"mass": float(s["mass_kg"]),
			"drag_area": float(s["drag_area_m2"]),
			"drag_mach": Table.new().build(s["drag_mach"], 0.01),
		}
		_store_names.append(store_name)
	loads = PackedInt32Array()
	loads.resize(pylons.size())
	loads.fill(-1)
	_update_mass_properties()


func state_size() -> int:
	return BASE_STATE_SIZE + pylons.size()


## Hangs a store on a pylon, by store name. An empty name clears the pylon.
func load_store(pylon: int, store_name: String) -> void:
	loads[pylon] = _store_names.find(store_name) if store_name != "" else -1
	_update_mass_properties()


func place(start_position: Vector3, start_velocity: Vector3, start_orientation: Quaternion) -> void:
	position = start_position
	velocity = start_velocity
	orientation = start_orientation.normalized()
	angular_velocity = Vector3.ZERO
	elevator = 0.0
	aileron = 0.0
	rudder = 0.0
	core_spool = 0.8
	afterburner = 0.0
	previous_buttons = 0
	crashed = false
	fbw_trim = 0.0
	fbw_last_alpha = _air_alpha()
	fbw_alpha_command = fbw_last_alpha
	fbw_roll_command = 0.0


## The jet hit the ground: it stops where it hit.
func crash(at: Vector3) -> void:
	position = at
	velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	crashed = true


func step(inputs: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	var stick_pitch: float = inputs[offset]
	var stick_roll: float = inputs[offset + 1]
	var stick_yaw: float = inputs[offset + 2]
	var throttle: float = inputs[offset + 3]
	var buttons: int = int(inputs[offset + 4])

	if buttons & BUTTON_RELEASE_STORE and not previous_buttons & BUTTON_RELEASE_STORE:
		_release_next_store()
	previous_buttons = buttons

	# The air this tick.
	_wind = world.wind.wind_at(position, world.tick)
	var altitude: float = position.y
	_density = Atmosphere.density(altitude)
	_sound = Atmosphere.speed_of_sound(altitude)
	var air_speed: float = (velocity - _wind).length()
	var q: float = 0.5 * _density * air_speed * air_speed

	# Surface commands: straight from the stick in Hardcore, or from the
	# fly-by-wire computer.
	var commands := Vector3(stick_pitch * elevator_max, stick_roll * aileron_max, stick_yaw * rudder_max)
	if assists:
		commands = _fly_by_wire(stick_pitch, stick_roll, stick_yaw, air_speed, q, dt)
	surface_commands = commands

	# Actuators: rate-limited, and short of full travel at high dynamic pressure.
	elevator = move_toward(elevator, _limited(commands.x, elevator_max, elevator_force_limit_q, q), elevator_rate * dt)
	aileron = move_toward(aileron, _limited(commands.y, aileron_max, aileron_force_limit_q, q), aileron_rate * dt)
	rudder = move_toward(rudder, _limited(commands.z, rudder_max, rudder_force_limit_q, q), rudder_rate * dt)

	# Engine: the core spools to military first, then the afterburner lights.
	var dry_target: float = clampf(throttle / military_detent, 0.0, 1.0)
	var wet_target: float = clampf((throttle - military_detent) / (1.0 - military_detent), 0.0, 1.0)
	var spool_time: float = spool_up_time if dry_target > core_spool else spool_down_time
	core_spool = move_toward(core_spool, dry_target, dt / spool_time)
	if wet_target > afterburner and core_spool >= 1.0:
		afterburner = move_toward(afterburner, wet_target, dt / afterburner_light_time)
	elif wet_target < afterburner or core_spool < 1.0:
		afterburner = move_toward(afterburner, wet_target if core_spool >= 1.0 else 0.0, dt / afterburner_cut_time)
	thrust = thrust_at(altitude, air_speed / _sound, core_spool, afterburner)

	# Midpoint integration of the rigid body.
	_telemetry = true
	var k1: Array = _accelerations(velocity, orientation, angular_velocity)
	_telemetry = false
	var half: float = 0.5 * dt
	var v_mid: Vector3 = velocity + k1[0] * half
	var w_mid: Vector3 = angular_velocity + k1[1] * half
	var q_mid: Quaternion = _rotated(orientation, angular_velocity, half)
	var k2: Array = _accelerations(v_mid, q_mid, w_mid)
	position += v_mid * dt
	velocity += k2[0] * dt
	orientation = _rotated(orientation, w_mid, dt)
	angular_velocity += k2[1] * dt


## Runs the force model on the current state without moving, to refresh the
## telemetry (angle of attack, G and so on) after a tick or a restore.
func measure(world: RefCounted) -> void:
	_wind = world.wind.wind_at(position, world.tick)
	_density = Atmosphere.density(position.y)
	_sound = Atmosphere.speed_of_sound(position.y)
	thrust = thrust_at(position.y, (velocity - _wind).length() / _sound, core_spool, afterburner)
	_telemetry = true
	_accelerations(velocity, orientation, angular_velocity)
	_telemetry = false


## Angle of attack from the current state, in radians.
func _air_alpha() -> float:
	var air: Vector3 = orientation.inverse() * (velocity - _wind)
	return atan2(-air.y, -air.z)


## The fly-by-wire computer. Reads the stick as requests and returns surface
## commands (elevator, aileron, rudder, in radians), worked out from the
## current state alone, so a replay or a rewind computes the same.
##
## Pitch: the stick asks for G (full back is the G limit, centre is 1 G, full
## forward the negative limit). The computer turns the G into an angle of
## attack from the airframe's lift curve, trims out any error, and never asks
## past the angle-of-attack limit, so it can't stall the wing; above the limit
## it drives the nose down, which is the stall recovery.
## Roll: the stick asks for a roll rate. Rudder: the computer holds the
## sideslip at zero, or at what the pedals ask for.
func _fly_by_wire(stick_pitch: float, stick_roll: float, stick_yaw: float, speed: float, q: float, dt: float) -> Vector3:
	if speed < 1.0 or q < 1.0:
		return Vector3.ZERO
	var air: Vector3 = orientation.inverse() * (velocity - _wind)
	var a: float = atan2(-air.y, -air.z)
	var b: float = asin(clampf(air.x / speed, -1.0, 1.0))
	var m: float = speed / _sound
	var a_deg: float = rad_to_deg(a)
	var factor: float = lift_mach.at(m)
	var g_now: float = q * wing_area * (lift.at(a_deg) * factor * cos(a) + (drag_zero_lift.at(m) + drag_alpha.at(a_deg) * drag_alpha_mach.at(m)) * sin(a)) / (mass * SimConstants.GRAVITY)

	var g_wanted: float = 1.0 + stick_pitch * ((fbw_g_max - 1.0) if stick_pitch >= 0.0 else (1.0 - fbw_g_min))
	var load_coefficient: float = mass * SimConstants.GRAVITY / (q * wing_area)
	var a_wanted: float = _alpha_for_load(g_wanted * load_coefficient * (1.0 + fbw_trim), factor, m)
	# Too slow for what's asked and the pilot isn't hauling on the stick:
	# unload, so the jet gathers speed instead of mushing at the limit.
	if a_wanted >= fbw_alpha_limit and stick_pitch < 0.3:
		a_wanted = fbw_alpha_limit - deg_to_rad(10.0)
	var limited: bool = a_wanted >= fbw_alpha_limit or a_wanted <= fbw_alpha_negative_limit
	a_wanted = clampf(a_wanted, fbw_alpha_negative_limit, fbw_alpha_limit)
	var alpha_rate: float = (a - fbw_last_alpha) / dt
	# Trim only in steady flight, once the nose has caught up with the
	# command, so manoeuvring never winds it up.
	var steady: bool = absf(fbw_alpha_command - a) < deg_to_rad(0.3) and absf(alpha_rate) < deg_to_rad(1.0) \
		and absf(angular_velocity.z) < deg_to_rad(10.0)
	if not limited and steady and absf(g_wanted) > 0.2:
		fbw_trim = clampf(fbw_trim + 0.5 * (g_wanted - g_now) / g_wanted * dt, -0.15, 0.15)
	# The command moves at a finite rate, so the nose arrives at the limit
	# without overshooting it.
	fbw_alpha_command = move_toward(fbw_alpha_command, a_wanted, FBW_ALPHA_SLEW * dt)
	fbw_last_alpha = a
	var pitch_rate: float = angular_velocity.x
	var held: float = -(pitch_static.at(rad_to_deg(fbw_alpha_command)) * pitch_static_mach.at(m)
		+ pitch_damping * pitch_rate * chord / (2.0 * speed)) / pitch_per_elevator
	var elevator_command: float = held + 1.2 * (fbw_alpha_command - a) - 0.5 * alpha_rate
	# The limiter looks ahead and pushes back before the nose gets to the
	# angle-of-attack limit, or to the angle that would pull past the G limit.
	# (That angle is never below the command, so it's only worked out when
	# the nose is heading past the command.)
	var ahead: float = a + alpha_rate * 0.3
	if ahead > a_wanted:
		var top: float = minf(fbw_alpha_limit, _alpha_for_load(fbw_g_max * load_coefficient * (1.0 + fbw_trim), factor, m))
		if ahead > top:
			elevator_command -= 3.0 * (ahead - top)
	elif ahead < fbw_alpha_negative_limit:
		elevator_command -= 3.0 * (ahead - fbw_alpha_negative_limit)

	var span_scale: float = span / (2.0 * speed)
	var p: float = -angular_velocity.z
	# Rolling about the flight path at an angle of attack takes a yaw rate of
	# p·tan(α), so the roll rate may only build as fast as half the rudder's
	# yaw authority can follow.
	var rudder_reach: float = rudder_max if q <= rudder_force_limit_q else rudder_max * rudder_force_limit_q / q
	var yaw_accel: float = 0.5 * q * wing_area * span * yaw_per_rudder * rudder_reach / inertia.y.y
	var roll_accel: float = yaw_accel / maxf(absf(tan(clampf(a, -1.2, 1.2))), 0.02)
	var previous_roll_command: float = fbw_roll_command
	var roll_target: float = stick_roll * fbw_roll_rate_max
	# Easing off: the command never runs ahead of the roll the jet has, and it
	# stops a roll four times as fast as it starts one, for a crisp stop.
	var easing: bool = absf(roll_target) < absf(fbw_roll_command)
	if easing and absf(p) < absf(fbw_roll_command):
		fbw_roll_command = signf(fbw_roll_command) * maxf(absf(p), absf(roll_target))
	fbw_roll_command = move_toward(fbw_roll_command, roll_target, roll_accel * (4.0 if easing else 1.0) * dt)
	var roll_command_rate: float = (fbw_roll_command - previous_roll_command) / dt
	var p_wanted: float = fbw_roll_command
	var aileron_command: float = (-roll_damping * p_wanted * span_scale - roll_stability.at(a_deg) * b
		+ 1.0 * (p_wanted - p) * span_scale) / roll_per_aileron

	# Rudder: roll about the flight path, not the nose. That takes a yaw rate
	# of p·tan(α), and the rudder that cancels adverse yaw from the ailerons
	# and the roll; feedback holds the sideslip.
	var r: float = -angular_velocity.y
	var r_wanted: float = p * tan(clampf(a, -1.2, 1.2))
	var b_wanted: float = -stick_yaw * fbw_sideslip_per_pedal
	# Wing stalled: recover first. Ailerons neutral, so they can't feed a spin;
	# rudder against the yaw and the slide; the nose eased down.
	if a > fbw_alpha_limit + deg_to_rad(3.0) or a < fbw_alpha_negative_limit - deg_to_rad(3.0):
		fbw_roll_command = 0.0
		var spin_rudder: float = -1.0 * r * span_scale / yaw_per_rudder + 1.0 * b
		return Vector3(maxf(elevator_command, -deg_to_rad(16.0)), 0.0, spin_rudder)
	var tan_a: float = tan(clampf(a, -1.2, 1.2))
	var yaw_accel_wanted: float = roll_command_rate * tan_a
	var rudder_command: float = -(yaw_damping * r_wanted * span_scale + yaw_from_roll_rate * p * span_scale
		+ yaw_per_aileron * aileron_command) / yaw_per_rudder \
		+ yaw_accel_wanted * inertia.y.y / (q * wing_area * span * yaw_per_rudder) \
		+ 3.0 * (b - b_wanted) + 1.5 * (r_wanted - r) * span_scale / yaw_per_rudder
	return Vector3(elevator_command, aileron_command, rudder_command)


## Angle of attack (radians) that makes a body normal-force coefficient (lift
## and drag resolved square to the body, what the G meter feels), searched
## on the unstalled part of the curves, between the limits.
func _alpha_for_load(load: float, factor: float, flight_mach: float) -> float:
	var lo: float = rad_to_deg(fbw_alpha_negative_limit)
	var hi: float = rad_to_deg(fbw_alpha_limit)
	if _normal_coefficient(hi, factor, flight_mach) <= load:
		return fbw_alpha_limit
	if _normal_coefficient(lo, factor, flight_mach) >= load:
		return fbw_alpha_negative_limit
	# Start from a straight-line guess on the lift curve's slope at 10°, and
	# narrow the search to 2° either side of it when that brackets the answer.
	var slope: float = lift.at(10.0) * factor / 10.0
	if slope > 0.0:
		var guess: float = clampf(load / slope, lo, hi)
		var g_lo: float = maxf(guess - 2.0, lo)
		var g_hi: float = minf(guess + 2.0, hi)
		if _normal_coefficient(g_lo, factor, flight_mach) <= load and _normal_coefficient(g_hi, factor, flight_mach) >= load:
			lo = g_lo
			hi = g_hi
	for k in 12:
		var mid: float = 0.5 * (lo + hi)
		if _normal_coefficient(mid, factor, flight_mach) < load:
			lo = mid
		else:
			hi = mid
	return deg_to_rad(0.5 * (lo + hi))


func _normal_coefficient(a_deg: float, factor: float, flight_mach: float) -> float:
	var a: float = deg_to_rad(a_deg)
	return lift.at(a_deg) * factor * cos(a) + (drag_zero_lift.at(flight_mach) + drag_alpha.at(a_deg) * drag_alpha_mach.at(flight_mach)) * sin(a)


static func _limited(command: float, travel: float, limit_q: float, q: float) -> float:
	var reach: float = travel if q <= limit_q else travel * limit_q / q
	return clampf(command, -reach, reach)


static func _rotated(q: Quaternion, body_rate: Vector3, dt: float) -> Quaternion:
	var angle: float = body_rate.length() * dt
	if angle <= 0.0:
		return q
	return (q * Quaternion(body_rate.normalized(), angle)).normalized()


func thrust_at(altitude: float, flight_mach: float, core: float, wet: float) -> float:
	var sigma: float = Atmosphere.density(altitude) / SEA_LEVEL_DENSITY
	var dry: float = (thrust_idle + (thrust_military - thrust_idle) * core) * pow(sigma, dry_density_exponent) * dry_ram.at(flight_mach)
	var boost: float = wet * (thrust_afterburner - thrust_military) * pow(sigma, afterburner_density_exponent) * afterburner_ram.at(flight_mach)
	return dry + boost


## The linear and angular accelerations for a state: [world m/s², body rad/s²].
func _accelerations(vel: Vector3, orient: Quaternion, body_rate: Vector3) -> Array:
	var force := Vector3.ZERO  # Godot body axes, N
	var moment := Vector3.ZERO  # Godot body axes, N·m
	var air: Vector3 = orient.inverse() * (vel - _wind)
	var u: float = -air.z
	var v: float = air.x
	var w: float = -air.y
	var speed: float = air.length()
	var a: float = 0.0
	var b: float = 0.0
	var m: float = 0.0
	var q: float = 0.0
	var cl: float = 0.0
	if speed > 0.5:
		a = atan2(w, u)
		b = asin(clampf(v / speed, -1.0, 1.0))
		m = speed / _sound
		q = 0.5 * _density * speed * speed
		var a_deg: float = rad_to_deg(a)
		var p: float = -body_rate.z  # roll rate, right wing down
		var pitch_rate: float = body_rate.x  # nose up
		var r: float = -body_rate.y  # yaw rate, nose right
		var span_scale: float = span / (2.0 * speed)
		var chord_scale: float = chord / (2.0 * speed)

		cl = lift.at(a_deg) * lift_mach.at(m)
		var cd: float = drag_zero_lift.at(m) + drag_alpha.at(a_deg) * drag_alpha_mach.at(m)
		var cy: float = side_force_per_rad * b + side_force_per_rudder * rudder
		var c_roll: float = roll_stability.at(a_deg) * b + roll_damping * p * span_scale \
			+ roll_from_yaw_rate * r * span_scale + roll_per_aileron * aileron + roll_per_rudder * rudder
		var c_pitch: float = pitch_static.at(a_deg) * pitch_static_mach.at(m) \
			+ pitch_damping * pitch_rate * chord_scale + pitch_per_elevator * elevator
		var c_yaw: float = yaw_stability.at(a_deg) * b + yaw_damping * r * span_scale \
			+ yaw_from_roll_rate * p * span_scale + yaw_per_rudder * rudder + yaw_per_aileron * aileron

		# Lift is square to the airflow in the plane of symmetry, drag is
		# against it, side force is square to both. Aircraft axes.
		var ca: float = cos(a)
		var sa: float = sin(a)
		var cb: float = cos(b)
		var sb: float = sin(b)
		var qs: float = q * wing_area
		var fx: float = qs * (cl * sa - cd * ca * cb - cy * ca * sb)
		var fy: float = qs * (-cd * sb + cy * cb)
		var fz: float = qs * (-cl * ca - cd * sa * cb - cy * sa * sb)
		force = Vector3(fy, -fz, -fx)
		moment = Vector3(qs * chord * c_pitch, -qs * span * c_yaw, -qs * span * c_roll)

	# Thrust along the body, through the airframe's reference point.
	force += Vector3(0.0, 0.0, -thrust)
	# Forces at the reference point turn the jet about its centre of mass.
	moment += (-center_of_mass).cross(force)

	# Stores drag where they hang.
	if speed > 0.5:
		for i in loads.size():
			if loads[i] < 0:
				continue
			var store: Dictionary = store_types[_store_names[loads[i]]]
			var drag: Vector3 = air * (-q * store.drag_area * store.drag_mach.at(m) / speed)
			force += drag
			moment += (pylons[i].position - center_of_mass).cross(drag)

	if _telemetry:
		alpha = a
		beta = b
		mach = m
		airspeed = speed
		dynamic_pressure = q
		lift_coefficient = cl
		load_factor = force.y / (mass * SimConstants.GRAVITY)

	var accel: Vector3 = orient * force / mass + Vector3(0.0, -SimConstants.GRAVITY, 0.0)
	var spin: Vector3 = inertia_inverse * (moment - body_rate.cross(inertia * body_rate))
	return [accel, spin]


func _release_next_store() -> void:
	for i in loads.size():
		if loads[i] >= 0:
			release_store(i)
			return


## Drops the store on a pylon. The centre of mass moves, so the jet's
## position (its centre of mass) moves with it, without the airframe jumping.
func release_store(pylon: int) -> void:
	if loads[pylon] < 0:
		return
	var old_center: Vector3 = center_of_mass
	loads[pylon] = -1
	_update_mass_properties()
	position += orientation * (center_of_mass - old_center)


func _update_mass_properties() -> void:
	mass = empty_mass
	var moment_sum := Vector3.ZERO
	for i in loads.size():
		if loads[i] >= 0:
			var m: float = store_types[_store_names[loads[i]]].mass
			mass += m
			moment_sum += pylons[i].position * m
	center_of_mass = moment_sum / mass
	# Inertia about the centre of mass: the airframe's own, moved by the
	# parallel-axis rule, plus each store as a point mass.
	var t := [airframe_inertia.x, airframe_inertia.y, airframe_inertia.z, 0.0, 0.0, 0.0]
	_add_point_mass(t, empty_mass, -center_of_mass)
	for i in loads.size():
		if loads[i] >= 0:
			_add_point_mass(t, store_types[_store_names[loads[i]]].mass, pylons[i].position - center_of_mass)
	inertia = Basis(Vector3(t[0], t[3], t[4]), Vector3(t[3], t[1], t[5]), Vector3(t[4], t[5], t[2]))
	inertia_inverse = inertia.inverse()


## Adds m(|r|²E - r rᵀ) to [xx, yy, zz, xy, xz, yz].
static func _add_point_mass(t: Array, m: float, r: Vector3) -> void:
	t[0] += m * (r.y * r.y + r.z * r.z)
	t[1] += m * (r.x * r.x + r.z * r.z)
	t[2] += m * (r.x * r.x + r.y * r.y)
	t[3] -= m * r.x * r.y
	t[4] -= m * r.x * r.z
	t[5] -= m * r.y * r.z


func write_state(out: PackedFloat64Array) -> void:
	for value in [position.x, position.y, position.z, velocity.x, velocity.y, velocity.z,
			orientation.x, orientation.y, orientation.z, orientation.w,
			angular_velocity.x, angular_velocity.y, angular_velocity.z,
			elevator, aileron, rudder, core_spool, afterburner, float(previous_buttons),
			1.0 if crashed else 0.0, mass, center_of_mass.x, center_of_mass.y,
			1.0 if assists else 0.0, fbw_trim, fbw_last_alpha, fbw_alpha_command, fbw_roll_command]:
		out.append(value)
	for l in loads:
		out.append(float(l))


func read_state(src: PackedFloat64Array, offset: int) -> int:
	position = Vector3(src[offset], src[offset + 1], src[offset + 2])
	velocity = Vector3(src[offset + 3], src[offset + 4], src[offset + 5])
	orientation = Quaternion(src[offset + 6], src[offset + 7], src[offset + 8], src[offset + 9])
	angular_velocity = Vector3(src[offset + 10], src[offset + 11], src[offset + 12])
	elevator = src[offset + 13]
	aileron = src[offset + 14]
	rudder = src[offset + 15]
	core_spool = src[offset + 16]
	afterburner = src[offset + 17]
	previous_buttons = int(src[offset + 18])
	crashed = src[offset + 19] != 0.0
	assists = src[offset + 23] != 0.0
	fbw_trim = src[offset + 24]
	fbw_last_alpha = src[offset + 25]
	fbw_alpha_command = src[offset + 26]
	fbw_roll_command = src[offset + 27]
	for i in loads.size():
		loads[i] = int(src[offset + BASE_STATE_SIZE + i])
	_update_mass_properties()
	return offset + state_size()
