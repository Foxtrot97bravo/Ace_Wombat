extends SceneTree
## Flies whole Rival Squadron matches with an AI Ace in your seat and prints
## each one's log, winner and length. Args: seeds (default 1 2 3).

const RivalSquadron = preload("res://sim/missions/rival_squadron.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const DataFiles = preload("res://sim/data_files.gd")

const MAX_S: float = 600.0


func _init() -> void:
	var seeds: Array = []
	for a in OS.get_cmdline_user_args():
		seeds.append(int(a))
	if seeds.is_empty():
		seeds = [1, 2, 3]
	for seed in seeds:
		_match(seed)
	quit()


func _match(seed: int) -> void:
	var world: RefCounted = TestWorlds.airfield()
	world.wind.configure_weather(DataFiles.load_json("res://data/weather/test_range_weather.json"), DataFiles.load_json("res://data/weather/weather_types.json"))
	for k in 8:
		world.add_jet(JetFactory.create("light_fighter"))
	var match_: RefCounted = RivalSquadron.new()
	match_.set_up(world, PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7]), seed, true)
	var packed := PackedFloat32Array()
	packed.resize(world.input_width())
	var started: int = Time.get_ticks_msec()
	var missiles: int = 0
	var ticks: int = int(MAX_S * SimConstants.TICK_RATE)
	var t: int = 0
	while t < ticks:
		match_.fly(packed)
		var before: int = world.next_missile_id
		world.step_flat(packed)
		missiles += world.next_missile_id - before
		t += 1
		if match_.after_step(world):
			break
	var lines := PackedStringArray()
	for e in match_.log:
		lines.append("%.0f s %s down (%s%s)" % [e[0] / 120.0, match_.callsigns[e[1]], e[3], ", by " + match_.callsigns.get(e[2], "?") if e[2] >= 0 else ""])
	print("seed %d: winner %s after %.0f s, %d missiles; %s; %.1f s to fly" % [seed, ["you", "the Aces", "nobody"][match_.winner()] if match_.winner() >= 0 else "none yet", t / 120.0, missiles, "; ".join(lines), (Time.get_ticks_msec() - started) / 1000.0])
	var said := PackedStringArray()
	for call in match_.radio.log.slice(0, 12):
		said.append(call.text)
	print("  radio: " + " | ".join(said))
