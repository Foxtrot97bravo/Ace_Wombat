## A missile type's game numbers, from res://data/missiles. A missile is a
## speed and a direction run by a few tuned rules, not an aerodynamic model:
## its motor adds speed for a while, it loses speed as it flies (more in thick
## low air, and more for every G it turns), climbing costs speed and diving
## gives it back, and the slower it goes the less it can turn. Every missile of
## a type shares one of these; each missile's own state lives in missile.gd.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

var id: String = ""
var name: String = ""
## How long the motor burns, and the speed it adds each second while it does.
var boost_time: float = 3.0
var boost_ticks: int = 360
var boost: float = 170.0  # m/s²
## The share of its speed it loses each second in sea-level air.
var speed_loss: float = 0.15
## How much thinner air cuts that loss: 0 means not at all, 1 means in
## proportion to the air's density.
var thin_air_effect: float = 0.4
## The hardest it can turn, in G, at or above `turn_full_speed`; below that,
## its turn falls away with the square of its speed.
var turn_g: float = 40.0
var turn_full_speed: float = 600.0  # m/s
## Speed it loses each second for every G it turns, m/s².
var turn_speed_loss: float = 1.6
## Unguided off the rail for this long before the motor lights.
var rail_drop_time: float = 0.25
var rail_drop_ticks: int = 30
## m/s, straight down from the jet, on top of the jet's own velocity.
var ejection_speed: float = 3.0
## m from where it left the rail before the fuse can arm.
var arming_distance: float = 300.0
## m: the proximity fuse's outer edge.
var fuse_radius: float = 6.0
## The fuse's forward cone: it sees a jet within this many degrees of the
## nose, and is blind behind the missile outside it.
var fuse_cone_deg: float = 180.0
var fuse_cone_cos: float = -1.0
var seeker: String = "heat"
var seeker_cone_deg: float = 40.0
var seeker_cone_cos: float = 0.766
## The script that flies missiles of this type: missile.gd, unless a test
## swaps in a control.
var body: GDScript = null


func configure(type_id: String, data: Dictionary) -> RefCounted:
	id = type_id
	name = data.get("name", type_id)
	boost_time = float(data["boost_s"])
	boost_ticks = roundi(boost_time * SimConstants.TICK_RATE)
	boost = float(data["boost_m_s2"])
	speed_loss = float(data["speed_loss_per_s"])
	thin_air_effect = float(data["thin_air_effect"])
	turn_g = float(data["turn_g"])
	turn_full_speed = float(data["turn_full_speed_m_s"])
	turn_speed_loss = float(data["turn_speed_loss_m_s2_per_g"])
	rail_drop_time = float(data["rail_drop_s"])
	rail_drop_ticks = roundi(rail_drop_time * SimConstants.TICK_RATE)
	ejection_speed = float(data["ejection_m_s"])
	arming_distance = float(data["arming_distance_m"])
	fuse_radius = float(data["fuse_outer_edge_m"])
	fuse_cone_deg = float(data.get("fuse_cone_deg", 180.0))
	fuse_cone_cos = cos(deg_to_rad(fuse_cone_deg))
	seeker = String(data.get("seeker", "heat"))
	seeker_cone_deg = float(data.get("seeker_cone_deg", 40.0))
	seeker_cone_cos = cos(deg_to_rad(seeker_cone_deg))
	return self


## The hardest it can turn at a speed, in G.
func turn_limit(speed: float) -> float:
	var share: float = minf(speed / turn_full_speed, 1.0)
	return turn_g * share * share
