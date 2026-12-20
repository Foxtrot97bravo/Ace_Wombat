"""Builds the Front Line map: data/terrain/front_line.terrain and data/maps/front_line.json.

Run once; the game loads the files, so the map never changes unless this
script is run again. Usage: python3 tools/make_front_line_terrain.py [--preview out.png]

A carrier-against-airbase map (True Star, Front Line), 36 km east to west and
24 km north to south (Godot axes: +X east, -Z north):
  - the sea along the west, about a fifth of the map: the carrier side starts
    there and the land side holds all the land, the rest
  - a landing beach in a bay, the one long gentle stretch of a coast that is
    otherwise low cliffs to the north and high cliffs to the south
  - the coast road, north from the beach along the cliff tops, then inland up
    a river valley to the central plain
  - the canyon road, east from the beach through a winding canyon in the
    coastal ridge, up onto the central plain
  - the plain road, north to south across the plain, joining the two
  - roads laid on graded beds, never steeper than 7%, meeting level where
    they join
  - a central plain at about 300 m with mesas to hide behind
  - the airbase deep in the land side's ground, with its runway running north
  - mountains behind the airbase
  - the carrier's waters offshore, and the supply lane its supply ship sails
    up the coast from the south-west
"""
import json
import struct
import sys

import numpy as np

CELL = 32.0
CELLS_X = 1125  # 36 km
CELLS_Z = 750  # 24 km
ORIGIN_X = -18000.0
ORIGIN_Z = -12000.0
MAGIC = 0x52545741  # "AWTR"
VERSION = 1

AIRBASE = (8500.0, 300.0, 0.0)  # centre of the runway, and the pad's height
RUNWAY_LENGTH = 2400.0
RUNWAY_WIDTH = 45.0
BEACH_Z = 1500.0  # the middle of the landing beach
CARRIER_START = (-15500.0, 1500.0)
ROAD_GRADE = 0.07  # the steepest a road may climb
ROAD_HALF_WIDTH = 5.0
# The road bed: flattened either side of the road's centre line far enough
# that every terrain triangle the road crosses (cells are 32 m, 45 m across
# the diagonal) lies wholly in it, then blended back into the ground.
ROAD_FLAT_M = 50.0
ROAD_BLEND_M = 140.0


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _hash(ix, iz, seed):
    """A 32-bit hash of lattice points, for gradient noise."""
    h = (ix.astype(np.uint64) * np.uint64(0x9E3779B1)) ^ (iz.astype(np.uint64) * np.uint64(0x85EBCA77)) \
        ^ np.uint64((seed * 0xC2B2AE3D) & 0xFFFFFFFF)
    h = h & np.uint64(0xFFFFFFFF)
    h ^= h >> np.uint64(15)
    h = (h * np.uint64(0x2C1B3C6D)) & np.uint64(0xFFFFFFFF)
    h ^= h >> np.uint64(12)
    h = (h * np.uint64(0x297A2D39)) & np.uint64(0xFFFFFFFF)
    h ^= h >> np.uint64(15)
    return h


def perlin(x, z, scale, seed):
    """Gradient noise on a lattice of the given scale, about -1 to 1."""
    gx = x / scale
    gz = z / scale
    x0 = np.floor(gx)
    z0 = np.floor(gz)
    fx = gx - x0
    fz = gz - z0
    ix = x0.astype(np.int64) + 1000000
    iz = z0.astype(np.int64) + 1000000

    def corner(dx, dz):
        angle = _hash(ix + dx, iz + dz, seed).astype(np.float64) * (2.0 * np.pi / 4294967296.0)
        return np.cos(angle) * (fx - dx) + np.sin(angle) * (fz - dz)

    u = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
    v = fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0)
    a = corner(0, 0) + (corner(1, 0) - corner(0, 0)) * u
    b = corner(0, 1) + (corner(1, 1) - corner(0, 1)) * u
    return (a + (b - a) * v) * 1.41421356


def fbm(x, z, scale, octaves, seed, gain=0.5):
    total = np.zeros_like(x)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        total += amp * perlin(x, z, scale / (2.0 ** o), seed + 17 * o)
        norm += amp
        amp *= gain
    return total / norm


