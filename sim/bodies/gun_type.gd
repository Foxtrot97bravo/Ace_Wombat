## A gun's profile from the gun data: how fast it fires, how fast its rounds
## leave, how they slow, what they do, how they spread. Also the round's
## flight, shared by the rounds in the world and the gunsight that predicts
## them, so the sight and the rounds can never disagree.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

var id: String = ""
var display_name: String = ""
var rate: float = 100.0  # rounds per second
var muzzle_velocity: float = 1000.0  # m/s
var drag_per_m: float = 0.0005
var damage: float = 1.0
var dispersion: float = 0.0015  # rad, one standard deviation
var barrels: int = 1
var lifetime_ticks: int = 480


func configure(type_id: String, data: Dictionary) -> RefCounted:
	id = type_id
	display_name = String(data.get("name", type_id))
	rate = float(data["rounds_per_s"])
	muzzle_velocity = float(data["muzzle_velocity_m_s"])
	drag_per_m = float(data["drag_per_m"])
	damage = float(data["damage"])
	dispersion = float(data["dispersion_mrad"]) / 1000.0
	barrels = int(data.get("barrels", 1))
	lifetime_ticks = roundi(float(data["self_destruct_s"]) / SimConstants.DT)
	return self


## One tick of a round's flight: gravity, and drag against the air it's
## moving through (`air_ratio`: the air's density over sea level's). Midpoint
## integration. Returns [position, velocity].
static func flight_step(p: Vector3, v: Vector3, wind: Vector3, air_ratio: float, drag: float, dt: float) -> Array:
	var k: float = drag * air_ratio
	var air: Vector3 = v - wind
	var a1: Vector3 = Vector3(0.0, -SimConstants.GRAVITY, 0.0) - air * (k * air.length())
	var v_mid: Vector3 = v + a1 * (0.5 * dt)
	var air_mid: Vector3 = v_mid - wind
	var a2: Vector3 = Vector3(0.0, -SimConstants.GRAVITY, 0.0) - air_mid * (k * air_mid.length())
	return [p + v_mid * dt, v + a2 * dt]


## A round's spread off the gun line, radians right and up: a Gaussian spread,
## drawn from the round's id alone so a replay spreads every round the same.
static func spread(round_id: int, sigma: float) -> Vector2:
	var x: int = (round_id * 2654435761) & 0xFFFFFFFF
	x = _mix(x)
	var u1: float = (float(x & 0xFFFFFF) + 0.5) / 16777216.0
	x = _mix(x)
	var u2: float = float(x & 0xFFFFFF) / 16777216.0
	var r: float = sigma * sqrt(-2.0 * log(u1))
	return Vector2(r * cos(TAU * u2), r * sin(TAU * u2))


## xorshift32: 32-bit mixing with no multiplication, so it can't overflow.
static func _mix(x: int) -> int:
	x = (x ^ (x << 13)) & 0xFFFFFFFF
	x = x ^ (x >> 17)
	x = (x ^ (x << 5)) & 0xFFFFFFFF
	return x
