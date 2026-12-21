// The sim terrain's swept collision (sim/world/terrain.gd's first_hit), in
// native code: the same walk, step for step, in the same number types, so it
// gives GDScript's answers to the bit. terrain.gd hands it its heights once
// and calls it for every path a body moves and every line of sight.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <cstdint>
#include <vector>

namespace godot {

class TerrainWalker : public RefCounted {
	GDCLASS(TerrainWalker, RefCounted)

	int64_t cells_x = 1;
	int64_t cells_z = 1;
	double origin_x = 0.0;
	double origin_z = 0.0;
	std::vector<float> heights;
	double max_height = 0.0;
	double edge_max = 0.0;
	int64_t blocks_x = 1;
	int64_t blocks_z = 1;
	std::vector<float> block_max;
	int64_t stride = 2;
	double inv_cell = 1.0;
	double block_size = 1.0;
	double min_x = 0.0;
	double max_x = 0.0;
	double min_z = 0.0;
	double max_z = 0.0;

	double walk_beyond(double x0, double y0, double z0, double dx, double dy, double dz, double s, double e) const;
	double walk_blocks(double x0, double y0, double z0, double dx, double dy, double dz, double s, double e) const;
	double walk_cells(double x0, double y0, double z0, double dx, double dy, double dz, double s, double e) const;

protected:
	static void _bind_methods();

public:
	// Takes terrain.gd's grid and the values its _setup worked out.
	void setup(const PackedFloat32Array &p_heights, int64_t p_cells_x, int64_t p_cells_z, double p_origin_x,
			double p_origin_z, double p_max_height, double p_edge_max, int64_t p_blocks_x, int64_t p_blocks_z,
			const PackedFloat32Array &p_block_max, double p_inv_cell, double p_block_size, double p_max_x,
			double p_max_z);
	double height_at(double x, double z) const;
	// The ground's upward normal at (x, z) (terrain.gd's normal_at).
	Vector3 normal_at(double x, double z) const;
	double first_hit(const Vector3 &p0, const Vector3 &p1, double clearance) const;
};

} // namespace godot