def ridged(x, z, scale, octaves, seed):
    """Ridged noise, 0 to 1: sharp crests and branching spurs, for mountains."""
    total = np.zeros_like(x)
    amp = 1.0
    weight = np.ones_like(x)
    norm = 0.0
    for o in range(octaves):
        n = 1.0 - np.abs(perlin(x, z, scale / (2.0 ** o), seed + 31 * o))
        n = n * n * weight
        weight = np.clip(n * 1.6, 0.0, 1.0)
        total += amp * n
        norm += amp
        amp *= 0.5
    return total / norm


def coast_x(z):
    """Where the land meets the sea, by z: a ragged coast about 11 km west of
    the middle, with headlands and coves, pushed in by the bay at the beach
    and by the river's mouth."""
    z = np.asarray(z, dtype=np.float64)
    x = -11000.0 + 380.0 * np.sin(z / 2300.0 + 0.7) + 210.0 * np.sin(z / 830.0 + 2.1) + 90.0 * np.sin(z / 310.0 + 0.4)
    x += 1150.0 * np.exp(-(((z - BEACH_Z) / 1400.0) ** 4))
    x += 450.0 * np.exp(-(((z + 8500.0) / 500.0) ** 4))
    return x


def beachness(z):
    """1 along the landing beach, a little at the river's mouth, 0 on the cliffs."""
    z = np.asarray(z, dtype=np.float64)
    return np.maximum(np.exp(-(((z - BEACH_Z) / 1250.0) ** 4)), 0.6 * np.exp(-(((z + 8500.0) / 380.0) ** 4)))


def ridge_x(z):
    """The coastal ridge's spine, by z: it swings west to meet the sea south of the bay."""
    z = np.asarray(z, dtype=np.float64)
    return -5700.0 + 450.0 * np.sin(z / 2600.0 + 1.2) - 2700.0 * smoothstep(4500.0, 8000.0, z)


def ridge_half_width(z):
    """Half the ridge's width: broadest where the canyon cuts through it."""
    z = np.asarray(z, dtype=np.float64)
    return 1900.0 + 1300.0 * np.exp(-(((z - BEACH_Z) / 2600.0) ** 2))


def canyon_z(x):
    """The canyon's floor centre line through the ridge, by x."""
    x = np.asarray(x, dtype=np.float64)
    return BEACH_Z + 330.0 * np.sin((x + 8800.0) / 950.0) + 140.0 * np.sin((x + 8800.0) / 370.0 + 0.8)


CANYON_FROM = -9000.0
CANYON_TO = -2600.0


def canyon_floor(x):
    x = np.asarray(x, dtype=np.float64)
    return 42.0 + 250.0 * smoothstep(CANYON_FROM, CANYON_TO, x)


def valley_z(x):
    """The river valley's floor centre line, coast to plain, by x."""
    x = np.asarray(x, dtype=np.float64)
    return -8500.0 + 320.0 * np.sin(x / 1900.0 + 0.4) + 120.0 * np.sin(x / 640.0 + 1.9)


def valley_floor(x):
    x = np.asarray(x, dtype=np.float64)
    return 8.0 + 268.0 * smoothstep(-11000.0, -2000.0, x)


