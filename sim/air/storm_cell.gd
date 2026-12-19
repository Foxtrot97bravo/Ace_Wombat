## A storm cell: a tower of cloud and rain from its base to its top. An updraft
## rises through its heart and a downdraft falls through its rain shaft, and
## the air all through it, and for a little way around it, is rough. Inside,
## you can barely see.
##
## The cell drifts with the wind and carries everything in it along: its
## drafts, its eddies and its cloud. What it does to the air at a point
## depends only on where that point is in the cell, so the same air always
## gives the same ride, whenever a jet meets it.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

## Koschmieder: where a dark object fades to 2% contrast against cloud.
const VISIBILITY_EXTINCTION: float = 3.912

var name: String = ""
var centre := Vector2.ZERO  # x, z at tick 0, m
var base: float = 600.0  # cloud base, m above sea level
var top: float = 11000.0  # cloud top, m
var radius: float = 3500.0  # m
var drift := Vector3.ZERO  # m/s, level
var turbulence: float = 4.0  # RMS gust speed inside, m/s
var scale: float = 1500.0  # the biggest eddies' size, m
## Rough air eases in over this distance either side of the cloud's edge, m.
var edge: float = 500.0
var updraft: float = 15.0  # m/s, at the heart of the updraft
var updraft_radius: float = 1200.0  # m
var downdraft: float = 8.0  # m/s, at the heart of the rain shaft
var shaft_radius: float = 1100.0  # m
var shaft_offset := Vector2.ZERO  # the rain shaft's heart, from the centre, m
var visibility: float = 150.0  # inside the cloud, m
var _offset := Vector3.ZERO  # where in the shared turbulence this cell's eddies are
var _extinction: float = 0.0  # 1/m


## data: this cell on the map; type: its kind's numbers; drift: the wind that
## steers it, m/s; index: its place among the map's weather, so each feature
## has eddies of its own.
func configure(data: Dictionary, type: Dictionary, steering_wind: Vector3, index: int) -> RefCounted:
	name = String(data.get("name", "storm cell"))
	var at: Array = data["centre_m"]
	centre = Vector2(float(at[0]), float(at[1]))
	base = float(data.get("base_m", type.get("base_m", base)))
	top = float(data.get("top_m", type.get("top_m", top)))
	radius = float(data.get("radius_m", type.get("radius_m", radius)))
	turbulence = float(type["turbulence_rms_m_s"])
	scale = float(type["turbulence_scale_m"])
	edge = float(type["edge_m"])
	updraft = float(type["updraft_m_s"])
	updraft_radius = radius * float(type["updraft_radius_fraction"])
	downdraft = float(type["downdraft_m_s"])
	shaft_radius = radius * float(type["shaft_radius_fraction"])
	var bearing: float = deg_to_rad(float(data.get("rain_shaft_bearing_deg", 90.0)))
	var reach: float = radius * float(type["shaft_offset_fraction"])
	# Bearings are compass bearings: 0 north (-Z), 90 east (+X).
	shaft_offset = Vector2(sin(bearing), -cos(bearing)) * reach
	visibility = float(type["visibility_m"])
	_extinction = VISIBILITY_EXTINCTION / visibility
	var d: Array = data.get("drift_m_s", [])
	drift = Vector3(float(d[0]), 0.0, float(d[2])) if d.size() == 3 else Vector3(steering_wind.x, 0.0, steering_wind.z)
	_offset = Vector3(1000.0 * (index + 1), 0.0, -700.0 * (index + 1))
	return self


## Where the cell's centre is at a tick.
func centre_at(tick: int) -> Vector2:
	var t: float = tick * SimConstants.DT
	return Vector2(centre.x + drift.x * t, centre.y + drift.z * t)


