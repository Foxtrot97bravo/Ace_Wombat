## The sim terrain: a heightfield that everything collides with and that
## blocks radar and line of sight.
##
## The surface is exact and simple. Every grid cell is two flat triangles,
## split along the diagonal from its (x, z) corner to its (x + 1, z + 1)
## corner. The renderer draws the same triangles, so what you see is what you
## hit. Beyond the grid's edges, the edge heights carry on.
##
## Swept collision: `first_hit` checks the whole path a body moved in a tick,
## so nothing can skip through a ridge however fast it goes. With the native
## module loaded (sim/native.gd), the walk runs in C++ (TerrainWalker), giving
## the GDScript walk's answers to the bit; walk_first_hit is the GDScript walk.
extends RefCounted

const Native = preload("res://sim/native.gd")

const MAGIC: int = 0x52545741  # "AWTR"
const VERSION: int = 1
## Cells per side of a block. Each block stores its highest point, so long
## lines of sight skip whole blocks they pass over.
const BLOCK_CELLS: int = 16

var cells_x: int = 1
var cells_z: int = 1
var cell_size: float = 1.0
var origin_x: float = 0.0
var origin_z: float = 0.0
## (cells_z + 1) rows of (cells_x + 1) heights, row by row along +Z.
var heights := PackedFloat32Array()
var max_height: float = 0.0
var edge_max: float = 0.0
var blocks_x: int = 1
var blocks_z: int = 1
var block_max := PackedFloat32Array()

var _stride: int = 2
var _inv_cell: float = 1.0
var _block_size: float = 1.0
var _min_x: float = 0.0
var _max_x: float = 0.0
var _min_z: float = 0.0
var _max_z: float = 0.0
## The native walk, or null to walk in GDScript.
var _walker: Object = null


## Flat ground at one height, everywhere.
func make_flat(height: float) -> void:
	cells_x = 1
	cells_z = 1
	cell_size = 1.0
	origin_x = -0.5
	origin_z = -0.5
	heights = PackedFloat32Array([height, height, height, height])
	_setup()


