## A kind of bomb or rocket. A bomb is a store, with the same mass, drag area
## and drag by Mach it has on a pylon (res://data/stores/stores.json); a
## rocket is one of a pod's (res://data/stores/rockets.json), with a motor.
## Each has its blast (res://data/stores/blasts.json), in game numbers. One
## with no blast falls the same way and does no damage.
extends RefCounted

const Table = preload("res://sim/math/table.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

## Its name in the data.
var id: String = ""
var name: String = ""
var mass: float = 1.0
## Drag area (m²) and its drag factor by Mach.
var drag_area: float = 0.0
var drag_mach: RefCounted
## A rocket's motor: how many ticks it burns, and how hard it pushes (m/s²)
## along the line the rocket left its pod on. A bomb has none.
var motor_ticks: int = 0
var motor_push: float = 0.0
## How far a rocket leaves its pod turned off the nose, at random: one
## standard deviation, radians. A bomb has none.
var dispersion: float = 0.0
## The blast. A truck or jet part the bomb or rocket strikes takes the direct
## hit. Everything within full_within m of the burst takes the full blast;
## past that the damage falls off in a straight line to nothing at edge m.
## Up into the air the blast reaches up_share as far as it does along the
## ground; behind the way it was flying, back_share as far as ahead.
var direct_hit: float = 0.0
var full_within: float = 0.0
var full: float = 0.0
var edge: float = 0.0
var up_share: float = 1.0
var back_share: float = 1.0
## How wide a crater its burst on the ground digs, m (craters.gd); 0 for none.
var crater: float = 0.0
## How far from its burst it kills men in the open, m (squad.gd); its blast's
## edge where the data gives none.
var men_reach: float = 0.0
## Armour that turns its direct hit: for each vehicle kind named, the share of
## the direct hit that kind takes when struck on its front, the round coming
## at it from within front_arc (radians) either side of its nose. Struck
## anywhere else, or a kind not named, it takes all of it.
var front_shares: Dictionary = {}
var front_arc: float = 0.0
## The body it flies as (a script extending bomb.gd): rocket.gd for a
## rocket; tests swap in others. Empty for a plain bomb.
var body: GDScript = null


func configure(store_id: String, store: Dictionary, blast: Dictionary) -> RefCounted:
	id = store_id
	name = String(store.get("name", store_id))
	mass = float(store["mass_kg"])
	drag_area = float(store["drag_area_m2"])
	drag_mach = Table.new().build(store["drag_mach"], 0.01)
	var burn_s: float = float(store.get("motor_s", 0.0))
	motor_ticks = roundi(burn_s * SimConstants.TICK_RATE)
	motor_push = float(store.get("motor_adds_m_s", 0.0)) / burn_s if burn_s > 0.0 else 0.0
	dispersion = float(store.get("dispersion_mrad", 0.0)) * 0.001
	direct_hit = float(blast.get("direct_hit", 0.0))
	full_within = float(blast.get("full_within_m", 0.0))
	full = float(blast.get("full", 0.0))
	edge = float(blast.get("edge_m", 0.0))
	up_share = float(blast.get("up_share", 1.0))
	back_share = float(blast.get("back_share", 1.0))
	crater = float(blast.get("crater_m", 0.0))
	men_reach = float(blast.get("men_m", edge))
	front_shares = blast.get("front_shares", {})
	front_arc = deg_to_rad(float(blast.get("front_arc_deg", 0.0)))
	return self
