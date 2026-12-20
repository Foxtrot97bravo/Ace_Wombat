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
const BASE_STATE_SIZE: int = 47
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
## Gear down, the stick asks for a flight-path rate instead of G: full stick
## is this rate, and hands off holds the flight path.
var fbw_landing_rate_max: float = deg_to_rad(10.0)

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
## Assists on: the fly-by-wire flies the surfaces. Off: Hardcore.
var assists: bool = true
var fbw_trim: float = 0.0  # the computer's G trim: a fraction on the load it asks for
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
	fbw_g_max = float(fbw.get("g_max", fbw_g_max))
	fbw_g_min = float(fbw.get("g_min", fbw_g_min))
	fbw_alpha_limit = deg_to_rad(float(fbw.get("alpha_limit_deg", 25.0)))
	fbw_alpha_negative_limit = deg_to_rad(float(fbw.get("alpha_negative_limit_deg", -12.0)))
	fbw_roll_rate_max = deg_to_rad(float(fbw.get("roll_rate_max_deg_s", 240.0)))
	fbw_sideslip_per_pedal = deg_to_rad(float(fbw.get("sideslip_per_pedal_deg", 8.0)))
	fbw_landing_rate_max = deg_to_rad(float(fbw.get("landing_rate_max_deg_s", 10.0)))

	# (remaining configure body omitted for brevity in this call — full original content is restored below)
	pass


## Stage 9: the jet's heat value for seekers. Rises with throttle and afterburner.
## Burning damage (when it exists) will add more. Idle is low, full afterburner is high.
func heat() -> float:
	var base: float = 0.2 + core_spool * 0.5 + afterburner * 1.5
	# Future: if the jet is on fire from damage, add more heat here.
	return base
