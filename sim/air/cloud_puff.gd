## A cloud puff: a heap of cloud on its own, shaped like a squashed ball,
## at the heights fights are flown, to skim past and punch through. Inside it
## the air is a little rough and there's little to see by, as in a cloud bank.
## It drifts with the wind and carries its eddies along; what it does at a
## point depends only on where that point is in the puff.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

## Koschmieder: where a dark object fades to 2% contrast against cloud.
const VISIBILITY_EXTINCTION: float = 3.912

var name: String = ""
var centre := Vector3.ZERO  # at tick 0, m
## Half its size east to west, bottom to top and north to south, m.
var half := Vector3(400.0, 200.0, 400.0)
var drift := Vector3.ZERO  # m/s, level
var turbulence: float = 0.8  # RMS gust speed inside, m/s
var scale: float = 300.0  # the biggest eddies' size, m
var edge: float = 80.0  # rough air eases in over this either side of the edge, m
var visibility: float = 200.0  # inside the cloud, m
var _offset := Vector3.ZERO
var _extinction: float = 0.0
var _reach := Vector3.ZERO  # outside this box around the middle nothing happens


func configure(data: Dictionary, type: Dictionary, steering_wind: Vector3, index: int) -> RefCounted:
	name = String(data.get("name", "cloud puff"))
	var at: Array = data["centre_m"]
	centre = Vector3(float(at[0]), float(at[1]), float(at[2]))
	var size: Array = data["size_m"]
	half = Vector3(float(size[0]), float(size[1]), float(size[2])) * 0.5
	turbulence = float(type["turbulence_rms_m_s"])
	scale = float(type["turbulence_scale_m"])
	edge = float(type["edge_m"])
	visibility = float(type["visibility_m"])
	_extinction = VISIBILITY_EXTINCTION / visibility
	var d: Array = data.get("drift_m_s", [])
	drift = Vector3(float(d[0]), 0.0, float(d[2])) if d.size() == 3 else Vector3(steering_wind.x, 0.0, steering_wind.z)
	_offset = Vector3(-800.0 * (index + 1), 0.0, 900.0 * (index + 1))
	_reach = half + Vector3.ONE * edge
	return self


func centre_at(tick: int) -> Vector3:
	return centre + drift * (tick * SimConstants.DT)


## The puff's eddies at a point, m/s.
func air_at(p: Vector3, tick: int, field: RefCounted) -> Vector3:
	var d: Vector3 = p - centre_at(tick)
	if absf(d.x) >= _reach.x or absf(d.y) >= _reach.y or absf(d.z) >= _reach.z:
		return Vector3.ZERO
	var rough: float = _envelope(d)
	if rough <= 0.0:
		return Vector3.ZERO
	return field.gust((d + _offset) / scale) * (turbulence * rough)


func roughness_at(p: Vector3, tick: int) -> float:
	var d: Vector3 = p - centre_at(tick)
	if absf(d.x) >= _reach.x or absf(d.y) >= _reach.y or absf(d.z) >= _reach.z:
		return 0.0
	return turbulence * _envelope(d)


func inside_cloud(p: Vector3, tick: int) -> bool:
	var d: Vector3 = p - centre_at(tick)
	if absf(d.x) > half.x or absf(d.y) > half.y or absf(d.z) > half.z:
		return false
	return _scaled(d).length_squared() <= 1.0


## How much cloud lies on the straight line from a to b (dimensionless; sight
## fades as e^-depth): the length of the line inside the puff over the
## distance the puff's visibility fades a thing out.
func optical_depth(a: Vector3, b: Vector3, tick: int) -> float:
	var c: Vector3 = centre_at(tick)
	var la: Vector3 = _scaled(a - c)
	var e: Vector3 = _scaled(b - c) - la
	var qa: float = e.dot(e)
	if qa < 1e-12:
		return 0.0
	var qb: float = 2.0 * la.dot(e)
	var qc: float = la.dot(la) - 1.0
	var disc: float = qb * qb - 4.0 * qa * qc
	if disc <= 0.0:
		return 0.0
	var root: float = sqrt(disc)
	var lo: float = maxf((-qb - root) / (2.0 * qa), 0.0)
	var hi: float = minf((-qb + root) / (2.0 * qa), 1.0)
	if hi <= lo:
		return 0.0
	return (hi - lo) * a.distance_to(b) * _extinction


## A point from the middle in units of the puff's own half sizes: length 1 on
## its surface.
func _scaled(d: Vector3) -> Vector3:
	return Vector3(d.x / half.x, d.y / half.y, d.z / half.z)


## 1 well inside, 0 well outside, easing over `edge` either side of the
## surface, measured along the line from the middle.
func _envelope(d: Vector3) -> float:
	var r: float = _scaled(d).length()
	if r < 1e-6:
		return 1.0
	var beyond: float = d.length() * (1.0 - 1.0 / r)
	if beyond <= -edge:
		return 1.0
	if beyond >= edge:
		return 0.0
	var s: float = (edge - beyond) / (2.0 * edge)
	return s * s * (3.0 - 2.0 * s)
