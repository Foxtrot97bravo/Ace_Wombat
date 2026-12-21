## Stage 9, the countermeasure buttons (not in the gate): each press of the
## flare button drops one flare, and each press of the chaff button one
## bundle of chaff, just behind the jet where it ended the tick, through the
## same controls a player uses; and flares and chaff replay and rewind
## exactly.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const Jet = preload("res://sim/bodies/jet.gd")
const NoCountermeasuresWorld = preload("res://tests/controls/no_countermeasures_world.gd")

const STAGE: String = "Stage 9: Heat, radar and warnings"
const TESTS: Array[String] = [
	"test_flare_and_chaff_buttons",
	"test_heat_rises_with_throttle",
	"test_flare_only_beats_hotter_than_tailpipe",
	"test_chaff_breaks_radar_lock",
	"test_sun_pulls_heat_seeker",
	"test_burning_jet_is_hotter",
]

## Ten seconds of flight; the flare button pressed at 1 s, 2 s (and held a
## second tick) and 5 s, the chaff button at 3 s and 4 s, both at 6 s.
const TICKS: int = 10 * 120
const FLARE_PRESSES: Array[int] = [120, 240, 241, 600, 720]
const CHAFF_PRESSES: Array[int] = [360, 480, 720]
## The ticks a new press starts (240 and 241 are one press held).
const FLARE_DROPS: Array[int] = [120, 240, 600, 720]
const CHAFF_DROPS: Array[int] = [360, 480, 720]
const MIDDLE: int = 5 * 120 + 60


## A light fighter at 3,000 m over the test range, in `world_script`'s world.
static func _world(world_script: GDScript) -> RefCounted:
	var world: RefCounted = world_script.new()
	world.terrain = TestWorlds.test_range_terrain()
	var jet: RefCounted = JetFactory.create("light_fighter")
	jet.place(Vector3(0.0, 3000.0, 0.0), Vector3(0.0, 0.0, -220.0), Quaternion(Vector3.RIGHT, deg_to_rad(4.0)))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	return world


## The packed inputs, tick by tick: throttle up, stick still, the buttons
## pressed on their ticks.
static func _flats() -> Array:
	var out: Array = []
	var input := SimInput.new()
	input.throttle = 1.0
	for i in TICKS:
		input.buttons = 0
		if i in FLARE_PRESSES:
			input.buttons |= Jet.BUTTON_DROP_FLARE
		if i in CHAFF_PRESSES:
			input.buttons |= Jet.BUTTON_DROP_CHAFF
		var flat := PackedFloat32Array()
		flat.resize(SimInput.FIELDS)
		input.write_to(flat, 0)
		out.append(flat)
	return out


## Flies the inputs in a world. Returns the ticks a flare or chaff appeared
## on, whether each appeared just behind the jet where it ended that tick
## (the drop points in drop_flare and drop_chaff, worked out here), the
## state at MIDDLE and at the end, and the world.
static func _fly(world_script: GDScript, flats: Array) -> Dictionary:
	var world: RefCounted = _world(world_script)
	var jet: RefCounted = world.jets[0]
	var out: Dictionary = {"flares": [], "chaff": [], "placed": true, "middle": PackedFloat64Array()}
	for i in TICKS:
		if i == MIDDLE:
			out.middle = world.snapshot()
		var flares_before: Array = world.flares.duplicate()
		var chaff_before: Array = world.chaff.duplicate()
		world.step_flat(flats[i])
		for f in _new(world.flares, flares_before):
			out.flares.append(i)
			out.placed = out.placed and f.from_jet == 0 \
					and f.position.distance_to(jet.position + jet.orientation * Vector3(0.0, -1.5, 4.0)) < 0.001
		for c in _new(world.chaff, chaff_before):
			out.chaff.append(i)
			out.placed = out.placed and c.from_jet == 0 \
					and c.position.distance_to(jet.position + jet.orientation * Vector3(0.0, -1.0, 3.0)) < 0.001
	out["end"] = world.snapshot()
	out["world"] = world
	return out


## The entries of `now` that weren't in `before`, the very same ones.
static func _new(now: Array, before: Array) -> Array:
	var out: Array = []
	for entry in now:
		var seen: bool = false
		for old in before:
			if is_same(entry, old):
				seen = true
				break
		if not seen:
			out.append(entry)
	return out


