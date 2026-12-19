"""Builds the test range terrain: data/terrain/test_range.terrain.

Run once; the game loads the file, so the terrain never changes unless this
script is run again. Usage: python3 tools/make_test_range_terrain.py [--preview out.png]

Layout (Godot axes: +X east, -Z north):
  - an airfield pad around the origin, 40 m up, with a runway running north
  - a valley from the airfield south to the coast, under the runway's approach
  - four winding ridgelines to the north, with sharp crests up to 1,500 m
  - a plateau to the west cut by a deep winding canyon and a side canyon
  - steep-sided mesas and rolling hills to the east
  - the sea to the south, at 0 m, with the carrier anchored 8 km south
"""
import struct
import sys

import numpy as np

CELL = 32.0
CELLS = 640
ORIGIN = -CELLS * CELL / 2.0  # the map is centred on the world origin
MAGIC = 0x52545741  # "AWTR"
VERSION = 1


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def value_noise(x, z, scale, rng):
    """Smooth value noise on a lattice of the given scale, in [-1, 1]."""
    gx = x / scale
    gz = z / scale
    x0 = np.floor(gx).astype(np.int64)
    z0 = np.floor(gz).astype(np.int64)
    fx = gx - x0
    fz = gz - z0
    size = 4096
    table = rng.uniform(-1.0, 1.0, size)

    def lattice(ix, iz):
        return table[(ix * 73856093 ^ iz * 19349663) % size]

    sx = fx * fx * (3.0 - 2.0 * fx)
    sz = fz * fz * (3.0 - 2.0 * fz)
    a = lattice(x0, z0)
    b = lattice(x0 + 1, z0)
    c = lattice(x0, z0 + 1)
    d = lattice(x0 + 1, z0 + 1)
    return (a * (1 - sx) + b * sx) * (1 - sz) + (c * (1 - sx) + d * sx) * sz


