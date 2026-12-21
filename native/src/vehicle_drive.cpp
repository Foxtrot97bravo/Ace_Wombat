// A vehicle's tick on the ground, ported line for line from
// sim/bodies/vehicle.gd's drive, forces, next_speed, turn_rate, _take_cover,
// _ahead and _normal. GDScript works its floats in 64 bits and a Vector2's or
// Vector3's parts in 32, so this does too, in the same order: forces' Vector2
// rounds what pushes and what holds to 32 bits. min and max pick as Godot's
// do, and the engine's own sin, cos, tan, signf and wrapf are used, so every
// platform gives the same answers. Keep them in step: a change to one is a
// change to both, and the native drive test checks they agree to the bit.
#include "vehicle_drive.h"

#include "rounds_stepper.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/math.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <cmath>
#include <cstring>

using namespace godot;

namespace {

inline bool same_bits(double a, double b) {
	uint64_t x;
	uint64_t y;
	std::memcpy(&x, &a, sizeof(x));
	std::memcpy(&y, &b, sizeof(y));
	return x == y;
}

inline bool same_bits(float a, float b) {
	uint32_t x;
	uint32_t y;
	std::memcpy(&x, &a, sizeof(x));
	std::memcpy(&y, &b, sizeof(y));
	return x == y;
}

inline double gd_minf(double a, double b) {
	return a < b ? a : b;
}

inline double gd_maxf(double a, double b) {
	return a > b ? a : b;
}

// vehicle.gd's _normal: level on the deck, the terrain's anywhere else.
inline Vector3 normal_of(const TerrainWalker *p_walker, double x, double z, int p_surface) {
	if (p_surface == SURFACE_DECK) {
		return Vector3(0.0, 1.0, 0.0);
	}
	return p_walker->normal_at(x, z);
}

} // namespace

void VehicleDrive::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "numbers", "ground", "cover"), &VehicleDrive::setup);
	ClassDB::bind_method(D_METHOD("drive_with_up", "speed", "heading", "covered", "ground_x", "ground_z", "half_z",
								 "up_x", "up_y", "up_z", "throttle", "steer", "brake", "buttons", "surfaces", "walker",
								 "dt"),
			&VehicleDrive::drive_with_up);
	ClassDB::bind_method(D_METHOD("drive", "speed", "heading", "covered", "ground_x", "ground_z", "half_z",
								 "throttle", "steer", "brake", "buttons", "surfaces", "walker", "dt"),
			&VehicleDrive::drive);
}

void VehicleDrive::setup(const PackedFloat64Array &p_numbers, const PackedFloat64Array &p_ground,
		const PackedFloat64Array &p_cover) {
	mass = p_numbers[0];
	power = p_numbers[1];
	tractive_share = p_numbers[2];
	reverse_share = p_numbers[3];
	drag_area = p_numbers[4];
	rolling_per_ms = p_numbers[5];
	tracked = p_numbers[6] != 0.0;
	pivot_rate = p_numbers[7];
	wheelbase = p_numbers[8];
	steer_max = p_numbers[9];
	gravity = p_numbers[10];
	creep = p_numbers[11];
	cover_button = (int64_t)p_numbers[12];
	dig_button = (int64_t)p_numbers[13];
	for (int s = 0; s < SURFACE_COUNT; s++) {
		rolling[s] = p_ground[s * 2];
		grip[s] = p_ground[s * 2 + 1];
	}
	takes_cover = p_cover.size() == 5 + SURFACE_COUNT;
	if (takes_cover) {
		moving_m_s = p_cover[0];
		hull_down_share = p_cover[1];
		hull_down_s = p_cover[2];
		dug_in_share = p_cover[3];
		dig_in_s = p_cover[4];
		for (int s = 0; s < SURFACE_COUNT; s++) {
			cover_on[s] = p_cover[5 + s] != 0.0;
		}
	}
}

// _ahead: the way it faces, laid along the ground under it.
Vector3 VehicleDrive::ahead_of(double p_heading, const Vector3 &p_normal) const {
	const Vector3 level((real_t)UtilityFunctions::sin(p_heading), 0.0, (real_t)(-UtilityFunctions::cos(p_heading)));
	return (level - p_normal * level.dot(p_normal)).normalized();
}

// forces and next_speed.
double VehicleDrive::next_speed(double p_v, double p_throttle, double p_brake, int p_on, const Vector3 &p_normal,
		const Vector3 &p_ahead, double p_height, double p_dt) const {
	const double weight = mass * gravity;
	const double pressing = weight * (double)p_normal.y;
	const double on_grip = grip[p_on] * pressing;
	const double most = gd_minf(tractive_share * weight, on_grip);
	double push = 0.0;
	if (p_throttle > 0.0) {
		push = p_throttle * gd_minf(power / gd_maxf(std::fabs(p_v), creep), most);
	} else if (p_throttle < 0.0) {
		push = p_throttle * gd_minf(reverse_share * power / gd_maxf(std::fabs(p_v), creep), most);
	}
	const double air = 0.5 * RoundsStepper::density(p_height) * drag_area * p_v * std::fabs(p_v);
	// forces returns a Vector2: both round to 32 bits.
	const double free = (double)(real_t)(push - weight * (double)p_ahead.y - air);
	const double hold =
			(double)(real_t)((rolling[p_on] + rolling_per_ms * std::fabs(p_v)) * pressing + p_brake * on_grip);
	if (p_v == 0.0) {
		if (std::fabs(free) <= hold) {
			return 0.0;
		}
		return (free - UtilityFunctions::signf(free) * hold) / mass * p_dt;
	}
	const double next = p_v + (free - UtilityFunctions::signf(p_v) * hold) / mass * p_dt;
	if (UtilityFunctions::signf(next) != UtilityFunctions::signf(p_v)) {
		return 0.0;
	}
	return next;
}