## The air's motion the cell adds at a point: its drafts and its gusts, m/s.
func air_at(p: Vector3, tick: int, field: RefCounted) -> Vector3:
	var c: Vector2 = centre_at(tick)
	var dx: float = p.x - c.x
	var dz: float = p.z - c.y
	var reach: float = radius + edge
	var d2: float = dx * dx + dz * dz
	if d2 > reach * reach or p.y > top + edge or p.y < 0.0:
		return Vector3.ZERO
	var h: float = p.y
	# The updraft is still at the ground and the top, strongest half way up.
	var up: float = updraft * exp(-d2 / (updraft_radius * updraft_radius)) * sin(PI * clampf(h / top, 0.0, 1.0))
	# The rain shaft falls fastest a third of the way up and spreads out
	# before it reaches the ground.
	var sx: float = dx - shaft_offset.x
	var sz: float = dz - shaft_offset.y
	var down: float = downdraft * exp(-(sx * sx + sz * sz) / (shaft_radius * shaft_radius)) \
		* sin(PI * clampf(h / (0.75 * top), 0.0, 1.0))
	var air := Vector3(0.0, up - down, 0.0)
	var rough: float = _envelope(sqrt(d2), h)
	if rough > 0.0:
		air += field.gust((Vector3(dx, h, dz) + _offset) / scale) * (turbulence * rough)
	return air


## How rough the air is at a point: the gusts' RMS speed there, m/s.
func roughness_at(p: Vector3, tick: int) -> float:
	var c: Vector2 = centre_at(tick)
	var dx: float = p.x - c.x
	var dz: float = p.z - c.y
	return turbulence * _envelope(sqrt(dx * dx + dz * dz), p.y)


func inside_cloud(p: Vector3, tick: int) -> bool:
	var c: Vector2 = centre_at(tick)
	var dx: float = p.x - c.x
	var dz: float = p.z - c.y
	return p.y >= base and p.y <= top and dx * dx + dz * dz <= radius * radius


## How much cloud lies on the straight line from a to b: the length inside
## the cloud times its extinction (dimensionless; sight fades as e^-depth).
func optical_depth(a: Vector3, b: Vector3, tick: int) -> float:
	var c: Vector2 = centre_at(tick)
	var ax: float = a.x - c.x
	var az: float = a.z - c.y
	var ex: float = b.x - a.x
	var ez: float = b.z - a.z
	var lo: float = 0.0
	var hi: float = 1.0
	# The circle: |(ax, az) + s (ex, ez)|² <= r².
	var qa: float = ex * ex + ez * ez
	var qb: float = 2.0 * (ax * ex + az * ez)
	var qc: float = ax * ax + az * az - radius * radius
	if qa < 1e-9:
		if qc > 0.0:
			return 0.0
	else:
		var disc: float = qb * qb - 4.0 * qa * qc
		if disc <= 0.0:
			return 0.0
		var root: float = sqrt(disc)
		lo = maxf(lo, (-qb - root) / (2.0 * qa))
		hi = minf(hi, (-qb + root) / (2.0 * qa))
	# The slab between the base and the top.
	var ey: float = b.y - a.y
	if absf(ey) < 1e-9:
		if a.y < base or a.y > top:
			return 0.0
	else:
		var s0: float = (base - a.y) / ey
		var s1: float = (top - a.y) / ey
		lo = maxf(lo, minf(s0, s1))
		hi = minf(hi, maxf(s0, s1))
	if hi <= lo:
		return 0.0
	return (hi - lo) * a.distance_to(b) * _extinction


## 1 well inside the cell, easing to 0 a little way outside it.
func _envelope(d: float, h: float) -> float:
	return _fade(d, radius - edge, radius + edge) * _fade(base - h, -edge, edge) * _fade(h - top, -edge, edge)


## 1 at or below `full`, 0 at or beyond `none`, smooth between.
static func _fade(x: float, full: float, none: float) -> float:
	if x <= full:
		return 1.0
	if x >= none:
		return 0.0
	var s: float = (none - x) / (none - full)
	return s * s * (3.0 - 2.0 * s)
