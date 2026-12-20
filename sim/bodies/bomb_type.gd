## A kind of bomb: the store it is, with the same mass, drag area and drag by
## Mach it has on a pylon (res://data/stores/stores.json), and its blast
## (res://data/stores/blasts.json), in game numbers. A store with no blast
## falls the same way and does no damage.
extends RefCounted

const Table = preload("res://sim/math/table.gd")

## The store's name in the data.
var id: String = ""
var name: String = ""
var mass: float = 1.0
## Drag area (m²) and its drag factor by Mach.
var drag_area: float = 0.0
var drag_mach: RefCounted
## The blast. A truck or jet part the bomb strikes takes the direct hit.
## Everything within full_within m of the burst takes the full blast; past
## that the damage falls off in a straight line to nothing at edge m. Up
## into the air the blast reaches up_share as far as it does along the
## ground.
var direct_hit: float = 0.0
var full_within: float = 0.0
var full: float = 0.0
var edge: float = 0.0
var up_share: float = 1.0
## Tests swap in another bomb body here (a script extending bomb.gd). The
## game leaves it empty.
var body: GDScript = null


func configure(store_id: String, store: Dictionary, blast: Dictionary) -> RefCounted:
	id = store_id
	name = String(store.get("name", store_id))
	mass = float(store["mass_kg"])
	drag_area = float(store["drag_area_m2"])
	drag_mach = Table.new().build(store["drag_mach"], 0.01)
	direct_hit = float(blast.get("direct_hit", 0.0))
	full_within = float(blast.get("full_within_m", 0.0))
	full = float(blast.get("full", 0.0))
	edge = float(blast.get("edge_m", 0.0))
	up_share = float(blast.get("up_share", 1.0))
	return self
