## A line of smoke puffs. Each is laid at a point on a sim tick, then drifts
## with the wind where it was laid, and spreads and thins as it ages: its
## radius grows with the square root of its age, as smoke spreads, and it
## thins as the same smoke covers the bigger area. Age is counted in sim
## ticks, so the same flight always leaves the same smoke, at any frame rate.
## Reads nothing from the sim itself: whoever lays the puffs does.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

var radius: float = 1.0  # m, as laid
var spread: float = 2.5  # m of radius per root second of age
var gone_at: float = 0.01  # the opacity at which a puff has thinned away

var points := PackedVector3Array()
var ticks := PackedInt32Array()
var drift := PackedVector3Array()


func configure(data: Dictionary) -> RefCounted:
	radius = float(data.get("puff_radius_m", radius))
	spread = float(data.get("spread_m_per_root_s", spread))
	gone_at = float(data.get("gone_at_opacity", gone_at))
	return self


func lay(at: Vector3, tick: int, wind: Vector3) -> void:
	points.append(at)
	ticks.append(tick)
	drift.append(wind)


func size() -> int:
	return points.size()


## Where puff i is on a tick: where it was laid, carried by the wind since.
func position_at(i: int, tick: int) -> Vector3:
	return points[i] + drift[i] * (maxi(tick - ticks[i], 0) * SimConstants.DT)


func radius_at(i: int, tick: int) -> float:
	return radius + spread * sqrt(maxi(tick - ticks[i], 0) * SimConstants.DT)


## 1 as laid, falling as the puff spreads.
func opacity_at(i: int, tick: int) -> float:
	var r: float = radius_at(i, tick)
	return (radius * radius) / (r * r)


## True once even the newest puff has thinned away.
func thinned(tick: int) -> bool:
	return points.is_empty() or opacity_at(points.size() - 1, tick) < gone_at


## Drops the oldest puffs that have thinned away.
func drop_thinned(tick: int) -> void:
	var keep: int = 0
	while keep < points.size() and opacity_at(keep, tick) < gone_at:
		keep += 1
	if keep == 0:
		return
	points = points.slice(keep)
	ticks = ticks.slice(keep)
	drift = drift.slice(keep)
