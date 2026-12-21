// Gun rounds' tick, ported line for line from sim/bodies/rounds.gd's step,
// sim/bodies/gun_type.gd's flight_step, sim/air/atmosphere.gd's density and
// sim/world/structures.gd's first_hit. GDScript works its floats in 64 bits
// and a Vector3's parts in 32, so this does too, in the same order; min and
// max pick as Godot's do, and exp and pow are Godot's own, so they agree on
// every platform. Keep them in step: a change to one is a change to both, and
// the native rounds test checks they agree to the bit.
#include "rounds_stepper.h"

#include "terrain_walker.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/vector2.hpp>

#include <cmath>
#include <cstdint>
#include <vector>

using namespace godot;

namespace {

// rounds.gd's End.
const int64_t END_HIT = 0;
const int64_t END_GROUND = 1;
const int64_t END_SPENT = 2;
const double SEA_LEVEL_DENSITY = 1.225;
// sim_constants.gd.
const double GRAVITY = 9.80665;

// atmosphere.gd.
const double EARTH_RADIUS = 6356766.0;
const double G0 = 9.80665;
const double GAS_CONSTANT = 287.0530720470647;
const double LAYER_BASE[4] = { 0.0, 11000.0, 20000.0, 32000.0 };
const double LAYER_TEMPERATURE[4] = { 288.15, 216.65, 216.65, 228.65 };
const double LAYER_LAPSE[4] = { -0.0065, 0.0, 0.001, 0.0028 };
const double LAYER_PRESSURE[4] = { 101325.0, 22632.063973462933, 5474.888669677781, 868.0186847552296 };

inline double gd_minf(double a, double b) {
	return a < b ? a : b;
}

inline double gd_maxf(double a, double b) {
	return a > b ? a : b;
}

inline float gd_min32(float a, float b) {
	return a < b ? a : b;
}

inline float gd_max32(float a, float b) {
	return a > b ? a : b;
}

double geopotential(double altitude) {
	return EARTH_RADIUS * altitude / (EARTH_RADIUS + altitude);
}

int layer(double geo) {
	if (geo < LAYER_BASE[1]) {
		return 0;
	}
	if (geo < LAYER_BASE[2]) {
		return 1;
	}
	if (geo < LAYER_BASE[3]) {
		return 2;
	}
	return 3;
}

double temperature(double altitude) {
	const double geo = geopotential(altitude);
	const int i = layer(geo);
	return LAYER_TEMPERATURE[i] + LAYER_LAPSE[i] * (geo - LAYER_BASE[i]);
}

double pressure(double altitude) {
	const double geo = geopotential(altitude);
	const int i = layer(geo);
	const double base_temperature = LAYER_TEMPERATURE[i];
	const double lapse = LAYER_LAPSE[i];
	const double rise = geo - LAYER_BASE[i];
	if (lapse == 0.0) {
		return LAYER_PRESSURE[i] * UtilityFunctions::exp(-G0 * rise / (GAS_CONSTANT * base_temperature));
	}
	const double t = base_temperature + lapse * rise;
	return LAYER_PRESSURE[i] * UtilityFunctions::pow(t / base_temperature, -G0 / (GAS_CONSTANT * lapse));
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

Vector3 deck_local(const Carrier &c, const Vector3 &p) {
	const Vector3 d = p - c.centre;
	return Vector3(d.dot(c.right), d.y, d.dot(c.forward));
}

double hull_hit(const Carrier &c, const Vector3 &p0, const Vector3 &p1, double clearance) {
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
		t0 = gd_maxf(t0, gd_minf(ta, tb));
		t1 = gd_minf(t1, gd_maxf(ta, tb));
		if (t0 > t1) {
			return -1.0;
		}
	}
	return t0;
}

// sim_world.gd's _first_hit: the terrain or the hull, whichever comes first.
double ground_hit(const TerrainWalker *walker, const Carrier &c, const Vector3 &p0, const Vector3 &p1) {
	const double t = walker->first_hit(p0, p1, 0.0);
	const double h = hull_hit(c, p0, p1, 0.0);
	if (h >= 0.0 && (t < 0.0 || h < t)) {
		return h;
	}
	return t;
}

} // namespace

void RoundsStepper::_bind_methods() {
	ClassDB::bind_method(D_METHOD("step", "rounds", "types", "winds", "lows", "highs", "walker", "carrier", "dt",
								 "solid_top", "tick", "hit_on", "take_hit"),
			&RoundsStepper::step);
	ClassDB::bind_method(D_METHOD("air_density", "altitude"), &RoundsStepper::air_density);
}

double RoundsStepper::density(double p_altitude) {
	return pressure(p_altitude) / (GAS_CONSTANT * temperature(p_altitude));
}

double RoundsStepper::air_density(double p_altitude) const {
	return density(p_altitude);
}

