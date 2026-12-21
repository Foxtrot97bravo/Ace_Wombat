// A road driver's controls, ported line for line from
// sim/pilots/road_driver.gd's control, _project, bend, point_at, heading_at,
// length, _find and _steer_for. GDScript works its floats in 64 bits and a
// Vector2's parts in 32, so this does too, in the same order: a Vector2
// times a float takes the float in 32 bits, as Godot's does. min, max and
// clamp pick as Godot's do, and the engine's own sin, cos, atan, atan2 and
// wrapf are used, so every platform gives the same answers. Keep them in
// step: a change to one is a change to both, and the native drivers test
// checks they agree to the bit.
#include "route_follower.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/math.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/vector2.hpp>

#include <cmath>

using namespace godot;

namespace {

inline double gd_minf(double a, double b) {
	return a < b ? a : b;
}

inline double gd_maxf(double a, double b) {
	return a > b ? a : b;
}

inline double gd_clampf(double v, double lo, double hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

inline int64_t gd_mini(int64_t a, int64_t b) {
	return a < b ? a : b;
}

inline int64_t gd_maxi(int64_t a, int64_t b) {
	return a > b ? a : b;
}

// A route as road_driver.gd keeps it: its points, each one's distance along
// it, and how sharply it turns at each.
struct Route {
	const Vector2 *at = nullptr;
	const double *along = nullptr;
	const double *turns = nullptr;
	int64_t size = 0;
	int64_t alongs = 0;

	double length() const {
		return alongs > 0 ? along[alongs - 1] : 0.0;
	}

	// _find: the segment a distance along the route lies on.
	int64_t find(double distance) const {
		int64_t lo = 0;
		int64_t hi = alongs - 2;
		while (lo < hi) {
			const int64_t mid = (lo + hi + 1) >> 1;
			if (along[mid] <= distance) {
				lo = mid;
			} else {
				hi = mid - 1;
			}
		}
		return lo;
	}

	Vector2 point_at(double distance) const {
		if (distance <= 0.0) {
			return at[0];
		}
		if (distance >= length()) {
			return at[size - 1];
		}
		const int64_t i = find(distance);
		const double span = along[i + 1] - along[i];
		return at[i].lerp(at[i + 1], (real_t)((distance - along[i]) / gd_maxf(span, 1e-9)));
	}

	double heading_at(double distance) const {
		const int64_t i = find(gd_clampf(distance, 0.0, length() - 1e-6));
		const Vector2 d = at[i + 1] - at[i];
		return UtilityFunctions::atan2((double)d.x, (double)-d.y);
	}

	double bend(double from, double to) const {
		double tightest = 0.0;
		int64_t i = gd_maxi(find(gd_clampf(from, 0.0, length() - 1e-6)), 1);
		while (i < size - 1 && along[i] <= to) {
			tightest = gd_maxf(tightest, turns[i]);
			i += 1;
		}
		return tightest;
	}

	// _project: the distance along the route of the point on it nearest p,
	// searching the segments from first to last; segment becomes the one it
	// lies on.
	double project(const Vector2 &p, int64_t first, int64_t last, double along_now, int64_t &segment) const {
		double best = INFINITY;
		double best_along = along_now;
		const int64_t end = gd_mini(last, size - 1);
		for (int64_t i = first; i < end; i++) {
			const Vector2 a = at[i];
			const Vector2 ab = at[i + 1] - a;
			const double t = gd_clampf((double)(p - a).dot(ab) / gd_maxf((double)ab.length_squared(), 1e-9), 0.0, 1.0);
			const double d = (a + ab * (real_t)t).distance_squared_to(p);
			if (d < best) {
				best = d;
				best_along = along[i] + (double)ab.length() * t;
				segment = i;
			}
		}
		return best_along;
	}
};

} // namespace

void RouteFollower::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "numbers"), &RouteFollower::setup);
	ClassDB::bind_method(D_METHOD("nearest", "route", "alongs", "x", "z", "along", "segment"), &RouteFollower::nearest);
	ClassDB::bind_method(D_METHOD("control", "route", "alongs", "turns", "along", "segment", "trim", "speed",
								 "aim_seconds", "aim_nearest", "aim_farthest", "gap", "stop_at", "lane", "ground_x",
								 "ground_z", "v", "heading", "half_z", "grip", "tracked", "pivot_rate", "wheelbase",
								 "steer_max", "has_leader", "leader_along", "leader_half_z", "leader_speed"),
			&RouteFollower::control);
}

void RouteFollower::setup(const PackedFloat64Array &p_numbers) {
	bend_grip_share = p_numbers[0];
	bend_look_m = p_numbers[1];
	throttle_gain = p_numbers[2];
	trim_rate = p_numbers[3];
	brake_gain = p_numbers[4];
	brake_over = p_numbers[5];
	closing_gain = p_numbers[6];
	stop_grip_share = p_numbers[7];
	catch_up_share = p_numbers[8];
	turn_about_speed = p_numbers[9];
	dt = p_numbers[10];
}