## Flare and chaff buttons: in a ten-second flight, every press of the flare
## button dropped one flare and every press of the chaff button one bundle
## of chaff, on the tick of the press, just behind the jet where it ended
## that tick; a button held a second tick dropped nothing more. Replayed
## from its inputs the flight ends identical to the bit, and rewound with
## flares and chaff in the air it re-simulates exactly. Control: a world
## that never drops what the buttons ask for is caught.
func test_flare_and_chaff_buttons() -> Dictionary:
	var flats: Array = _flats()
	var first: Dictionary = _fly(SimWorld, flats)
	var right_ticks: bool = first.flares == FLARE_DROPS and first.chaff == CHAFF_DROPS
	var replay: Dictionary = _fly(SimWorld, flats)
	var same: bool = replay.end == first.end
	var rewound: RefCounted = _world(SimWorld)
	rewound.restore(first.middle)
	var in_air: int = rewound.flares.size() + rewound.chaff.size()
	for i in range(MIDDLE, TICKS):
		rewound.step_flat(flats[i])
	var rewind_same: bool = rewound.snapshot() == first.end
	var deaf: Dictionary = _fly(NoCountermeasuresWorld, flats)
	var caught: bool = deaf.flares != FLARE_DROPS or deaf.chaff != CHAFF_DROPS
	return {
		"name": "Flare and chaff buttons",
		"passed": right_ticks and first.placed and same and rewind_same and in_air > 0 and caught,
		"detail": "in a ten-second flight, %d presses of the flare button (one held a second tick) dropped flares on ticks %s and %d presses of the chaff button dropped chaff on ticks %s (wanted %s and %s), %s; replayed from its inputs it ended %s, and rewound with %d in the air it re-simulated %s; control: a world that never drops them %s" % [
			FLARE_DROPS.size(), str(first.flares), CHAFF_DROPS.size(), str(first.chaff), str(FLARE_DROPS), str(CHAFF_DROPS),
			"each just behind the jet where it ended that tick" if first.placed else "NOT where the jet ended the tick",
			"identical to the bit" if same else "DIFFERENT", in_air, "exactly" if rewind_same else "DIFFERENTLY",
			"was caught" if caught else "was NOT caught"],
	}


## True Star Stage 9: heat rises with throttle and afterburner.
func test_heat_rises_with_throttle() -> Dictionary:
	var jet: RefCounted = Jet.new()
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	jet.configure(data, stores)
	jet.core_spool = 0.2
	jet.afterburner = 0.0
	var idle: float = jet.heat()
	jet.core_spool = 1.0
	jet.afterburner = 0.0
	var mil: float = jet.heat()
	jet.afterburner = 1.0
	var ab: float = jet.heat()
	var rises: bool = idle < mil and mil < ab
	return {
		"name": "Heat rises with throttle",
		"passed": rises,
		"detail": "idle %.2f, military %.2f, afterburner %.2f" % [idle, mil, ab],
	}


## True Star Stage 9: a flare only beats a lock when hotter than the tailpipe.
func test_flare_only_beats_hotter_than_tailpipe() -> Dictionary:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
	var shooter: RefCounted = world.jets[0]
	var target: RefCounted = Jet.new()
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	target.configure(data, stores)
	world.add_jet(target)
	target.place(Vector3(0.0, 1000.0, -600.0), Vector3.ZERO, Quaternion.IDENTITY)
	target.core_spool = 0.5
	target.afterburner = 0.0
	var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
			Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
	missile.type.seeker = "heat"
	missile.target = 1
	# Cold flare should not steal
	var cold: Dictionary = {"position": Vector3(0.0, 1000.0, -500.0), "heat": 0.1, "from_jet": 1, "life": 60}
	world.flares.append(cold)
	world.step([])
	var stayed: bool = missile.target == 1
	# Hot flare should steal
	world.flares.clear()
	var hot: Dictionary = {"position": Vector3(0.0, 1000.0, -500.0), "heat": 3.0, "from_jet": 1, "life": 60}
	world.flares.append(hot)
	world.step([])
	var stolen: bool = missile.target == -3
	return {
		"name": "Flare only beats hotter than tailpipe",
		"passed": stayed and stolen,
		"detail": "cold flare kept lock=%s, hot flare stole=%s" % [stayed, stolen],
	}


## True Star Stage 9: chaff or a hard turn breaks a radar lock.
func test_chaff_breaks_radar_lock() -> Dictionary:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
	var shooter: RefCounted = world.jets[0]
	var target: RefCounted = Jet.new()
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	target.configure(data, stores)
	world.add_jet(target)
	target.place(Vector3(0.0, 1000.0, -800.0), Vector3.ZERO, Quaternion.IDENTITY)
	var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
			Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
	missile.type.seeker = "radar"
	missile.target = 1
	var chaff: Dictionary = {"position": Vector3(0.0, 1000.0, -400.0), "from_jet": 1, "life": 60}
	world.chaff.append(chaff)
	world.step([])
	var broken: bool = missile.lock_lost or missile.target == -1
	return {
		"name": "Chaff breaks radar lock",
		"passed": broken,
		"detail": "radar lock broken by chaff: lock_lost=%s target=%d" % [missile.lock_lost, missile.target],
	}


## True Star Stage 9: the sun can pull a heat-seeker.
func test_sun_pulls_heat_seeker() -> Dictionary:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
	var shooter: RefCounted = world.jets[0]
	var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
			Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3(0.3, 0.7, 0.2).normalized())
	missile.type.seeker = "heat"
	missile.target = -1
	for i in 10:
		world.step([])
	var pulled: bool = missile.target == -2
	return {
		"name": "Sun pulls heat-seeker",
		"passed": pulled,
		"detail": "heat-seeker pointed at the sun locked it (target=%d)" % missile.target,
	}


## True Star Stage 9: a burning jet is hotter than a clean one.
func test_burning_jet_is_hotter() -> Dictionary:
	var jet: RefCounted = Jet.new()
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	jet.configure(data, stores)
	jet.core_spool = 0.5
	var clean: float = jet.heat()
	jet.damage_heat = 1.5
	var burning: float = jet.heat()
	var hotter: bool = burning > clean
	return {
		"name": "Burning jet is hotter",
		"passed": hotter,
		"detail": "clean %.2f, burning %.2f" % [clean, burning],
	}
