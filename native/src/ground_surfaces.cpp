// The surface under a point, ported line for line from structures.gd's
// surface_at, over_deck and on_runway, ground_cover.gd's on_road and
// on_sand, craters.gd's add and on, and wrecks.gd's in_the_way and overlaps. GDScript works its floats in 64 bits and a Vector3's parts in 32,
// so this does too, in the same order. Keep them in step: a change to one is
// a change to both, and the native ground test checks they agree to the bit.
#include "ground_surfaces.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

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

inline int64_t gd_floori(double x) {
	return (int64_t)std::floor(x);
}

// A Vector2i bucket as one key: its parts are 32-bit, as Vector2i's are.
inline int64_t bucket_key(int64_t bx, int64_t bz) {
	return ((int64_t)(int32_t)bx << 32) ^ (int64_t)(uint32_t)(int32_t)bz;
}

} // namespace

void GroundSurfaces::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "deck", "runway", "segments", "bucket", "sand"), &GroundSurfaces::setup);
	ClassDB::bind_method(D_METHOD("surface_at", "x", "z", "walker"), &GroundSurfaces::surface_at);
	ClassDB::bind_method(D_METHOD("drive_surface_at", "x", "z", "walker"), &GroundSurfaces::drive_surface_at);
	ClassDB::bind_method(D_METHOD("clear_craters", "bucket"), &GroundSurfaces::clear_craters);
	ClassDB::bind_method(D_METHOD("add_crater", "x", "z", "radius"), &GroundSurfaces::add_crater);
	ClassDB::bind_method(D_METHOD("clear_wrecks"), &GroundSurfaces::clear_wrecks);
	ClassDB::bind_method(D_METHOD("add_wreck", "x", "z", "sine", "cosine", "half_x", "half_z"),
			&GroundSurfaces::add_wreck);
	ClassDB::bind_method(D_METHOD("in_the_way", "x0", "z0", "heading0", "x1", "z1", "heading1", "half_x", "half_z"),
			&GroundSurfaces::in_the_way);
}

void GroundSurfaces::setup(const Array &p_deck, const Array &p_runway, const PackedFloat64Array &p_segments,
		double p_bucket, const Array &p_sand) {
	has_carrier = p_deck.size() == 5;
	if (has_carrier) {
		deck_centre = p_deck[0];
		deck_right = p_deck[1];
		deck_forward = p_deck[2];
		deck_width = p_deck[3];
		deck_length = p_deck[4];
	}
	has_runway = p_runway.size() == 4;
	if (has_runway) {
		runway_threshold = p_runway[0];
		runway_heading = p_runway[1];
		runway_length = p_runway[2];
		runway_width = p_runway[3];
	}
	bucket = p_bucket;
	segments.assign(p_segments.size(), 0.0);
	for (int64_t i = 0; i < p_segments.size(); i++) {
		segments[i] = p_segments[i];
	}
	has_roads = !segments.empty();
	// ground_cover.gd's _add_segment: each segment filed in every bucket its
	// box, grown by its half width, reaches into.
	buckets.clear();
	const int64_t count = (int64_t)segments.size() / 5;
	for (int64_t index = 0; index < count; index++) {
		const double x0 = segments[index * 5];
		const double z0 = segments[index * 5 + 1];
		const double x1 = segments[index * 5 + 2];
		const double z1 = segments[index * 5 + 3];
		const double half = segments[index * 5 + 4];
		const int64_t lo_x = (int32_t)gd_floori((gd_minf(x0, x1) - half) / bucket);
		const int64_t lo_z = (int32_t)gd_floori((gd_minf(z0, z1) - half) / bucket);
		const int64_t hi_x = (int32_t)gd_floori((gd_maxf(x0, x1) + half) / bucket);
		const int64_t hi_z = (int32_t)gd_floori((gd_maxf(z0, z1) + half) / bucket);
		for (int64_t bx = lo_x; bx < hi_x + 1; bx++) {
			for (int64_t bz = lo_z; bz < hi_z + 1; bz++) {
				buckets[bucket_key(bx, bz)].push_back((int32_t)index);
			}
		}
	}
	sand.clear();
	for (int64_t s = 0; s < p_sand.size(); s++) {
		const Array strip = p_sand[s];
		Strip out;
		out.z0 = strip[0];
		out.dz = strip[1];
		const PackedFloat64Array from = strip[2];
		const PackedFloat64Array to = strip[3];
		out.from_x.assign(from.size(), 0.0);
		out.to_x.assign(to.size(), 0.0);
		for (int64_t i = 0; i < from.size(); i++) {
			out.from_x[i] = from[i];
		}
		for (int64_t i = 0; i < to.size(); i++) {
			out.to_x[i] = to[i];
		}
		sand.push_back(out);
	}
	has_sand = !sand.empty();
	deck_name = "deck";
	sea_name = "sea";
	runway_name = "runway";
	road_name = "road";
	sand_name = "sand";
	ground_name = "ground";
	crater_name = "crater";
}

