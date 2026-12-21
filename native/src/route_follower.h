// A road driver's controls for a tick (sim/pilots/road_driver.gd's control),
// in native code: the same steps in the same order and number types, so it
// gives GDScript's answers to the bit. road_driver.gd hands it the route and
// what its driver reads of its own vehicle and the one in front each tick,
// and takes back where it is along the route and the controls it sets.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>

#include <cstdint>

namespace godot {

class RouteFollower : public RefCounted {
	GDCLASS(RouteFollower, RefCounted)

	double bend_grip_share = 0.35;
	double bend_look_m = 60.0;
	double throttle_gain = 0.25;
	double trim_rate = 0.08;
	double brake_gain = 0.3;
	double brake_over = 0.8;
	double closing_gain = 0.25;
	double stop_grip_share = 0.25;
	double catch_up_share = 0.15;
	double turn_about_speed = 4.0;
	double dt = 1.0 / 120.0;

protected:
	static void _bind_methods();

public:
	// road_driver.gd's numbers: [BEND_GRIP_SHARE, BEND_LOOK_M, THROTTLE_GAIN,
	// TRIM_RATE, BRAKE_GAIN, BRAKE_OVER, CLOSING_GAIN, STOP_GRIP_SHARE,
	// CATCH_UP_SHARE, TURN_ABOUT_SPEED, the tick's length].
	void setup(const PackedFloat64Array &p_numbers);
	// route, alongs, turns: the driver's route, each point's distance along
	// it and how sharply it turns there, as many of each (at least two). Then
	// the driver's along, segment, trim, speed, aim_seconds, aim_nearest,
	// aim_farthest, gap, stop_at and lane; its vehicle's ground_x, ground_z,
	// speed, heading and half_z, its grip (on the road, or on open ground off
	// it, times gravity), tracked, pivot_rate, wheelbase and steer_max; and
	// the vehicle in front, if any: its driver's along, its half_z and speed.
	// Returns [along, segment, trim, throttle, brake, steer].
	// road_driver.gd's nearest_along: where along the route (with at least
	// two points) the point (x, z) lies, projected on its nearest segment, the
	// first of any that tie, as its grid finds it. along: the driver's now,
	// kept if no segment is nearer than infinity. Returns [along, segment],
	// segment as it was if none was.
	PackedFloat64Array nearest(const PackedVector2Array &p_route, const PackedFloat64Array &p_alongs, double p_x,
			double p_z, double p_along, int64_t p_segment) const;
	PackedFloat64Array control(const PackedVector2Array &p_route, const PackedFloat64Array &p_alongs,
			const PackedFloat64Array &p_turns, double p_along, int64_t p_segment, double p_trim, double p_speed,
			double p_aim_seconds, double p_aim_nearest, double p_aim_farthest, double p_gap, double p_stop_at,
			double p_lane, double p_ground_x, double p_ground_z, double p_v, double p_heading, double p_half_z,
			double p_grip, bool p_tracked, double p_pivot_rate, double p_wheelbase, double p_steer_max,
			bool p_has_leader, double p_leader_along, double p_leader_half_z, double p_leader_speed) const;
};

} // namespace godot
