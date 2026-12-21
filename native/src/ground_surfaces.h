// What lies under a point of the map (sim/world/structures.gd's surface_at,
// with sim/world/ground_cover.gd's roads and sand), in native code: the same
// checks in the same order and number types, so it gives GDScript's answers
// to the bit. structures.gd hands it the deck, the runway, the road segments
// and the sand strips whenever they change, and asks it for every vehicle,
// truck and jet over the ground each tick.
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
	String deck_name;
	String sea_name;
	String runway_name;
	String road_name;
	String sand_name;
	String ground_name;

	bool over_deck(double x, double z) const;
	bool on_runway(double x, double z) const;
	bool on_road(double x, double z) const;
	bool on_sand(double x, double z) const;

protected:
	static void _bind_methods();

public:
	// deck: [deck_centre, deck_right, deck_forward, deck_width, deck_length],
	// or empty for none. runway: [threshold, heading, length_m, width_m], or
	// empty. segments: ground_cover.gd's (x0, z0, x1, z1, half width each);
	// bucket: its BUCKET. sand: [[z0, dz, from_x, to_x], ...].
	void setup(const Array &p_deck, const Array &p_runway, const PackedFloat64Array &p_segments, double p_bucket,
			const Array &p_sand);
	// [height, surface name] under (x, z), over the walker's terrain.
	Array surface_at(double x, double z, Object *p_walker) const;
	// The height under (x, z), with the surface's number in r_surface.
	double surface(double x, double z, const TerrainWalker *p_walker, int &r_surface) const;
};

} // namespace godot