Array RoundsStepper::step(const Array &p_rounds, const Array &p_types, const PackedVector3Array &p_winds,
		const PackedVector3Array &p_lows, const PackedVector3Array &p_highs, Object *p_walker,
		const Array &p_carrier, double p_dt, double p_solid_top, int64_t p_tick, const Callable &p_hit_on,
		const Callable &p_take_hit) {
	const PackedInt64Array ids = p_rounds[0];
	const PackedInt32Array shooters = p_rounds[1];
	const PackedInt32Array types = p_rounds[2];
	const PackedInt32Array ages = p_rounds[3];
	const PackedVector3Array positions = p_rounds[4];
	const PackedVector3Array velocities = p_rounds[5];
	const PackedFloat64Array drags = p_types[0];
	const PackedInt32Array lifetimes = p_types[1];
	const Array damages = p_types[2];
	const TerrainWalker *walker = Object::cast_to<TerrainWalker>(p_walker);
	Carrier carrier;
	if (p_carrier.size() == 6) {
		carrier.has = true;
		carrier.centre = p_carrier[0];
		carrier.right = p_carrier[1];
		carrier.forward = p_carrier[2];
		carrier.width = p_carrier[3];
		carrier.length = p_carrier[4];
		carrier.hull_bottom = p_carrier[5];
	}
	const int64_t n = ids.size();
	const int64_t jets = p_lows.size();
	const bool calm = p_winds.is_empty();
	const Vector3 gravity(0.0, (real_t)(-GRAVITY), 0.0);
	PackedInt64Array out_ids;
	PackedInt32Array out_shooters;
	PackedInt32Array out_types;
	PackedInt32Array out_ages;
	PackedVector3Array out_positions;
	PackedVector3Array out_velocities;
	out_ids.resize(n);
	out_shooters.resize(n);
	out_types.resize(n);
	out_ages.resize(n);
	out_positions.resize(n);
	out_velocities.resize(n);
	Array ends;
	int64_t keep = 0;
	for (int64_t i = 0; i < n; i++) {
		const int32_t type = types[i];
		const Vector3 p0 = positions[i];
		const Vector3 v = velocities[i];
		const Vector3 wind = calm ? Vector3() : p_winds[i];
		// gun_type.gd's flight_step.
		const double air_ratio = density((double)p0.y) / SEA_LEVEL_DENSITY;
		const double k = drags[type] * air_ratio;
		const Vector3 air = v - wind;
		const Vector3 a1 = gravity - air * (real_t)(k * (double)air.length());
		const Vector3 v_mid = v + a1 * (real_t)(0.5 * p_dt);
		const Vector3 air_mid = v_mid - wind;
		const Vector3 a2 = gravity - air_mid * (real_t)(k * (double)air_mid.length());
		const Vector3 p1 = p0 + v_mid * (real_t)p_dt;
		const Vector3 v1 = v + a2 * (real_t)p_dt;
		const int32_t shooter = shooters[i];
		double first = INFINITY;
		int64_t hit_jet = -1;
		int64_t hit_part = -1;
		const Vector3 lo(gd_min32(p0.x, p1.x), gd_min32(p0.y, p1.y), gd_min32(p0.z, p1.z));
		const Vector3 hi(gd_max32(p0.x, p1.x), gd_max32(p0.y, p1.y), gd_max32(p0.z, p1.z));
		for (int64_t j = 0; j < jets; j++) {
			if (j == shooter) {
				continue;
			}
			const Vector3 low = p_lows[j];
			const Vector3 high = p_highs[j];
			if (lo.x > high.x || hi.x < low.x || lo.y > high.y || hi.y < low.y || lo.z > high.z || hi.z < low.z) {
				continue;
			}
			const Vector2 hit = p_hit_on.call(j, p0, p1);
			if ((double)hit.x >= 0.0 && (double)hit.x < first) {
				first = hit.x;
				hit_jet = j;
				hit_part = (int64_t)(double)hit.y;
			}
		}
		if (gd_minf((double)p0.y, (double)p1.y) <= p_solid_top) {
			const double ground = ground_hit(walker, carrier, p0, p1);
			if (ground >= 0.0 && ground < first) {
				first = ground;
				hit_jet = -1;
			}
		}
		if (first <= 1.0) {
			Dictionary end;
			end["id"] = ids[i];
			end["shooter"] = shooter;
			end["at"] = p0.lerp(p1, (real_t)first);
			end["share"] = first;
			end["tick"] = p_tick;
			if (hit_jet >= 0) {
				end["how"] = END_HIT;
				end["jet"] = hit_jet;
				end["part"] = hit_part;
				end["damage"] = damages[type];
				p_take_hit.call(hit_jet, hit_part, damages[type]);
			} else {
				end["how"] = END_GROUND;
			}
			ends.push_back(end);
			continue;
		} else if (ages[i] + 1 >= lifetimes[type]) {
			Dictionary end;
			end["id"] = ids[i];
			end["shooter"] = shooter;
			end["how"] = END_SPENT;
			end["at"] = p1;
			end["share"] = 1.0;
			end["tick"] = p_tick;
			ends.push_back(end);
			continue;
		}
		out_ids.set(keep, ids[i]);
		out_shooters.set(keep, shooter);
		out_types.set(keep, type);
		out_ages.set(keep, ages[i] + 1);
		out_positions.set(keep, p1);
		out_velocities.set(keep, v1);
		keep++;
	}
	out_ids.resize(keep);
	out_shooters.resize(keep);
	out_types.resize(keep);
	out_ages.resize(keep);
	out_positions.resize(keep);
	out_velocities.resize(keep);
	Array out;
	out.push_back(out_ids);
	out.push_back(out_shooters);
	out.push_back(out_types);
	out.push_back(out_ages);
	out.push_back(out_positions);
	out.push_back(out_velocities);
	out.push_back(ends);
	return out;
}