double VehicleDrive::turn_rate(double p_steer, double p_at_speed, int p_on, const Vector3 &p_normal) const {
	const double sideways = grip[p_on] * gravity * (double)p_normal.y;
	if (tracked) {
		return p_steer * gd_minf(pivot_rate, sideways / gd_maxf(std::fabs(p_at_speed), creep));
	}
	double curve = UtilityFunctions::tan(p_steer * steer_max) / wheelbase;
	if (p_at_speed * p_at_speed * std::fabs(curve) > sideways) {
		curve = UtilityFunctions::signf(curve) * sideways / (p_at_speed * p_at_speed);
	}
	return p_at_speed * curve;
}

// _take_cover: the covered share after this tick.
double VehicleDrive::take_cover(double p_covered, double p_speed, double p_turn, double p_half_z, int64_t p_buttons,
		int p_surface, double p_dt) const {
	if (!takes_cover) {
		return p_covered;
	}
	const double still = moving_m_s;
	if (std::fabs(p_speed) > still || std::fabs(p_turn) * p_half_z > still) {
		return 0.0;
	}
	if (!(p_buttons & cover_button) || !cover_on[p_surface]) {
		return p_covered;
	}
	const double hull_down = hull_down_share;
	if (p_covered < hull_down) {
		return gd_minf(p_covered + hull_down / hull_down_s * p_dt, hull_down);
	}
	if (p_buttons & dig_button) {
		const double deepest = dug_in_share;
		return gd_minf(p_covered + (deepest - hull_down) / dig_in_s * p_dt, deepest);
	}
	return p_covered;
}

PackedFloat64Array VehicleDrive::drive(double p_speed, double p_heading, double p_covered, double p_ground_x,
		double p_ground_z, double p_half_z, double p_throttle, double p_steer, double p_brake, int64_t p_buttons,
		Object *p_surfaces, Object *p_walker, double p_dt) const {
	PackedFloat64Array out = drive_with_up(p_speed, p_heading, p_covered, p_ground_x, p_ground_z, p_half_z, NAN,
			NAN, NAN, p_throttle, p_steer, p_brake, p_buttons, p_surfaces, p_walker, p_dt);
	out.set(11, 1.0);
	return out;
}

PackedFloat64Array VehicleDrive::drive_with_up(double p_speed, double p_heading, double p_covered, double p_ground_x,
		double p_ground_z, double p_half_z, double p_up_x, double p_up_y, double p_up_z, double p_throttle,
		double p_steer, double p_brake, int64_t p_buttons, Object *p_surfaces, Object *p_walker, double p_dt) const {
	const GroundSurfaces *surfaces = Object::cast_to<GroundSurfaces>(p_surfaces);
	const TerrainWalker *walker = Object::cast_to<TerrainWalker>(p_walker);
	PackedFloat64Array out;
	out.resize(12);
	double *o = out.ptrw();
	int under = SURFACE_GROUND;
	const double height = surfaces->surface(p_ground_x, p_ground_z, walker, under);
	if (under == SURFACE_SEA) {
		o[0] = 1.0;
		return out;
	}
	const Vector3 normal = normal_of(walker, p_ground_x, p_ground_z, under);
	const Vector3 ahead = ahead_of(p_heading, normal);
	const double speed = next_speed(p_speed, p_throttle, p_brake, under, normal, ahead, height, p_dt);
	const double turn = turn_rate(p_steer, speed, under, normal);
	const double heading = UtilityFunctions::wrapf(p_heading + turn * p_dt, -Math_PI, Math_PI);
	const double covered = take_cover(p_covered, speed, turn, p_half_z, p_buttons, under, p_dt);
	// It moves along the ground, and sits on it. Standing still, the ground
	// under it is the ground it started the tick on.
	const double ground_x = p_ground_x + (double)ahead.x * speed * p_dt;
	const double ground_z = p_ground_z + (double)ahead.z * speed * p_dt;
	double after_height = height;
	int after = under;
	Vector3 after_up = normal;
	if (ground_x != p_ground_x || ground_z != p_ground_z) {
		after_height = surfaces->surface(ground_x, ground_z, walker, after);
		after_up = normal_of(walker, ground_x, ground_z, after);
	}
	o[0] = after == SURFACE_SEA ? 2.0 : 0.0;
	o[1] = speed;
	o[2] = heading;
	o[3] = covered;
	o[4] = ground_x;
	o[5] = ground_z;
	o[6] = after_height;
	o[7] = after_up.x;
	o[8] = after_up.y;
	o[9] = after_up.z;
	o[10] = same_bits(heading, p_heading) ? 0.0 : 1.0;
	o[11] = same_bits(after_up.x, (real_t)p_up_x) && same_bits(after_up.y, (real_t)p_up_y) &&
					same_bits(after_up.z, (real_t)p_up_z)
			? 0.0
			: 1.0;
	return out;
}
