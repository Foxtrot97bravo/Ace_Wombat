// A crew's look out, ported line for line from sim/pilots/sight.gd (look,
// _beyond, sees, clear_line, _update and _look_for_friends) for crews whose
// sight changes none of them, with sim/air/smoke.gd's depth and inside_share
// for the smoke on a line. GDScript works its floats in 64 bits and a
// Vector3's parts in 32, so this does too, in the same order, and min picks
// as Godot's does. Keep them in step: a change to one is a change to both,
// and the native sight test checks they agree to the bit.
#include "sight_looker.h"

#include <cmath>

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

using namespace godot;

namespace {

// sight.gd's.
const double FIGHTER_SPOT_M = 5000.0;
const double FIGHTER_SIZE_M = 10.0;
const double SEE_THROUGH = 0.5;
const double STANDS_WITHIN_M = 10.0;

inline double gd_minf(double a, double b) {
	return a < b ? a : b;
}

inline double gd_maxf(double a, double b) {
	return a > b ? a : b;
}

// smoke.gd's VIEW_FIELDS.
const int64_t SMOKE_FIELDS = 8;

} // namespace

void SightLooker::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_view", "vehicles", "jets", "vehicle_keys", "jet_keys", "walker", "carrier",
								 "sight_through", "clear_air", "world_id", "tick"),
			&SightLooker::set_view);
	ClassDB::bind_method(D_METHOD("set_smoke", "columns", "cloud_sight", "has_cloud"), &SightLooker::set_smoke);
	ClassDB::bind_method(D_METHOD("matches", "world_id", "tick"), &SightLooker::matches);
	ClassDB::bind_method(D_METHOD("look", "contacts", "eyes", "side", "optics", "visibility", "self", "unit", "reaction"),
			&SightLooker::look);
}

void SightLooker::set_view(const Array &p_vehicles, const Array &p_jets, const PackedStringArray &p_vehicle_keys,
		const PackedStringArray &p_jet_keys, Object *p_walker, const Array &p_carrier, const Callable &p_sight_through,
		bool p_clear_air, int64_t p_world_id, int64_t p_tick) {
	const PackedVector3Array p = p_vehicles[0];
	const PackedFloat64Array hz = p_vehicles[1];
	const PackedVector3Array c = p_vehicles[2];
	const PackedFloat64Array l = p_vehicles[3];
	const PackedVector3Array v = p_vehicles[4];
	const PackedByteArray w = p_vehicles[5];
	const PackedInt32Array s = p_vehicles[6];
	const int64_t n = p.size();
	positions.assign(n, Vector3());
	half_z.assign(n, 0.0);
	centres.assign(n, Vector3());
	lengths.assign(n, 0.0);
	velocities.assign(n, Vector3());
	wrecked.assign(n, 0);
	sides.assign(n, -1);
	for (int64_t k = 0; k < n; k++) {
		positions[k] = p[k];
		half_z[k] = hz[k];
		centres[k] = c[k];
		lengths[k] = l[k];
		velocities[k] = v[k];
		wrecked[k] = w[k];
		// world.vehicle_sides is as long as the vehicles.
		sides[k] = k < s.size() ? s[k] : -1;
	}
	const PackedVector3Array jp = p_jets[0];
	const PackedVector3Array jv = p_jets[1];
	const PackedByteArray jc = p_jets[2];
	const PackedInt32Array js = p_jets[3];
	const int64_t m = jp.size();
	jet_positions.assign(m, Vector3());
	jet_velocities.assign(m, Vector3());
	jet_crashed.assign(m, 0);
	for (int64_t j = 0; j < m; j++) {
		jet_positions[j] = jp[j];
		jet_velocities[j] = jv[j];
		jet_crashed[j] = jc[j];
	}
	// world.jet_sides may be shorter than the jets: those beyond it have no side.
	jet_sides.assign(js.size(), -1);
	for (int64_t j = 0; j < js.size(); j++) {
		jet_sides[j] = js[j];
	}
	vehicle_keys = p_vehicle_keys;
	jet_keys = p_jet_keys;
	walker = Ref<TerrainWalker>(Object::cast_to<TerrainWalker>(p_walker));
	carrier = hull::from(p_carrier);
	sight_through = p_sight_through;
	clear_air = p_clear_air;
	native_air = false;
	has_cloud = false;
	cloud_sight = Callable();
	smoke.clear();
	world_id = p_world_id;
	tick = p_tick;
	vehicle_kind = "vehicle";
	jet_kind = "jet";
	in_sight_key = "in_sight";
	key_kind = String("kind");
	key_since = String("since");
	key_spotted = String("spotted");
	key_at = String("at");
	key_heading = String("heading");
	key_tick = String("tick");
	key_in_sight = in_sight_key;
}

