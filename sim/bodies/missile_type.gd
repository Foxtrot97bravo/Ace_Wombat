## A missile type's fixed data, from res://data/missiles: its mass and motor,
## its drag and lift, its limits, how it leaves the rail and its fuse. Every
## missile of a type shares one of these; each missile's own state lives in
## missile.gd.
extends RefCounted

const Table = preload("res://sim/math/table.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

var id: String = ""
var name: String = ""
## kg at launch, propellant included.
var launch_mass: float = 70.0
var propellant_mass: float = 15.0
var dry_mass: float = 55.0
## N, along the nose, while the motor burns.
var thrust: float = 13000.0
## s the motor burns; the propellant burns at an even rate.
var burn_time: float = 3.0
var burn_rate: float = 5.0
## m², the area the drag and normal-force coefficients are based on.
var reference_area: float = 0.0177
## The drag coefficient at zero angle of attack, by Mach.
var drag_mach: RefCounted
## The normal-force coefficient per radian of angle of attack: how hard the
## body and fins push across the nose when it's turned off the airflow.
var normal_force_slope: float = 40.0
## rad: as far as the fins will hold the nose off the airflow.
var max_alpha: float = 0.35
## G: the most the structure takes, whatever the fins could do.
var g_limit: float = 40.0
## s: how quickly the nose follows what the autopilot asks for.
var response_time: float = 0.12
## Unguided off the rail for this long before the motor lights.
var rail_drop_time: float = 0.25
var rail_drop_ticks: int = 30
## m/s, straight down from the jet, on top of the jet's own velocity.
var ejection_speed: float = 3.0
## m from where it left the rail before the fuse can arm.
var arming_distance: float = 300.0
## m: the proximity fuse's outer edge.
var fuse_radius: float = 6.0
## The script that flies missiles of this type: missile.gd, unless a test
## swaps in a control.
var body: GDScript = null


func configure(type_id: String, data: Dictionary) -> RefCounted:
	id = type_id
	name = data.get("name", type_id)
	launch_mass = float(data["launch_mass_kg"])
	propellant_mass = float(data["propellant_kg"])
	dry_mass = launch_mass - propellant_mass
	thrust = float(data["thrust_n"])
	burn_time = float(data["burn_s"])
	burn_rate = propellant_mass / burn_time if burn_time > 0.0 else 0.0
	reference_area = float(data["reference_area_m2"])
	drag_mach = Table.new().build(data["drag_mach"], 0.05)
	normal_force_slope = float(data["normal_force_per_rad"])
	max_alpha = deg_to_rad(float(data["max_alpha_deg"]))
	g_limit = float(data["g_limit"])
	response_time = float(data["response_s"])
	rail_drop_time = float(data["rail_drop_s"])
	rail_drop_ticks = roundi(rail_drop_time * SimConstants.TICK_RATE)
	ejection_speed = float(data["ejection_m_s"])
	arming_distance = float(data["arming_distance_m"])
	fuse_radius = float(data["fuse_outer_edge_m"])
	return self