void GroundSurfaces::clear_craters(double p_bucket) {
	crater_bucket = p_bucket;
	craters.clear();
	crater_buckets.clear();
}

// craters.gd's add: the crater filed in every bucket its box reaches.
void GroundSurfaces::add_crater(double x, double z, double p_radius) {
	const int32_t index = (int32_t)(craters.size() / 3);
	craters.push_back(x);
	craters.push_back(z);
	craters.push_back(p_radius);
	const int64_t lo_x = (int32_t)gd_floori((x - p_radius) / crater_bucket);
	const int64_t lo_z = (int32_t)gd_floori((z - p_radius) / crater_bucket);
	const int64_t hi_x = (int32_t)gd_floori((x + p_radius) / crater_bucket);
	const int64_t hi_z = (int32_t)gd_floori((z + p_radius) / crater_bucket);
	for (int64_t bx = lo_x; bx < hi_x + 1; bx++) {
		for (int64_t bz = lo_z; bz < hi_z + 1; bz++) {
			crater_buckets[bucket_key(bx, bz)].push_back(index);
		}
	}
}

bool GroundSurfaces::over_deck(double x, double z) const {
	if (!has_carrier) {
		return false;
	}
	const Vector3 d((real_t)(x - (double)deck_centre.x), 0.0, (real_t)(z - (double)deck_centre.z));
	return std::fabs((double)d.dot(deck_right)) <= deck_width * 0.5 &&
			std::fabs((double)d.dot(deck_forward)) <= deck_length * 0.5;
}

bool GroundSurfaces::on_runway(double x, double z) const {
	if (!has_runway) {
		return false;
	}
	const Vector3 d((real_t)(x - (double)runway_threshold.x), 0.0, (real_t)(z - (double)runway_threshold.z));
	const double along = d.dot(runway_heading);
	const double across = d.dot(runway_heading.cross(Vector3(0.0, 1.0, 0.0)).normalized());
	return along >= 0.0 && along <= runway_length && std::fabs(across) <= runway_width * 0.5;
}

bool GroundSurfaces::on_road(double x, double z) const {
	if (!has_roads) {
		return false;
	}
	const auto found = buckets.find(bucket_key((int32_t)gd_floori(x / bucket), (int32_t)gd_floori(z / bucket)));
	if (found == buckets.end()) {
		return false;
	}
	for (const int32_t index : found->second) {
		const int64_t b = (int64_t)index * 5;
		const double ax = segments[b];
		const double az = segments[b + 1];
		const double dx = segments[b + 2] - ax;
		const double dz = segments[b + 3] - az;
		const double half = segments[b + 4];
		const double length2 = dx * dx + dz * dz;
		double t = 0.0;
		if (length2 > 0.0) {
			t = gd_clampf(((x - ax) * dx + (z - az) * dz) / length2, 0.0, 1.0);
		}
		const double px = ax + dx * t - x;
		const double pz = az + dz * t - z;
		if (px * px + pz * pz <= half * half) {
			return true;
		}
	}
	return false;
}

bool GroundSurfaces::on_sand(double x, double z) const {
	if (!has_sand) {
		return false;
	}
	for (const Strip &strip : sand) {
		const int64_t size = (int64_t)strip.from_x.size();
		const double row = (z - strip.z0) / strip.dz;
		if (row < 0.0 || row > (double)(size - 1)) {
			continue;
		}
		int64_t i = (int64_t)row;
		if (size - 2 < i) {
			i = size - 2;
		}
		// GDScript reads a negative index from the end.
		const int64_t at = i < 0 ? i + size : i;
		const int64_t next = i + 1 < 0 ? i + 1 + size : i + 1;
		const int64_t to_size = (int64_t)strip.to_x.size();
		const int64_t to_at = i < 0 ? i + to_size : i;
		const int64_t to_next = i + 1 < 0 ? i + 1 + to_size : i + 1;
		const double u = row - (double)i;
		const double west = strip.from_x[at] + (strip.from_x[next] - strip.from_x[at]) * u;
		const double east = strip.to_x[to_at] + (strip.to_x[to_next] - strip.to_x[to_at]) * u;
		if (x >= west && x <= east) {
			return true;
		}
	}
	return false;
}

void GroundSurfaces::clear_wrecks() {
	wrecks.clear();
}

void GroundSurfaces::add_wreck(double x, double z, double s, double c, double half_x, double half_z) {
	wrecks.push_back(x);
	wrecks.push_back(z);
	wrecks.push_back(s);
	wrecks.push_back(c);
	wrecks.push_back(half_x);
	wrecks.push_back(half_z);
}

