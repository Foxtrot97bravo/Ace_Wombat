// The sim terrain's swept collision, ported line for line from
// sim/world/terrain.gd. GDScript works its floats in 64 bits and reads the
// heights and a Vector3's parts in 32, so this does too, in the same order;
// min and max pick as Godot's do. Keep the two in step: a change to one is a
// change to both, and the native terrain test checks they agree to the bit.
#include "terrain_walker.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>

using namespace godot;

namespace {

const int64_t BLOCK_CELLS = 16;

inline double gd_minf(double a, double b) {
	return a < b ? a : b;
}

inline double gd_maxf(double a, double b) {
	return a > b ? a : b;
}

inline int64_t gd_mini(int64_t a, int64_t b) {
	return a < b ? a : b;
}

inline int64_t gd_maxi(int64_t a, int64_t b) {
	return a > b ? a : b;
}

inline int64_t gd_clampi(int64_t v, int64_t lo, int64_t hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

inline int64_t gd_ceili(double x) {
	return (int64_t)std::ceil(x);
}

inline int64_t gd_floori(double x) {
	return (int64_t)std::floor(x);
}

// Scratch for the split points of a walk, reused across calls.
thread_local std::vector<double> block_breaks;
thread_local std::vector<double> cell_breaks;

} // namespace

void TerrainWalker::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "heights", "cells_x", "cells_z", "origin_x", "origin_z", "max_height",
								 "edge_max", "blocks_x", "blocks_z", "block_max", "inv_cell", "block_size", "max_x",
								 "max_z"),
			&TerrainWalker::setup);
	ClassDB::bind_method(D_METHOD("height_at", "x", "z"), &TerrainWalker::height_at);
	ClassDB::bind_method(D_METHOD("normal_at", "x", "z"), &TerrainWalker::normal_at);
	ClassDB::bind_method(D_METHOD("first_hit", "p0", "p1", "clearance"), &TerrainWalker::first_hit);
}

void TerrainWalker::setup(const PackedFloat32Array &p_heights, int64_t p_cells_x, int64_t p_cells_z,
		double p_origin_x, double p_origin_z, double p_max_height, double p_edge_max, int64_t p_blocks_x,
		int64_t p_blocks_z, const PackedFloat32Array &p_block_max, double p_inv_cell, double p_block_size,
		double p_max_x, double p_max_z) {
	cells_x = p_cells_x;
	cells_z = p_cells_z;
	origin_x = p_origin_x;
	origin_z = p_origin_z;
	heights.assign(p_heights.ptr(), p_heights.ptr() + p_heights.size());
	max_height = p_max_height;
	edge_max = p_edge_max;
	blocks_x = p_blocks_x;
	blocks_z = p_blocks_z;
	block_max.assign(p_block_max.ptr(), p_block_max.ptr() + p_block_max.size());
	stride = cells_x + 1;
	inv_cell = p_inv_cell;
	block_size = p_block_size;
	min_x = origin_x;
	min_z = origin_z;
	max_x = p_max_x;
	max_z = p_max_z;
}

double TerrainWalker::height_at(double x, double z) const {
	double gx = (x - origin_x) * inv_cell;
	double gz = (z - origin_z) * inv_cell;
	if (gx < 0.0) {
		gx = 0.0;
	} else if (gx > (double)cells_x) {
		gx = (double)cells_x;
	}
	if (gz < 0.0) {
		gz = 0.0;
	} else if (gz > (double)cells_z) {
		gz = (double)cells_z;
	}
	int64_t ix = (int64_t)gx;
	int64_t iz = (int64_t)gz;
	if (ix >= cells_x) {
		ix = cells_x - 1;
	}
	if (iz >= cells_z) {
		iz = cells_z - 1;
	}
	double u = gx - (double)ix;
	double v = gz - (double)iz;
	int64_t b = iz * stride + ix;
	double h00 = heights[b];
	if (u >= v) {
		double h10 = heights[b + 1];
		return h00 + (h10 - h00) * u + ((double)heights[b + stride + 1] - h10) * v;
	}
	double h01 = heights[b + stride];
	return h00 + ((double)heights[b + stride + 1] - h01) * u + (h01 - h00) * v;
}

