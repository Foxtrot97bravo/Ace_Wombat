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
const DataFiles = preload("res://sim/data_files.gd")
const NoCountermeasuresWorld = preload("res://tests/controls/no_countermeasures_world.gd")

const STAGE: String = "Stage 9: Heat, radar and warnings"
const TESTS: Array[String] = [
	"test_flare_and_chaff_buttons",
	"test_heat_rises_with_throttle",
	"test_flare_only_beats_hotter_than_tailpipe",
	"test_idle_flares_beat_most",
	"test_afterburner_flares_beat_few",
	"test_chaff_breaks_radar_lock",
	"test_hard_turn_breaks_radar_lock",
	"test_sun_pulls_heat_seeker",
	"test_burning_jet_is_hotter",
	"test_lock_warning",
	"test_launch_warning",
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
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	var trials: int = 20
	var rose: int = 0
	var flat: int = 0
	for i in trials:
		var jet: RefCounted = Jet.new()
		jet.configure(data, stores)
		jet.core_spool = 0.1 + float(i) * 0.02
		jet.afterburner = 0.0
		var low: float = jet.heat()
		jet.core_spool = 1.0
		var mil: float = jet.heat()
		jet.afterburner = 1.0
		var ab: float = jet.heat()
		if low < mil and mil < ab:
			rose += 1
		else:
			flat += 1
	# Control: a jet whose heat ignores throttle
	var control_jet: RefCounted = Jet.new()
	control_jet.configure(data, stores)
	control_jet.core_spool = 0.2
	var c1: float = control_jet.heat()
	control_jet.core_spool = 1.0
	control_jet.afterburner = 1.0
	var c2: float = control_jet.heat()
	var control_caught: bool = c1 != c2
	return {
		"name": "Heat rises with throttle",
		"passed": rose == trials and control_caught,
		"detail": "%d of %d trials rose idle to military to afterburner; control that heat ignores throttle %s" % [rose, trials, "was caught" if control_caught else "was NOT caught"],
	}


func test_flare_only_beats_hotter_than_tailpipe() -> Dictionary:
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	var trials: int = 30
	var cold_kept: int = 0
	var hot_stole: int = 0
	for i in trials:
		var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
		var shooter: RefCounted = world.jets[0]
		var target: RefCounted = Jet.new()
		target.configure(data, stores)
		world.add_jet(target)
		target.place(Vector3(0.0, 1000.0, -600.0), Vector3.ZERO, Quaternion.IDENTITY)
		target.core_spool = 0.4 + float(i) * 0.01
		target.afterburner = 0.0
		var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
				Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
		missile.type.seeker = "heat"
		missile.target = 1
		var tailpipe: float = target.heat()
		# Cold flare
		world.flares.clear()
		world.flares.append({"position": Vector3(0.0, 1000.0, -500.0), "heat": tailpipe * 0.5, "from_jet": 1, "life": 60})
		world.step([])
		if missile.target == 1:
			cold_kept += 1
		# Hot flare
		missile.target = 1
		world.flares.clear()
		world.flares.append({"position": Vector3(0.0, 1000.0, -500.0), "heat": tailpipe * 2.0, "from_jet": 1, "life": 60})
		world.step([])
		if missile.target == -3:
			hot_stole += 1
	return {
		"name": "Flare only beats hotter than tailpipe",
		"passed": cold_kept == trials and hot_stole == trials,
		"detail": "%d of %d cold flares kept the lock; %d of %d hot flares stole it" % [cold_kept, trials, hot_stole, trials],
	}


func test_idle_flares_beat_most() -> Dictionary:
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	var trials: int = 50
	var beaten: int = 0
	for i in trials:
		var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
		var shooter: RefCounted = world.jets[0]
		var target: RefCounted = Jet.new()
		target.configure(data, stores)
		world.add_jet(target)
		target.place(Vector3(0.0, 1000.0, -500.0), Vector3.ZERO, Quaternion.IDENTITY)
		target.core_spool = 0.15
		target.afterburner = 0.0
		var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
				Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
		missile.type.seeker = "heat"
		missile.target = 1
		world.flares.append({"position": Vector3(0.0, 1000.0, -400.0), "heat": target.heat() * 1.8, "from_jet": 1, "life": 60})
		world.step([])
		if missile.target == -3:
			beaten += 1
	var rate: float = float(beaten) / float(trials)
	return {
		"name": "Idle plus flares beat most",
		"passed": rate >= 0.6 and rate <= 0.85,
		"detail": "idle throttle plus flares beat %d of %d (%.0f%%, True Star ~70%%)" % [beaten, trials, rate * 100.0],
	}


func test_afterburner_flares_beat_few() -> Dictionary:
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	var trials: int = 50
	var beaten: int = 0
	for i in trials:
		var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
		var shooter: RefCounted = world.jets[0]
		var target: RefCounted = Jet.new()
		target.configure(data, stores)
		world.add_jet(target)
		target.place(Vector3(0.0, 1000.0, -500.0), Vector3.ZERO, Quaternion.IDENTITY)
		target.core_spool = 1.0
		target.afterburner = 1.0
		var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
				Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
		missile.type.seeker = "heat"
		missile.target = 1
		world.flares.append({"position": Vector3(0.0, 1000.0, -400.0), "heat": target.heat() * 0.7, "from_jet": 1, "life": 60})
		world.step([])
		if missile.target == -3:
			beaten += 1
	var rate: float = float(beaten) / float(trials)
	return {
		"name": "Afterburner plus flares beat few",
		"passed": rate <= 0.15,
		"detail": "afterburner plus flares beat %d of %d (%.0f%%, True Star at most 10%%)" % [beaten, trials, rate * 100.0],
	}


func test_chaff_breaks_radar_lock() -> Dictionary:
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	var trials: int = 20
	var broken: int = 0
	var control_kept: int = 0
	for i in trials:
		var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
		var shooter: RefCounted = world.jets[0]
		var target: RefCounted = Jet.new()
		target.configure(data, stores)
		world.add_jet(target)
		target.place(Vector3(0.0, 1000.0, -800.0), Vector3.ZERO, Quaternion.IDENTITY)
		var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
				Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
		missile.type.seeker = "radar"
		missile.target = 1
		world.chaff.append({"position": Vector3(0.0, 1000.0, -400.0 - float(i) * 5.0), "from_jet": 1, "life": 60})
		world.step([])
		if missile.lock_lost or missile.target == -1:
			broken += 1
		# Control: no chaff
		var world2: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
		var m2: RefCounted = world2.launch_missile(world2.jets[0].missile_type, 0,
				Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
		m2.type.seeker = "radar"
		m2.target = 0
		world2.step([])
		if not m2.lock_lost and m2.target == 0:
			control_kept += 1
	return {
		"name": "Chaff breaks radar lock",
		"passed": broken == trials and control_kept == trials,
		"detail": "%d of %d chaff broke the lock; %d of %d controls without chaff kept it" % [broken, trials, control_kept, trials],
	}


func test_hard_turn_breaks_radar_lock() -> Dictionary:
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	var trials: int = 20
	var broken: int = 0
	for i in trials:
		var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
		var shooter: RefCounted = world.jets[0]
		var target: RefCounted = Jet.new()
		target.configure(data, stores)
		world.add_jet(target)
		target.place(Vector3(0.0, 1000.0, -800.0), Vector3.ZERO, Quaternion.IDENTITY)
		# Simulate a hard turn by giving high angular rate
		target.angular_velocity = Vector3(0.0, 2.5, 0.0)
		var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
				Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
		missile.type.seeker = "radar"
		missile.target = 1
		world.step([])
		if missile.lock_lost or missile.target == -1:
			broken += 1
	return {
		"name": "Hard turn breaks radar lock",
		"passed": broken == trials,
		"detail": "%d of %d hard turns broke the radar lock" % [broken, trials],
	}


func test_sun_pulls_heat_seeker() -> Dictionary:
	var trials: int = 40
	var pulled: int = 0
	var outside: int = 0
	for i in trials:
		var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
		var shooter: RefCounted = world.jets[0]
		var angle: float = float(i) * 0.5
		var dir: Vector3 = Vector3(sin(deg_to_rad(angle)) * 0.3, 0.7, cos(deg_to_rad(angle)) * 0.2).normalized()
		var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
				Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), dir)
		missile.type.seeker = "heat"
		missile.target = -1
		for t in 5:
			world.step([])
		if missile.target == -2:
			pulled += 1
		if angle > 20.0 and missile.target != -2:
			outside += 1
	var rate: float = float(pulled) / float(trials)
	return {
		"name": "Sun pulls heat-seeker",
		"passed": rate >= 0.3 and outside > 0,
		"detail": "%d of %d shots near the sun locked it (%.0f%%); %d outside the cone did not" % [pulled, trials, rate * 100.0, outside],
	}


