extends SceneTree
## How steadily two jets fly level under the test pilot, the time-to-kill
## engagement's set-up without the shooting: the light fighter at 650 km/h
## and 3,000 m, one 300 m in trail of the other. For 10 s after a 5 s settle,
## how much each nose wanders (the spread of its pitch and heading, mrad), the
## pitch rate, the G and the stick, and how the shooter's nose wanders against
## the line to the target. Gun hits from 300 m need the nose steady to about
## a milliradian.

const TestWorlds = preload("res://tests/test_worlds.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const KMH: float = 1.0 / 3.6
const SETTLE_TICKS: int = 600
const LOOK_TICKS: int = 1200


func _init() -> void:
	var target: RefCounted = JetFactory.create("light_fighter")
	var world: RefCounted = TestWorlds.open_air(target, 3000.0, 650.0 * KMH, false)
	target.core_spool = 1.0
	var shooter: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(shooter)
	shooter.place(target.position + Vector3(0.0, -3.0, 300.0), target.velocity, target.orientation)
	shooter.core_spool = 1.0
	shooter.measure(world)
	var target_pilot := TestPilot.new(target)
	target_pilot.level(3000.0, 650.0 * KMH)
	var shooter_pilot := TestPilot.new(shooter)
	shooter_pilot.level(shooter.position.y, 650.0 * KMH)
	var pitch: Array = [[], []]
	var heading: Array = [[], []]
	var rate: Array = [[], []]
	var g: Array = [[], []]
	var stick: Array = [[], []]
	var off_line: Array = []
	for tick in SETTLE_TICKS + LOOK_TICKS:
		var a: RefCounted = target_pilot.fly(target, world)
		var b: RefCounted = shooter_pilot.fly(shooter, world)
		var sticks: Array = [a.pitch, b.pitch]
		world.step([a, b])
		if tick % 60 == 0:
			var los: Vector3 = (target.position - shooter.position).normalized()
			var fwd: Vector3 = shooter.orientation * Vector3.FORWARD
			print("t %4.1f s  target %.2f m  shooter %.2f m  apart up %.3f m  shooter nose off the line %+.2f mrad  climb target %+.3f shooter %+.3f m/s  alpha target %.3f shooter %.3f deg" % [
				tick * SimConstants.DT, target.position.y, shooter.position.y, target.position.y - shooter.position.y,
				(asin(fwd.y) - asin(los.y)) * 1000.0, target.velocity.y, shooter.velocity.y, rad_to_deg(target.alpha), rad_to_deg(shooter.alpha)])
		if tick < SETTLE_TICKS:
			continue
		var k: int = 0
		for jet in [target, shooter]:
			var nose: Vector3 = jet.orientation * Vector3.FORWARD
			pitch[k].append(asin(nose.y))
			heading[k].append(atan2(nose.x, -nose.z))
			rate[k].append(rad_to_deg(jet.angular_velocity.x))
			g[k].append(jet.load_factor)
			stick[k].append(sticks[k])
			k += 1
		var to_target: Vector3 = (target.position - shooter.position).normalized()
		var nose: Vector3 = shooter.orientation * Vector3.FORWARD
		off_line.append(Vector2(asin(nose.y) - asin(to_target.y), atan2(nose.x, -nose.z) - atan2(to_target.x, -to_target.z)))
	var names: Array = ["target", "shooter"]
	for k in 2:
		print("%s: nose pitch spread %.2f mrad, heading spread %.2f mrad; pitch rate rms %.3f deg/s, worst %.3f; G %.3f to %.3f; stick %.4f to %.4f, rms change a tick %.5f" % [
			names[k], _spread(pitch[k]) * 1000.0, _spread(heading[k]) * 1000.0, _rms(rate[k]), _worst(rate[k]),
			_lowest(g[k]), _highest(g[k]), _lowest(stick[k]), _highest(stick[k]), _rms(_changes(stick[k]))])
	var ups: Array = []
	var sides: Array = []
	for v in off_line:
		ups.append(v.x)
		sides.append(v.y)
	print("shooter's nose against the line to the target: up and down spread %.2f mrad, side to side %.2f mrad" % [_spread(ups) * 1000.0, _spread(sides) * 1000.0])
	quit()


static func _mean(values: Array) -> float:
	var total: float = 0.0
	for v in values:
		total += v
	return total / maxf(values.size(), 1.0)


static func _spread(values: Array) -> float:
	var m: float = _mean(values)
	var total: float = 0.0
	for v in values:
		total += (v - m) * (v - m)
	return sqrt(total / maxf(values.size(), 1.0))


static func _rms(values: Array) -> float:
	var total: float = 0.0
	for v in values:
		total += v * v
	return sqrt(total / maxf(values.size(), 1.0))


static func _worst(values: Array) -> float:
	var w: float = 0.0
	for v in values:
		w = maxf(w, absf(v))
	return w


static func _lowest(values: Array) -> float:
	var w: float = INF
	for v in values:
		w = minf(w, v)
	return w


static func _highest(values: Array) -> float:
	var w: float = -INF
	for v in values:
		w = maxf(w, v)
	return w


static func _changes(values: Array) -> Array:
	var out: Array = []
	for i in range(1, values.size()):
		out.append(values[i] - values[i - 1])
	return out