Vector3 TerrainWalker::normal_at(double x, double z) const {
	double gx = (x - origin_x) * inv_cell;
	gx = gx < 0.0 ? 0.0 : (gx > (double)cells_x ? (double)cells_x : gx);
	double gz = (z - origin_z) * inv_cell;
	gz = gz < 0.0 ? 0.0 : (gz > (double)cells_z ? (double)cells_z : gz);
	const int64_t ix = gd_mini((int64_t)gx, cells_x - 1);
	const int64_t iz = gd_mini((int64_t)gz, cells_z - 1);
	const int64_t b = iz * stride + ix;
	double slope_x;
	double slope_z;
	if (gx - (double)ix >= gz - (double)iz) {
		slope_x = (double)heights[b + 1] - (double)heights[b];
		slope_z = (double)heights[b + stride + 1] - (double)heights[b + 1];
	} else {
		slope_x = (double)heights[b + stride + 1] - (double)heights[b + stride];
		slope_z = (double)heights[b + stride] - (double)heights[b];
	}
	return Vector3((real_t)(-slope_x * inv_cell), 1.0, (real_t)(-slope_z * inv_cell)).normalized();
}

double TerrainWalker::first_hit(const Vector3 &p0, const Vector3 &p1, double clearance) const {
	double x0 = p0.x;
	double y0 = (double)p0.y - clearance;
	double z0 = p0.z;
	double dx = (double)p1.x - x0;
	double dy = (double)p1.y - clearance - y0;
	double dz = (double)p1.z - z0;
	if (gd_minf(y0, y0 + dy) > max_height) {
		return -1.0;
	}
	// Clip the path to the grid. Beyond the edges, the edge heights carry on.
	double t_in = 0.0;
	double t_out = 1.0;
	bool over_grid = true;
	if (dx == 0.0) {
		over_grid = x0 >= min_x && x0 <= max_x;
	} else {
		double a = (min_x - x0) / dx;
		double b = (max_x - x0) / dx;
		t_in = gd_maxf(t_in, gd_minf(a, b));
		t_out = gd_minf(t_out, gd_maxf(a, b));
	}
	if (dz == 0.0) {
		over_grid = over_grid && z0 >= min_z && z0 <= max_z;
	} else {
		double a = (min_z - z0) / dz;
		double b = (max_z - z0) / dz;
		t_in = gd_maxf(t_in, gd_minf(a, b));
		t_out = gd_minf(t_out, gd_maxf(a, b));
	}
	if (!over_grid || t_in > t_out) {
		return walk_beyond(x0, y0, z0, dx, dy, dz, 0.0, 1.0);
	}
	double t;
	if (t_in > 0.0) {
		t = walk_beyond(x0, y0, z0, dx, dy, dz, 0.0, t_in);
		if (t >= 0.0) {
			return t;
		}
	}
	t = walk_blocks(x0, y0, z0, dx, dy, dz, t_in, t_out);
	if (t >= 0.0) {
		return t;
	}
	if (t_out < 1.0) {
		return walk_beyond(x0, y0, z0, dx, dy, dz, t_out, 1.0);
	}
	return -1.0;
}

double TerrainWalker::walk_beyond(double x0, double y0, double z0, double dx, double dy, double dz, double s,
		double e) const {
	if (gd_minf(y0 + dy * s, y0 + dy * e) > edge_max) {
		return -1.0;
	}
	return walk_cells(x0, y0, z0, dx, dy, dz, s, e);
}

