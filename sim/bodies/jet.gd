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
const PilotG = preload("res://sim/bodies/pilot_g.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Hitboxes = preload("res://sim/world/hitboxes.gd")

## The pilot's G tolerance, shared by every pilot for now.
const PILOT_FILE: String = "res://data/pilots/pilot.json"
## How hits read: the True Star's costs of a wing hit and an engine hit.
const DAMAGE_FILE: String = "res://data/damage/damage.json"

## SimInput.buttons: release the next store, in pylon order.
const BUTTON_RELEASE_STORE: int = 1
## Tyres: the slip angle (as a tangent) where side force nears its peak, and
## the sideways speed it builds over when the wheel barely rolls, m/s.
const TYRE_SLIP: float = 0.07
const TYRE_CREEP: float = 0.8
## SimInput.buttons: wheel brakes, held.
const BUTTON_BRAKES: int = 2
## SimInput.buttons: landing gear up or down, on each press.
const BUTTON_GEAR: int = 4
## SimInput.buttons: tailhook up or down, on each press.
const BUTTON_HOOK: int = 8
## SimInput.buttons: fire a base missile from the magazine, on each press.
const BUTTON_FIRE_MISSILE: int = 16
## SimInput.buttons: fire the gun, held.
const BUTTON_FIRE_GUN: int = 32
const BUTTON_DROP_FLARE: int = 64
const BUTTON_DROP_CHAFF: int = 128
## Fires a rocket from every rocket pod at once, then again each pod's ripple
## time for as long as it's held, until the pods are empty.
const BUTTON_FIRE_ROCKETS: int = 256
const BASE_STATE_SIZE: int = 49
const SEA_LEVEL_DENSITY: float = 1.225
const FBW_ALPHA_SLEW: float = deg_to_rad(45.0)  # rad/s
const FBW_TRIM_MAX: float = deg_to_rad(5.0)  # rad of elevator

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
## Gear down, the stick asks for a flight-path rate instead of G: full stick
## is this rate, and hands off holds the flight path.
var fbw_landing_rate_max: float = deg_to_rad(10.0)
## How quickly the fly-by-wire must be able to stop the yaw a roll takes at an
## angle of attack, s: it caps the roll rate to keep that true.
var fbw_yaw_stop_s: float = 0.3
## The fly-by-wire's pitch loop: elevator per radian the angle of attack is
## short of its command (fbw_alpha_limit_gain when the stick asks for more
## than a limit allows, or the gear is down), per rad/s the nose moves, and
## how much of the command's own movement it lets the nose follow undamped.
## Above 1.2 with that lead, the AI pilots' gun tracking wobbles: on a
## turning target an Ace held 5 mrad at 1.2, 7 at 1.4 (one run 33), 11 at
## 1.6 and 15 at 2.0, and missed more of its firing chances.
var fbw_alpha_gain: float = 1.2
var fbw_alpha_limit_gain: float = 1.2
var fbw_alpha_rate_gain: float = 0.5
var fbw_alpha_lead: float = 0.3

# The flight feel (apply_feel, from a data/feel file): numbers that move the
# jet toward an arcade feel while it keeps flying on the same rules. At 1 (0
# for let_go_hold) each leaves the flight exactly as it was.
## Every speed times this, every time kept: forces are worked out at the
## speed divided by it, then every acceleration, gravity included, is
## multiplied by it. Turns, rolls and climbs take the same time; speeds, the
## distances they cover and the sound barrier all scale.
var speed_ratio: float = 1.0
## How hard the engine pushes, on top of that, below the sound barrier: the
## extra fades out between Mach 0.8 and 1, so the jet gets up to speed
## quicker without its top speed running away.
var thrust_scale: float = 1.0
## The wing works at this many times the jet's angle of attack: the same
## lift, drag and pitch at that many times fewer degrees, so the nose sits
## that much nearer the flight path. G, speed and turning stay as they were.
var alpha_scale: float = 1.0
## Lift times this, the most the wing can make included.
var lift_scale: float = 1.0
## Hands off the pitch stick: 0 asks for 1 G, so after a pull the nose drops
## back toward the flight path as the G unloads; 1 holds the flight path
## where it is, so the nose stays where the pull left it.
var let_go_hold: float = 0.0
## Spool and afterburner times times this.
var spool_scale: float = 1.0
## The air at a height is the standard air at that height times this: under
## 1, the air thins more slowly as the jet climbs.
var height_scale: float = 1.0
# The airframe's own numbers the feel scales, from configure.
var _feel_base: Dictionary = {}

# Landing gear: each strut is a spring and damper ending in a wheel.
## Struts: {"name", "attach" (body m), "stroke", "spring", "damping",
## "steers", "brakes"}. Each wheel hangs straight down the body's -Y axis.
var gear: Array = []
var gear_drag_area: float = 0.6
var gear_transit_time: float = 4.0
var gear_collapse_speed: float = 5.0  # m/s of strut compression at full stroke
var nose_steering_max: float = deg_to_rad(25.0)
var hook_tip := Vector3(0.0, -2.1, 5.8)
## Where the hook's shank pivots on the airframe. Under load the shank swings
## up into line with the wire, so the wire pulls on the airframe here.
var hook_pivot := Vector3(0.0, -1.0, 4.4)
var hook_transit_time: float = 1.5
## The angle of attack the jet is flown at on approach, gear down: the
## approach speed is whatever speed holds it at 1 G.
var approach_alpha: float = deg_to_rad(12.0)
## Points of the airframe that hit the ground before the fuselage does:
## nose, tail and wingtips (body m).
var airframe_points: Array = []
## How far any wheel, hook or airframe point reaches from the airframe's
## reference point, m. Higher than about twice this over the ground, nothing
## on the jet can be touching it.
var reach: float = 10.0

## The load the airframe is built for. Today nothing breaks past it: every
## over-G is recorded, so a structural limit can be switched on later.
var g_limit: float = 9.0
var g_limit_negative: float = -3.0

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
var lock_warning: bool = false
var launch_warning: bool = false
## Missile approach warning fitted. Heat-seekers stay silent without it.
var missile_warning: bool = false
## Assists on: the fly-by-wire flies the surfaces. Off: Hardcore.
var assists: bool = true
var fbw_trim: float = 0.0  # the computer's pitch trim: elevator (rad) for the moments it doesn't model
var fbw_last_alpha: float = 0.0
var fbw_alpha_command: float = 0.0  # rad, slewed toward what the stick asks
var fbw_roll_command: float = 0.0  # rad/s, slewed so the rudder can keep up
var gear_position: float = 0.0  # 0 up, 1 down and locked
var gear_down: bool = false  # where the gear is going
var hook_position: float = 0.0  # 0 up, 1 down
var hook_down: bool = false
var wire: int = -1  # the arresting wire the hook holds, or -1
var wire_anchor: float = 0.0  # where that wire crosses the deck (m along it)
## The pilot's G meter.
var pilot := PilotG.new()
## Seconds spent past the airframe's G limits, and the furthest past them (G).
var over_g_time: float = 0.0
var over_g_peak: float = 0.0

## The magazine: this airframe's own base missile, how many it holds, how long
## each one takes to reload once it's emptied, and the rails they leave from,
## in firing order. Total ammo is infinite: an emptied magazine always reloads.
var base_missile: String = ""
var magazine_size: int = 0
var missile_reload_time: float = 3.0  # s per missile
var missile_rails: Array[Vector3] = []
## Set by the world when the jet joins it: base_missile's place in its list.
var missile_type: int = -1
## Missiles ready to fire, and ticks left before an emptied magazine is full
## again (0 when it isn't reloading).
var magazine: int = 0
var reload_ticks: int = 0
var next_rail: int = 0
## The rail a missile leaves from at the end of this tick, or -1. The world
## launches it and clears this.
var launch_rail: int = -1
## Stores let go this tick, as [pylon, store name]. The world drops each one
## as a falling body (bomb.gd) and clears this.
var dropped: Array = []
## A flare, and chaff, to drop at the end of this tick. The world drops them
## and clears these.
var flare_to_drop: bool = false
var chaff_to_drop: bool = false
## Rockets left in the pod on each pylon (0 where there's no pod), the ticks
## until the pods can fire again, and the rockets fired this tick as
## [pylon, rocket name] (the world fires them and clears this).
var pod_rockets := PackedInt32Array()
var rocket_wait: int = 0
var rockets_to_fire: Array = []

## Hitboxes: the fuselage capsule (centre and engine) and the wing boxes.
var hitboxes: RefCounted = Hitboxes.new()
## Each part's full structure: centre, engine, left wing, right wing.
var part_strength := PackedFloat64Array([150.0, 170.0, 135.0, 135.0])
## A part counts as hit once it has lost this fraction of its structure.
var hit_fraction: float = 0.2
var wing_hit_roll_factor: float = 0.85
var engine_hit_afterburner_factor: float = 0.8
## The gun: its profile's name, and the ports its rounds leave from (body m).
var gun: String = ""
var gun_ports: Array[Vector3] = []
## Set by the world when the jet joins it: the gun profile's place in its
## list, and its rate of fire.
var gun_type: int = -1
var gun_rate: float = 0.0
## Each part's structure left. A part with none left ends the jet.
var structure := PackedFloat64Array([150.0, 170.0, 135.0, 135.0])
## Out of the fight: a part lost all its structure. Its controls and engine
## are dead and it falls until it hits the ground.
var killed: bool = false
## The gun: rounds owed this burst (whole ones leave each tick), and rounds
## fired since the jet was placed.
var gun_owed: float = 0.0
var rounds_fired: int = 0
## Rounds that leave the gun at the end of this tick. The world fires them.
var rounds_to_fire: int = 0

# --- Derived from the loads ---
var mass: float = 10000.0
var center_of_mass := Vector3.ZERO
var inertia := Basis.IDENTITY
var inertia_inverse := Basis.IDENTITY

# --- Telemetry: the last force evaluation, for instruments and tests ---
var alpha: float = 0.0
## The angle of attack the wing works at: alpha times the feel's alpha_scale,
## what buffet and the stall go by.
var wing_alpha: float = 0.0
var beta: float = 0.0
var mach: float = 0.0
var airspeed: float = 0.0
var dynamic_pressure: float = 0.0
var load_factor: float = 1.0
var lift_coefficient: float = 0.0
var thrust: float = 0.0
## The wind at the jet: what the airspeed and sideslip instruments measure
## against, m/s.
var wind := Vector3.ZERO
## The jet's acceleration over the last tick, gravity included (world m/s²).
var acceleration := Vector3.ZERO
## How rough the air is at the jet: the gusts' RMS speed, m/s.
var turbulence: float = 0.0
## Gusts that differ across the airframe twist it: an updraft under one wing
## acts like a roll toward the other, one under the tail like a pitch up, and
## air pushing the tail sideways like a yaw. These are those rolls, pitches
## and yaws, rad/s: roll right, pitch up, yaw right.
var gust_rates := Vector3.ZERO
## What the stick (or the fly-by-wire) asked of the surfaces this tick, in
## radians: elevator, aileron, rudder, before the actuators.
var surface_commands := Vector3.ZERO

## True while any wheel is on the ground: the fly-by-wire hands the surfaces
## straight to the stick, and nose-wheel steering follows the pedals.
var weight_on_wheels: bool = false

# Per-tick values, set before integrating.
var _world: RefCounted
var _low: bool = false  # close enough to the ground for the wheels to reach it
var _brakes: float = 0.0
var _steering: float = 0.0
var _wind := Vector3.ZERO
var _rough: bool = false
## What's left of the ailerons' roll power after wing hits.
var _roll_power: float = 1.0
## Where the jet feels the air across its airframe: the wingtips, the nose and
## the tail (body m), from its outline points.
var _probe_left := Vector3(-5.0, 0.0, 0.0)
var _probe_right := Vector3(5.0, 0.0, 0.0)
var _probe_nose := Vector3(0.0, 0.0, -6.0)
var _probe_tail := Vector3(0.0, 0.0, 6.0)
var _density: float = SEA_LEVEL_DENSITY
var _sound: float = 340.0
var _telemetry: bool = false


func configure(data: Dictionary, stores: Dictionary, pilot_data: Dictionary = {}) -> void:
	pilot.configure(pilot_data if not pilot_data.is_empty() else DataFiles.load_json(PILOT_FILE))
	base_missile = String(data.get("base_missile", ""))
	magazine_size = int(data.get("magazine", 0))
	missile_reload_time = float(data.get("missile_reload_s", missile_reload_time))
	missile_rails = []
	for r in data.get("missile_rails_m", []):
		missile_rails.append(Vector3(float(r[0]), float(r[1]), float(r[2])))
	var structure: Dictionary = data.get("structure", {})
	g_limit = float(structure.get("g_limit", g_limit))
	g_limit_negative = float(structure.get("g_limit_negative", g_limit_negative))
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
	fbw_landing_rate_max = deg_to_rad(float(fbw.get("landing_path_rate_max_deg_s", 10.0)))
	fbw_yaw_stop_s = float(fbw.get("yaw_stop_s", 0.3))

	gear = []
	var landing: Dictionary = data.get("landing_gear", {})
	for strut in landing.get("struts", []):
		var at: Array = strut["attach_m"]
		gear.append({
			"name": strut["name"],
			"attach": Vector3(float(at[0]), float(at[1]), float(at[2])),
			"stroke": float(strut["stroke_m"]),
			"spring": float(strut["spring_n_per_m"]),
			"damping": float(strut["damping_n_s_per_m"]),
			"steers": bool(strut.get("steers", false)),
			"brakes": bool(strut.get("brakes", false)),
		})
	gear_drag_area = float(landing.get("drag_area_m2", gear_drag_area))
	gear_transit_time = float(landing.get("transit_s", gear_transit_time))
	gear_collapse_speed = float(landing.get("collapse_speed_m_s", gear_collapse_speed))
	nose_steering_max = deg_to_rad(float(landing.get("nose_steering_max_deg", 25.0)))
	var hook: Array = landing.get("hook_tip_m", [0.0, -2.1, 5.8])
	hook_tip = Vector3(float(hook[0]), float(hook[1]), float(hook[2]))
	var pivot: Array = landing.get("hook_pivot_m", [0.0, -1.0, 4.4])
	hook_pivot = Vector3(float(pivot[0]), float(pivot[1]), float(pivot[2]))
	hook_transit_time = float(landing.get("hook_transit_s", hook_transit_time))
	approach_alpha = deg_to_rad(float(landing.get("approach_alpha_deg", 12.0)))
	_feel_base = {
		"alpha_limit": fbw_alpha_limit, "alpha_negative_limit": fbw_alpha_negative_limit,
		"approach_alpha": approach_alpha, "spool_up": spool_up_time, "spool_down": spool_down_time,
		"afterburner_light": afterburner_light_time, "afterburner_cut": afterburner_cut_time,
		"collapse_speed": gear_collapse_speed,
	}
	airframe_points = []
	for point in data.get("airframe_points_m", []):
		airframe_points.append(Vector3(float(point[0]), float(point[1]), float(point[2])))
	reach = 0.0
	for point in airframe_points:
		reach = maxf(reach, point.length())
	# The wingtips and the nose and tail from the outline points (the tail is the
	# hindmost point near the fuselage line, not the top of the fin); without
	# an outline, the span either side and two chords fore and aft.
	_probe_left = Vector3(-0.5 * span, 0.0, 0.0)
	_probe_right = Vector3(0.5 * span, 0.0, 0.0)
	_probe_nose = Vector3(0.0, 0.0, -2.0 * chord)
	_probe_tail = Vector3(0.0, 0.0, 2.0 * chord)
	if not airframe_points.is_empty():
		_probe_left = airframe_points[0]
		_probe_right = airframe_points[0]
		_probe_nose = airframe_points[0]
		_probe_tail = airframe_points[0]
		for point in airframe_points:
			if point.x < _probe_left.x:
				_probe_left = point
			if point.x > _probe_right.x:
				_probe_right = point
			if point.z < _probe_nose.z:
				_probe_nose = point
			if point.z > _probe_tail.z and absf(point.y) < 1.0:
				_probe_tail = point
	for strut in gear:
		reach = maxf(reach, strut.attach.length() + strut.stroke)
	reach = maxf(reach, hook_tip.length())

	if data.has("hitboxes"):
		hitboxes.configure(data["hitboxes"])
	var strength: Dictionary = data.get("part_strength", {})
	part_strength = PackedFloat64Array([float(strength.get("centre", 150.0)), float(strength.get("engine", 170.0)),
		float(strength.get("left_wing", 135.0)), float(strength.get("right_wing", 135.0))])
	var damage: Dictionary = DataFiles.load_json(DAMAGE_FILE)
	hit_fraction = float(damage["hit_at_fraction_lost"])
	wing_hit_roll_factor = float(damage["wing_hit_roll_factor"])
	engine_hit_afterburner_factor = float(damage["engine_hit_afterburner_factor"])
	gun = String(data.get("gun", ""))
	gun_ports = []
	for port in data.get("gun_ports_m", []):
		gun_ports.append(Vector3(float(port[0]), float(port[1]), float(port[2])))
	self.structure = part_strength.duplicate()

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
			# A rocket pod: its rocket, how many it holds, its mass once
			# empty, and the ticks between shots while the button is held.
			"rocket": String(s.get("rocket", "")),
			"rockets": int(s.get("rockets", 0)),
			"empty_mass": float(s.get("empty_mass_kg", s["mass_kg"])),
			"ripple_ticks": roundi(float(s.get("ripple_s", 0.0)) * SimConstants.TICK_RATE),
		}
		_store_names.append(store_name)
	loads = PackedInt32Array()
	loads.resize(pylons.size())
	loads.fill(-1)
	pod_rockets = PackedInt32Array()
	pod_rockets.resize(pylons.size())
	pod_rockets.fill(0)
	_update_mass_properties()