def build_terrain():
    xs = ORIGIN_X + np.arange(CELLS_X + 1) * CELL
    zs = ORIGIN_Z + np.arange(CELLS_Z + 1) * CELL
    x, z = np.meshgrid(xs, zs)  # rows are z, columns are x
    # Warped coordinates, so nothing runs in straight lines or perfect circles.
    wx = x + 700.0 * fbm(x, z, 6000.0, 3, 11)
    wz = z + 700.0 * fbm(x, z, 6000.0, 3, 12)

    # The land rises from a coastal plain at about 30 m to a central plain at
    # about 300 m, rolling and broken by low ridges.
    h = 36.0 + 264.0 * smoothstep(-9200.0, -2400.0, wx)
    h += 55.0 * fbm(wx, wz, 3200.0, 5, 21)
    lows = ridged(wx, wz, 4200.0, 4, 23)
    h += 120.0 * smoothstep(0.35, 0.85, lows) * smoothstep(-3000.0, -1000.0, wx)

    # The coastal ridge: a broken spine with spurs and ravines, broad where
    # the canyon cuts it, fading out in the north before the river valley.
    across = np.abs(wx - ridge_x(wz)) / ridge_half_width(wz)
    body = smoothstep(1.0, 0.15, across)
    crest = 470.0 + 480.0 * ridged(wx, wz, 3600.0, 5, 31)
    reach = smoothstep(-7600.0, -6000.0, wz)
    h = np.maximum(h, h * (1.0 - body * reach) + (60.0 + crest) * (body ** 1.3) * reach)

    # Hills north of the river valley, and in the south of the plain.
    north = smoothstep(-9200.0, -11200.0, wz)
    h += north * (140.0 + 260.0 * ridged(wx, wz, 2600.0, 4, 41))
    south = smoothstep(6000.0, 10500.0, wz) * smoothstep(-3000.0, -800.0, wx)
    h += south * (90.0 + 230.0 * ridged(wx, wz, 2900.0, 4, 43))

    # Buttes on the plain, flat-topped and ragged-edged, to hide behind.
    # Each is its own shape: long or round, turned its own way, ragged.
    for k, (mx, mz, radius, top, stretch, turn) in enumerate((
            (-300.0, -4600.0, 650.0, 590.0, 2.1, 0.5), (3400.0, 4300.0, 820.0, 660.0, 1.4, -0.9),
            (2100.0, -8400.0, 560.0, 540.0, 1.8, 1.3), (5600.0, 7200.0, 700.0, 610.0, 2.6, 0.2),
            (1200.0, 6900.0, 380.0, 470.0, 1.2, 0.0))):
        ca, sa = np.cos(turn), np.sin(turn)
        u = (wx - mx) * ca + (wz - mz) * sa
        v = (wz - mz) * ca - (wx - mx) * sa
        r = np.hypot(u / stretch, v) * (1.0 + 0.35 * fbm(x, z, 600.0, 4, 71 + 7 * k))
        side = 1.0 - smoothstep(radius - 180.0, radius + 110.0, r)
        tops = top + 30.0 * fbm(x, z, 450.0, 3, 81 + k) - 60.0 * smoothstep(0.55 * radius, radius, r)
        h = np.maximum(h, h + (tops - h) * side)

    # Mountains behind the airbase: ridged peaks rising toward the east edge.
    mx_ = wx + 1600.0 * fbm(x, z, 3100.0, 3, 63)
    mz_ = wz + 1600.0 * fbm(x, z, 3100.0, 3, 64)
    mountains = smoothstep(10800.0, 16000.0, wx)
    peaks = 1150.0 * ridged(mx_, mz_, 4300.0, 6, 61) + 260.0 * (0.5 + 0.5 * fbm(mx_, mz_, 2200.0, 4, 65))
    h += mountains * (220.0 + peaks * smoothstep(10800.0, 17500.0, wx))

    # The canyon through the ridge, winding, its walls steep and deep.
    dist = np.abs(z - canyon_z(x))
    wall = smoothstep(80.0, 380.0, dist) ** 0.6
    floor = canyon_floor(x)
    cut = floor + np.maximum(h - floor, 0.0) * wall
    mouth = smoothstep(CANYON_FROM - 700.0, CANYON_FROM, x) * (1.0 - smoothstep(CANYON_TO, CANYON_TO + 700.0, x))
    h = h * (1.0 - mouth) + np.minimum(h, cut) * mouth

    # The river valley, from its mouth to the plain.
    dist = np.abs(z - valley_z(x))
    wall = smoothstep(450.0, 1400.0, dist)
    floor = valley_floor(x)
    cut = floor + np.maximum(h - floor, 0.0) * wall
    reach = 1.0 - smoothstep(-2400.0, -1200.0, x)
    h = h * (1.0 - reach) + np.minimum(h, cut) * reach

    # The airbase: a flat pad at 300 m, its edges eased into the plain.
    ax, ay, az = AIRBASE
    pad = (1.0 - smoothstep(850.0, 1450.0, np.abs(x - ax))) * (1.0 - smoothstep(1800.0, 2500.0, np.abs(z - az)))
    h = h * (1.0 - pad) + ay * pad

    # The coast: the sea west of it, low cliffs and high cliffs along it, and
    # the landing beach, rising gently from the water.
    d = x - coast_x(z)
    beach = beachness(z)
    shore = 45.0 * (1.0 - beach) + 760.0 * beach
    rise = np.clip(d / shore, 0.0, 1.0)
    # The sand only reaches inland a little way past the shore, then the land
    # takes over again.
    beach = beach * (1.0 - smoothstep(shore, shore + 600.0, d))
    sand = np.minimum(h, 0.032 * np.maximum(d, 0.0))
    shaped = h * smoothstep(0.0, 1.0, rise) * (1.0 - beach) + sand * beach
    h = np.where(d <= 0.0, 0.0, shaped)
    return x, z, np.clip(h, 0.0, None)