def build():
    rng = np.random.default_rng(97)
    coords = ORIGIN + np.arange(CELLS + 1) * CELL
    x, z = np.meshgrid(coords, coords)  # rows are z, columns are x

    # Rolling base: a few octaves of value noise.
    h = 90.0 + 0.0 * x
    for scale, amp in ((4200.0, 110.0), (1700.0, 55.0), (650.0, 22.0), (260.0, 8.0)):
        h += amp * value_noise(x, z, scale, rng)

    # Four ridgelines to the north, sharp-crested, peaks varying along each ridge.
    ridges = ((-4300.0, 1150.0, 800.0), (-6000.0, 1500.0, 950.0),
              (-7700.0, 1250.0, 850.0), (-9300.0, 1000.0, 750.0))
    for i, (zc, peak, half_width) in enumerate(ridges):
        centre = zc + 380.0 * np.sin(x / (2100.0 + 300.0 * i) + 1.7 * i) \
            + 150.0 * np.sin(x / (640.0 + 90.0 * i) + 0.6 * i)
        along = 0.62 + 0.38 * (0.5 + 0.5 * np.sin(x / (1500.0 + 200.0 * i) + 2.1 * i))
        d = np.abs(z - centre) / half_width
        profile = np.clip(1.0 - d, 0.0, 1.0) ** 1.25
        fade = smoothstep(-2600.0, -1600.0, x) * (1.0 - smoothstep(8200.0, 9800.0, x))
        h = np.maximum(h, 60.0 + peak * along * profile * fade)

    # West: a plateau cut by a deep winding canyon running north-south,
    # and a side canyon running east-west into it.
    plateau = smoothstep(-2600.0, -3600.0, x) * (1.0 - smoothstep(5200.0, 6200.0, z))
    plateau_h = 860.0 + 40.0 * value_noise(x, z, 900.0, rng)
    h = h * (1.0 - plateau) + np.maximum(h, plateau_h) * plateau
    floor_h = 130.0
    canyon_x = -6500.0 + 900.0 * np.sin(z / 1700.0) + 380.0 * np.sin(z / 730.0 + 1.3)
    side_z = -1500.0 + 260.0 * np.sin(x / 900.0 + 0.4)
    side_reach = smoothstep(-9700.0, -9200.0, x) * (1.0 - smoothstep(-3800.0, -3300.0, x))
    for dist, floor_half, top_half, mask in (
            (np.abs(x - canyon_x), 70.0, 230.0, plateau),
            (np.abs(z - side_z), 55.0, 190.0, plateau * side_reach)):
        wall = smoothstep(floor_half, top_half, dist)
        cut = floor_h + (h - floor_h) * wall
        h = h * (1.0 - mask) + np.minimum(h, cut) * mask

    # East: steep-sided mesas for terrain masking.
    mesas = ((4300.0, -2600.0, 650.0, 900.0), (6900.0, 300.0, 520.0, 1150.0),
             (3600.0, 2600.0, 430.0, 700.0), (8200.0, -5200.0, 600.0, 820.0))
    for mx, mz, radius, top in mesas:
        r = np.hypot(x - mx, z - mz)
        side = 1.0 - smoothstep(radius - 140.0, radius + 60.0, r)
        h = np.maximum(h, 70.0 + (top - 70.0) * side)

    # The airfield: a flat pad around the origin, 40 m up.
    pad = (1.0 - smoothstep(700.0, 1300.0, np.abs(x))) * (1.0 - smoothstep(2700.0, 3300.0, np.abs(z)))
    h = h * (1.0 - pad) + 40.0 * pad

    # A valley from the airfield down to the coast: the runway's approach,
    # flown north up the valley, clears the hills.
    valley = (1.0 - smoothstep(450.0, 1100.0, np.abs(x))) * smoothstep(1500.0, 2700.0, z)
    valley_floor = 40.0 - 32.0 * smoothstep(2700.0, 5800.0, z)
    h = h * (1.0 - valley) + np.minimum(h, valley_floor) * valley

    # The sea to the south.
    land = 1.0 - smoothstep(5600.0, 6600.0, z)
    h = h * land

    return np.clip(h, 0.0, None).astype(np.float32)


def save(heights, path):
    with open(path, "wb") as f:
        f.write(struct.pack("<IIIIfff", MAGIC, VERSION, CELLS, CELLS, CELL, ORIGIN, ORIGIN))
        f.write(heights.astype("<f4").tobytes())


def preview(heights, path):
    from PIL import Image
    gz, gx = np.gradient(heights.astype(np.float64), CELL)
    # Hillshade lit from the north-west, plus a height colour ramp.
    nx, ny, nz = -gx, np.ones_like(gx), -gz
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    light = np.array([-0.5, 0.75, -0.43])
    light /= np.linalg.norm(light)
    shade = np.clip((nx * light[0] + ny * light[1] + nz * light[2]) / norm, 0.15, 1.0)
    t = np.clip(heights / 1500.0, 0, 1)[..., None]
    low = np.array([0.30, 0.55, 0.28])
    mid = np.array([0.62, 0.52, 0.34])
    high = np.array([0.92, 0.92, 0.90])
    rgb = np.where(t < 0.5, low + (mid - low) * (t / 0.5), mid + (high - mid) * ((t - 0.5) / 0.5))
    rgb = rgb * shade[..., None]
    rgb[heights <= 0.5] = (0.15, 0.3, 0.55)
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).resize((960, 960)).save(path)


if __name__ == "__main__":
    heights = build()
    save(heights, "data/terrain/test_range.terrain")
    gz, gx = np.gradient(heights.astype(np.float64), CELL)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    print("samples %d x %d, cell %.0f m, heights %.1f to %.1f m, steepest %.0f deg"
          % (CELLS + 1, CELLS + 1, CELL, heights.min(), heights.max(), slope.max()))
    if "--preview" in sys.argv:
        preview(heights, sys.argv[sys.argv.index("--preview") + 1])