## Sets the flight feel from `feel` (a data/feel file's numbers; see the feel
## fields above). Keys left out stay at today's flight. The limits it scales
## are worked out from the airframe's own numbers each time, so applying a
## feel twice is the same as once.
func apply_feel(feel: Dictionary) -> void:
	speed_ratio = float(feel.get("speed_ratio", 1.0))
	thrust_scale = float(feel.get("thrust_scale", 1.0))
	alpha_scale = float(feel.get("alpha_scale", 1.0))
	lift_scale = float(feel.get("lift_scale", 1.0))
	let_go_hold = float(feel.get("let_go_hold", 0.0))
	spool_scale = float(feel.get("spool_scale", 1.0))
	height_scale = float(feel.get("height_scale", 1.0))
	fbw_alpha_limit = _feel_base.alpha_limit / alpha_scale
	fbw_alpha_negative_limit = _feel_base.alpha_negative_limit / alpha_scale
	approach_alpha = _feel_base.approach_alpha / alpha_scale
	spool_up_time = _feel_base.spool_up * spool_scale
	spool_down_time = _feel_base.spool_down * spool_scale
	afterburner_light_time = _feel_base.afterburner_light * spool_scale
	afterburner_cut_time = _feel_base.afterburner_cut * spool_scale
	gear_collapse_speed = _feel_base.collapse_speed * speed_ratio


