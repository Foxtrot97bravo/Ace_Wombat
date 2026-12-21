## Stage 9 gate: heat, radar and warnings. A heat-seeker takes the highest
## heat in its cone. Flares work only when hotter than the tailpipe. A radar
## lock holds unless the target notches with terrain behind it, drops chaff,
## or pulls a hard turn. Radar needs line of sight. Radar locks and launches
## warn; heat-seekers stay silent without a missile approach warning part.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const Jet = preload("res://sim/bodies/jet.gd")
const DataFiles = preload("res://sim/data_files.gd")
const NoCountermeasuresWorld = preload("res://tests/controls/no_countermeasures_world.gd")
const FlareBlindWorld = preload("res://tests/controls/flare_blind_world.gd")
const SunBlindWorld = preload("res://tests/controls/sun_blind_world.gd")
const OpenNotchWorld = preload("res://tests/controls/open_notch_world.gd")
const SightlessRadarWorld = preload("res://tests/controls/sightless_radar_world.gd")
const HeatWarnsWorld = preload("res://tests/controls/heat_warns_world.gd")
const FlatHeatJet = preload("res://tests/controls/flat_heat_jet.gd")
const DamageBlindJet = preload("res://tests/controls/damage_blind_jet.gd")
const SearchRadar = preload("res://sim/avionics/search_radar.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Missile = preload("res://sim/bodies/missile.gd")

const STAGE: String = "Stage 9: Heat, radar and warnings"
const TESTS: Array[String] = [
	"test_flare_and_chaff_buttons",
	"test_heat_rises_with_throttle",
	"test_burning_jet_is_hotter",
	"test_highest_heat_in_the_cone",
	"test_flare_only_beats_hotter_than_tailpipe",
	"test_idle_flares_beat_most",
	"test_afterburner_flares_beat_few",
	"test_chaff_breaks_radar_lock",
	"test_hard_turn_breaks_radar_lock",
	"test_notch_with_terrain_behind",
	"test_radar_needs_line_of_sight",
	"test_sun_pulls_heat_seeker",
	"test_warnings",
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




## Heat rises with throttle and afterburner, on both airframes. Control: a
## heat value that ignores the throttle does not rise, and is caught.
func test_heat_rises_with_throttle() -> Dictionary:
	var rose: int = 0
	var trials: int = 0
	for airframe in ["light_fighter", "heavy_interceptor"]:
		for i in 8:
			trials += 1
			var jet: RefCounted = JetFactory.create(airframe)
			jet.core_spool = 0.1 + float(i) * 0.05
			jet.afterburner = 0.0
			var low: float = jet.heat()
			jet.core_spool = 1.0
			var mil: float = jet.heat()
			jet.afterburner = 1.0
			var ab: float = jet.heat()
			if low < mil and mil < ab:
				rose += 1
	var flat: RefCounted = FlatHeatJet.new()
	flat.core_spool = 0.1
	flat.afterburner = 0.0
	var flat_low: float = flat.heat()
	flat.core_spool = 1.0
	var flat_mil: float = flat.heat()
	flat.afterburner = 1.0
	var flat_ab: float = flat.heat()
	var control_caught: bool = not (flat_low < flat_mil and flat_mil < flat_ab)
	return {
		"name": "Heat rises with throttle",
		"passed": rose == trials and control_caught,
		"detail": "%d of %d trials rose from idle to military to afterburner; control: a heat that ignores throttle %s" % [
			rose, trials, "was caught" if control_caught else "was NOT caught"],
	}


## A burning engine is hotter than the same jet undamaged. Control: an
## undamaged jet reads the same heat twice.
func test_burning_jet_is_hotter() -> Dictionary:
	var hotter: int = 0
	var same: int = 0
	var trials: int = 8
	for i in trials:
		var jet: RefCounted = JetFactory.create("light_fighter")
		jet.core_spool = 0.3 + float(i) * 0.05
		var clean: float = jet.heat()
		jet.take_hit(1, 40.0 + float(i) * 5.0)
		if jet.heat() > clean + 0.05:
			hotter += 1
		var blind: RefCounted = DamageBlindJet.new()
		blind.core_spool = 0.3 + float(i) * 0.05
		var blind_clean: float = blind.heat()
		blind.take_hit(1, 40.0 + float(i) * 5.0)
		if absf(blind.heat() - blind_clean) < 0.001:
			same += 1
	return {
		"name": "Burning jet is hotter",
		"passed": hotter == trials and same == trials,
		"detail": "%d of %d damaged engines were hotter; control: a heat that ignores damage stayed the same on %d of %d, and %s" % [
			hotter, trials, same, trials, "was caught" if same == trials else "was NOT caught"],
	}


## The heat-seeker takes the hotter jet in its cone, including a hotter
## second jet. Control: a cooler second jet does not steal the lock.
func test_highest_heat_in_the_cone() -> Dictionary:
	var took_hot: int = 0
	var kept_cool: int = 0
	var trials: int = 6
	for i in trials:
		var hot: RefCounted = _heat_pair(0.2, 1.0)
		if hot.target == 2:
			took_hot += 1
		var cool: RefCounted = _heat_pair(1.0, 0.2)
		if cool.target == 1:
			kept_cool += 1
	return {
		"name": "Highest heat in the cone",
		"passed": took_hot == trials and kept_cool == trials,
		"detail": "the hotter second jet took the lock on %d of %d; control: a cooler second jet left the lock on %d of %d" % [
			took_hot, trials, kept_cool, trials],
	}


static func _heat_pair(first_ab: float, second_ab: float) -> RefCounted:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 2000.0, 0.0, false)
	world.jets[0].place(Vector3(0.0, 2000.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
	for spec in [[1, first_ab, -40.0], [2, second_ab, 40.0]]:
		var jet: RefCounted = JetFactory.create("light_fighter")
		world.add_jet(jet)
		jet.place(Vector3(spec[2], 2000.0, -1800.0), Vector3(0.0, 0.0, -160.0), Quaternion.IDENTITY)
		jet.core_spool = 1.0
		jet.afterburner = spec[1]
	var missile: RefCounted = world.launch_missile(0, 0, Vector3(0.0, 2000.0, -20.0), Vector3(0.0, 0.0, -520.0), Vector3(0.0, 0.0, -1.0))
	missile.type.seeker = "heat"
	missile.age = missile.type.rail_drop_ticks + 1
	world.step([])
	return missile


## A flare cooler than the tailpipe leaves the lock. A hotter flare takes it.
## Both airframes, several throttles. Control: a seeker blind to flares keeps
## the lock against the hotter flare, and is caught.
func test_flare_only_beats_hotter_than_tailpipe() -> Dictionary:
	var cold_kept: int = 0
	var hot_stole: int = 0
	var blind_kept: int = 0
	var trials: int = 0
	for airframe in ["light_fighter", "heavy_interceptor"]:
		for ab in [0.0, 1.0]:
			trials += 1
			if _flare_lock(SimWorld, airframe, ab, 0.4) == 1:
				cold_kept += 1
			if _flare_lock(SimWorld, airframe, ab, 3.0) == -3:
				hot_stole += 1
			if _flare_lock(FlareBlindWorld, airframe, ab, 3.0) == 1:
				blind_kept += 1
	var caught: bool = blind_kept == trials
	return {
		"name": "Flare only beats hotter than tailpipe",
		"passed": cold_kept == trials and hot_stole == trials and caught,
		"detail": "a cooler flare kept the lock on %d of %d, and a hotter flare took it on %d; control: a seeker blind to flares kept the lock on %d, and %s" % [
			cold_kept, trials, hot_stole, blind_kept, "was caught" if caught else "was NOT caught"],
	}


static func _flare_lock(world_script: GDScript, airframe: String, afterburner: float, flare_heat: float) -> int:
	var world: RefCounted = world_script.new()
	world.terrain = TestWorlds.open_air(airframe, 2000.0, 0.0, false).terrain
	var shooter: RefCounted = JetFactory.create(airframe)
	shooter.place(Vector3(0.0, 2000.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
	world.add_jet(shooter)
	var target: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(target)
	target.place(Vector3(0.0, 2000.0, -1600.0), Vector3(0.0, 0.0, -160.0), Quaternion.IDENTITY)
	target.core_spool = 1.0
	target.afterburner = afterburner
	var missile: RefCounted = world.launch_missile(0, 0, Vector3(0.0, 2000.0, -20.0), Vector3(0.0, 0.0, -520.0), Vector3(0.0, 0.0, -1.0))
	missile.type.seeker = "heat"
	missile.target = 1
	missile.age = missile.type.rail_drop_ticks + 1
	world.drop_flare(1, flare_heat)
	world.step([])
	return missile.target


## Long-range shots, idle throttle, flare dropped from early to late. About
## 7 of 10 miss the jet. Control: the same shots with no flare all hit, and
## a seeker blind to flares hits them too.
func test_idle_flares_beat_most() -> Dictionary:
	var delays: Array[int] = [60, 120, 180, 240, 300, 360, 420, 600, 660, 720]
	var beaten: int = 0
	var bare_hits: int = 0
	var blind_hits: int = 0
	for delay in delays:
		if _flare_shot(SimWorld, false, delay).missed:
			beaten += 1
		if _flare_shot(SimWorld, false, -1).hit:
			bare_hits += 1
		if _flare_shot(FlareBlindWorld, false, delay).hit:
			blind_hits += 1
	var rate: float = float(beaten) / float(delays.size())
	var caught: bool = bare_hits == delays.size() and blind_hits == delays.size()
	return {
		"name": "Idle plus flares beat most",
		"passed": beaten >= 6 and beaten <= 8 and caught,
		"detail": "idle throttle plus flares beat %d of %d (True Star about 7); control: with no flare %d of %d hit, and a seeker blind to flares hit %d, and %s" % [
			beaten, delays.size(), bare_hits, delays.size(), blind_hits, "was caught" if caught else "was NOT caught"],
	}


## The same shots on afterburner. Flares beat at most 1 of 10. Control: the
## idle shots above are the ones the flare can beat; here the tailpipe is
## hotter than the flare, so a seeker that ignores heat would be caught by
## the idle gate's blind control.
func test_afterburner_flares_beat_few() -> Dictionary:
	var delays: Array[int] = [60, 120, 180, 240, 300, 360, 420, 600, 660, 720]
	var beaten: int = 0
	var bare_hits: int = 0
	for delay in delays:
		if _flare_shot(SimWorld, true, delay).missed:
			beaten += 1
		if _flare_shot(SimWorld, true, -1).hit:
			bare_hits += 1
	var caught: bool = bare_hits == delays.size()
	return {
		"name": "Afterburner plus flares beat few",
		"passed": beaten <= 1 and caught,
		"detail": "afterburner plus flares beat %d of %d (True Star at most 1); control: with no flare %d of %d hit, and %s" % [
			beaten, delays.size(), bare_hits, delays.size(), "was caught" if caught else "was NOT caught"],
	}


static func _flare_shot(world_script: GDScript, afterburner: bool, delay: int) -> Dictionary:
	var world: RefCounted = world_script.new()
	world.terrain = TestWorlds.open_air("light_fighter", 2500.0, 0.0, false).terrain
	var shooter: RefCounted = JetFactory.create("light_fighter")
	shooter.place(Vector3(0.0, 2500.0, 0.0), Vector3(0.0, 0.0, -220.0), Quaternion.IDENTITY)
	world.add_jet(shooter)
	var target: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(target)
	target.place(Vector3(0.0, 2500.0, -2800.0), Vector3(0.0, 0.0, -160.0), Quaternion.IDENTITY)
	target.core_spool = 1.0 if afterburner else 0.2
	target.afterburner = 1.0 if afterburner else 0.0
	var hold := SimInput.new()
	hold.throttle = 1.0 if afterburner else 0.15
	var shooter_hold := SimInput.new()
	shooter_hold.throttle = 0.7
	var missile: RefCounted = world.launch_missile(0, 0, Vector3(0.0, 2500.0, -20.0), Vector3(0.0, 0.0, -560.0), Vector3(0.0, 0.0, -1.0))
	missile.type.seeker = "heat"
	missile.target = 1
	missile.age = missile.type.rail_drop_ticks + 1
	var hit: bool = false
	for i in 1600:
		if delay >= 0 and i == delay:
			world.drop_flare(1)
		if world.missiles.is_empty():
			break
		world.step([shooter_hold, hold])
		if not world.missile_ends.is_empty():
			var how: int = world.missile_ends[0].how
			hit = how == Missile.End.FUSE or how == Missile.End.HIT
			break
	return {"hit": hit, "missed": not hit}


## Chaff dropped by the locked target breaks a radar lock. Control: the same
## shot with no chaff keeps the lock.
func test_chaff_breaks_radar_lock() -> Dictionary:
	var broken: int = 0
	var held: int = 0
	var trials: int = 6
	for i in trials:
		if _radar_shot(true, false).lost:
			broken += 1
		if not _radar_shot(false, false).lost:
			held += 1
	return {
		"name": "Chaff breaks radar lock",
		"passed": broken == trials and held == trials,
		"detail": "chaff broke the lock on %d of %d; control: with no chaff the lock held on %d" % [broken, trials, held],
	}


static func _radar_shot(chaff: bool, hard: bool) -> Dictionary:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 2000.0, 0.0, false)
	world.jets[0].place(Vector3(0.0, 2000.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
	var target: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(target)
	target.place(Vector3(0.0, 2000.0, -1800.0), Vector3(0.0, 0.0, -180.0), Quaternion.IDENTITY)
	var missile: RefCounted = world.launch_missile(0, 0, Vector3(0.0, 2000.0, -20.0), Vector3(0.0, 0.0, -520.0), Vector3(0.0, 0.0, -1.0))
	missile.type.seeker = "radar"
	missile.target = 1
	missile.age = missile.type.rail_drop_ticks + 1
	if chaff:
		world.drop_chaff(1)
	var pull := SimInput.new()
	pull.throttle = 1.0
	pull.pitch = 1.0 if hard else 0.0
	var shooter := SimInput.new()
	shooter.throttle = 0.7
	var peak: float = 0.0
	for i in 180:
		world.step([shooter, pull])
		peak = maxf(peak, target.load_factor)
		if world.missiles.is_empty():
			break
	var lost: bool = world.missiles.is_empty() or missile.lock_lost or missile.target != 1
	return {"lost": lost, "peak": peak}


## A hard pull breaks a radar lock. A gentle pull holds it. Control: the
## gentle pull is the case the hard-turn rule must not break.
func test_hard_turn_breaks_radar_lock() -> Dictionary:
	var broken: int = 0
	var held: int = 0
	var trials: int = 4
	var peak: float = 0.0
	var gentle_peak: float = 0.0
	for i in trials:
		var hard: Dictionary = _radar_shot(false, true)
		peak = maxf(peak, hard.peak)
		if hard.lost and hard.peak >= 6.5:
			broken += 1
		var gentle: Dictionary = _radar_gentle()
		gentle_peak = maxf(gentle_peak, gentle.peak)
		if not gentle.lost and gentle.peak < 6.5:
			held += 1
	return {
		"name": "Hard turn breaks radar lock",
		"passed": broken == trials and held == trials,
		"detail": "a hard pull reached %.1f G and broke the lock on %d of %d; control: a gentle pull reached %.1f G and held the lock on %d" % [
			peak, broken, trials, gentle_peak, held],
	}


static func _radar_gentle() -> Dictionary:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 2000.0, 0.0, false)
	world.jets[0].place(Vector3(0.0, 2000.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
	var target: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(target)
	target.place(Vector3(0.0, 2000.0, -1800.0), Vector3(0.0, 0.0, -180.0), Quaternion.IDENTITY)
	var missile: RefCounted = world.launch_missile(0, 0, Vector3(0.0, 2000.0, -20.0), Vector3(0.0, 0.0, -520.0), Vector3(0.0, 0.0, -1.0))
	missile.type.seeker = "radar"
	missile.target = 1
	missile.age = missile.type.rail_drop_ticks + 1
	var pull := SimInput.new()
	pull.throttle = 0.7
	pull.pitch = 0.2
	var shooter := SimInput.new()
	shooter.throttle = 0.7
	var peak: float = 0.0
	for i in 180:
		world.step([shooter, pull])
		peak = maxf(peak, target.load_factor)
		if world.missiles.is_empty():
			break
	var lost: bool = world.missiles.is_empty() or missile.lock_lost or missile.target != 1
	return {"lost": lost, "peak": peak}


## Ten notch attempts with terrain behind the target. About 7 break the
## lock. The same turns with clear sky behind hold. Control: a radar that
## ignores the terrain breaks the clear-sky notches, and is caught.
func test_notch_with_terrain_behind() -> Dictionary:
	var offsets: Array[float] = [0.0, 5.0, 10.0, 15.0, 20.0, 25.0, 30.0, 40.0, 50.0, 60.0]
	var broke: int = 0
	var sky_held: int = 0
	var control_broke: int = 0
	for off in offsets:
		if _notch(SimWorld, true, off):
			broke += 1
		if not _notch(SimWorld, false, off):
			sky_held += 1
		if _notch(OpenNotchWorld, false, off):
			control_broke += 1
	var caught: bool = control_broke >= 6
	return {
		"name": "Notch with terrain behind",
		"passed": broke >= 6 and broke <= 8 and sky_held == offsets.size() and caught,
		"detail": "notching with terrain behind broke the lock on %d of %d (True Star about 7); the same turns with clear sky held on %d; control: a radar that ignores the terrain broke %d clear-sky notches, and %s" % [
			broke, offsets.size(), sky_held, control_broke, "was caught" if caught else "was NOT caught"],
	}


static func _notch(world_script: GDScript, ridge: bool, off_deg: float) -> bool:
	var world: RefCounted = world_script.new()
	if ridge:
		world.terrain = TestWorlds.test_range_terrain()
	else:
		world.terrain = TestWorlds.open_air("light_fighter", 700.0, 0.0, false).terrain
	var shooter: RefCounted = JetFactory.create("light_fighter")
	var target_at := Vector3(-3000.0, 700.0, -3000.0)
	var missile_at := Vector3(-1000.0, 700.0, -3000.0)
	shooter.place(missile_at, Vector3(-200.0, 0.0, 0.0), Quaternion.IDENTITY)
	world.add_jet(shooter)
	var target: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(target)
	var look := Vector3(-1.0, 0.0, 0.0)
	var beam := Vector3(0.0, 0.0, 1.0)
	var phi: float = deg_to_rad(off_deg)
	var vel: Vector3 = (beam * cos(phi) + look * sin(phi)) * 180.0
	target.place(target_at, vel, Quaternion.IDENTITY)
	var missile: RefCounted = world.launch_missile(0, 0, missile_at + Vector3(-20.0, 0.0, 0.0), Vector3(-520.0, 0.0, 0.0), look)
	missile.type.seeker = "radar"
	missile.target = 1
	missile.age = missile.type.rail_drop_ticks + 1
	world.step([])
	return missile.lock_lost or missile.target != 1


## A radar lock needs line of sight. Terrain between the missile and the jet
## loses the lock, and the fitted search radar hides that jet. Control: a
## radar that ignores terrain keeps the lock, and is caught.
func test_radar_needs_line_of_sight() -> Dictionary:
	var hidden: int = 0
	var shown: int = 0
	var control_kept: int = 0
	var trials: int = 4
	var radar: RefCounted = SearchRadar.fitted("light_fighter")
	for i in trials:
		var z: float = -1480.0 + float(i) * 40.0
		if _los_lock(SimWorld, z):
			hidden += 1
		if not _los_lock(SimWorld, z, false):
			shown += 1
		if not _los_lock(SightlessRadarWorld, z):
			control_kept += 1
	var terrain: RefCounted = TestWorlds.test_range_terrain()
	var eye := Vector3(-1200.0, 700.0, -1480.0)
	var clear_jet := Vector3(-2000.0, 700.0, -1480.0)
	var hidden_jet := Vector3(-3700.0, 700.0, -1480.0)
	var radar_hides: bool = radar.shows(terrain, eye, Vector3(-1.0, 0.0, 0.0), clear_jet) \
			and not radar.shows(terrain, eye, Vector3(-1.0, 0.0, 0.0), hidden_jet)
	var caught: bool = control_kept == trials
	return {
		"name": "Radar needs line of sight",
		"passed": hidden == trials and shown == trials and radar_hides and caught,
		"detail": "terrain hid the lock on %d of %d, and a clear line held it on %d; the search radar hid the blocked jet; control: a radar that ignores terrain kept the lock on %d, and %s" % [
			hidden, trials, shown, control_kept, "was caught" if caught else "was NOT caught"],
	}


## Returns true when the lock is lost. `blocked` puts the target behind the ridge.
static func _los_lock(world_script: GDScript, z: float, blocked: bool = true) -> bool:
	var world: RefCounted = world_script.new()
	world.terrain = TestWorlds.test_range_terrain()
	var shooter: RefCounted = JetFactory.create("light_fighter")
	var missile_at := Vector3(-1200.0, 700.0, z)
	shooter.place(missile_at, Vector3(-200.0, 0.0, 0.0), Quaternion.IDENTITY)
	world.add_jet(shooter)
	var target: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(target)
	var target_at := Vector3(-3700.0 if blocked else -2000.0, 700.0, z)
	target.place(target_at, Vector3(-160.0, 0.0, 0.0), Quaternion.IDENTITY)
	var missile: RefCounted = world.launch_missile(0, 0, missile_at + Vector3(-20.0, 0.0, 0.0), Vector3(-520.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0))
	missile.type.seeker = "radar"
	missile.target = 1
	missile.age = missile.type.rail_drop_ticks + 1
	world.step([])
	return missile.lock_lost or missile.target != 1


## Shots within 10° of the sun, against a military tailpipe, chase the sun
## about half the time. A shot 20° off stays on the jet. Control: a seeker
## blind to the sun never takes it.
func test_sun_pulls_heat_seeker() -> Dictionary:
	var pulled: int = 0
	var blind: int = 0
	var trials: int = 10
	for i in trials:
		var off: float = 0.5 + float(i)
		if _sun_shot(SimWorld, off) == -2:
			pulled += 1
		if _sun_shot(SunBlindWorld, off) == -2:
			blind += 1
	var outside: bool = _sun_shot(SimWorld, 20.0) == 1
	var caught: bool = blind == 0
	return {
		"name": "Sun pulls heat-seeker",
		"passed": pulled >= 4 and pulled <= 6 and outside and caught,
		"detail": "%d of %d shots within 10° of the sun chased it (True Star about half); a shot 20° off %s; control: a seeker blind to the sun chased it on %d, and %s" % [
			pulled, trials, "stayed on the jet" if outside else "left the jet", blind, "was caught" if caught else "was NOT caught"],
	}


static func _sun_shot(world_script: GDScript, off_deg: float) -> int:
	var world: RefCounted = world_script.new()
	world.terrain = TestWorlds.open_air("light_fighter", 2500.0, 0.0, false).terrain
	var shooter: RefCounted = JetFactory.create("light_fighter")
	shooter.place(Vector3(0.0, 2500.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
	world.add_jet(shooter)
	var aim: Vector3 = _off_sun(off_deg)
	var target: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(target)
	target.place(aim * 2000.0 + Vector3(0.0, 2500.0, 0.0), aim * 160.0, Quaternion.IDENTITY)
	target.core_spool = 1.0
	target.afterburner = 0.0
	var missile: RefCounted = world.launch_missile(0, 0, Vector3(0.0, 2500.0, 0.0), aim * 560.0, aim)
	missile.type.seeker = "heat"
	missile.age = missile.type.rail_drop_ticks + 1
	world.step([])
	return missile.target


static func _off_sun(deg: float) -> Vector3:
	var sun: Vector3 = SimConstants.SUN
	var side: Vector3 = sun.cross(Vector3.UP).normalized()
	return (sun * cos(deg_to_rad(deg)) + side * sin(deg_to_rad(deg))).normalized()


## A radar lock and a radar launch warn at once. A heat-seeker stays silent
## unless the jet carries a missile approach warning part. Control: a world
## that warns on every lock is caught.
func test_warnings() -> Dictionary:
	var radar_lock: bool = _lock_warns(SimWorld, "radar", false)
	var heat_silent: bool = not _lock_warns(SimWorld, "heat", false)
	var heat_part: bool = _lock_warns(SimWorld, "heat", true)
	var radar_launch: bool = _launch_warns(SimWorld, "heavy_interceptor", false)
	var heat_launch_silent: bool = not _launch_warns(SimWorld, "light_fighter", false)
	var heat_launch_part: bool = _launch_warns(SimWorld, "light_fighter", true)
	var control_caught: bool = _lock_warns(HeatWarnsWorld, "heat", false) and _launch_warns(HeatWarnsWorld, "light_fighter", false)
	var passed: bool = radar_lock and heat_silent and heat_part and radar_launch and heat_launch_silent and heat_launch_part and control_caught
	return {
		"name": "Radar warns, heat stays silent",
		"passed": passed,
		"detail": "radar lock warned %s, radar launch warned %s; heat lock silent %s and heat launch silent %s; with the warning part, heat lock warned %s and heat launch warned %s; control: a world that warns on every heat-seeker %s" % [
			radar_lock, radar_launch, heat_silent, heat_launch_silent, heat_part, heat_launch_part,
			"was caught" if control_caught else "was NOT caught"],
	}


static func _lock_warns(world_script: GDScript, seeker: String, part: bool) -> bool:
	var world: RefCounted = world_script.new()
	world.terrain = TestWorlds.open_air("light_fighter", 2000.0, 0.0, false).terrain
	var shooter: RefCounted = JetFactory.create("light_fighter")
	shooter.place(Vector3(0.0, 2000.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
	world.add_jet(shooter)
	var target: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(target)
	target.place(Vector3(0.0, 2000.0, -1600.0), Vector3(0.0, 0.0, -160.0), Quaternion.IDENTITY)
	target.missile_warning = part
	var missile: RefCounted = world.launch_missile(0, 0, Vector3(0.0, 2000.0, -20.0), Vector3(0.0, 0.0, -520.0), Vector3(0.0, 0.0, -1.0))
	missile.type.seeker = seeker
	missile.target = 1
	missile.age = missile.type.rail_drop_ticks + 1
	world.step([])
	return target.lock_warning


static func _launch_warns(world_script: GDScript, airframe: String, part: bool) -> bool:
	var world: RefCounted = world_script.new()
	world.terrain = TestWorlds.open_air(airframe, 2000.0, 0.0, false).terrain
	var shooter: RefCounted = JetFactory.create(airframe)
	shooter.place(Vector3(0.0, 2000.0, 0.0), Vector3(0.0, 0.0, -220.0), Quaternion.IDENTITY)
	world.add_jet(shooter)
	var target: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(target)
	target.place(Vector3(0.0, 2000.0, -1500.0), Vector3(0.0, 0.0, -180.0), Quaternion.IDENTITY)
	target.missile_warning = part
	var fire := SimInput.new()
	fire.throttle = 0.8
	fire.buttons = Jet.BUTTON_FIRE_MISSILE
	var hold := SimInput.new()
	hold.throttle = 0.6
	world.step([fire, hold])
	return target.launch_warning
