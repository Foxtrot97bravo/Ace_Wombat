"""Scratch: writes the test range's cloud field, data/weather/test_range_cloud_field.json.

Two layers of cloud puffs over the test range, the same every time (seeded):
fair-weather heaps with their bases at 1,050 to 1,500 m, and bigger ones higher
up at 2,500 to 3,300 m, spread with gaps between them so there are edges to
skim and heaps to punch through wherever a fight goes. Godot axes: -Z north,
+X east. Run from the repo root: python3 wip/make_cloud_field.py
"""
import json
import math
import random

rng = random.Random(22)
LAYERS = [
    # name, count, base range, width range, height range
    ("low puff", 34, (1050.0, 1500.0), (400.0, 1300.0), (300.0, 650.0)),
    ("high puff", 12, (2500.0, 3300.0), (800.0, 1800.0), (400.0, 900.0)),
]
AREA = ((-8500.0, 9000.0), (-8500.0, 6500.0))
GAP_M = 250.0

features = []
for name, count, base_range, width_range, height_range in LAYERS:
    placed = []
    tries = 0
    while len(placed) < count and tries < 20000:
        tries += 1
        width = rng.uniform(*width_range)
        depth = width * rng.uniform(0.7, 1.3)
        height = rng.uniform(*height_range)
        x = rng.uniform(*AREA[0])
        z = rng.uniform(*AREA[1])
        radius = 0.5 * max(width, depth)
        if any(math.hypot(x - px, z - pz) < radius + pr + GAP_M for px, pz, pr in placed):
            continue
        base = rng.uniform(*base_range)
        placed.append((x, z, radius))
        features.append({
            "type": "cloud_puff",
            "name": "%s %d" % (name, len(placed)),
            "centre_m": [round(x), round(base + 0.5 * height), round(z)],
            "size_m": [round(width), round(height), round(depth)],
        })

data = {
    "note": "The test range's cloud field: cloud puffs the test range adds to its weather "
            "(test_range_weather.json), so there are cloud edges to skim and heaps to punch through "
            "at fight height. Made by wip/make_cloud_field.py. Godot axes: -Z north, +X east. "
            "centre_m and size_m in metres; each drifts with the wind at its height.",
    "features": features,
}
with open("data/weather/test_range_cloud_field.json", "w") as f:
    json.dump(data, f, indent="\t")
    f.write("\n")
print(len(features), "puffs")