## The lift coefficient at angle of attack `a` (rad) at low Mach, the feel's
## scales included.
func lift_coefficient_at(a: float) -> float:
	return lift.at(rad_to_deg(a) * alpha_scale) * lift_scale


func state_size() -> int:
	return BASE_STATE_SIZE + 2 * pylons.size()


## Hangs a store on a pylon, by store name. An empty name clears the pylon.
func load_store(pylon: int, store_name: String) -> void:
	loads[pylon] = _store_names.find(store_name) if store_name != "" else -1
	pod_rockets[pylon] = store_types[store_name].rockets if store_types.has(store_name) else 0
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
	gear_position = 0.0
	gear_down = false
	hook_position = 0.0
	hook_down = false
	wire = -1
	wire_anchor = 0.0
	weight_on_wheels = false
	pilot.reset()
	over_g_time = 0.0
	over_g_peak = 0.0
	magazine = magazine_size
	reload_ticks = 0
	next_rail = 0
	launch_rail = -1
	missile_warning = false
	dropped = []
	flare_to_drop = false
	chaff_to_drop = false
	rocket_wait = 0
	rockets_to_fire = []
	self.structure = part_strength.duplicate()
	killed = false
	_roll_power = 1.0
	gun_owed = 0.0
	rounds_fired = 0
	rounds_to_fire = 0


## Sets the gear (and hook) down and locked at once: for a jet that starts on
## the ground or on final approach.
func lower_gear(with_hook: bool = false) -> void:
	gear_down = true
	gear_position = 1.0
	hook_down = with_hook
	hook_position = 1.0 if with_hook else 0.0


## The jet hit the ground: it stops where it hit, as it was when it hit.
func crash(at: Vector3, attitude: Quaternion) -> void:
	position = at
	orientation = attitude
	velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	crashed = true


