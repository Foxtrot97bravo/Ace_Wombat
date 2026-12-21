// A ground vehicle's tick on the ground (sim/bodies/vehicle.gd's drive, from
// finding the ground under it to sitting on the ground it ends on), in native
// code: the same steps in the same order and number types, so it gives
// GDScript's answers to the bit. vehicle.gd hands it the vehicle's numbers
// whenever they change, and each tick its state and controls; reading the
// controls and working the gun stay in GDScript.
#pragma once

#include "ground_surfaces.h"
#include "terrain_walker.h"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <cstdint>

namespace godot {

class VehicleDrive : public RefCounted {
	GDCLASS(VehicleDrive, RefCounted)

	double mass = 1.0;
	double power = 0.0;
	double tractive_share = 0.5;
	double reverse_share = 0.3;
	double drag_area = 1.0;
	double rolling_per_ms = 0.0;
	bool tracked = true;
	double pivot_rate = 0.5;
	double wheelbase = 3.0;
	double steer_max = 0.5;
	double gravity = 9.80665;
	double creep = 0.01;
	int64_t cover_button = 0;
	int64_t dig_button = 0;
	double rolling[SURFACE_COUNT] = {};
	double grip[SURFACE_COUNT] = {};
	bool takes_cover = false;
	double moving_m_s = 0.0;
	double hull_down_share = 0.0;
	double hull_down_s = 1.0;
	double dug_in_share = 0.0;
	double dig_in_s = 1.0;
	bool cover_on[SURFACE_COUNT] = {};

	Vector3 ahead_of(double p_heading, const Vector3 &p_normal) const;
	double next_speed(double p_v, double p_throttle, double p_brake, int p_on, const Vector3 &p_normal,
			const Vector3 &p_ahead, double p_height, double p_dt) const;
	double turn_rate(double p_steer, double p_at_speed, int p_on, const Vector3 &p_normal) const;
	double take_cover(double p_covered, double p_speed, double p_turn, double p_half_z, int64_t p_buttons,
			int p_surface, double p_dt) const;

protected:
	static void _bind_methods();

public:
	// numbers: [mass, power, tractive_share, reverse_share, drag_area,
	// rolling_per_ms, tracked (1 or 0), pivot_rate, wheelbase, steer_max,
	// gravity, creep, the cover button, the dig button]. ground: rolling and
	// grip for each surface, in GroundSurfaces' order. cover: empty for a
	// vehicle that takes no cover, or [moving_m_s, hull_down_share,
	// hull_down_s, dug_in_share, dig_in_s, then 1 or 0 for each surface, in
	// that order: whether it takes cover there].
	void setup(const PackedFloat64Array &p_numbers, const PackedFloat64Array &p_ground,
			const PackedFloat64Array &p_cover);
	// One tick from its state (its up's parts as the 32-bit numbers they are)
	// and its controls (already clamped), over the structures' surfaces and
	// the terrain's walker. Returns [0 if it drove, 1 if it stood in the sea
	// (and floods there, nothing else changed), 2 if it drove into the sea;
	// then its speed, heading, covered share, ground_x, ground_z, the height
	// it sits at, its up's x, y and z, and 1 or 0: whether its heading
	// changed, to the bit, and whether its up did].
	PackedFloat64Array drive_with_up(double p_speed, double p_heading, double p_covered, double p_ground_x,
			double p_ground_z, double p_half_z, double p_up_x, double p_up_y, double p_up_z, double p_throttle,
			double p_steer, double p_brake, int64_t p_buttons, Object *p_surfaces, Object *p_walker,
			double p_dt) const;
	// The same without its up, for vehicle.gd from before drive_with_up:
	// its up always counts as changed.
	PackedFloat64Array drive(double p_speed, double p_heading, double p_covered, double p_ground_x,
			double p_ground_z, double p_half_z, double p_throttle, double p_steer, double p_brake,
			int64_t p_buttons, Object *p_surfaces, Object *p_walker, double p_dt) const;
};

} // namespace godot
