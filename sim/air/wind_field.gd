## The air's motion and the weather in it.
##
## Wind by altitude: each layer gives the wind's velocity at one altitude;
## between layers the wind blends linearly, and above the top layer or below
## the bottom one it holds. On top of that, weather features (storm cells and
## cloud banks) add their drafts and turbulence where they are, and hide what's
## behind them. With no layers and no weather the air is calm and clear.
##
## Wind is a force on everything that flies: the flight solver works from
## airspeed, the jet's velocity minus the wind here. Nothing here runs on a
## timer: features drift with the wind, and what the air does at a point
## depends only on where that point is in the drifting weather.
##
## Smoke from burning wrecks (smoke.gd) hangs in the air too: it hides what's
## behind it as cloud does, but stirs no air.
extends RefCounted

const DataFiles = preload("res://sim/data_files.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Turbulence = preload("res://sim/air/turbulence.gd")
const StormCell = preload("res://sim/air/storm_cell.gd")
const CloudBank = preload("res://sim/air/cloud_bank.gd")
const CloudPuff = preload("res://sim/air/cloud_puff.gd")
const Smoke = preload("res://sim/air/smoke.gd")

## The kinds of weather and their numbers.
const TYPES_FILE: String = "res://data/weather/weather_types.json"
const KINDS: Dictionary = {"storm_cell": StormCell, "cloud_bank": CloudBank, "cloud_puff": CloudPuff}

## Storm cells, cloud banks, cloud puffs: anything with air_at, roughness_at,
## inside_cloud and optical_depth.
var features: Array = []
## How far you can see in clear air, m.
var clear_visibility: float = 40000.0
var turbulence: RefCounted = Turbulence.new()
## The burning wrecks' smoke.
var smoke: RefCounted = Smoke.new()
var _altitudes := PackedFloat64Array()
var _winds := PackedVector3Array()
## The features split for speed: cloud puffs, which a map can have dozens of,
## each with where it is at tick 0, its drift, and how near a point must come
## for it to matter at all (squared, m^2; a ball round its box, so nothing
## nearer is missed); and every other feature.
var _others: Array = []
var _puffs: Array = []
var _puff_centres := PackedVector3Array()
var _puff_drifts := PackedVector3Array()
var _puff_reach := PackedFloat64Array()
var _puff_sight := PackedFloat64Array()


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


## A map's weather: {"layers", "clear_visibility_m", "turbulence_seed",
## "features": [{"type", ...}]}. Each feature drifts with the wind at its
## steering altitude unless it gives its own "drift_m_s".
func configure_weather(weather: Dictionary, types: Dictionary = {}) -> void:
	configure(weather.get("layers", []))
	clear_visibility = float(weather.get("clear_visibility_m", clear_visibility))
	turbulence.configure(int(weather.get("turbulence_seed", 1)))
	var kinds: Dictionary = types if not types.is_empty() else DataFiles.load_json(TYPES_FILE)
	features = []
	for data in weather.get("features", []):
		var kind: String = String(data["type"])
		assert(KINDS.has(kind) and kinds.has(kind), "No weather kind '%s'" % kind)
		var type: Dictionary = kinds[kind]
		features.append(KINDS[kind].new().configure(data, type, _steering_wind(data, type), features.size()))
	_others = []
	_puffs = []
	_puff_centres = PackedVector3Array()
	_puff_drifts = PackedVector3Array()
	_puff_reach = PackedFloat64Array()
	_puff_sight = PackedFloat64Array()
	for feature in features:
		if feature.get_script() == CloudPuff:
			_puffs.append(feature)
			_puff_centres.append(feature.centre)
			_puff_drifts.append(feature.drift)
			var reach: float = (feature.half + Vector3.ONE * feature.edge).length()
			_puff_reach.append(reach * reach)
			var widest: float = maxf(feature.half.x, maxf(feature.half.y, feature.half.z))
			_puff_sight.append(widest * widest)
		else:
			_others.append(feature)


func is_calm() -> bool:
	return _altitudes.is_empty() and features.is_empty()


## The air's velocity at a point, in m/s: the wind, and any drafts and gusts.
func wind_at(position: Vector3, tick: int) -> Vector3:
	var air: Vector3 = layered_wind(position.y)
	for feature in _others:
		air += feature.air_at(position, tick, turbulence)
	var t: float = tick * SimConstants.DT
	for k in _puffs.size():
		if (position - _puff_centres[k] - _puff_drifts[k] * t).length_squared() < _puff_reach[k]:
			air += _puffs[k].air_at(position, tick, turbulence)
	return air


## The wind by altitude alone, without the weather, m/s.
func layered_wind(altitude: float) -> Vector3:
	var count: int = _altitudes.size()
	if count == 0:
		return Vector3.ZERO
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


## How rough the air is at a point: the gusts' RMS speed, m/s. 0 in smooth air.
func roughness_at(position: Vector3, tick: int) -> float:
	var sum: float = 0.0
	for feature in _others:
		var r: float = feature.roughness_at(position, tick)
		sum += r * r
	var t: float = tick * SimConstants.DT
	for k in _puffs.size():
		if (position - _puff_centres[k] - _puff_drifts[k] * t).length_squared() < _puff_reach[k]:
			var r: float = _puffs[k].roughness_at(position, tick)
			sum += r * r
	return sqrt(sum)


## How far you can see from a point, m: the cloud's visibility inside cloud.
func visibility_at(position: Vector3, tick: int) -> float:
	var seen: float = clear_visibility
	for feature in _others:
		if feature.inside_cloud(position, tick):
			seen = minf(seen, feature.visibility)
	var t: float = tick * SimConstants.DT
	for k in _puffs.size():
		if (position - _puff_centres[k] - _puff_drifts[k] * t).length_squared() < _puff_sight[k] and _puffs[k].inside_cloud(position, tick):
			seen = minf(seen, _puffs[k].visibility)
	return seen


## How much of a sight line gets through the cloud and the smoke on it: 1 in
## clear air, falling as e^-depth through each (about 2% across one
## visibility's worth).
func sight(from: Vector3, to: Vector3, tick: int) -> float:
	return cloud_sight(from, to, tick) * smoke.through(from, to, tick)


## How much of a sight line gets through the cloud on it alone.
func cloud_sight(from: Vector3, to: Vector3, tick: int) -> float:
	var depth: float = 0.0
	for feature in _others:
		depth += feature.optical_depth(from, to, tick)
	if not _puffs.is_empty():
		var t: float = tick * SimConstants.DT
		var line: Vector3 = to - from
		var length_squared: float = maxf(line.length_squared(), 1e-9)
		for k in _puffs.size():
			# Only a puff the line comes within its widest half of.
			var c: Vector3 = _puff_centres[k] + _puff_drifts[k] * t
			var along: float = clampf((c - from).dot(line) / length_squared, 0.0, 1.0)
			if (from + line * along - c).length_squared() < _puff_sight[k]:
				depth += _puffs[k].optical_depth(from, to, tick)
	return exp(-depth)


## The wind that steers a feature: the wind a third of the way up a storm,
## or at a cloud bank's own height.
func _steering_wind(data: Dictionary, type: Dictionary) -> Vector3:
	if data.has("centre_m") and (data["centre_m"] as Array).size() == 3:
		return layered_wind(float(data["centre_m"][1]))
	var base: float = float(data.get("base_m", type.get("base_m", 0.0)))
	var top: float = float(data.get("top_m", type.get("top_m", base)))
	return layered_wind(base + (top - base) / 3.0)
