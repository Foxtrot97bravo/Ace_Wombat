## Scratch (Operation Poseidon's wip/): loads scripts by path and says
## whether each parses, for scripts no suite preloads yet.
## Run: godot --headless --path . --script res://wip/parse_check.gd -- res://path.gd ...
extends SceneTree
func _initialize() -> void:
	for p in OS.get_cmdline_user_args():
		var s: Variant = load(p)
		print(p, ": ", "ok" if s != null else "FAILED")
	quit()
