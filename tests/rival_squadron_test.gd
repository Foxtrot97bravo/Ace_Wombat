## Rival Squadron (Prototype missions): a whole match runs start to finish
## against AI pilots, an Ace in your seat, and re-flies from its recorded
## inputs alone the same to the tick. Control: the same replay with one
## jet's stick moved half its throw for a quarter of a second at the match's
## middle parts from the recording, and is caught.
extends RefCounted

const RivalSquadron = preload("res://sim/missions/rival_squadron.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")

const STAGE: String = "Prototype missions: Rival Squadron"
const TESTS: Array[String] = ["test_full_match"]
## The longest a match may take to end before the test calls it unfinished.
const MAX_S: float = 900.0
const SEED: int = 1
## The control's change to one jet's stick, and for how many ticks.
const NUDGE: float = 0.5
const NUDGE_TICKS: int = 30
const WEATHER_FILE: String = "res://data/weather/test_range_weather.json"
const WEATHER_TYPES_FILE: String = "res://data/weather/weather_types.json"


static func _world() -> RefCounted:
	var world: RefCounted = TestWorlds.airfield()
	world.wind.configure_weather(DataFiles.load_json(WEATHER_FILE), DataFiles.load_json(WEATHER_TYPES_FILE))
	for k in 8:
		world.add_jet(JetFactory.create("light_fighter"))
	return world


## A full match: flown to its end, then flown again from its inputs.
func test_full_match() -> Dictionary:
	var world: RefCounted = _world()
	var match_: RefCounted = RivalSquadron.new()
	match_.set_up(world, PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7]), SEED, true)
	var start: PackedFloat64Array = world.snapshot()
	var width: int = world.input_width()
	var packed := PackedFloat32Array()
	packed.resize(width)
	var inputs := PackedFloat32Array()
	var marks := PackedInt64Array()
	var ticks: int = int(MAX_S * SimConstants.TICK_RATE)
	var ended: bool = false
	while marks.size() < ticks and not ended:
		match_.fly(packed)
		world.step_flat(packed)
		inputs.append_array(packed)
		marks.append(hash(world.snapshot()))
		ended = match_.after_step(world)
	var parted: int = _replay(start, inputs, width, marks, -1)["parted"]
	var control: Dictionary = _replay(start, inputs, width, marks, marks.size() / 2)
	var nudged: int = control["parted"]
	var down := PackedStringArray()
	for e in match_.log:
		down.append("%s at %.0f s (%s%s)" % [match_.callsigns[e[1]], e[0] / 120.0, e[3], ", " + match_.callsigns.get(e[2], "?") if e[2] >= 0 else ""])
	var caught: bool = nudged >= 0
	return {
		"name": "A full match replays",
		"passed": ended and parted < 0 and caught,
		"detail": "%s after %.0f s (%s); flown again from its inputs alone, %s; control: %s's stick moved half its throw for a quarter of a second at %.0f s parted %s, and was %s" % [
			["your flight won", "the Rival Squadron won", "both flights went down together"][match_.winner()] if ended else "NOT finished within %.0f s" % MAX_S,
			marks.size() / 120.0, "; ".join(down),
			"every one of its %d ticks matched" % marks.size() if parted < 0 else "it parted at tick %d" % parted,
			match_.callsigns.get(control["jet"], "no jet"), marks.size() / 2 / 120.0, "at tick %d" % nudged if nudged >= 0 else "NOWHERE", "caught" if caught else "NOT caught"],
	}


## Re-flies a match from its start state and recorded inputs. "parted": the
## first tick whose world differs from the recording, or -1. `nudge_at`: the
## tick to start moving the stick of the first jet still flying (-1 for
## none); "jet": which jet that was.
static func _replay(start: PackedFloat64Array, inputs: PackedFloat32Array, width: int, marks: PackedInt64Array, nudge_at: int) -> Dictionary:
	var world: RefCounted = _world()
	world.restore(start)
	var nudged: int = -1
	for t in marks.size():
		var tick_inputs: PackedFloat32Array = inputs.slice(t * width, (t + 1) * width)
		if t == nudge_at:
			for k in world.jets.size():
				if not world.jets[k].crashed and not world.jets[k].killed:
					nudged = k
					break
		if nudged >= 0 and t < nudge_at + NUDGE_TICKS:
			var stick: float = tick_inputs[nudged * SimInput.FIELDS]
			tick_inputs[nudged * SimInput.FIELDS] = stick - NUDGE if stick > 0.0 else stick + NUDGE
		world.step_flat(tick_inputs)
		if hash(world.snapshot()) != marks[t]:
			return {"parted": t, "jet": nudged}
	return {"parted": -1, "jet": nudged}
