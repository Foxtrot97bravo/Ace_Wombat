## PLACEHOLDER JET: Stages 0 and 1 only.
## A deliberately simple body so the foundation (fixed tick, tick history,
## replay, rewind, the headless runner, terrain and swept collision) can be
## proven before the flight solver exists. Stage 2 replaces it with the real
## flight solver. Nothing in this file counts toward any flight gate.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

const STATE_SIZE: int = 15

## How close the jet's centre can come to the ground before it hits.
const TERRAIN_CLEARANCE: float = 1.5

var position: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
var orientation: Quaternion = Quaternion.IDENTITY
## Body-axis rates in rad/s. Godot axes: x = pitch, y = yaw, z = roll.
var angular_velocity: Vector3 = Vector3.ZERO
var engine_spool: float = 0.0
var crashed: bool = false

var mass: float = 12000.0
var max_thrust: float = 120000.0
var drag_constant: float = 1.3
var max_pitch_rate: float = 1.2
var max_yaw_rate: float = 0.3
var max_roll_rate: float = 3.5
var rate_response: float = 8.0
var spool_rate: float = 0.5
var path_alignment: float = 1.5


func configure(data: Dictionary) -> void:
	mass = float(data.get("mass_kg", mass))
	max_thrust = float(data.get("max_thrust_n", max_thrust))
	drag_constant = float(data.get("drag_constant", drag_constant))
	max_pitch_rate = float(data.get("max_pitch_rate", max_pitch_rate))
	max_yaw_rate = float(data.get("max_yaw_rate", max_yaw_rate))
	max_roll_rate = float(data.get("max_roll_rate", max_roll_rate))
	rate_response = float(data.get("rate_response", rate_response))
	spool_rate = float(data.get("spool_rate", spool_rate))
	path_alignment = float(data.get("path_alignment", path_alignment))


func place(start_position: Vector3, start_velocity: Vector3, start_orientation: Quaternion) -> void:
	position = start_position
	velocity = start_velocity
	orientation = start_orientation.normalized()
	angular_velocity = Vector3.ZERO
	engine_spool = 0.8
	crashed = false


## The jet hit the ground: it stops where it hit.
func crash(at: Vector3) -> void:
	position = at
	velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	crashed = true


func step(inputs: PackedFloat32Array, offset: int, dt: float) -> void:
	var pitch_cmd: float = inputs[offset]
	var roll_cmd: float = inputs[offset + 1]
	var yaw_cmd: float = inputs[offset + 2]
	var throttle_cmd: float = inputs[offset + 3]

	engine_spool = move_toward(engine_spool, throttle_cmd, spool_rate * dt)

	var target_rates := Vector3(pitch_cmd * max_pitch_rate, -yaw_cmd * max_yaw_rate, -roll_cmd * max_roll_rate)
	var blend: float = minf(rate_response * dt, 1.0)
	angular_velocity += (target_rates - angular_velocity) * blend

	var spin: Vector3 = angular_velocity * dt
	var angle: float = spin.length()
	if angle > 0.0:
		orientation = (orientation * Quaternion(spin / angle, angle)).normalized()

	var forward: Vector3 = orientation * Vector3.FORWARD
	var speed: float = velocity.length()

	var force: Vector3 = forward * (max_thrust * engine_spool)
	if speed > 0.0:
		force -= velocity * (drag_constant * speed)
	force += Vector3.DOWN * (mass * SimConstants.GRAVITY)
	velocity += force / mass * dt

	# Placeholder lift: swing the flight path toward the nose, keeping speed.
	var new_speed: float = velocity.length()
	if new_speed > 1.0:
		var direction: Vector3 = velocity / new_speed
		if direction.dot(forward) > -0.95:
			var aligned: Vector3 = direction.slerp(forward, minf(path_alignment * dt, 1.0))
			velocity = aligned.normalized() * new_speed

	position += velocity * dt


func write_state(out: PackedFloat64Array) -> void:
	out.append(position.x)
	out.append(position.y)
	out.append(position.z)
	out.append(velocity.x)
	out.append(velocity.y)
	out.append(velocity.z)
	out.append(orientation.x)
	out.append(orientation.y)
	out.append(orientation.z)
	out.append(orientation.w)
	out.append(angular_velocity.x)
	out.append(angular_velocity.y)
	out.append(angular_velocity.z)
	out.append(engine_spool)
	out.append(1.0 if crashed else 0.0)


func read_state(src: PackedFloat64Array, offset: int) -> int:
	position = Vector3(src[offset], src[offset + 1], src[offset + 2])
	velocity = Vector3(src[offset + 3], src[offset + 4], src[offset + 5])
	orientation = Quaternion(src[offset + 6], src[offset + 7], src[offset + 8], src[offset + 9])
	angular_velocity = Vector3(src[offset + 10], src[offset + 11], src[offset + 12])
	engine_spool = src[offset + 13]
	crashed = src[offset + 14] != 0.0
	return offset + STATE_SIZE