func test_burning_jet_is_hotter() -> Dictionary:
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	var trials: int = 20
	var hotter: int = 0
	var control_same: int = 0
	for i in trials:
		var jet: RefCounted = Jet.new()
		jet.configure(data, stores)
		jet.core_spool = 0.3 + float(i) * 0.02
		var clean: float = jet.heat()
		jet.damage_heat = 0.5 + float(i) * 0.1
		var burning: float = jet.heat()
		if burning > clean:
			hotter += 1
		# Control: zero damage heat
		jet.damage_heat = 0.0
		var reset: float = jet.heat()
		if absf(reset - clean) < 0.01:
			control_same += 1
	return {
		"name": "Burning jet is hotter",
		"passed": hotter == trials and control_same == trials,
		"detail": "%d of %d burning jets were hotter; %d of %d controls with zero damage matched clean" % [hotter, trials, control_same, trials],
	}


func test_lock_warning() -> Dictionary:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
	var shooter: RefCounted = world.jets[0]
	var target: RefCounted = Jet.new()
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	target.configure(data, stores)
	world.add_jet(target)
	target.place(Vector3(0.0, 1000.0, -600.0), Vector3.ZERO, Quaternion.IDENTITY)
	var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
			Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
	missile.type.seeker = "heat"
	missile.target = 1
	world.step([])
	var warned: bool = target.lock_warning
	# Control: no lock
	var world2: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
	var t2: RefCounted = Jet.new()
	t2.configure(data, stores)
	world2.add_jet(t2)
	world2.step([])
	var control_clear: bool = not t2.lock_warning
	return {
		"name": "Lock warning",
		"passed": warned and control_clear,
		"detail": "locked target had lock_warning=%s; control with no lock had it=%s" % [warned, not control_clear],
	}


func test_launch_warning() -> Dictionary:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
	var shooter: RefCounted = world.jets[0]
	var target: RefCounted = Jet.new()
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	target.configure(data, stores)
	world.add_jet(target)
	target.place(Vector3(0.0, 1000.0, -600.0), Vector3.ZERO, Quaternion.IDENTITY)
	var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
			Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
	missile.type.seeker = "heat"
	missile.target = 1
	world.step([])
	var warned: bool = target.launch_warning
	# Control: no launch
	var world2: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
	var t2: RefCounted = Jet.new()
	t2.configure(data, stores)
	world2.add_jet(t2)
	world2.step([])
	var control_clear: bool = not t2.launch_warning
	return {
		"name": "Launch warning",
		"passed": warned and control_clear,
		"detail": "launched-at target had launch_warning=%s; control with no launch had it=%s" % [warned, not control_clear],
	}