def beach_exit():
    """Where the roads leave the beach: past its top, 900 m up from the water."""
    return (float(coast_x(BEACH_Z)) + 900.0, BEACH_Z)


def road_points():
    """Every road's centre line, as (x, z) points, in the order they're laid:
    a road that starts or ends on one laid before it meets it at its height."""
    exit_ = beach_exit()
    canyon = [exit_]
    canyon += [(float(cx), float(canyon_z(cx))) for cx in np.arange(exit_[0] + 120.0, CANYON_TO + 1.0, 120.0)]
    canyon += [(-1900.0, 1750.0), (-600.0, 2150.0), (1100.0, 2350.0), (2600.0, 1900.0), (3900.0, 1350.0),
               (5400.0, 950.0), (6600.0, 600.0), (7500.0, 380.0)]

    def along_coast(cz):
        # The coast, smoothed, 1.2 km inland: clear of the beach and the cliff edge.
        return float(np.mean(coast_x(np.array([cz - 450.0, cz, cz + 450.0])))) + 1200.0

    coast = [exit_, (exit_[0] + 80.0, 900.0)]
    coast += [(along_coast(cz), float(cz)) for cz in np.arange(0.0, -7801.0, -300.0)]
    coast += [(float(vx), float(valley_z(vx))) for vx in np.arange(-9900.0, -1799.0, 180.0)]
    coast += [(-800.0, -7700.0), (600.0, -7100.0), (2000.0, -6500.0), (3300.0, -5600.0), (4600.0, -4900.0),
              (5900.0, -3900.0), (7000.0, -2900.0), (7900.0, -2150.0)]
    plain = [(-1900.0, 1750.0), (-2050.0, 500.0), (-1700.0, -900.0), (-1950.0, -2400.0), (-1650.0, -3900.0),
             (-1900.0, -5400.0), (-1750.0, -6900.0), (-1800.0, float(valley_z(-1800.0)))]
    return {"canyon_road": canyon, "coast_road": coast, "plain_road": plain}


def rounded(points, passes=3):
    """A line with its corners rounded off (Chaikin's corner cutting), its ends
    kept where they are, so roads curve instead of kinking at each point."""
    pts = [tuple(p) for p in points]
    for _ in range(passes):
        out = [pts[0]]
        for (x0, z0), (x1, z1) in zip(pts[:-1], pts[1:]):
            out.append((0.75 * x0 + 0.25 * x1, 0.75 * z0 + 0.25 * z1))
            out.append((0.25 * x0 + 0.75 * x1, 0.25 * z0 + 0.75 * z1))
        out.append(pts[-1])
        pts = out
    return pts


def densify(points, step):
    out = [points[0]]
    for (x0, z0), (x1, z1) in zip(points[:-1], points[1:]):
        n = max(1, int(np.ceil(np.hypot(x1 - x0, z1 - z0) / step)))
        for k in range(1, n + 1):
            out.append((x0 + (x1 - x0) * k / n, z0 + (z1 - z0) * k / n))
    return np.array(out)