double TerrainWalker::walk_blocks(double x0, double y0, double z0, double dx, double dy, double dz, double s,
		double e) const {
	std::vector<double> &breaks = block_breaks;
	breaks.clear();
	breaks.push_back(s);
	breaks.push_back(e);
	double span = e - s;
	if (dx != 0.0) {
		double ga = (x0 + dx * s - origin_x) / block_size;
		double gb = (x0 + dx * e - origin_x) / block_size;
		int64_t last = gd_mini(gd_floori(gd_maxf(ga, gb)), blocks_x - 1);
		for (int64_t k = gd_maxi(gd_ceili(gd_minf(ga, gb)), 1); k <= last; k++) {
			double t = s + span * ((double)k - ga) / (gb - ga);
			if (t > s && t < e) {
				breaks.push_back(t);
			}
		}
	}
	if (dz != 0.0) {
		double ga = (z0 + dz * s - origin_z) / block_size;
		double gb = (z0 + dz * e - origin_z) / block_size;
		int64_t last = gd_mini(gd_floori(gd_maxf(ga, gb)), blocks_z - 1);
		for (int64_t k = gd_maxi(gd_ceili(gd_minf(ga, gb)), 1); k <= last; k++) {
			double t = s + span * ((double)k - ga) / (gb - ga);
			if (t > s && t < e) {
				breaks.push_back(t);
			}
		}
	}
	if (breaks.size() > 2) {
		std::sort(breaks.begin(), breaks.end());
	}
	// The cells' walk has scratch of its own, so this one stands while it runs.
	for (size_t i = 1; i < breaks.size(); i++) {
		double a = breaks[i - 1];
		double b = breaks[i];
		double mid = 0.5 * (a + b);
		int64_t bx = gd_clampi((int64_t)((x0 + dx * mid - origin_x) / block_size), 0, blocks_x - 1);
		int64_t bz = gd_clampi((int64_t)((z0 + dz * mid - origin_z) / block_size), 0, blocks_z - 1);
		if (gd_minf(y0 + dy * a, y0 + dy * b) > (double)block_max[bz * blocks_x + bx]) {
			continue;
		}
		double t = walk_cells(x0, y0, z0, dx, dy, dz, a, b);
		if (t >= 0.0) {
			return t;
		}
	}
	return -1.0;
}

double TerrainWalker::walk_cells(double x0, double y0, double z0, double dx, double dy, double dz, double s,
		double e) const {
	std::vector<double> &breaks = cell_breaks;
	breaks.clear();
	breaks.push_back(s);
	breaks.push_back(e);
	double span = e - s;
	double gxs = (x0 + dx * s - origin_x) * inv_cell;
	double gxe = (x0 + dx * e - origin_x) * inv_cell;
	double gzs = (z0 + dz * s - origin_z) * inv_cell;
	double gze = (z0 + dz * e - origin_z) * inv_cell;
	if (gxs != gxe) {
		int64_t last = gd_mini(gd_floori(gd_maxf(gxs, gxe)), cells_x);
		for (int64_t i = gd_maxi(gd_ceili(gd_minf(gxs, gxe)), 0); i <= last; i++) {
			double t = s + span * ((double)i - gxs) / (gxe - gxs);
			if (t > s && t < e) {
				breaks.push_back(t);
			}
		}
	}
	if (gzs != gze) {
		int64_t last = gd_mini(gd_floori(gd_maxf(gzs, gze)), cells_z);
		for (int64_t j = gd_maxi(gd_ceili(gd_minf(gzs, gze)), 0); j <= last; j++) {
			double t = s + span * ((double)j - gzs) / (gze - gzs);
			if (t > s && t < e) {
				breaks.push_back(t);
			}
		}
	}
	double ds = gxs - gzs;
	double de = gxe - gze;
	if (ds != de) {
		int64_t last = gd_floori(gd_maxf(ds, de));
		for (int64_t k = gd_ceili(gd_minf(ds, de)); k <= last; k++) {
			double t = s + span * ((double)k - ds) / (de - ds);
			if (t > s && t < e) {
				breaks.push_back(t);
			}
		}
	}
	if (breaks.size() > 2) {
		std::sort(breaks.begin(), breaks.end());
	}
	double prev_t = s;
	double prev_gap = y0 + dy * s - height_at(x0 + dx * s, z0 + dz * s);
	if (prev_gap <= 0.0) {
		return s;
	}
	for (size_t i = 1; i < breaks.size(); i++) {
		double t = breaks[i];
		double gap = y0 + dy * t - height_at(x0 + dx * t, z0 + dz * t);
		if (gap <= 0.0) {
			return prev_t + (t - prev_t) * prev_gap / (prev_gap - gap);
		}
		prev_t = t;
		prev_gap = gap;
	}
	return -1.0;
}
