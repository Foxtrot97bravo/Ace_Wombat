## A cloud bank: a long body of cloud lying across the land. The air in it is a
## little rough and there's little to see by, so it makes a corridor a jet can
## hide in. It drifts with the wind and carries its eddies along; what it does
## at a point depends only on where that point is in the bank.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

## Koschmieder: where a dark object fades to 2% contrast against cloud.
const VISIBILITY_EXTINCTION: float = 3.912

var name: String = ""
var centre := Vector3.ZERO  # at tick 0, m
## Half its width, half its thickness and half its length, m.
var half := Vector3(1500.0, 400.0, 8000.0)
## The compass bearing of its long axis, radians: 0 north (-Z), PI/2 east (+X).
var heading: float = 0.0
var drift := Vector3.ZERO  # m/s, level
var turbulence: float = 1.0  # RMS gust speed inside, m/s
var scale: float = 600.0  # the biggest eddies' size, m
var edge: float = 150.0  # rough air eases in over this either side of the edge, m
var visibility: float = 250.0  # inside the cloud, m
var _along := Vector3(0.0, 0.0, -1.0)
var _across := Vector3(1.0, 0.0, 0.0)
var _offset := Vector3.ZERO
var _extinction: float = 0.0


func configure(data: Dictionary, type: Dictionary, steering_wind: Vector3, index: int) -> RefCounted:
	name = String(data.get("name", "cloud bank"))
	var at: Array = data["centre_m"]
	centre = Vector3(float(at[0]), float(at[1]), float(at[2]))
	var size: Array = data["size_m"]
	half = Vector3(float(size[0]), float(size[1]), float(size[2])) * 0.5
	heading = deg_to_rad(float(data.get("heading_deg", 0.0)))
	_along = Vector3(sin(heading), 0.0, -cos(heading))
	_across = Vector3(cos(heading), 0.0, sin(heading))
	turbulence = float(type["turbulence_rms_m_s"])
	scale = float(type["turbulence_scale_m"])
	edge = float(type["edge_m"])
	visibility = float(type["visibility_m"])
	_extinction = VISIBILITY_EXTINCTION / visibility
	var d: Array = data.get("drift_m_s", [])
	drift = Vector3(float(d[0]), 0.0, float(d[2])) if d.size() == 3 else Vector3(steering_wind.x, 0.0, steering_wind.z)
	_offset = Vector3(1000.0 * (index + 1), 0.0, -700.0 * (index + 1))
	return self


func centre_at(tick: int) -> Vector3:
	return centre + drift * (tick * SimConstants.DT)


## A point in the bank's own axes: across (right of the long axis), up, along.
func local(p: Vector3, tick: int) -> Vector3:
	var d: Vector3 = p - centre_at(tick)
	return Vector3(d.dot(_across), d.y, d.dot(_along))


## The bank's eddies at a point, m/s.
func air_at(p: Vector3, tick: int, field: RefCounted) -> Vector3:
	var l: Vector3 = local(p, tick)
	if absf(l.x) >= half.x + edge or absf(l.y) >= half.y + edge or absf(l.z) >= half.z + edge:
		return Vector3.ZERO
	var rough: float = _envelope(l)
	if rough <= 0.0:
		return Vector3.ZERO
	return field.gust((p - centre_at(tick) + _offset) / scale) * (turbulence * rough)


func roughness_at(p: Vector3, tick: int) -> float:
	return turbulence * _envelope(local(p, tick))


func inside_cloud(p: Vector3, tick: int) -> bool:
	var l: Vector3 = local(p, tick)
	return absf(l.x) <= half.x and absf(l.y) <= half.y and absf(l.z) <= half.z


## How much cloud lies on the straight line from a to b (dimensionless; sight
## fades as e^-depth).
func optical_depth(a: Vector3, b: Vector3, tick: int) -> float:
	var la: Vector3 = local(a, tick)
	var lb: Vector3 = local(b, tick)
	var e: Vector3 = lb - la
	var lo: float = 0.0
	var hi: float = 1.0
	for axis in 3:
		var start: float = la[axis]
		var step: float = e[axis]
		var h: float = half[axis]
		if absf(step) < 1e-9:
			if absf(start) > h:
				return 0.0
			continue
		var s0: float = (-h - start) / step
		var s1: float = (h - start) / step
		lo = maxf(lo, minf(s0, s1))
		hi = minf(hi, maxf(s0, s1))
		if hi <= lo:
			return 0.0
	return (hi - lo) * a.distance_to(b) * _extinction


func _envelope(l: Vector3) -> float:
	return _fade(absf(l.x), half.x - edge, half.x + edge) * _fade(absf(l.y), half.y - edge, half.y + edge) \
		* _fade(absf(l.z), half.z - edge, half.z + edge)


static func _fade(x: float, full: float, none: float) -> float:
	if x <= full:
		return 1.0
	if x >= none:
		return 0.0
	var s: float = (none - x) / (none - full)
	return s * s * (3.0 - 2.0 * s)