def sample(h, x, z):
    """The terrain's height at a point, by bilinear interpolation."""
    gx = (x - ORIGIN_X) / CELL
    gz = (z - ORIGIN_Z) / CELL
    i = np.clip(np.floor(gx).astype(int), 0, CELLS_X - 1)
    j = np.clip(np.floor(gz).astype(int), 0, CELLS_Z - 1)
    fx = gx - i
    fz = gz - j
    return (h[j, i] * (1 - fx) * (1 - fz) + h[j, i + 1] * fx * (1 - fz)
            + h[j + 1, i] * (1 - fx) * fz + h[j + 1, i + 1] * fx * fz)


def road_profile(h, line, pins):
    """A road's height along its points: the terrain smoothed over 300 m, then
    held to ROAD_GRADE both ways, never below the sea. `pins` holds the
    heights its ends must meet ({index: height}), where it joins a road laid
    before it."""
    ground = sample(h, line[:, 0], line[:, 1])
    step = np.hypot(np.diff(line[:, 0]), np.diff(line[:, 1]))
    width = 15
    padded = np.pad(ground, width, mode="edge")
    smooth = np.convolve(padded, np.ones(2 * width + 1) / (2 * width + 1), mode="valid")
    smooth = np.maximum(smooth, 2.0)
    smooth = _grade_limited(smooth, step, pins)
    # Round the crests and dips off, the way a road's vertical curves are,
    # then hold the grade again: an average of a grade-limited line is no
    # steeper than it was.
    width = 6
    padded = np.pad(smooth, width, mode="edge")
    smooth = np.convolve(padded, np.ones(2 * width + 1) / (2 * width + 1), mode="valid")
    return _grade_limited(smooth, step, pins)


def _grade_limited(smooth, step, pins):
    smooth = smooth.copy()
    for k, y in pins.items():
        smooth[k] = y
    # Grade-limit both ways, never moving a pinned point, until nothing changes.
    for _ in range(50):
        before = smooth.copy()
        for k in range(1, len(smooth)):
            if k not in pins:
                smooth[k] = np.clip(smooth[k], smooth[k - 1] - ROAD_GRADE * step[k - 1], smooth[k - 1] + ROAD_GRADE * step[k - 1])
        for k in range(len(smooth) - 2, -1, -1):
            if k not in pins:
                smooth[k] = np.clip(smooth[k], smooth[k + 1] - ROAD_GRADE * step[k], smooth[k + 1] + ROAD_GRADE * step[k])
        if np.max(np.abs(smooth - before)) < 1e-6:
            break
    return smooth


def carve_roads(h, roads):
    """Lays every road into the terrain: flat across ROAD_FLAT_M of its centre
    line, blended back into the ground by ROAD_BLEND_M. Returns the heights,
    and each road's densified line with its height."""
    best = np.full(h.shape, np.inf)
    level = np.zeros(h.shape)
    laid = {}
    for name, points in roads.items():
        line = densify(rounded(points), 10.0)
        # Where it runs within the bed of a road laid before it (at a
        # junction), it lies at that road's height, so the two meet level.
        pins = {}
        for k in range(len(line)):
            for other in laid.values():
                gap = np.hypot(other[:, 0] - line[k, 0], other[:, 1] - line[k, 1])
                if gap.min() < ROAD_FLAT_M + 30.0:
                    pins[k] = float(other[np.argmin(gap), 2])
        prof = road_profile(h, line, pins)
        laid[name] = np.column_stack([line, prof])
        for (x0, z0), (x1, z1), y0, y1 in zip(line[:-1], line[1:], prof[:-1], prof[1:]):
            lo_x = int(max(0, np.floor((min(x0, x1) - ROAD_BLEND_M - ORIGIN_X) / CELL)))
            hi_x = int(min(CELLS_X, np.ceil((max(x0, x1) + ROAD_BLEND_M - ORIGIN_X) / CELL)))
            lo_z = int(max(0, np.floor((min(z0, z1) - ROAD_BLEND_M - ORIGIN_Z) / CELL)))
            hi_z = int(min(CELLS_Z, np.ceil((max(z0, z1) + ROAD_BLEND_M - ORIGIN_Z) / CELL)))
            gx = ORIGIN_X + np.arange(lo_x, hi_x + 1) * CELL
            gz = ORIGIN_Z + np.arange(lo_z, hi_z + 1) * CELL
            px, pz = np.meshgrid(gx, gz)
            dx, dz = x1 - x0, z1 - z0
            span = dx * dx + dz * dz
            t = np.clip(((px - x0) * dx + (pz - z0) * dz) / span, 0.0, 1.0) if span > 0 else np.zeros(px.shape)
            dist = np.hypot(px - (x0 + t * dx), pz - (z0 + t * dz))
            window = (slice(lo_z, hi_z + 1), slice(lo_x, hi_x + 1))
            closer = dist < best[window]
            best[window] = np.where(closer, dist, best[window])
            level[window] = np.where(closer, y0 + t * (y1 - y0), level[window])
    w = 1.0 - smoothstep(ROAD_FLAT_M, ROAD_BLEND_M, best)
    return h * (1.0 - w) + level * w, laid


