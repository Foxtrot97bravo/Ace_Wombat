// The carrier's hull (sim/world/structures.gd's first_hit), for the native
// classes that check paths and sight lines against it: the same slab test
// in the same number types, so it gives GDScript's answers to the bit.
#pragma once

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <godot_cpp/variant/vector3.hpp>

namespace godot {
namespace hull {

inline double minf(double a, double b) {
	return a < b ? a : b;
}

inline double maxf(double a, double b) {
	return a > b ? a : b;
}

// structures.gd's carrier hull, as a box in the deck's frame.
struct Carrier {
	bool has = false;
	Vector3 centre;
	Vector3 right;
	Vector3 forward;
	double width = 0.0;
	double length = 0.0;
	double hull_bottom = 0.0;
};

// From [deck_centre, deck_right, deck_forward, deck_width, deck_length,
// hull_bottom], or no carrier for anything else.
inline Carrier from(const Array &p_carrier) {
	Carrier c;
	if (p_carrier.size() == 6) {
		c.has = true;
		c.centre = p_carrier[0];
		c.right = p_carrier[1];
		c.forward = p_carrier[2];
		c.width = p_carrier[3];
		c.length = p_carrier[4];
		c.hull_bottom = p_carrier[5];
	}
	return c;
}

inline Vector3 deck_local(const Carrier &c, const Vector3 &p) {
	const Vector3 d = p - c.centre;
	return Vector3(d.dot(c.right), d.y, d.dot(c.forward));
}

// The fraction along p0 -> p1 where the path, kept a clearance away, first
// meets the hull box, or -1.
inline double hit(const Carrier &c, const Vector3 &p0, const Vector3 &p1, double clearance) {
	if (!c.has) {
		return -1.0;
	}
	const Vector3 a = deck_local(c, p0);
	const Vector3 b = deck_local(c, p1);
	const Vector3 lo((real_t)(-c.width * 0.5 - clearance), (real_t)(c.hull_bottom - (double)c.centre.y - clearance),
			(real_t)(-c.length * 0.5 - clearance));
	const Vector3 hi((real_t)(c.width * 0.5 + clearance), (real_t)clearance, (real_t)(c.length * 0.5 + clearance));
	double t0 = 0.0;
	double t1 = 1.0;
	for (int axis = 0; axis < 3; axis++) {
		const double start = a[axis];
		const double delta = (double)b[axis] - (double)a[axis];
		if (delta == 0.0) {
			if (start < (double)lo[axis] || start > (double)hi[axis]) {
				return -1.0;
			}
			continue;
		}
		const double ta = ((double)lo[axis] - start) / delta;
		const double tb = ((double)hi[axis] - start) / delta;
		t0 = maxf(t0, minf(ta, tb));
		t1 = minf(t1, maxf(ta, tb));
		if (t0 > t1) {
			return -1.0;
		}
	}
	return t0;
}

} // namespace hull
} // namespace godot
