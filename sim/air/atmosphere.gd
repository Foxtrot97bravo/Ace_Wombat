## The International Standard Atmosphere: temperature, pressure, density and
## the speed of sound by altitude. It matches the U.S. Standard Atmosphere,
## 1976, which is the same model below 32 km.
##
## Thick air low gives more drag and snappier turns; thin air high trades turn
## authority for speed. Every force that depends on the air reads it here.
##
## Altitudes are geometric metres above sea level. The standard's layers are
## defined in geopotential metres, so each call converts first.
extends RefCounted

const EARTH_RADIUS: float = 6356766.0  # m, the standard's effective radius
const G0: float = 9.80665  # m/s²
const GAS_CONSTANT: float = 287.0530720470647  # J/(kg·K): 8.31432 / 0.0289644
const HEAT_RATIO: float = 1.4

# Layers: base geopotential altitude (m), base temperature (K), lapse rate (K/m)
# and base pressure (Pa). Each base pressure follows from the layer below.
const LAYER_BASE: Array[float] = [0.0, 11000.0, 20000.0, 32000.0]
const LAYER_TEMPERATURE: Array[float] = [288.15, 216.65, 216.65, 228.65]
const LAYER_LAPSE: Array[float] = [-0.0065, 0.0, 0.001, 0.0028]
const LAYER_PRESSURE: Array[float] = [101325.0, 22632.063973462933, 5474.888669677781, 868.0186847552296]


## Geopotential altitude for a geometric altitude.
static func geopotential(altitude: float) -> float:
	return EARTH_RADIUS * altitude / (EARTH_RADIUS + altitude)


static func _layer(geo: float) -> int:
	if geo < LAYER_BASE[1]:
		return 0
	if geo < LAYER_BASE[2]:
		return 1
	if geo < LAYER_BASE[3]:
		return 2
	return 3


## Air temperature in kelvin.
static func temperature(altitude: float) -> float:
	var geo: float = geopotential(altitude)
	var i: int = _layer(geo)
	return LAYER_TEMPERATURE[i] + LAYER_LAPSE[i] * (geo - LAYER_BASE[i])


## Air pressure in pascals.
static func pressure(altitude: float) -> float:
	var geo: float = geopotential(altitude)
	var i: int = _layer(geo)
	var base_temperature: float = LAYER_TEMPERATURE[i]
	var lapse: float = LAYER_LAPSE[i]
	var rise: float = geo - LAYER_BASE[i]
	if lapse == 0.0:
		return LAYER_PRESSURE[i] * exp(-G0 * rise / (GAS_CONSTANT * base_temperature))
	var t: float = base_temperature + lapse * rise
	return LAYER_PRESSURE[i] * pow(t / base_temperature, -G0 / (GAS_CONSTANT * lapse))


## Air density in kg/m³.
static func density(altitude: float) -> float:
	return pressure(altitude) / (GAS_CONSTANT * temperature(altitude))


## The speed of sound in m/s.
static func speed_of_sound(altitude: float) -> float:
	return sqrt(HEAT_RATIO * GAS_CONSTANT * temperature(altitude))


## Density (kg/m³) and the speed of sound (m/s) together, for bodies that need
## both every tick: the same numbers as density() and speed_of_sound().
static func air(altitude: float) -> Vector2:
	var geo: float = EARTH_RADIUS * altitude / (EARTH_RADIUS + altitude)
	var i: int = _layer(geo)
	var base_temperature: float = LAYER_TEMPERATURE[i]
	var lapse: float = LAYER_LAPSE[i]
	var rise: float = geo - LAYER_BASE[i]
	var t: float = base_temperature + lapse * rise
	var p: float
	if lapse == 0.0:
		p = LAYER_PRESSURE[i] * exp(-G0 * rise / (GAS_CONSTANT * base_temperature))
	else:
		p = LAYER_PRESSURE[i] * pow(t / base_temperature, -G0 / (GAS_CONSTANT * lapse))
	return Vector2(p / (GAS_CONSTANT * t), sqrt(HEAT_RATIO * GAS_CONSTANT * t))