def sand_strips():
    """Where the ground is sand, for the sim: strips along the coast, a row
    every 25 m north to south, each from the water's edge to where the sand
    gives way to the land (where it's less than half the ground's make-up, by
    the same blend the terrain is shaped with)."""
    strips = []
    d = np.arange(0.0, 3000.0, 1.0)
    for lo, hi in ((BEACH_Z - 1300.0, BEACH_Z + 1300.0), (-8500.0 - 300.0, -8500.0 + 300.0)):
        rows = []
        for z in np.arange(lo, hi + 0.1, 25.0):
            beach = float(beachness(z))
            shore = 45.0 * (1.0 - beach) + 760.0 * beach
            share = beach * (1.0 - smoothstep(shore, shore + 600.0, d))
            sandy = d[share > 0.5]
            if sandy.size:
                west = float(coast_x(z))
                rows.append((float(z), round(west, 1), round(west + float(sandy.max()), 1)))
        if len(rows) >= 2:
            strips.append({"z0": rows[0][0], "dz": 25.0,
                           "from_x": [r[1] for r in rows], "to_x": [r[2] for r in rows]})
    return strips


def map_data(laid):
    ax, ay, az = AIRBASE
    roads = {}
    for name, line in laid.items():
        keep = line[::5]
        if not np.array_equal(keep[-1], line[-1]):
            keep = np.vstack([keep, line[-1]])
        roads[name] = {"width_m": 2.0 * ROAD_HALF_WIDTH, "points": [[round(float(p[0]), 1), round(float(p[1]), 1)] for p in keep]}
    return {
        "note": "The Front Line map (tools/make_front_line_terrain.py writes this and its terrain). Godot axes: -Z is north. The land side's airbase is deep inland; the carrier side starts at sea and lands on the beach. Roads are centre lines, every 50 m, that drivers follow, and their width: the terrain is laid flat along them, and within half their width the ground is road. The sand is strips along the coast, a row every 25 m from the water's edge to where the land takes over. The carrier's waters and the supply lane are where the navy sails.",
        "terrain": "res://data/terrain/front_line.terrain",
        "runway": {"threshold": [ax, ay, az + RUNWAY_LENGTH / 2.0], "heading": [0.0, 0.0, -1.0],
                   "length_m": RUNWAY_LENGTH, "width_m": RUNWAY_WIDTH},
        "surfaces": {
            "runway": {"rolling": 0.02, "braking": 0.5, "cornering": 0.75},
            "ground": {"rolling": 0.08, "braking": 0.3, "cornering": 0.5},
            "deck": {"rolling": 0.02, "braking": 0.45, "cornering": 0.7},
            "road": {"rolling": 0.02, "braking": 0.5, "cornering": 0.75},
            "sand": {"rolling": 0.25, "braking": 0.3, "cornering": 0.35},
        },
        "roads": roads,
        "sand": sand_strips(),
        "carrier": {"deck_centre": [CARRIER_START[0], 20.0, CARRIER_START[1]], "heading": [0.0, 0.0, -1.0],
                    "length_m": 300.0, "width_m": 70.0, "hull_bottom_m": -10.0,
                    "wires_from_stern_m": [45.0, 57.0, 69.0, 81.0], "wire_span_m": 28.0, "wire_height_m": 0.12,
                    "wire_force_max_n": 1000000.0, "wire_runout_m": 120.0, "wire_hold_n_per_m": 100000.0,
                    "wire_take_up_m": 25.0},
        "front_line": {
            "sides": {"land": "the airbase", "sea": "the carrier"},
            "airbase": {"centre": [ax, ay, az]},
            "beach": {"from_z": BEACH_Z - 1000.0, "to_z": BEACH_Z + 1000.0, "exit": [round(beach_exit()[0], 1), BEACH_Z]},
            "carrier_waters": {"min": [-17500.0, -4000.0], "max": [-13500.0, 6000.0]},
            "supply_lane": [[-17500.0, 11500.0], [-14800.0, 8000.0], [-13200.0, 4500.0], [-11800.0, 2500.0]],
        },
    }


