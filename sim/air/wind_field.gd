## Wind by altitude. Each layer gives the wind's velocity at one altitude;
## between layers the wind blends linearly, and above the top layer or below
## the bottom one it holds. With no layers the air is calm.
##
## Wind is a force on everything that flies: the flight solver works from
## airspeed, the jet's velocity minus the wind. Weather in Stage 12 adds
## turbulence and storm cells on top of this field.
extends RefCounted

var _altitudes := PackedFloat64Array()
var _winds := PackedVector3Array()


## Layers: an Array of {"altitude": metres, "wind": [x, y, z] in m/s}.
func configure(layers: Array) -> void:
	var sorted_layers: Array = layers.duplicate()
	sorted_layers.sort_custom(func(a, b): return float(a["altitude"]) < float(b["altitude"]))
	_altitudes = PackedFloat64Array()
	_winds = PackedVector3Array()
	for layer in sorted_layers:
		var w: Array = layer["wind"]
		_altitudes.append(float(layer["altitude"]))
		_winds.append(Vector3(float(w[0]), float(w[1]), float(w[2])))


func is_calm() -> bool:
	return _altitudes.is_empty()


## The wind's velocity at a point, in m/s. The tick is for weather that moves
## (Stage 12); the layered field doesn't change with time.
func wind_at(position: Vector3, _tick: int) -> Vector3:
	var count: int = _altitudes.size()
	if count == 0:
		return Vector3.ZERO
	var altitude: float = position.y
	if altitude <= _altitudes[0]:
		return _winds[0]
	if altitude >= _altitudes[count - 1]:
		return _winds[count - 1]
	var i: int = 1
	while _altitudes[i] < altitude:
		i += 1
	var a0: float = _altitudes[i - 1]
	var blend: float = (altitude - a0) / (_altitudes[i] - a0)
	return _winds[i - 1].lerp(_winds[i], blend)