bool GroundSurfaces::in_the_way(double x0, double z0, double heading0, double x1, double z1, double heading1,
		double half_x, double half_z) const {
	if (wrecks.empty()) {
		return false;
	}
	const double s0 = UtilityFunctions::sin(heading0);
	const double c0 = UtilityFunctions::cos(heading0);
	const double s1 = UtilityFunctions::sin(heading1);
	const double c1 = UtilityFunctions::cos(heading1);
	const int64_t n = (int64_t)wrecks.size() / 6;
	for (int64_t w = 0; w < n; w++) {
		if (overlaps(w, x1, z1, s1, c1, half_x, half_z) && !overlaps(w, x0, z0, s0, c0, half_x, half_z)) {
			return true;
		}
	}
	return false;
}

bool GroundSurfaces::overlaps(int64_t w, double x, double z, double s, double c, double half_x, double half_z) const {
	const int64_t o = w * 6;
	const double dx = wrecks[o] - x;
	const double dz = wrecks[o + 1] - z;
	const double ws = wrecks[o + 2];
	const double wc = wrecks[o + 3];
	const double wx = wrecks[o + 4];
	const double wz = wrecks[o + 5];
	// Quick check: too far apart for the boxes' corners to meet.
	const double reach = std::sqrt(half_x * half_x + half_z * half_z) + std::sqrt(wx * wx + wz * wz);
	if (dx * dx + dz * dz > reach * reach) {
		return false;
	}
	// Each box's right (cos, sin) and ahead (sin, -cos).
	const double axes[4][2] = { { c, s }, { s, -c }, { wc, ws }, { ws, -wc } };
	for (int a = 0; a < 4; a++) {
		const double nx = axes[a][0];
		const double nz = axes[a][1];
		const double own = half_x * std::fabs(c * nx + s * nz) + half_z * std::fabs(s * nx - c * nz);
		const double theirs = wx * std::fabs(wc * nx + ws * nz) + wz * std::fabs(ws * nx - wc * nz);
		if (std::fabs(dx * nx + dz * nz) > own + theirs) {
			return false;
		}
	}
	return true;
}

// craters.gd's on: within the radius of a crater filed in this bucket.
bool GroundSurfaces::on_crater(double x, double z) const {
	if (craters.empty()) {
		return false;
	}
	const auto found = crater_buckets.find(
			bucket_key((int32_t)gd_floori(x / crater_bucket), (int32_t)gd_floori(z / crater_bucket)));
	if (found == crater_buckets.end()) {
		return false;
	}
	for (const int32_t index : found->second) {
		const int64_t b = (int64_t)index * 3;
		const double dx = x - craters[b];
		const double dz = z - craters[b + 1];
		const double r = craters[b + 2];
		if (dx * dx + dz * dz <= r * r) {
			return true;
		}
	}
	return false;
}

double GroundSurfaces::surface(double x, double z, const TerrainWalker *p_walker, int &r_surface, bool p_craters) const {
	if (over_deck(x, z)) {
		r_surface = SURFACE_DECK;
		return (double)deck_centre.y;
	}
	const double h = p_walker->height_at(x, z);
	if (h <= 0.5) {
		r_surface = SURFACE_SEA;
	} else if (on_runway(x, z)) {
		r_surface = SURFACE_RUNWAY;
	} else if (p_craters && on_crater(x, z)) {
		r_surface = SURFACE_CRATER;
	} else if (on_road(x, z)) {
		r_surface = SURFACE_ROAD;
	} else if (on_sand(x, z)) {
		r_surface = SURFACE_SAND;
	} else {
		r_surface = SURFACE_GROUND;
	}
	return h;
}

Array GroundSurfaces::surface_at(double x, double z, Object *p_walker) const {
	int code = SURFACE_GROUND;
	const double h = surface(x, z, Object::cast_to<TerrainWalker>(p_walker), code);
	return named(h, code);
}

Array GroundSurfaces::drive_surface_at(double x, double z, Object *p_walker) const {
	int code = SURFACE_GROUND;
	const double h = surface(x, z, Object::cast_to<TerrainWalker>(p_walker), code, true);
	return named(h, code);
}

Array GroundSurfaces::named(double p_height, int p_surface) const {
	Array out;
	out.push_back(p_height);
	switch (p_surface) {
		case SURFACE_DECK:
			out.push_back(deck_name);
			break;
		case SURFACE_SEA:
			out.push_back(sea_name);
			break;
		case SURFACE_RUNWAY:
			out.push_back(runway_name);
			break;
		case SURFACE_ROAD:
			out.push_back(road_name);
			break;
		case SURFACE_SAND:
			out.push_back(sand_name);
			break;
		case SURFACE_CRATER:
			out.push_back(crater_name);
			break;
		default:
			out.push_back(ground_name);
			break;
	}
	return out;
}