## Loads a terrain file written by tools/make_test_range_terrain.py.
func load_file(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Can't open terrain file %s" % path)
		return false
	if file.get_32() != MAGIC or file.get_32() != VERSION:
		push_error("%s is not a version %d terrain file" % [path, VERSION])
		return false
	cells_x = file.get_32()
	cells_z = file.get_32()
	cell_size = file.get_float()
	origin_x = file.get_float()
	origin_z = file.get_float()
	var count: int = (cells_x + 1) * (cells_z + 1)
	heights = file.get_buffer(count * 4).to_float32_array()
	if heights.size() != count:
		push_error("%s is cut short" % path)
		return false
	_setup()
	return true


func _setup() -> void:
	_stride = cells_x + 1
	_inv_cell = 1.0 / cell_size
	_min_x = origin_x
	_min_z = origin_z
	_max_x = origin_x + cells_x * cell_size
	_max_z = origin_z + cells_z * cell_size
	max_height = -INF
	for h in heights:
		max_height = maxf(max_height, h)
	edge_max = -INF
	for i in _stride:
		edge_max = maxf(edge_max, maxf(heights[i], heights[cells_z * _stride + i]))
	for j in cells_z + 1:
		edge_max = maxf(edge_max, maxf(heights[j * _stride], heights[j * _stride + cells_x]))
	blocks_x = ceili(float(cells_x) / BLOCK_CELLS)
	blocks_z = ceili(float(cells_z) / BLOCK_CELLS)
	_block_size = BLOCK_CELLS * cell_size
	block_max = PackedFloat32Array()
	block_max.resize(blocks_x * blocks_z)
	for bz in blocks_z:
		var j0: int = bz * BLOCK_CELLS
		var j1: int = mini(j0 + BLOCK_CELLS, cells_z)
		for bx in blocks_x:
			var i0: int = bx * BLOCK_CELLS
			var i1: int = mini(i0 + BLOCK_CELLS, cells_x)
			var top: float = -INF
			for j in range(j0, j1 + 1):
				var row: int = j * _stride
				for i in range(i0, i1 + 1):
					top = maxf(top, heights[row + i])
			block_max[bz * blocks_x + bx] = top
	_walker = Native.terrain_walker()
	if _walker != null:
		_walker.setup(heights, cells_x, cells_z, origin_x, origin_z, max_height, edge_max, blocks_x, blocks_z,
			block_max, _inv_cell, _block_size, _max_x, _max_z)


## The ground height under a point.
func height_at(x: float, z: float) -> float:
	var gx: float = (x - origin_x) * _inv_cell
	var gz: float = (z - origin_z) * _inv_cell
	if gx < 0.0:
		gx = 0.0
	elif gx > cells_x:
		gx = cells_x
	if gz < 0.0:
		gz = 0.0
	elif gz > cells_z:
		gz = cells_z
	var ix: int = int(gx)
	var iz: int = int(gz)
	if ix >= cells_x:
		ix = cells_x - 1
	if iz >= cells_z:
		iz = cells_z - 1
	var u: float = gx - ix
	var v: float = gz - iz
	var b: int = iz * _stride + ix
	var h00: float = heights[b]
	if u >= v:
		var h10: float = heights[b + 1]
		return h00 + (h10 - h00) * u + (heights[b + _stride + 1] - h10) * v
	var h01: float = heights[b + _stride]
	return h00 + (heights[b + _stride + 1] - h01) * u + (h01 - h00) * v


## The surface's upward normal under a point.
func normal_at(x: float, z: float) -> Vector3:
	var gx: float = clampf((x - origin_x) * _inv_cell, 0.0, cells_x)
	var gz: float = clampf((z - origin_z) * _inv_cell, 0.0, cells_z)
	var ix: int = mini(int(gx), cells_x - 1)
	var iz: int = mini(int(gz), cells_z - 1)
	var b: int = iz * _stride + ix
	var slope_x: float
	var slope_z: float
	if gx - ix >= gz - iz:
		slope_x = heights[b + 1] - heights[b]
		slope_z = heights[b + _stride + 1] - heights[b + 1]
	else:
		slope_x = heights[b + _stride + 1] - heights[b + _stride]
		slope_z = heights[b + _stride] - heights[b]
	return Vector3(-slope_x * _inv_cell, 1.0, -slope_z * _inv_cell).normalized()


## Swept collision. Returns the fraction of the way from p0 to p1 where the
## path first touches the ground, or -1.0 if it never does. With a clearance,
## the path touches when it comes within that height of the ground.
func first_hit(p0: Vector3, p1: Vector3, clearance: float = 0.0) -> float:
	if _walker != null:
		return _walker.first_hit(p0, p1, clearance)
	return walk_first_hit(p0, p1, clearance)


## The same walk in GDScript.
func walk_first_hit(p0: Vector3, p1: Vector3, clearance: float = 0.0) -> float:
	var x0: float = p0.x
	var y0: float = p0.y - clearance
	var z0: float = p0.z
	var dx: float = p1.x - x0
	var dy: float = p1.y - clearance - y0
	var dz: float = p1.z - z0
	if minf(y0, y0 + dy) > max_height:
		return -1.0
	# Clip the path to the grid. Beyond the edges, the edge heights carry on.
	var t_in: float = 0.0
	var t_out: float = 1.0
	var over_grid: bool = true
	if dx == 0.0:
		over_grid = x0 >= _min_x and x0 <= _max_x
	else:
		var a: float = (_min_x - x0) / dx
		var b: float = (_max_x - x0) / dx
		t_in = maxf(t_in, minf(a, b))
		t_out = minf(t_out, maxf(a, b))
	if dz == 0.0:
		over_grid = over_grid and z0 >= _min_z and z0 <= _max_z
	else:
		var a: float = (_min_z - z0) / dz
		var b: float = (_max_z - z0) / dz
		t_in = maxf(t_in, minf(a, b))
		t_out = minf(t_out, maxf(a, b))
	if not over_grid or t_in > t_out:
		return _walk_beyond(x0, y0, z0, dx, dy, dz, 0.0, 1.0)
	var t: float
	if t_in > 0.0:
		t = _walk_beyond(x0, y0, z0, dx, dy, dz, 0.0, t_in)
		if t >= 0.0:
			return t
	t = _walk_blocks(x0, y0, z0, dx, dy, dz, t_in, t_out)
	if t >= 0.0:
		return t
	if t_out < 1.0:
		return _walk_beyond(x0, y0, z0, dx, dy, dz, t_out, 1.0)
	return -1.0


## True when nothing solid lies on the straight line between two points.
func line_of_sight(a: Vector3, b: Vector3) -> bool:
	return first_hit(a, b) < 0.0


func _walk_beyond(x0: float, y0: float, z0: float, dx: float, dy: float, dz: float, s: float, e: float) -> float:
	if minf(y0 + dy * s, y0 + dy * e) > edge_max:
		return -1.0
	return _walk_cells(x0, y0, z0, dx, dy, dz, s, e)


## Splits the part of the path over the grid at block edges, and skips every
## block the path stays above.
func _walk_blocks(x0: float, y0: float, z0: float, dx: float, dy: float, dz: float, s: float, e: float) -> float:
	var breaks := PackedFloat64Array([s, e])
	var span: float = e - s
	if dx != 0.0:
		var ga: float = (x0 + dx * s - origin_x) / _block_size
		var gb: float = (x0 + dx * e - origin_x) / _block_size
		for k in range(maxi(ceili(minf(ga, gb)), 1), mini(floori(maxf(ga, gb)), blocks_x - 1) + 1):
			var t: float = s + span * (k - ga) / (gb - ga)
			if t > s and t < e:
				breaks.append(t)
	if dz != 0.0:
		var ga: float = (z0 + dz * s - origin_z) / _block_size
		var gb: float = (z0 + dz * e - origin_z) / _block_size
		for k in range(maxi(ceili(minf(ga, gb)), 1), mini(floori(maxf(ga, gb)), blocks_z - 1) + 1):
			var t: float = s + span * (k - ga) / (gb - ga)
			if t > s and t < e:
				breaks.append(t)
	if breaks.size() > 2:
		breaks.sort()
	for i in range(1, breaks.size()):
		var a: float = breaks[i - 1]
		var b: float = breaks[i]
		var mid: float = 0.5 * (a + b)
		var bx: int = clampi(int((x0 + dx * mid - origin_x) / _block_size), 0, blocks_x - 1)
		var bz: int = clampi(int((z0 + dz * mid - origin_z) / _block_size), 0, blocks_z - 1)
		if minf(y0 + dy * a, y0 + dy * b) > block_max[bz * blocks_x + bx]:
			continue
		var t: float = _walk_cells(x0, y0, z0, dx, dy, dz, a, b)
		if t >= 0.0:
			return t
	return -1.0


## The exact walk. Over one triangle the ground is a plane, so the gap between
## the path and the ground changes linearly. Splitting the path wherever it
## crosses a grid line or a cell diagonal leaves pieces that each lie over one
## triangle, so checking the gap at every split point finds the first touch
## exactly.
func _walk_cells(x0: float, y0: float, z0: float, dx: float, dy: float, dz: float, s: float, e: float) -> float:
	var breaks := PackedFloat64Array([s, e])
	var span: float = e - s
	var gxs: float = (x0 + dx * s - origin_x) * _inv_cell
	var gxe: float = (x0 + dx * e - origin_x) * _inv_cell
	var gzs: float = (z0 + dz * s - origin_z) * _inv_cell
	var gze: float = (z0 + dz * e - origin_z) * _inv_cell
	if gxs != gxe:
		for i in range(maxi(ceili(minf(gxs, gxe)), 0), mini(floori(maxf(gxs, gxe)), cells_x) + 1):
			var t: float = s + span * (i - gxs) / (gxe - gxs)
			if t > s and t < e:
				breaks.append(t)
	if gzs != gze:
		for j in range(maxi(ceili(minf(gzs, gze)), 0), mini(floori(maxf(gzs, gze)), cells_z) + 1):
			var t: float = s + span * (j - gzs) / (gze - gzs)
			if t > s and t < e:
				breaks.append(t)
	var ds: float = gxs - gzs
	var de: float = gxe - gze
	if ds != de:
		for k in range(ceili(minf(ds, de)), floori(maxf(ds, de)) + 1):
			var t: float = s + span * (k - ds) / (de - ds)
			if t > s and t < e:
				breaks.append(t)
	if breaks.size() > 2:
		breaks.sort()
	var prev_t: float = s
	var prev_gap: float = y0 + dy * s - height_at(x0 + dx * s, z0 + dz * s)
	if prev_gap <= 0.0:
		return s
	for i in range(1, breaks.size()):
		var t: float = breaks[i]
		var gap: float = y0 + dy * t - height_at(x0 + dx * t, z0 + dz * t)
		if gap <= 0.0:
			return prev_t + (t - prev_t) * prev_gap / (prev_gap - gap)
		prev_t = t
		prev_gap = gap
	return -1.0