def save(heights, path):
    with open(path, "wb") as f:
        f.write(struct.pack("<IIIIfff", MAGIC, VERSION, CELLS_X, CELLS_Z, CELL, ORIGIN_X, ORIGIN_Z))
        f.write(heights.astype("<f4").tobytes())


def preview(heights, data, path):
    """A labelled picture of the layout, for Kish to approve."""
    from PIL import Image, ImageDraw, ImageFont
    gz, gx = np.gradient(heights.astype(np.float64), CELL)
    nx, ny, nz = -gx, np.ones_like(gx), -gz
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    light = np.array([-0.5, 0.75, -0.43])
    light /= np.linalg.norm(light)
    shade = np.clip((nx * light[0] + ny * light[1] + nz * light[2]) / norm, 0.2, 1.0)
    t = np.clip(heights / 1600.0, 0, 1)[..., None]
    low = np.array([0.36, 0.56, 0.30])
    mid = np.array([0.64, 0.55, 0.38])
    high = np.array([0.93, 0.93, 0.91])
    rgb = np.where(t < 0.35, low + (mid - low) * (t / 0.35), mid + (high - mid) * ((t - 0.35) / 0.65))
    rgb = rgb * shade[..., None]
    sea = heights <= 0.5
    rgb[sea] = (0.16, 0.32, 0.56)
    # Sand on the beach.
    xs = ORIGIN_X + np.arange(CELLS_X + 1) * CELL
    zs = ORIGIN_Z + np.arange(CELLS_Z + 1) * CELL
    x, z = np.meshgrid(xs, zs)
    sandy = (~sea) & (heights < 22.0) & (beachness(z) > 0.5) & (x - coast_x(z) < 800.0)
    rgb[sandy] = (0.86, 0.80, 0.58)
    scale = 1.6
    w, h = int((CELLS_X + 1) * scale), int((CELLS_Z + 1) * scale)
    image = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS)
    draw = ImageDraw.Draw(image)
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 22)
    small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 17)
    bold = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 26)

    def px(xw, zw):
        return ((xw - ORIGIN_X) / CELL * scale, (zw - ORIGIN_Z) / CELL * scale)

    def label(text, xw, zw, f=font, fill=(255, 255, 255)):
        cx, cz = px(xw, zw)
        draw.text((cx, cz), text, font=f, fill=fill, anchor="mm", stroke_width=3, stroke_fill=(20, 20, 20))

    fl = data["front_line"]
    colours = {"canyon_road": (255, 214, 90), "coast_road": (255, 150, 70), "plain_road": (240, 240, 240)}
    for name, road in data["roads"].items():
        pts = [px(p[0], p[1]) for p in road["points"]]
        draw.line(pts, fill=(25, 25, 25), width=7)
        draw.line(pts, fill=colours[name], width=4)
    lane = [px(p[0], p[1]) for p in fl["supply_lane"]]
    for a, b in zip(lane[:-1], lane[1:]):
        n = int(np.hypot(b[0] - a[0], b[1] - a[1]) / 16)
        for k in range(0, n, 2):
            draw.line([(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n),
                       (a[0] + (b[0] - a[0]) * (k + 1) / n, a[1] + (b[1] - a[1]) * (k + 1) / n)],
                      fill=(170, 220, 255), width=4)
    lo, hi = fl["carrier_waters"]["min"], fl["carrier_waters"]["max"]
    draw.rectangle([px(lo[0], lo[1]), px(hi[0], hi[1])], outline=(170, 220, 255), width=3)
    rw = data["runway"]
    t0 = rw["threshold"]
    draw.line([px(t0[0], t0[2]), px(t0[0], t0[2] - rw["length_m"])], fill=(30, 30, 30), width=9)
    draw.line([px(t0[0], t0[2]), px(t0[0], t0[2] - rw["length_m"])], fill=(250, 250, 250), width=3)
    cx, cz = px(CARRIER_START[0], CARRIER_START[1])
    draw.polygon([(cx, cz - 16), (cx + 7, cz + 14), (cx - 7, cz + 14)], fill=(250, 250, 250), outline=(20, 20, 20))
    label("AIRBASE (land side)", AIRBASE[0], AIRBASE[2] - 1900.0, bold)
    label("CARRIER GROUP", CARRIER_START[0], CARRIER_START[1] - 1400.0, bold)
    label("(sea side)", CARRIER_START[0], CARRIER_START[1] - 800.0, small)
    label("carrier's waters", -15500.0, 6600.0, small, (190, 230, 255))
    label("supply lane", -15600.0, 9600.0, small, (190, 230, 255))
    label("Landing beach", -10800.0, BEACH_Z + 1500.0, font, (255, 240, 190))
    label("Canyon road", -5800.0, 3000.0, font, (255, 225, 120))
    label("Coast road", -8200.0, -4600.0, font, (255, 185, 120))
    label("River valley", -6500.0, -9800.0, small)
    label("Coastal ridge", -5600.0, -3600.0, small)
    label("Central plain", 1500.0, -1500.0, font)
    label("Plain road", -500.0, -3000.0, small)
    label("Mountains", 15200.0, -6000.0, font)
    label("Sea", -15300.0, -9000.0, bold, (190, 230, 255))
    # Scale bar and north arrow.
    bx, bz = px(9000.0, 10800.0)
    ex, _ = px(14000.0, 10800.0)
    draw.line([(bx, bz), (ex, bz)], fill=(255, 255, 255), width=5)
    draw.text(((bx + ex) / 2, bz - 18), "5 km", font=small, fill=(255, 255, 255), anchor="mm", stroke_width=3, stroke_fill=(20, 20, 20))
    nx0, nz0 = px(16500.0, 9500.0)
    draw.polygon([(nx0, nz0 - 34), (nx0 + 12, nz0), (nx0 - 12, nz0)], fill=(255, 255, 255), outline=(20, 20, 20))
    draw.text((nx0, nz0 + 16), "N", font=font, fill=(255, 255, 255), anchor="mm", stroke_width=3, stroke_fill=(20, 20, 20))
    share = float(sea.mean())
    draw.text((18, 14), "Ace Wombat — Front Line map (draft)   36 × 24 km   sea %.0f%% of the map, land side %.0f%%" % (share * 100, (1 - share) * 100),
              font=font, fill=(255, 255, 255), stroke_width=3, stroke_fill=(20, 20, 20))
    image.save(path)


if __name__ == "__main__":
    x, z, heights = build_terrain()
    heights, laid = carve_roads(heights, road_points())
    heights = np.clip(heights, 0.0, None).astype(np.float32)
    data = map_data(laid)
    save(heights, "data/terrain/front_line.terrain")
    with open("data/maps/front_line.json", "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    gz, gx = np.gradient(heights.astype(np.float64), CELL)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    print("samples %d x %d, cell %.0f m, heights %.1f to %.1f m, steepest %.0f deg, sea %.1f%%"
          % (CELLS_X + 1, CELLS_Z + 1, CELL, heights.min(), heights.max(), slope.max(), 100.0 * (heights <= 0.5).mean()))
    for name, line in laid.items():
        step = np.hypot(np.diff(line[:, 0]), np.diff(line[:, 1]))
        grade = np.abs(np.diff(line[:, 2])) / np.maximum(step, 1e-6)
        print("%s: %.1f km, %.0f to %.0f m, steepest %.1f%%" % (name, step.sum() / 1000.0, line[:, 2].min(), line[:, 2].max(), 100.0 * grade.max()))
    if "--preview" in sys.argv:
        preview(heights, data, sys.argv[sys.argv.index("--preview") + 1])
