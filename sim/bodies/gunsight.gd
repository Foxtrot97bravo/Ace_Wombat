## The gyro gunsight. It ranges on the target and reads the real closing
## velocity: the target's velocity and acceleration against the jet's own.
## Then it flies a round through the same flight the rounds fly, and finds
## the gun line that puts a round fired now where the target will be when
## the round gets there. The pipper shows that line: put the pipper on the
## target and the rounds meet it.
##
## It knows the wind by altitude but not the gusts, as a real sight would.
extends RefCounted

const GunType = preload("res://sim/bodies/gun_type.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

## The gun's ranging: the nearest jet within this range and this angle of the
## nose is the sight's target.
const RANGE_M: float = 2000.0
const CONE_DEG: float = 20.0
const MAX_FLIGHT_S: float = 3.0
const ITERATIONS: int = 6
const WARM_ITERATIONS: int = 2
const SEA_LEVEL_DENSITY: float = 1.225


## The jet the gun ranges on: the nearest live one ahead, or -1. `among`, if
## given, holds the only jets it may range on (an AI pilot's: what its own
## senses found), keyed by slot.
static func target_for(world: RefCounted, shooter_index: int, among: Dictionary = {}) -> int:
	var shooter: RefCounted = world.jets[shooter_index]
	var nose: Vector3 = shooter.orientation * Vector3.FORWARD
	var best: int = -1
	var nearest: float = RANGE_M
	for j in world.jets.size():
		var jet: RefCounted = world.jets[j]
		if j == shooter_index or jet.crashed or (not among.is_empty() and not among.has(j)):
			continue
		var to: Vector3 = jet.position - shooter.position
		var d: float = to.length()
		if d < nearest and d > 1.0 and rad_to_deg(nose.angle_to(to)) <= CONE_DEG:
			nearest = d
			best = j
	return best


## The aim: {"aim": the world direction the gun line must point along, "time":
## the round's time of flight (s), "meets": where it meets the target,
## "pipper": the world direction to show the pipper in, "valid"}.
## `use_turn`: lead the target's acceleration as well as its velocity (a sight
## that leaves it out is a test control, never the game's).
## `warm`: the sight's last solution on the same target, a moment ago; the
## search starts from it, so a couple of rounds' flights find the answer.
static func solve(world: RefCounted, shooter: RefCounted, target: RefCounted, use_turn: bool = true, warm: Dictionary = {}) -> Dictionary:
	var type: RefCounted = world.gun_types[shooter.gun_type]
	var port: Vector3 = shooter.gun_ports[0] if not shooter.gun_ports.is_empty() else Vector3(0.0, 0.0, -shooter.chord)
	var muzzle: Vector3 = shooter.world_point(port)
	var carried: Vector3 = shooter.velocity + shooter.orientation * shooter.angular_velocity.cross(port - shooter.center_of_mass)
	var turn: Vector3 = target.acceleration if use_turn else Vector3(0.0, -SimConstants.GRAVITY, 0.0)
	var aim: Vector3 = (target.position - muzzle).normalized()
	var time: float = muzzle.distance_to(target.position) / type.muzzle_velocity
	var iterations: int = ITERATIONS
	if warm.has("aim") and warm.has("time"):
		aim = warm["aim"]
		time = warm["time"]
		iterations = WARM_ITERATIONS
	var meets: Vector3 = target.position
	var valid: bool = false
	for i in iterations:
		meets = target.position + target.velocity * time + turn * (0.5 * time * time)
		var flight: Array = _fly(world, type, muzzle, carried + aim * type.muzzle_velocity, meets)
		if flight.is_empty():
			valid = false
			break
		valid = true
		time = flight[0]
		var miss: Vector3 = meets - flight[1]
		aim = (aim * muzzle.distance_to(meets) + miss).normalized()
	# Put the target on the pipper and the gun line lies along the aim: the
	# pipper is the target's direction, turned as far as the aim is off the
	# gun line.
	var line: Vector3 = shooter.orientation * Vector3.FORWARD
	var to_target: Vector3 = (target.position - muzzle).normalized()
	var pipper: Vector3 = Quaternion(aim, line) * to_target if aim.cross(line).length() > 1e-9 else to_target
	return {"aim": aim, "time": time, "meets": meets, "pipper": pipper, "valid": valid}


## Flies a round from the muzzle until it crosses the plane through `toward`
## square to the line from the muzzle: [time (s), where]. Empty if it never
## gets there.
static func _fly(world: RefCounted, type: RefCounted, from: Vector3, velocity: Vector3, toward: Vector3) -> Array:
	var dt: float = SimConstants.DT
	var axis: Vector3 = (toward - from).normalized()
	var reach: float = (toward - from).dot(axis)
	var p: Vector3 = from
	var v: Vector3 = velocity
	var t: float = 0.0
	var gone: float = 0.0
	while t < MAX_FLIGHT_S:
		var next: Array = GunType.flight_step(p, v, world.wind.layered_wind(p.y),
			Atmosphere.density(p.y) / SEA_LEVEL_DENSITY, type.drag_per_m, dt)
		var after: float = (next[0] - from).dot(axis)
		if after >= reach:
			var f: float = (reach - gone) / maxf(after - gone, 1e-9)
			return [t + f * dt, p.lerp(next[0], f)]
		p = next[0]
		v = next[1]
		gone = after
		t += dt
	return []