void SightLooker::set_smoke(const PackedFloat64Array &p_columns, const Callable &p_cloud_sight, bool p_has_cloud) {
	native_air = true;
	has_cloud = p_has_cloud;
	cloud_sight = p_cloud_sight;
	smoke.assign(p_columns.size(), 0.0);
	for (int64_t i = 0; i < p_columns.size(); i++) {
		smoke[i] = p_columns[i];
	}
}

double SightLooker::inside_share(const Vector3 &p_a, const Vector3 &p_b, double x, double y, double z, double radius,
		double top, double lean_x, double lean_z) {
	const double ay = (double)p_a.y - y;
	const double by = (double)p_b.y - y;
	// Quick check: the line passes over or under it.
	if ((ay < 0.0 && by < 0.0) || (ay > top && by > top)) {
		return 0.0;
	}
	const double ax = (double)p_a.x - x - lean_x * ay;
	const double az = (double)p_a.z - z - lean_z * ay;
	const double bx = (double)p_b.x - x - lean_x * by;
	const double bz = (double)p_b.z - z - lean_z * by;
	// Quick check: the line passes it by to one side.
	if ((ax < -radius && bx < -radius) || (ax > radius && bx > radius) || (az < -radius && bz < -radius) ||
			(az > radius && bz > radius)) {
		return 0.0;
	}
	double lo = 0.0;
	double hi = 1.0;
	const double dy = by - ay;
	if (dy != 0.0) {
		const double t0 = (0.0 - ay) / dy;
		const double t1 = (top - ay) / dy;
		lo = gd_maxf(lo, gd_minf(t0, t1));
		hi = gd_minf(hi, gd_maxf(t0, t1));
		if (hi <= lo) {
			return 0.0;
		}
	}
	const double dx = bx - ax;
	const double dz = bz - az;
	const double qa = dx * dx + dz * dz;
	const double qb = ax * dx + az * dz;
	const double qc = ax * ax + az * az - radius * radius;
	if (qa == 0.0) {
		return qc <= 0.0 ? hi - lo : 0.0;
	}
	const double disc = qb * qb - qa * qc;
	if (disc <= 0.0) {
		return 0.0;
	}
	const double root = std::sqrt(disc);
	lo = gd_maxf(lo, (-qb - root) / qa);
	hi = gd_minf(hi, (-qb + root) / qa);
	return hi > lo ? hi - lo : 0.0;
}

// smoke.gd's depth, over the columns burning now.
double SightLooker::smoke_depth(const Vector3 &p_a, const Vector3 &p_b) const {
	double total = 0.0;
	double length = -1.0;
	const int64_t n = (int64_t)smoke.size() / SMOKE_FIELDS;
	for (int64_t c = 0; c < n; c++) {
		const double *s = &smoke[c * SMOKE_FIELDS];
		const double share = inside_share(p_a, p_b, s[0], s[1], s[2], s[3], s[4], s[5], s[6]);
		if (share <= 0.0) {
			continue;
		}
		if (length < 0.0) {
			const double dx = (double)p_b.x - (double)p_a.x;
			const double dy = (double)p_b.y - (double)p_a.y;
			const double dz = (double)p_b.z - (double)p_a.z;
			length = std::sqrt(dx * dx + dy * dy + dz * dz);
		}
		total += share * length * s[7];
	}
	return total;
}

bool SightLooker::matches(int64_t p_world_id, int64_t p_tick) const {
	return world_id == p_world_id && tick == p_tick && walker.is_valid();
}

double SightLooker::reach(double p_length, double p_optics) const {
	return FIGHTER_SPOT_M * p_length / FIGHTER_SIZE_M * p_optics;
}

bool SightLooker::beyond(const Vector3 &p_eyes, int64_t p_k, double p_optics, double p_visibility) const {
	const double most = gd_minf(reach(2.0 * half_z[p_k], p_optics), p_visibility) + STANDS_WITHIN_M;
	return (double)p_eyes.distance_squared_to(positions[p_k]) > most * most;
}

bool SightLooker::sees(const Vector3 &p_eyes, const Vector3 &p_at, double p_length, double p_optics,
		double p_visibility) const {
	if (!((double)p_eyes.distance_to(p_at) <= gd_minf(reach(p_length, p_optics), p_visibility))) {
		return false;
	}
	// clear_line: the terrain, the hull, then the cloud and smoke.
	if (walker->first_hit(p_eyes, p_at, 0.0) >= 0.0 || hull::hit(carrier, p_eyes, p_at, 0.0) >= 0.0) {
		return false;
	}
	if (native_air) {
		// The wind's sight: its cloud_sight times smoke.gd's through.
		double through = has_cloud ? (double)cloud_sight.call(p_eyes, p_at, tick) : 1.0;
		if (!smoke.empty()) {
			through = through * UtilityFunctions::exp(-smoke_depth(p_eyes, p_at));
		}
		return through >= SEE_THROUGH;
	}
	if (clear_air) {
		return true;
	}
	return (double)sight_through.call(p_eyes, p_at, tick) >= SEE_THROUGH;
}

