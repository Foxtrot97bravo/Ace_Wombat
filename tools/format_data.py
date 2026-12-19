"""Rewrites the data files in a readable layout: curves keep each point on one
line. Usage: python3 tools/format_data.py data/airframes/*.json data/stores/*.json"""
import json
import sys


def dump(value, indent=0):
    pad = "\t" * indent
    inner = "\t" * (indent + 1)
    if isinstance(value, dict):
        if not value:
            return "{}"
        items = [f'{inner}{json.dumps(k)}: {dump(v, indent + 1)}' for k, v in value.items()]
        return "{\n" + ",\n".join(items) + "\n" + pad + "}"
    if isinstance(value, list):
        if all(isinstance(v, (int, float)) for v in value):
            return "[" + ", ".join(json.dumps(v) for v in value) + "]"
        if all(isinstance(v, list) and all(isinstance(x, (int, float)) for x in v) for v in value):
            rows = [inner + "[" + ", ".join(json.dumps(x) for x in v) + "]" for v in value]
            return "[\n" + ",\n".join(rows) + "\n" + pad + "]"
        rows = [inner + dump(v, indent + 1) for v in value]
        return "[\n" + ",\n".join(rows) + "\n" + pad + "]"
    return json.dumps(value, ensure_ascii=False)


for path in sys.argv[1:]:
    with open(path) as f:
        data = json.load(f)
    with open(path, "w") as f:
        f.write(dump(data) + "\n")
