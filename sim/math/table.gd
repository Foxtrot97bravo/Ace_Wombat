## A curve from a data file: points joined by straight lines, held flat past
## the ends. It's resampled on a fine even grid when built, so a lookup is one
## multiply and one blend, with no searching.
extends RefCounted

var _x0: float = 0.0
var _inv_step: float = 1.0
var _last: int = 0
var _values := PackedFloat64Array([0.0])


## points: [[x, y], ...] in increasing x. step: the grid spacing. Breakpoints
## should sit on the grid, so the resampled curve is exactly the given one.
func build(points: Array, step: float) -> RefCounted:
	assert(points.size() >= 1, "a curve needs at least one point")
	var first: float = float(points[0][0])
	var last: float = float(points[points.size() - 1][0])
	_x0 = first
	_inv_step = 1.0 / step
	var count: int = maxi(1, roundi((last - first) / step) + 1)
	_values = PackedFloat64Array()
	_values.resize(count)
	var seg: int = 0
	for i in count:
		var x: float = first + i * step
		while seg < points.size() - 2 and x > float(points[seg + 1][0]):
			seg += 1
		_values[i] = _segment(points, seg, x)
	_last = count - 1
	return self


static func _segment(points: Array, seg: int, x: float) -> float:
	if points.size() == 1:
		return float(points[0][1])
	var xa: float = float(points[seg][0])
	var xb: float = float(points[seg + 1][0])
	var ya: float = float(points[seg][1])
	var yb: float = float(points[seg + 1][1])
	if x <= xa:
		return ya
	if x >= xb:
		return yb
	return ya + (yb - ya) * (x - xa) / (xb - xa)


func at(x: float) -> float:
	var f: float = (x - _x0) * _inv_step
	if f <= 0.0:
		return _values[0]
	if f >= _last:
		return _values[_last]
	var i: int = int(f)
	var a: float = _values[i]
	return a + (_values[i + 1] - a) * (f - i)