void SightLooker::update(Dictionary &p_contacts, const String &p_key, const String &p_kind, bool p_seen,
		const Vector3 &p_at, const Vector3 &p_velocity, double p_reaction) const {
	// sight.gd's known = contacts.get(key, {}), without making an empty
	// dictionary for a contact it doesn't have.
	const Variant key = p_key;
	const Variant found = p_contacts.get(key, Variant());
	const bool exists = found.get_type() == Variant::DICTIONARY;
	if (!p_seen) {
		if (exists) {
			Dictionary known = found;
			if (!known.is_empty()) {
				known[key_in_sight] = false;
			}
		}
		return;
	}
	bool fresh = true;
	Variant spotted = false;
	if (exists) {
		Dictionary was = found;
		fresh = was.is_empty() || !(bool)was[key_in_sight];
		if (fresh) {
			spotted = was.get(key_spotted, false);
		}
	}
	Dictionary known = fresh ? Dictionary() : Dictionary(found);
	if (fresh) {
		known[key_kind] = p_kind;
		known[key_since] = tick;
		known[key_spotted] = spotted;
		p_contacts[key] = known;
	}
	known[key_at] = p_at;
	known[key_heading] = p_velocity;
	known[key_tick] = tick;
	known[key_in_sight] = true;
	if (!(bool)known[key_spotted] && (double)(tick - (int64_t)known[key_since]) * (1.0 / 120.0) >= p_reaction) {
		known[key_spotted] = true;
	}
}

Dictionary SightLooker::look(Dictionary p_contacts, const Vector3 &p_eyes, int64_t p_side, double p_optics,
		double p_visibility, int64_t p_self, const PackedInt32Array &p_unit, double p_reaction) const {
	const int64_t n = (int64_t)positions.size();
	// The enemy's vehicles.
	for (int64_t k = 0; k < n; k++) {
		if (sides[k] == p_side || sides[k] < 0) {
			continue;
		}
		const String &key = vehicle_keys[k];
		if (wrecked[k] && !p_contacts.has(key)) {
			continue;
		}
		if (beyond(p_eyes, k, p_optics, p_visibility)) {
			if (p_contacts.has(key)) {
				Dictionary known = p_contacts[key];
				known[key_in_sight] = false;
			}
			continue;
		}
		const bool seen = sees(p_eyes, centres[k], lengths[k], p_optics, p_visibility);
		if (seen && wrecked[k]) {
			p_contacts.erase(key);
			continue;
		}
		update(p_contacts, key, vehicle_kind, seen, centres[k], velocities[k], p_reaction);
	}
	// The enemy's jets.
	const int64_t m = (int64_t)jet_positions.size();
	for (int64_t j = 0; j < m; j++) {
		if ((int64_t)jet_sides.size() <= j || jet_sides[j] == p_side || jet_sides[j] < 0) {
			continue;
		}
		const bool in_sky = !jet_crashed[j];
		update(p_contacts, jet_keys[j], jet_kind,
				in_sky && sees(p_eyes, jet_positions[j], FIGHTER_SIZE_M, p_optics, p_visibility), jet_positions[j],
				jet_velocities[j], p_reaction);
	}
	// Friends outside their own unit.
	Dictionary friends;
	for (int64_t k = 0; k < n; k++) {
		if (sides[k] != p_side) {
			continue;
		}
		if (k == p_self || wrecked[k] || beyond(p_eyes, k, p_optics, p_visibility)) {
			continue;
		}
		bool own = false;
		for (int64_t u = 0; u < p_unit.size(); u++) {
			if (p_unit[u] == k) {
				own = true;
				break;
			}
		}
		if (own) {
			continue;
		}
		if (sees(p_eyes, centres[k], lengths[k], p_optics, p_visibility)) {
			Dictionary seen;
			seen[key_kind] = vehicle_kind;
			seen[key_at] = centres[k];
			friends[vehicle_keys[k]] = seen;
		}
	}
	const int64_t known_jets = m < (int64_t)jet_sides.size() ? m : (int64_t)jet_sides.size();
	for (int64_t j = 0; j < known_jets; j++) {
		if (jet_sides[j] != p_side || jet_crashed[j]) {
			continue;
		}
		if (sees(p_eyes, jet_positions[j], FIGHTER_SIZE_M, p_optics, p_visibility)) {
			Dictionary seen;
			seen[key_kind] = jet_kind;
			seen[key_at] = jet_positions[j];
			friends[jet_keys[j]] = seen;
		}
	}
	return friends;
}
