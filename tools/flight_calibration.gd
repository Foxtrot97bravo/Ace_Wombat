## Steady-state flight numbers for an airframe, worked out from its curves.
## A tuning aid only: the gates fly the real sim with a scripted test pilot.
## Run: godot --headless --path . --script res://tools/flight_calibration.gd -- light_fighter
extends SceneTree

const JetFactory = preload("res://sim/jet_factory.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const G: float = 9.80665

var jet: RefCounted


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var ids: Array = ["light_fighter", "heavy_interceptor"] if args.is_empty() else Array(args)
	for id in ids:
		jet = JetFactory.create(id)
		_report(id)
		if id == "light_fighter":
			jet.load_store(0, "heavy_bomb")
			jet.load_store(1, "heavy_bomb")
			print("  with two heavy bombs: top speed SL %d km/h, 6000 m %d km/h; roll %s" % [
				roundi(_top_speed(0.0) * 3.6), roundi(_top_speed(6000.0) * 3.6), _roll_summary(650.0)])
			jet.load_store(0, "")
			jet.load_store(1, "")
	quit(0)


func _report(id: String) -> void:
	print("== %s: mass %d kg, wing loading %d kg/m2" % [id, jet.mass, jet.mass / jet.wing_area])
	var peak: Array = _lift_peak()
	print("  lift peak: CL %.2f at %.1f deg; 1 G stall speed SL %d km/h" % [peak[1], peak[0], roundi(sqrt(2.0 * jet.mass * G / (1.225 * jet.wing_area * peak[1])) * 3.6)])
	var corner: Array = _corner(0.0)
	print("  corner speed SL %d km/h at %.1f G, %.1f deg/s" % [roundi(corner[0] * 3.6), corner[1], corner[2]])
	for kmh in [400.0, 500.0, 600.0, 650.0, 700.0, 800.0, 1000.0]:
		var v: float = kmh / 3.6
		var s: Array = _sustained(v, 0.0)
		var mg: Array = _max_g(v, 0.0)
		print("  %4d km/h SL: sustained %.2f G %.1f deg/s (360 in %.1f s); max %.2f G at %.1f deg, bleed %.0f km/h/s; alpha at 5 G %.1f deg" % [
			kmh, s[0], s[1], 360.0 / maxf(s[1], 0.001), mg[0], mg[1], mg[2], _alpha_for(5.0, v, 0.0)])
	for alt in [3000.0, 6000.0]:
		var line: String = "  sustained at %d m:" % alt
		for kmh in [400.0, 500.0, 600.0, 700.0]:
			line += " %d km/h %.1f deg/s;" % [kmh, _sustained(kmh / 3.6, alt)[1]]
		print(line)
	print("  regain 350 to 650 km/h SL full AB: %.1f s" % _regain(350.0 / 3.6, 650.0 / 3.6, 0.0))
	print("  top speed: SL %d km/h, 6000 m %d km/h, 11000 m %d km/h (Mach %.2f)" % [
		roundi(_top_speed(0.0) * 3.6), roundi(_top_speed(6000.0) * 3.6), roundi(_top_speed(11000.0) * 3.6),
		_top_speed(11000.0) / Atmosphere.speed_of_sound(11000.0)])
	var acc: String = "  acceleration (km/h per s):"
	for alt in [0.0, 6000.0, 11000.0]:
		for kmh in [1200.0, 1400.0, 1600.0]:
			acc += " %dm@%d %.1f;" % [alt, kmh, _accel(kmh / 3.6, alt) * 3.6]
	print(acc)
	print("  roll at 650 km/h SL: %s" % _roll_summary(650.0))
	print("  dive: %s" % _dive_estimate())


func _lift_peak() -> Array:
	var best: Array = [0.0, 0.0]
	for i in 400:
		var a: float = i * 0.1
		var c: float = jet.lift.at(a)
		if c > best[1]:
			best = [a, c]
	return best


func _cd(a_deg: float, m: float) -> float:
	return jet.drag_zero_lift.at(m) + jet.drag_alpha.at(a_deg) * jet.drag_alpha_mach.at(m)


func _stores_drag(q: float, m: float) -> float:
	var d: float = 0.0
	for i in jet.loads.size():
		if jet.loads[i] >= 0:
			var s: Dictionary = jet.store_types[jet._store_names[jet.loads[i]]]
			d += q * s.drag_area * s.drag_mach.at(m)
	return d


## Angle of attack (deg) for n G at speed v, altitude h, full afterburner.
func _alpha_for(n: float, v: float, h: float) -> float:
	var rho: float = Atmosphere.density(h)
	var m: float = v / Atmosphere.speed_of_sound(h)
	var q: float = 0.5 * rho * v * v
	var t: float = jet.thrust_at(h, m, 1.0, 1.0)
	var peak: float = _lift_peak()[0]
	var lo: float = -5.0
	var hi: float = peak
	for k in 60:
		var a: float = 0.5 * (lo + hi)
		var lift_n: float = q * jet.wing_area * jet.lift.at(a) * jet.lift_mach.at(m) + t * sin(deg_to_rad(a))
		if lift_n < n * jet.mass * G:
			lo = a
		else:
			hi = a
	return 0.5 * (lo + hi)


## [G, deg/s] of the best sustained level turn at full afterburner.
func _sustained(v: float, h: float) -> Array:
	var rho: float = Atmosphere.density(h)
	var m: float = v / Atmosphere.speed_of_sound(h)
	var q: float = 0.5 * rho * v * v
	var t: float = jet.thrust_at(h, m, 1.0, 1.0)
	var lo: float = 1.0
	var hi: float = 15.0
	for k in 50:
		var n: float = 0.5 * (lo + hi)
		var a: float = _alpha_for(n, v, h)
		var reachable: bool = q * jet.wing_area * jet.lift.at(a) * jet.lift_mach.at(m) + t * sin(deg_to_rad(a)) >= n * jet.mass * G * 0.999
		var drag: float = q * jet.wing_area * _cd(a, m) + _stores_drag(q, m)
		if reachable and t * cos(deg_to_rad(a)) >= drag:
			lo = n
		else:
			hi = n
	return [lo, rad_to_deg(G * sqrt(maxf(lo * lo - 1.0, 0.0)) / v)]


## [G, alpha deg, bleed km/h/s] for the hardest pull the elevator can hold,
## capped at the lift peak.
func _max_g(v: float, h: float) -> Array:
	var rho: float = Atmosphere.density(h)
	var m: float = v / Atmosphere.speed_of_sound(h)
	var q: float = 0.5 * rho * v * v
	var t: float = jet.thrust_at(h, m, 1.0, 1.0)
	var reach: float = jet.elevator_max if q <= jet.elevator_force_limit_q else jet.elevator_max * jet.elevator_force_limit_q / q
	var peak: float = _lift_peak()[0]
	var a: float = peak
	var n: float = 1.0
	for iteration in 30:
		var rate: float = G * (n - 1.0 / maxf(n, 1.0)) / v
		var damping: float = jet.pitch_damping * rate * jet.chord / (2.0 * v)
		# Trim: static + damping + elevator = 0, searched on the static curve.
		var trim_a: float = peak
		for k in 400:
			var aa: float = k * 0.1
			if jet.pitch_static.at(aa) * jet.pitch_static_mach.at(m) + damping + jet.pitch_per_elevator * reach < 0.0:
				trim_a = aa
				break
		a = minf(trim_a, peak)
		n = (q * jet.wing_area * jet.lift.at(a) * jet.lift_mach.at(m) + t * sin(deg_to_rad(a))) / (jet.mass * G)
	var drag: float = q * jet.wing_area * _cd(a, m) + _stores_drag(q, m)
	return [n, a, (drag - t * cos(deg_to_rad(a))) / jet.mass * 3.6]


## [speed m/s, G, deg/s] where the instantaneous turn rate peaks.
func _corner(h: float) -> Array:
	var best: Array = [0.0, 0.0, 0.0]
	for kmh in range(300, 1200, 10):
		var v: float = kmh / 3.6
		var n: float = _max_g(v, h)[0]
		var rate: float = rad_to_deg(G * sqrt(maxf(n * n - 1.0, 0.0)) / v)
		if rate > best[2]:
			best = [v, n, rate]
	return best


func _accel(v: float, h: float) -> float:
	var rho: float = Atmosphere.density(h)
	var m: float = v / Atmosphere.speed_of_sound(h)
	var q: float = 0.5 * rho * v * v
	var a: float = _alpha_for(1.0, v, h)
	var drag: float = q * jet.wing_area * _cd(a, m) + _stores_drag(q, m)
	return (jet.thrust_at(h, m, 1.0, 1.0) * cos(deg_to_rad(a)) - drag) / jet.mass


func _regain(v0: float, v1: float, h: float) -> float:
	var v: float = v0
	var t: float = 0.0
	var dt: float = 0.01
	while v < v1 and t < 120.0:
		v += _accel(v, h) * dt
		t += dt
	return t


func _top_speed(h: float) -> float:
	var v: float = 3000.0 / 3.6
	while v > 50.0 and _accel(v, h) < 0.0:
		v -= 1.0
	return v


func _roll_summary(kmh: float) -> String:
	var v: float = kmh / 3.6
	var q: float = 0.5 * 1.225 * v * v
	var reach: float = jet.aileron_max if q <= jet.aileron_force_limit_q else jet.aileron_max * jet.aileron_force_limit_q / q
	var p_ss: float = -jet.roll_per_aileron * reach / jet.roll_damping * 2.0 * v / jet.span
	var damping: float = -jet.roll_damping * q * jet.wing_area * jet.span * jet.span / (2.0 * v)
	var tau: float = jet.inertia.z.z / damping
	var ramp: float = reach / jet.aileron_rate
	var first_second: float = p_ss * (1.0 - ramp / 2.0 - tau * (1.0 - exp(-(1.0 - ramp) / tau)))
	return "steady %d deg/s, time constant %.3f s, first-second average %d deg/s, release overshoot about %.0f deg" % [
		roundi(rad_to_deg(p_ss)), tau, roundi(rad_to_deg(first_second)), rad_to_deg(p_ss * (tau + ramp / 2.0))]


func _dive_estimate() -> String:
	# 45 degree dive from 500 km/h with the throttle that holds 500 km/h level.
	var v: float = 500.0 / 3.6
	var h: float = 3000.0
	var m0: float = v / Atmosphere.speed_of_sound(h)
	var q0: float = 0.5 * Atmosphere.density(h) * v * v
	var drag0: float = q0 * jet.wing_area * _cd(_alpha_for(1.0, v, h), m0)
	var thrust_hold: float = drag0
	var dt: float = 0.01
	var lost: float = 0.0
	while lost < 1000.0:
		var m: float = v / Atmosphere.speed_of_sound(h)
		var q: float = 0.5 * Atmosphere.density(h) * v * v
		var a: float = _alpha_for(cos(PI / 4.0), v, h)
		var drag: float = q * jet.wing_area * _cd(a, m)
		v += ((thrust_hold - drag) / jet.mass + G * sin(PI / 4.0)) * dt
		var dh: float = v * sin(PI / 4.0) * dt
		h -= dh
		lost += dh
	return "45 deg dive from 500 km/h at 3000 m, cruise throttle: +%d km/h per 1000 m" % roundi(v * 3.6 - 500.0)
