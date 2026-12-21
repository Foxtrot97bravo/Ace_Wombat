// What lies under a point of the map (sim/world/structures.gd's surface_at,
// with sim/world/ground_cover.gd's roads and sand), in native code: the same
// checks in the same order and number types, so it gives GDScript's answers
// to the bit. structures.gd hands it the deck, the runway, the road segments
// and the sand strips whenever they change, and asks it for every vehicle,
// truck and jet over the ground each tick. It hands it the craters too
// (sim/world/craters.gd), one at a time as bursts leave them; only a vehicle
// driving finds a crater under it. And it hands it the wrecks' footprints
// (sim/world/wrecks.gd), which a vehicle driving can't go into.
#pragma once

#include "terrain_walker.h"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <cstdint>
#include <unordered_map>
#include <vector>

namespace godot {

// The surfaces, by number, in the order surface() tells them.
enum Surface {
	SURFACE_DECK,
	SURFACE_SEA,
	SURFACE_RUNWAY,
	SURFACE_ROAD,
	SURFACE_SAND,
	SURFACE_GROUND,
	SURFACE_CRATER,
	SURFACE_COUNT,
};

class GroundSurfaces : public RefCounted {
	GDCLASS(GroundSurfaces, RefCounted)

	struct Strip {
		double z0 = 0.0;
		double dz = 1.0;
		std::vector<double> from_x;
		std::vector<double> to_x;
	};

	bool has_carrier = false;
	Vector3 deck_centre;
	Vector3 deck_right;
	Vector3 deck_forward;
	double deck_width = 0.0;
	double deck_length = 0.0;
	bool has_runway = false;
	Vector3 runway_threshold;
	Vector3 runway_heading;
	double runway_length = 0.0;
	double runway_width = 0.0;
	bool has_roads = false;
	double bucket = 100.0;
	std::vector<double> segments;
	std::unordered_map<int64_t, std::vector<int32_t>> buckets;
	bool has_sand = false;
	std::vector<Strip> sand;
	double crater_bucket = 25.0;
	std::vector<double> craters;
	std::unordered_map<int64_t, std::vector<int32_t>> crater_buckets;
	// wrecks.gd's FIELDS numbers for each wreck.
	std::vector<double> wrecks;
	String deck_name;
	String sea_name;
	String runway_name;
	String road_name;
	String sand_name;
	String ground_name;
	String crater_name;

	bool over_deck(double x, double z) const;
	bool on_runway(double x, double z) const;
	bool on_road(double x, double z) const;
	bool on_sand(double x, double z) const;
	bool on_crater(double x, double z) const;
	bool overlaps(int64_t w, double x, double z, double s, double c, double half_x, double half_z) const;
	Array named(double p_height, int p_surface) const;

protected:
	static void _bind_methods();

public:
	// deck: [deck_centre, deck_right, deck_forward, deck_width, deck_length],
	// or empty for none. runway: [threshold, heading, length_m, width_m], or
	// empty. segments: ground_cover.gd's (x0, z0, x1, z1, half width each);
	// bucket: its BUCKET. sand: [[z0, dz, from_x, to_x], ...].
	void setup(const Array &p_deck, const Array &p_runway, const PackedFloat64Array &p_segments, double p_bucket,
			const Array &p_sand);
	// Forgets every crater; craters.gd files them in buckets this wide.
	void clear_craters(double p_bucket);
	// A crater of this radius about (x, z), after the others.
	void add_crater(double x, double z, double p_radius);
	// Forgets every wreck.
	void clear_wrecks();
	// A wreck's footprint, after the others: its ground point, the sine and
	// cosine of its heading, its half width and half length.
	void add_wreck(double x, double z, double s, double c, double half_x, double half_z);
	// wrecks.gd's in_the_way: whether a footprint moving from one place and
	// heading to another goes into a wreck it wasn't touching before.
	bool in_the_way(double x0, double z0, double heading0, double x1, double z1, double heading1, double half_x,
			double half_z) const;
	// [height, surface name] under (x, z), over the walker's terrain.
	Array surface_at(double x, double z, Object *p_walker) const;
	// The same for a vehicle driving there: "crater" where a crater lies on a
	// road, sand or open ground (structures.gd's drive_surface_at).
	Array drive_surface_at(double x, double z, Object *p_walker) const;
	// The height under (x, z), with the surface's number in r_surface; with
	// p_craters, a crater on a road, sand or open ground is SURFACE_CRATER.
	double surface(double x, double z, const TerrainWalker *p_walker, int &r_surface, bool p_craters = false) const;
};

} // namespace godot
