extends SceneTree
const JetFactory = preload("res://sim/jet_factory.gd")
func _init() -> void:
	var jet: RefCounted = JetFactory.create("light_fighter")
	print("I_xx(z) %.0f  I_yy %.0f  S %.1f  b %.1f  yaw_per_rudder %.4f  rudder_max %.3f  rudder_q %.0f  roll_per_ail %.3f  ail_max %.3f  ail_q %.0f  roll_damp %.3f  fbw_roll %.2f" % [jet.inertia.z.z, jet.inertia.y.y, jet.wing_area, jet.span, jet.yaw_per_rudder, jet.rudder_max, jet.rudder_force_limit_q, jet.roll_per_aileron, jet.aileron_max, jet.aileron_force_limit_q, jet.roll_damping, jet.fbw_roll_rate_max])
	for v in [100.0, 120.0, 150.0, 200.0, 250.0, 300.0]:
		var q: float = 0.5 * 1.19 * v * v
		var reach: float = jet.aileron_max if q <= jet.aileron_force_limit_q else jet.aileron_max * jet.aileron_force_limit_q / q
		var rate: float = minf(jet.fbw_roll_rate_max, reach * jet.roll_per_aileron * 2.0 * v / (-jet.roll_damping * jet.span))
		var rr: float = jet.rudder_max if q <= jet.rudder_force_limit_q else jet.rudder_max * jet.rudder_force_limit_q / q
		var build: float = 0.5 * q * jet.wing_area * jet.span * jet.yaw_per_rudder * rr / jet.inertia.y.y
		var ail_acc: float = q * jet.wing_area * jet.span * jet.roll_per_aileron * reach / jet.inertia.z.z
		print("v %3.0f q %6.0f  rate %4.0f deg/s  build %.3f  -> accel at a=5: %.1f  a=10: %.1f  a=25: %.2f   aileron accel %.1f" % [v, q, rad_to_deg(rate), build, build / tan(deg_to_rad(5.0)), build / tan(deg_to_rad(10.0)), build / tan(deg_to_rad(25.0)), ail_acc])
	quit()