PackedFloat64Array RouteFollower::nearest(const PackedVector2Array &p_route, const PackedFloat64Array &p_alongs,
		double p_x, double p_z, double p_along, int64_t p_segment) const {
	Route route;
	route.at = p_route.ptr();
	route.along = p_alongs.ptr();
	route.size = p_route.size();
	route.alongs = p_alongs.size();
	// The grid's answer is projecting on every segment's, the first of any
	// that tie (the nearest-along test checks it): so every segment, in order.
	int64_t segment = p_segment;
	const double along = route.project(Vector2((real_t)p_x, (real_t)p_z), 0, route.size - 1, p_along, segment);
	PackedFloat64Array out;
	out.resize(2);
	out.set(0, along);
	out.set(1, (double)segment);
	return out;
}

PackedFloat64Array RouteFollower::control(const PackedVector2Array &p_route, const PackedFloat64Array &p_alongs,
		const PackedFloat64Array &p_turns, double p_along, int64_t p_segment, double p_trim, double p_speed,
		double p_aim_seconds, double p_aim_nearest, double p_aim_farthest, double p_gap, double p_stop_at,
		double p_lane, double p_ground_x, double p_ground_z, double p_v, double p_heading, double p_half_z,
		double p_grip, bool p_tracked, double p_pivot_rate, double p_wheelbase, double p_steer_max,
		bool p_has_leader, double p_leader_along, double p_leader_half_z, double p_leader_speed) const {
	Route route;
	route.at = p_route.ptr();
	route.along = p_alongs.ptr();
	route.turns = p_turns.ptr();
	route.size = p_route.size();
	route.alongs = p_alongs.size();
	const Vector2 here((real_t)p_ground_x, (real_t)p_ground_z);
	int64_t segment = p_segment;
	const double along = route.project(here, gd_maxi(segment - 2, 0), gd_mini(segment + 4, route.size - 1), p_along,
			segment);
	const double v = p_v;
	const double grip = p_grip;
	// The speed it wants: its own, slowed for the bends it can see coming and
	// to keep its gap.
	const double stopping = v * v / (2.0 * gd_maxf(grip * 0.5, 0.5));
	const double curve = route.bend(along, along + gd_maxf(bend_look_m, stopping + bend_look_m * 0.5));
	double wanted = p_speed;
	if (p_has_leader) {
		const double room = p_leader_along - along - (p_leader_half_z + p_half_z) - p_gap;
		wanted = gd_minf(p_speed * (1.0 + catch_up_share), gd_maxf(p_leader_speed + closing_gain * room, 0.0));
		// Closed up behind a vehicle that has stopped: it stops too.
		if (room <= 0.5 && p_leader_speed < 0.5) {
			wanted = 0.0;
		}
	}
	if (curve > 0.0) {
		wanted = gd_minf(wanted, std::sqrt(bend_grip_share * grip / curve));
	}
	// It stops at the end of the route, or at a line it's told to stop at, its
	// front on the line.
	const double left = gd_minf(route.length(), p_stop_at) - along - p_half_z;
	wanted = gd_minf(wanted, std::sqrt(2.0 * stop_grip_share * grip * gd_maxf(left, 0.0)));
	if (left <= 0.5) {
		wanted = 0.0;
	}
	// The point it steers for, a little way along the line; behind it, it
	// turns about.
	const double reach = gd_clampf(p_aim_seconds * std::fabs(v), p_aim_nearest, p_aim_farthest);
	Vector2 aim = route.point_at(along + reach);
	if (p_lane != 0.0) {
		const double h = route.heading_at(along + reach);
		aim += Vector2((real_t)UtilityFunctions::cos(h), (real_t)UtilityFunctions::sin(h)) * (real_t)p_lane;
	}
	const Vector2 to_aim = aim - here;
	const double off = UtilityFunctions::wrapf(
			UtilityFunctions::atan2((double)to_aim.x, (double)-to_aim.y) - p_heading, -Math_PI, Math_PI);
	const bool about = std::fabs(off) > Math_PI * 0.5;
	if (about) {
		wanted = gd_minf(wanted, turn_about_speed);
	}
	// The throttle and brakes.
	const double error = wanted - v;
	double trim = p_trim;
	double throttle;
	double brake;
	if (error < -brake_over || wanted == 0.0) {
		throttle = 0.0;
		brake = wanted > 0.0 ? gd_clampf(-brake_gain * error, 0.0, 1.0) : 1.0;
		trim = gd_maxf(trim - trim_rate * dt, 0.0);
	} else {
		trim = gd_clampf(trim + trim_rate * error * dt, 0.0, 1.0);
		throttle = gd_clampf(trim + throttle_gain * error, 0.0, 1.0);
		brake = 0.0;
	}
	// The steering: toward that point, or hard over toward it turning about.
	double steer;
	if (about) {
		steer = off >= 0.0 ? 1.0 : -1.0;
	} else {
		const double curvature = 2.0 * UtilityFunctions::sin(off) / gd_maxf((double)to_aim.length(), 1.0);
		const double at_speed = gd_maxf(std::fabs(v), 2.0);
		if (p_tracked) {
			const double rate = at_speed * curvature;
			steer = gd_clampf(rate / gd_minf(p_pivot_rate, grip / at_speed), -1.0, 1.0);
		} else {
			steer = gd_clampf(UtilityFunctions::atan(curvature * p_wheelbase) / p_steer_max, -1.0, 1.0);
		}
	}
	PackedFloat64Array out;
	out.resize(6);
	double *o = out.ptrw();
	o[0] = along;
	o[1] = (double)segment;
	o[2] = trim;
	o[3] = throttle;
	o[4] = brake;
	o[5] = steer;
	return out;
}
