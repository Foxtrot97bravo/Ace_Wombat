## A jet's search radar: what its radar screen shows. It sees the jets ahead
## of it, out to its range and inside its scan cone around the nose, wherever
## nothing solid lies between. Cloud doesn't stop it; terrain does. It shows
## where a contact is and how it's moving, never which way it's pointing.
##
## Players' radar screens and AI pilots' senses both read this, so neither
## ever sees more than the other.
extends RefCounted

const DataFiles = preload("res://sim/data_files.gd")

const RADAR_FILE: String = "res://data/avionics/radar.json"

var range_m: float = 17500.0
var cone_deg: float = 60.0
var _cone_cos: float = 0.5


## The radar fitted to an airframe.
static func fitted(airframe_id: String, data: Dictionary = {}) -> RefCounted:
	var radars: Dictionary = data if not data.is_empty() else DataFiles.load_json(RADAR_FILE)
	var fits: Dictionary = radars.get("fitted", {})
	var spec: Dictionary = radars.get(String(fits.get(airframe_id, "standard")), {})
	var radar: RefCounted = new()
	radar.range_m = float(spec.get("range_m", radar.range_m))
	radar.cone_deg = float(spec.get("cone_deg", radar.cone_deg))
	radar._cone_cos = cos(deg_to_rad(radar.cone_deg))
	return radar


## Whether this radar, on a jet at `from` with its nose along `nose`, shows a
## contact at `point`.
func shows(terrain: RefCounted, from: Vector3, nose: Vector3, point: Vector3) -> bool:
	var to: Vector3 = point - from
	var d: float = to.length()
	if d > range_m or d < 1.0:
		return false
	if nose.dot(to) < _cone_cos * d:
		return false
	return terrain.line_of_sight(from, point)