func step(inputs: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	var stick_pitch: float = inputs[offset]
	var stick_roll: float = inputs[offset + 1]
	var stick_yaw: float = inputs[offset + 2]
	var throttle: float = inputs[offset + 3]
	var buttons: int = int(inputs[offset + 4])
	if killed:
		# Nobody is flying it any more: the controls and the engine are dead.
		stick_pitch = 0.0
		stick_roll = 0.0
		stick_yaw = 0.0
		throttle = 0.0
		buttons = 0

	if buttons & BUTTON_RELEASE_STORE and not previous_buttons & BUTTON_RELEASE_STORE:
		_release_next_store()
	if buttons & BUTTON_GEAR and not previous_buttons & BUTTON_GEAR:
		gear_down = not gear_down
	if buttons & BUTTON_HOOK and not previous_buttons & BUTTON_HOOK:
		hook_down = not hook_down
		if not hook_down:
			wire = -1
	_reload_tick()
	if buttons & BUTTON_FIRE_MISSILE and not previous_buttons & BUTTON_FIRE_MISSILE:
		_fire_missile()
	# The gun: the first round leaves the moment the trigger is pulled, then
	# they come at the gun's rate for as long as it's held.
	rounds_to_fire = 0
	if buttons & BUTTON_FIRE_GUN and gun_type >= 0:
		gun_owed = 1.0 if not previous_buttons & BUTTON_FIRE_GUN else gun_owed + gun_rate * dt
		rounds_to_fire = int(gun_owed)
		gun_owed -= rounds_to_fire
	else:
		gun_owed = 0.0
	# A flare or a bundle of chaff each press. The world drops them.
	flare_to_drop = buttons & BUTTON_DROP_FLARE != 0 and previous_buttons & BUTTON_DROP_FLARE == 0
	chaff_to_drop = buttons & BUTTON_DROP_CHAFF != 0 and previous_buttons & BUTTON_DROP_CHAFF == 0
	_rocket_tick(buttons)
	previous_buttons = buttons
	_brakes = 1.0 if buttons & BUTTON_BRAKES else 0.0
	gear_position = move_toward(gear_position, 1.0 if gear_down else 0.0, dt / gear_transit_time)
	hook_position = move_toward(hook_position, 1.0 if hook_down else 0.0, dt / hook_transit_time)
	_world = world

	# The air this tick.
	_read_air(world)
	var altitude: float = position.y
	_density = Atmosphere.density(altitude * height_scale)
	_sound = Atmosphere.speed_of_sound(altitude * height_scale)
	# The speed the forces are worked out at (see speed_ratio).
	var air_speed: float = (velocity - _wind).length() / speed_ratio
	var q: float = 0.5 * _density * air_speed * air_speed

	# Surface commands: straight from the stick in Hardcore or with weight on
	# the wheels, otherwise from the fly-by-wire computer.
	_low = _is_low(world)
	weight_on_wheels = _wheels_touching()
	var commands := Vector3(stick_pitch * elevator_max, stick_roll * aileron_max, stick_yaw * rudder_max)
	if assists and not weight_on_wheels and not killed:
		commands = _fly_by_wire(stick_pitch, stick_roll, stick_yaw, air_speed, q, dt)
	elif assists:
		# On the ground the computer stands by, tracking the jet, so it takes
		# over smoothly at lift-off.
		fbw_trim = 0.0
		fbw_last_alpha = _air_alpha()
		fbw_alpha_command = fbw_last_alpha
		fbw_roll_command = -angular_velocity.z
	surface_commands = commands
	# Nose-wheel steering from the pedals: full travel when slow, little when fast.
	var ground_speed: float = Vector2(velocity.x, velocity.z).length()
	_steering = stick_yaw * nose_steering_max * clampf(1.0 - (ground_speed - 15.0) / 30.0, 0.2, 1.0)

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
	thrust = 0.0 if killed else thrust_at(altitude, air_speed / _sound, core_spool, afterburner)

	# Midpoint integration of the rigid body.
	_telemetry = true
	var k1: Array = _accelerations(position, velocity, orientation, angular_velocity)
	_telemetry = false
	var half: float = 0.5 * dt
	var p_mid: Vector3 = position + velocity * half
	var v_mid: Vector3 = velocity + k1[0] * half
	var w_mid: Vector3 = angular_velocity + k1[1] * half
	var q_mid: Quaternion = _rotated(orientation, angular_velocity, half)
	var k2: Array = _accelerations(p_mid, v_mid, q_mid, w_mid)
	var hooking: bool = wire < 0 and hook_position > 0.0 and world.structures.has_carrier
	var hook_before: Vector3 = hook_point(world) if hooking else Vector3.ZERO
	position += v_mid * dt
	velocity += k2[0] * dt
	acceleration = k2[0]
	orientation = _rotated(orientation, w_mid, dt)
	angular_velocity += k2[1] * dt
	if hooking:
		_catch_wire(world, hook_before, hook_point(world))
	# What this tick's G did to the pilot and the airframe. The pilot's meter
	# never feeds back into the flight.
	pilot.update(load_factor, dt)
	var past: float = maxf(load_factor - g_limit, g_limit_negative - load_factor)
	if past > 0.0:
		over_g_time += dt
		over_g_peak = maxf(over_g_peak, past)
	# Hold no reference to the world between ticks: it holds the jet.
	_world = null


## Runs the force model on the current state without moving, to refresh the
## telemetry (angle of attack, G and so on) after a tick or a restore.
func measure(world: RefCounted) -> void:
	_world = world
	_read_air(world)
	_density = Atmosphere.density(position.y * height_scale)
	_sound = Atmosphere.speed_of_sound(position.y * height_scale)
	thrust = 0.0 if killed else thrust_at(position.y, (velocity - _wind).length() / speed_ratio / _sound, core_spool, afterburner)
	_low = _is_low(world)
	weight_on_wheels = _wheels_touching()
	_telemetry = true
	acceleration = _accelerations(position, velocity, orientation, angular_velocity)[0]
	_telemetry = false
	_world = null


## Where a point of the airframe (body m) is in the world.
func world_point(body_point: Vector3) -> Vector3:
	return position + orientation * (body_point - center_of_mass)


## The tailhook's tip in the world. Lowered, it hangs below the wheels and
## rides up on the deck rather than going through it.
func hook_point(world: RefCounted) -> Vector3:
	var up_tip := Vector3(hook_tip.x, hook_tip.y + 1.5, hook_tip.z)
	var tip: Vector3 = world_point(up_tip.lerp(hook_tip, hook_position))
	if world.structures.over_deck(tip.x, tip.z):
		tip.y = maxf(tip.y, world.structures.deck_centre.y + 0.02)
	return tip


## True when the jet is low enough over whatever is under it that a wheel
## could reach it.
func _is_low(world: RefCounted) -> bool:
	if gear_position < 1.0:
		return false
	var below: float = world.structures.surface_at(position.x, position.z, world.terrain)[0]
	return position.y - below < 2.0 * reach + 2.0


func _wheels_touching() -> bool:
	if gear_position < 1.0 or _world == null or not _low:
		return false
	for strut in gear:
		var bottom: Vector3 = world_point(strut.attach) + orientation * Vector3(0.0, -strut.stroke, 0.0)
		if bottom.y <= _world.structures.surface_at(bottom.x, bottom.z, _world.terrain)[0]:
			return true
	return false


## The hook catches a wire when it's down and its tip crosses the wire's line
## on the deck within the wire's span and below its height.
func _catch_wire(world: RefCounted, from: Vector3, to: Vector3) -> void:
	var structures: RefCounted = world.structures
	if not structures.has_carrier or hook_position < 1.0:
		return
	var a: Vector3 = structures.deck_local(from)
	var b: Vector3 = structures.deck_local(to)
	if b.z <= a.z:
		return
	for i in structures.wire_positions.size():
		var line: float = structures.wire_positions[i]
		if a.z < line and b.z >= line:
			var t: float = (line - a.z) / (b.z - a.z)
			var x: float = lerpf(a.x, b.x, t)
			var y: float = lerpf(a.y, b.y, t)
			if absf(x) <= structures.wire_span * 0.5 and y <= structures.wire_height:
				wire = i
				wire_anchor = line
				return


## True when this tick's landing broke the gear: a strut reached full
## stroke still compressing faster than it can take.
func gear_collapsed(world: RefCounted) -> bool:
	if gear_position < 1.0:
		return false
	for strut in gear:
		var top: Vector3 = world_point(strut.attach)
		var bottom: Vector3 = top + orientation * Vector3(0.0, -strut.stroke, 0.0)
		var surface: Array = world.structures.surface_at(bottom.x, bottom.z, world.terrain)
		if surface[1] == "sea" and bottom.y <= surface[0]:
			return true
		if top.y <= surface[0]:
			var point_velocity: Vector3 = velocity + (orientation * angular_velocity).cross(top - position)
			if -point_velocity.y > gear_collapse_speed:
				return true
	return false


## The air at the jet this tick: the wind at its centre of mass and, in rough
## air, how the gusts differ across the airframe. The wind is read once at
## the start of the tick, from where the jet is, so a replay reads the same.
func _read_air(world: RefCounted) -> void:
	_wind = world.wind.wind_at(position, world.tick)
	wind = _wind
	turbulence = 0.0
	gust_rates = Vector3.ZERO
	_rough = false
	if world.wind.features.is_empty():
		return
	turbulence = world.wind.roughness_at(position, world.tick)
	if turbulence <= 0.0:
		return
	_rough = true
	var inverse: Quaternion = orientation.inverse()
	var left: Vector3 = inverse * world.wind.wind_at(world_point(_probe_left), world.tick)
	var right: Vector3 = inverse * world.wind.wind_at(world_point(_probe_right), world.tick)
	var nose: Vector3 = inverse * world.wind.wind_at(world_point(_probe_nose), world.tick)
	var tail: Vector3 = inverse * world.wind.wind_at(world_point(_probe_tail), world.tick)
	# Body axes: +X right, +Y up. Rising air under the right wing meets it as a
	# right wing going down would; under the tail, as a pitch up would; air
	# pushing the tail right, as a yaw right would.
	var across: float = _probe_right.x - _probe_left.x
	var along: float = _probe_tail.z - _probe_nose.z
	gust_rates = Vector3((right.y - left.y) / across, (tail.y - nose.y) / along, (tail.x - nose.x) / along)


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
	# At the speed the forces are worked out at, like `speed` (see speed_ratio).
	var air: Vector3 = orientation.inverse() * (velocity - _wind) / speed_ratio
	var a: float = atan2(-air.y, -air.z)
	var b: float = asin(clampf(air.x / speed, -1.0, 1.0))
	var m: float = speed / _sound
	# Table lookups at the angle the wing works at (see alpha_scale).
	var a_deg: float = rad_to_deg(a) * alpha_scale
	var factor: float = lift_mach.at(m)

	# Hands off, the stick asks for 1 G, or with the feel's let_go_hold for
	# the G that holds the flight path where it is.
	var hands_off: float = 1.0
	if gear_down or let_go_hold > 0.0:
		var path: float = asin(clampf(velocity.y / maxf(velocity.length(), 1.0), -1.0, 1.0))
		var heading: Vector3 = (velocity - _wind).normalized()
		var level_up: Vector3 = Vector3.UP - heading * heading.y
		var body_up: Vector3 = orientation * Vector3.UP
		body_up -= heading * body_up.dot(heading)
		var cos_bank: float = 1.0
		if level_up.length() > 0.01 and body_up.length() > 0.01:
			cos_bank = level_up.normalized().dot(body_up.normalized())
		var hold: float = cos(path) / clampf(cos_bank, 0.5, 1.0) if cos_bank > 0.0 else cos(path)
		hands_off = hold if gear_down else lerpf(1.0, hold, let_go_hold)
	var g_wanted: float = hands_off + stick_pitch * ((fbw_g_max - hands_off) if stick_pitch >= 0.0 else (hands_off - fbw_g_min))
	if gear_down:
		# Landing gains: the stick asks for a flight-path rate and hands off
		# holds the path, so an approach is flown on small, steady inputs and
		# a rotation flows into the climb.
		g_wanted = clampf(hands_off + speed * stick_pitch * fbw_landing_rate_max / SimConstants.GRAVITY, fbw_g_min, fbw_g_max)
	var load_coefficient: float = mass * SimConstants.GRAVITY / (q * wing_area)
	var a_wanted: float = _alpha_for_load(g_wanted * load_coefficient, factor, m)
	# Too slow for what's asked and the pilot isn't hauling on the stick:
	# unload, so the jet gathers speed instead of mushing at the limit.
	if a_wanted >= fbw_alpha_limit and stick_pitch < 0.3:
		a_wanted = fbw_alpha_limit - deg_to_rad(10.0) / alpha_scale
	var limited: bool = a_wanted >= fbw_alpha_limit or a_wanted <= fbw_alpha_negative_limit
	a_wanted = clampf(a_wanted, fbw_alpha_negative_limit, fbw_alpha_limit)
	var alpha_rate: float = (a - fbw_last_alpha) / dt
	# Trim only in steady flight, once the nose has caught up with the
	# command, so manoeuvring never winds it up. The trim is elevator: it
	# takes over the correction that steady flight leaves standing, the pitch
	# from what the computer doesn't model (stores hanging under the jet, the
	# engine's push), so the nose sits on the command and the G it asks for
	# is the G the jet pulls, up to the limit. (A trim on the G asked instead
	# grows with the G: a few hundredths at 1 G became 0.4 G past 9.)
	var steady: bool = absf(fbw_alpha_command - a) < deg_to_rad(0.3) / alpha_scale and absf(alpha_rate) < deg_to_rad(1.0) / alpha_scale \
		and absf(angular_velocity.z) < deg_to_rad(10.0)
	if not limited and steady:
		fbw_trim = clampf(fbw_trim + 0.5 * fbw_alpha_gain * alpha_scale * (fbw_alpha_command - a) * dt, -FBW_TRIM_MAX, FBW_TRIM_MAX)
	# The command moves at a finite rate, so the nose arrives at the limit
	# without overshooting it.
	var previous_alpha_command: float = fbw_alpha_command
	fbw_alpha_command = move_toward(fbw_alpha_command, a_wanted, FBW_ALPHA_SLEW / alpha_scale * dt)
	var command_rate: float = (fbw_alpha_command - previous_alpha_command) / dt
	fbw_last_alpha = a
	# The elevator holds the jet at the commanded angle of attack, corrects
	# the error, and damps how fast the nose moves against how fast the
	# command moves: damping the nose's own speed instead would fight every
	# pull and every let-go, so the G would creep in and creep out.
	var pitch_rate: float = angular_velocity.x
	var held: float = -(pitch_static.at(rad_to_deg(fbw_alpha_command) * alpha_scale) * pitch_static_mach.at(m)
		+ pitch_damping * pitch_rate * chord / (2.0 * speed)) / pitch_per_elevator
	if thrust_scale != 1.0:
		# The feel's extra push acts along the thrust line, off the centre of
		# mass when stores hang low, so it pitches the jet; the computer
		# trims that part out with the elevator. (The airframe's own push
		# it leaves to the trim, as before.)
		var extra: float = thrust * (1.0 - 1.0 / _feel_push(m))
		held -= center_of_mass.y * extra / (q * wing_area * chord) / pitch_per_elevator
	# Heading for a limit, it eases the nose in, correcting more gently and
	# damping its whole speed, so the nose arrives without overshooting. Gear
	# down, it flies the approach that gently too.
	var gentle: bool = limited or gear_down
	# (The gains are per radian the wing works at: alpha_scale per radian
	# of the jet's own angle of attack.)
	var gain: float = (fbw_alpha_limit_gain if gentle else fbw_alpha_gain) * alpha_scale
	var lead: float = 0.0 if gentle else fbw_alpha_lead
	var elevator_command: float = held + fbw_trim + gain * (fbw_alpha_command - a) - fbw_alpha_rate_gain * alpha_scale * (alpha_rate - lead * command_rate)
	# The limiter looks ahead and pushes back before the nose gets to the
	# angle-of-attack limit, or to the angle that would pull past the G limit.
	# (That angle is never below the command, so it's only worked out when
	# the nose is heading past the command.)
	var ahead: float = a + alpha_rate * 0.3
	if ahead > a_wanted:
		var top: float = minf(fbw_alpha_limit, _alpha_for_load(fbw_g_max * load_coefficient, factor, m))
		if ahead > top:
			elevator_command -= 3.0 * alpha_scale * (ahead - top)
	elif ahead < fbw_alpha_negative_limit:
		elevator_command -= 3.0 * alpha_scale * (ahead - fbw_alpha_negative_limit)

	var span_scale: float = span / (2.0 * speed)
	var p: float = -angular_velocity.z
	# Rolling about the flight path at an angle of attack takes a yaw rate of
	# p·tan(α), so the roll rate may only build as fast as half the rudder's
	# yaw authority can follow.
	var rudder_reach: float = rudder_max if q <= rudder_force_limit_q else rudder_max * rudder_force_limit_q / q
	var yaw_accel: float = 0.5 * q * wing_area * span * yaw_per_rudder * rudder_reach / inertia.y.y
	var tan_alpha: float = maxf(absf(tan(clampf(a, -1.2, 1.2))), 0.02)
	var roll_accel: float = yaw_accel / tan_alpha
	var previous_roll_command: float = fbw_roll_command
	var roll_target: float = stick_roll * fbw_roll_rate_max * _roll_power
	# And the yaw rate a roll takes has to stop when the roll does. At a high
	# angle of attack the roll may only run as fast as the rudder's whole
	# authority can stop that yaw in fbw_yaw_stop_s; faster, and stopping the
	# roll would leave the nose skidding sideways.
	var roll_cap: float = 2.0 * yaw_accel * fbw_yaw_stop_s / tan_alpha
	roll_target = clampf(roll_target, -roll_cap, roll_cap)
	# Easing off: the command never runs ahead of the roll the jet has, and it
	# stops a roll four times as fast as it starts one, for a crisp stop; with
	# the roll capped as above, the yaw lags that stop by only a few degrees.
	var easing: bool = absf(roll_target) < absf(fbw_roll_command)
	if easing and absf(p) < absf(fbw_roll_command):
		fbw_roll_command = signf(fbw_roll_command) * maxf(absf(p), absf(roll_target))
	fbw_roll_command = move_toward(fbw_roll_command, roll_target, roll_accel * (4.0 if easing else 1.0) * dt)
	var roll_command_rate: float = (fbw_roll_command - previous_roll_command) / dt
	var p_wanted: float = fbw_roll_command
	var aileron_command: float = (-roll_damping * p_wanted * span_scale - roll_stability.at(a_deg) * b
		+ 1.0 * (p_wanted - p) * span_scale) / (roll_per_aileron * _roll_power)

	# Rudder: roll about the flight path, not the nose. That takes a yaw rate
	# of p·tan(α), and the rudder that cancels adverse yaw from the ailerons
	# and the roll; feedback holds the sideslip.
	var r: float = -angular_velocity.y
	var r_wanted: float = p * tan(clampf(a, -1.2, 1.2))
	var b_wanted: float = -stick_yaw * fbw_sideslip_per_pedal
	# Wing stalled: recover first. Ailerons neutral, so they can't feed a spin;
	# rudder against the yaw and the slide; the nose eased down.
	if a > fbw_alpha_limit + deg_to_rad(3.0) / alpha_scale or a < fbw_alpha_negative_limit - deg_to_rad(3.0) / alpha_scale:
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
	var slope: float = lift.at(10.0) * factor * lift_scale * alpha_scale / 10.0
	if slope > 0.0:
		var guess: float = clampf(load / slope, lo, hi)
		var g_lo: float = maxf(guess - 2.0 / alpha_scale, lo)
		var g_hi: float = minf(guess + 2.0 / alpha_scale, hi)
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
	var wing_deg: float = a_deg * alpha_scale
	return lift.at(wing_deg) * factor * lift_scale * cos(a) + (drag_zero_lift.at(flight_mach) + drag_alpha.at(wing_deg) * drag_alpha_mach.at(flight_mach)) * sin(a)


static func _limited(command: float, travel: float, limit_q: float, q: float) -> float:
	var reach: float = travel if q <= limit_q else travel * limit_q / q
	return clampf(command, -reach, reach)


static func _rotated(q: Quaternion, body_rate: Vector3, dt: float) -> Quaternion:
	var angle: float = body_rate.length() * dt
	if angle <= 0.0:
		return q
	return (q * Quaternion(body_rate.normalized(), angle)).normalized()


func thrust_at(altitude: float, flight_mach: float, core: float, wet: float) -> float:
	var sigma: float = Atmosphere.density(altitude * height_scale) / SEA_LEVEL_DENSITY
	var dry: float = (thrust_idle + (thrust_military - thrust_idle) * core) * pow(sigma, dry_density_exponent) * dry_ram.at(flight_mach)
	var boost: float = wet * (afterburner_peak() - thrust_military) * pow(sigma, afterburner_density_exponent) * afterburner_ram.at(flight_mach)
	return (dry + boost) * _feel_push(flight_mach)


## The feel's thrust_scale at a Mach number: all of it below Mach 0.8, fading
## to none by Mach 1.
func _feel_push(flight_mach: float) -> float:
	return lerpf(thrust_scale, 1.0, smoothstep(0.8, 1.0, flight_mach))


## The linear and angular accelerations for a state: [world m/s², body rad/s²].
func _accelerations(pos: Vector3, vel: Vector3, orient: Quaternion, body_rate: Vector3) -> Array:
	var force := Vector3.ZERO  # Godot body axes, N
	var moment := Vector3.ZERO  # Godot body axes, N·m
	# The air at the speed the forces are worked out at (see speed_ratio).
	var air: Vector3 = orient.inverse() * (vel - _wind) / speed_ratio
	var u: float = -air.z
	var v: float = air.x
	var w: float = -air.y
	var speed: float = air.length()
	var a: float = 0.0
	var b: float = 0.0
	var m: float = 0.0
	var q: float = 0.0
	var cl: float = 0.0
	var wing: float = 0.0
	if speed > 0.5:
		a = atan2(w, u)
		b = asin(clampf(v / speed, -1.0, 1.0))
		m = speed / _sound
		q = 0.5 * _density * speed * speed
		wing = a * alpha_scale
		var a_deg: float = rad_to_deg(a) * alpha_scale
		var p: float = -body_rate.z  # roll rate, right wing down
		var pitch_rate: float = body_rate.x  # nose up
		var r: float = -body_rate.y  # yaw rate, nose right
		if _rough:
			# The airframe meets the air's twist as it would its own rotation.
			p += gust_rates.x
			pitch_rate += gust_rates.y
			r += gust_rates.z
		var span_scale: float = span / (2.0 * speed)
		var chord_scale: float = chord / (2.0 * speed)

		cl = lift.at(a_deg) * lift_mach.at(m) * lift_scale
		var cd: float = drag_zero_lift.at(m) + drag_alpha.at(a_deg) * drag_alpha_mach.at(m)
		var cy: float = side_force_per_rad * b + side_force_per_rudder * rudder
		var c_roll: float = roll_stability.at(a_deg) * b + roll_damping * p * span_scale \
			+ roll_from_yaw_rate * r * span_scale + roll_per_aileron * _roll_power * aileron + roll_per_rudder * rudder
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

	# Stores drag where they hang, and the lowered gear drags too.
	if speed > 0.5:
		for i in loads.size():
			if loads[i] < 0:
				continue
			var store: Dictionary = store_types[_store_names[loads[i]]]
			var drag: Vector3 = air * (-q * store.drag_area * store.drag_mach.at(m) / speed)
			force += drag
			moment += (pylons[i].position - center_of_mass).cross(drag)
		if gear_position > 0.0:
			force += air * (-q * gear_drag_area * gear_position / speed)

	# Wheels and the arresting wire push on the airframe where they touch it.
	if _world != null and (gear_position >= 1.0 or wire >= 0):
		var contact: Array = _ground_forces(pos, vel, orient, body_rate)
		force += contact[0]
		moment += contact[1]

	if _telemetry:
		alpha = a
		wing_alpha = wing
		beta = b
		mach = m
		airspeed = speed * speed_ratio
		dynamic_pressure = q
		lift_coefficient = cl
		load_factor = force.y / (mass * SimConstants.GRAVITY)

	# Forces and gravity at the speed they were worked out at, scaled back up
	# to the jet's own speed (see speed_ratio).
	var accel: Vector3 = (orient * force / mass) * speed_ratio + Vector3(0.0, -SimConstants.GRAVITY * speed_ratio, 0.0)
	var spin: Vector3 = inertia_inverse * (moment - body_rate.cross(inertia * body_rate))
	return [accel, spin]


## Forces from the wheels and the arresting wire, in body axes:
## [force, moment about the centre of mass].
func _ground_forces(pos: Vector3, vel: Vector3, orient: Quaternion, body_rate: Vector3) -> Array:
	var force := Vector3.ZERO
	var moment := Vector3.ZERO
	var inverse: Quaternion = orient.inverse()
	var spin: Vector3 = orient * body_rate
	var down: Vector3 = orient * Vector3.DOWN
	var structures: RefCounted = _world.structures
	if gear_position >= 1.0 and _low:
		for strut in gear:
			var top: Vector3 = pos + orient * (strut.attach - center_of_mass)
			var bottom: Vector3 = top + down * strut.stroke
			var surface: Array = structures.surface_at(bottom.x, bottom.z, _world.terrain)
			var ground: float = surface[0]
			if bottom.y > ground or down.y > -0.2:
				continue
			# How far the strut is pushed in, along its own axis.
			var squeeze: float = (ground - bottom.y) / -down.y
			var contact: Vector3 = bottom - down * squeeze
			var point_velocity: Vector3 = vel + spin.cross(contact - pos)
			var squeeze_rate: float = point_velocity.y / down.y
			# An oleo strut: its air spring stiffens as it closes, to four times
			# the linear rate at full stroke; past full stroke it's solid.
			var closed: float = minf(squeeze, strut.stroke)
			var push: float = strut.spring * closed / (1.0 - 0.75 * closed / strut.stroke) + strut.damping * squeeze_rate
			if squeeze > strut.stroke:
				push += strut.spring * 30.0 * (squeeze - strut.stroke)
			if push <= 0.0:
				continue
			var friction: Dictionary = structures.surfaces[surface[1]] if structures.surfaces.has(surface[1]) else structures.surfaces["ground"]
			# The wheel rolls along the body's heading, turned by the steering.
			var heading: Vector3 = orient * Vector3.FORWARD
			heading = Vector3(heading.x, 0.0, heading.z).normalized()
			if strut.steers:
				heading = heading.rotated(Vector3.UP, -_steering)
			var side: Vector3 = heading.cross(Vector3.UP)
			var along: float = point_velocity.dot(heading)
			var across: float = point_velocity.dot(side)
			var resist: float = float(friction["rolling"]) + (float(friction["braking"]) * _brakes if strut.brakes else 0.0)
			# A tyre's side force builds with its slip angle and saturates by
			# about four degrees; crawling, it builds with the sideways speed.
			var slip_scale: float = maxf(absf(along) * TYRE_SLIP, TYRE_CREEP)
			var wheel: Vector3 = Vector3.UP * push \
				- heading * (push * resist * tanh(along / 0.5)) \
				- side * (push * float(friction["cornering"]) * tanh(across / slip_scale))
			force += inverse * wheel
			moment += inverse * (contact - pos).cross(wheel)
	if wire >= 0 and structures.has_carrier:
		# The wire pays out behind the hook and pulls it back along the deck.
		# Its arresting engine is a constant-runout brake set for the jet's
		# weight: the faster the jet comes in, the harder it pulls, so every
		# trap stops in the same runout; past the runout it holds the jet.
		var hook: Vector3 = pos + orient * (hook_pivot - center_of_mass)
		var local: Vector3 = structures.deck_local(hook)
		var payout: float = local.z - wire_anchor
		var hook_velocity: Vector3 = vel + spin.cross(hook - pos)
		var payout_rate: float = hook_velocity.dot(structures.deck_forward)
		# The pull builds over the first metres as the slack cable comes taut.
		var pull: float = structures.wire_hold * maxf(payout - structures.wire_runout, 0.0)
		if payout_rate > 0.0:
			var taut: float = smoothstep(0.0, structures.wire_take_up, payout)
			pull += taut * mass * payout_rate * payout_rate / (2.0 * maxf(structures.wire_runout - payout, 1.0))
		pull = minf(pull, structures.wire_force_max)
		# Set for the jet's own speed already, so taken out of speed_ratio's
		# scaling up.
		var wire_force: Vector3 = -structures.deck_forward * pull / speed_ratio
		force += inverse * wire_force
		moment += inverse * (hook - pos).cross(wire_force)
	return [force, moment]


## Fires the next missile in the magazine, if there is one. Emptying the
## magazine starts its reload: the reload time for every missile it holds,
## with nothing to fire until it's full again.
## A hit on one of the jet's parts (Hitboxes.Part), from a round or a blast:
## the part loses that much structure. A part with none left ends the jet.
func take_hit(part: int, damage: float) -> void:
	structure[part] = maxf(structure[part] - damage, 0.0)
	if structure[part] <= 0.0:
		killed = true
	_update_damage()


## True once a part has lost enough structure to count as hit.
func part_hit(part: int) -> bool:
	return structure[part] <= part_strength[part] * (1.0 - hit_fraction)


## How far the nose wheel is turned (rad, positive to the right), as the last
## tick steered it.
func nose_steering() -> float:
	return _steering


## Sea-level static thrust at full afterburner, less what an engine hit costs.
func afterburner_peak() -> float:
	if part_hit(Hitboxes.Part.ENGINE):
		return thrust_afterburner * engine_hit_afterburner_factor
	return thrust_afterburner


## Each hit wing takes its share of the ailerons' roll power.
func _update_damage() -> void:
	_roll_power = 1.0
	if part_hit(Hitboxes.Part.LEFT_WING):
		_roll_power *= wing_hit_roll_factor
	if part_hit(Hitboxes.Part.RIGHT_WING):
		_roll_power *= wing_hit_roll_factor


func _fire_missile() -> void:
	if magazine <= 0 or missile_type < 0 or missile_rails.is_empty():
		return
	magazine -= 1
	launch_rail = next_rail
	next_rail = (next_rail + 1) % missile_rails.size()
	if magazine == 0:
		reload_ticks = roundi(missile_reload_time * magazine_size * SimConstants.TICK_RATE)


## An emptied magazine counts down its reload and comes back full.
func _reload_tick() -> void:
	if reload_ticks > 0:
		reload_ticks -= 1
		if reload_ticks == 0:
			magazine = magazine_size


## Seconds until an emptied magazine is full again: 0 when it isn't reloading.
func reload_left() -> float:
	return reload_ticks * SimConstants.DT


## The release button: lets go of the next store that isn't a rocket pod. A
## pod stays on its pylon: its rockets go with the rocket button.
func _release_next_store() -> void:
	for i in loads.size():
		if loads[i] >= 0 and store_types[_store_names[loads[i]]].rockets <= 0:
			release_store(i)
			return


## The store on a pylon, by its name in the stores data, or "" if it's empty.
func store_on(pylon: int) -> String:
	return _store_names[loads[pylon]] if loads[pylon] >= 0 else ""


## Drops the store on a pylon. The centre of mass moves, so the jet's
## position (its centre of mass) moves with it, without the airframe jumping.
func release_store(pylon: int) -> void:
	if loads[pylon] < 0:
		return
	dropped.append([pylon, _store_names[loads[pylon]]])
	var old_center: Vector3 = center_of_mass
	loads[pylon] = -1
	pod_rockets[pylon] = 0
	_update_mass_properties()
	position += orientation * (center_of_mass - old_center)


## The rocket button, one tick: while it's held, every pod with rockets left
## fires one, and then the pods wait their ripple time before the next. A
## pod gets lighter by a rocket's share of its load each time; the centre of
## mass moves, and the jet's position with it, as when a store is let go.
func _rocket_tick(buttons: int) -> void:
	if rocket_wait > 0:
		rocket_wait -= 1
	if buttons & BUTTON_FIRE_ROCKETS == 0 or rocket_wait > 0:
		return
	var old_center: Vector3 = center_of_mass
	var wait: int = 0
	var fired: int = 0
	for i in pylons.size():
		if loads[i] >= 0 and pod_rockets[i] > 0:
			var pod: Dictionary = store_types[_store_names[loads[i]]]
			pod_rockets[i] -= 1
			rockets_to_fire.append([i, pod.rocket])
			fired += 1
			wait = maxi(wait, pod.ripple_ticks)
	if fired == 0:
		return
	rocket_wait = wait
	_update_mass_properties()
	position += orientation * (center_of_mass - old_center)


## What the store on a pylon weighs: a rocket pod less the rockets it's fired.
func _load_mass(pylon: int) -> float:
	var store: Dictionary = store_types[_store_names[loads[pylon]]]
	if store.rockets <= 0:
		return store.mass
	return store.empty_mass + (store.mass - store.empty_mass) * pod_rockets[pylon] / store.rockets


func _update_mass_properties() -> void:
	mass = empty_mass
	var moment_sum := Vector3.ZERO
	for i in loads.size():
		if loads[i] >= 0:
			var m: float = _load_mass(i)
			mass += m
			moment_sum += pylons[i].position * m
	center_of_mass = moment_sum / mass
	# Inertia about the centre of mass: the airframe's own, moved by the
	# parallel-axis rule, plus each store as a point mass.
	var t := [airframe_inertia.x, airframe_inertia.y, airframe_inertia.z, 0.0, 0.0, 0.0]
	_add_point_mass(t, empty_mass, -center_of_mass)
	for i in loads.size():
		if loads[i] >= 0:
			_add_point_mass(t, _load_mass(i), pylons[i].position - center_of_mass)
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
			1.0 if assists else 0.0, fbw_trim, fbw_last_alpha, fbw_alpha_command, fbw_roll_command,
			gear_position, 1.0 if gear_down else 0.0, hook_position, 1.0 if hook_down else 0.0,
			float(wire), wire_anchor, pilot.meter, over_g_time, over_g_peak,
			float(magazine), float(reload_ticks), float(next_rail),
			structure[0], structure[1], structure[2], structure[3], 1.0 if killed else 0.0,
			gun_owed, float(rounds_fired), float(rocket_wait),
			1.0 if missile_warning else 0.0]:
		out.append(value)
	for l in loads:
		out.append(float(l))
	for left in pod_rockets:
		out.append(float(left))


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
	gear_position = src[offset + 28]
	gear_down = src[offset + 29] != 0.0
	hook_position = src[offset + 30]
	hook_down = src[offset + 31] != 0.0
	wire = int(src[offset + 32])
	wire_anchor = src[offset + 33]
	pilot.meter = src[offset + 34]
	over_g_time = src[offset + 35]
	over_g_peak = src[offset + 36]
	magazine = int(src[offset + 37])
	reload_ticks = int(src[offset + 38])
	next_rail = int(src[offset + 39])
	for part in 4:
		structure[part] = src[offset + 40 + part]
	killed = src[offset + 44] != 0.0
	gun_owed = src[offset + 45]
	rounds_fired = int(src[offset + 46])
	rocket_wait = int(src[offset + 47])
	missile_warning = src[offset + 48] != 0.0
	rounds_to_fire = 0
	rockets_to_fire = []
	_update_damage()
	for i in loads.size():
		loads[i] = int(src[offset + BASE_STATE_SIZE + i])
		pod_rockets[i] = int(src[offset + BASE_STATE_SIZE + loads.size() + i])
	_update_mass_properties()
	return offset + state_size()


## Stage 9: the jet's heat value for seekers. Rises with throttle and afterburner.
## Burning damage (when it exists) will add more. Idle is low, full afterburner is high.
func heat() -> float:
	var base: float = 0.2 + core_spool * 0.5 + afterburner * 1.5
	# Burning jets are hotter. Engine damage and overall structure loss add heat.
	var damage_heat: float = 0.0
	if structure.size() >= 2:
		# Engine (index 1) damage adds the most heat
		var engine_lost: float = part_strength[1] - structure[1]
		damage_heat += engine_lost / part_strength[1] * 2.0
		# Any other part damage adds a little
		for i in structure.size():
			if i != 1:
				var lost: float = part_strength[i] - structure[i]
				damage_heat += lost / part_strength[i] * 0.4
	return base + damage_heat
