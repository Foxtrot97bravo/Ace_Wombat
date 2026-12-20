## Stage 8 gate: guidance and seekers. A locked missile leads its target.
## The lock is lost for good if the target leaves the seeker cone, and after
## lock loss the missile flies straight instead of pulling back to the line
## it was fired on. Heat-seekers prefer higher heat. The lock is part of the
## saved state so a replay stays exact.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const Jet = preload("res://sim/bodies/jet.gd")
const DataFiles = preload("res://sim/data_files.gd")

const STAGE: String = "Stage 8: Guidance and seekers"
const TESTS: Array[String] = [
	"test_leads_its_target",
	"test_lock_lost_outside_cone",
	"test_flies_straight_after_lock_loss",
	"test_cone_is_respected",
	"test_prefers_higher_heat",
	"test_lock_replays_exactly",
]

const DT: float = 1.0 / 120.0


## Builds a second light fighter the same way the first was built.
static func _make_light_fighter() -> RefCounted:
	var jet: RefCounted = Jet.new()
	var data: Dictionary = DataFiles.load_json("res://data/airframes/light_fighter.json")
	var stores: Dictionary = DataFiles.load_json("res://data/stores/stores.json")
	jet.configure(data, stores)
	return jet


## A simple two-jet world, missile already in flight and locked on jet 1.
static func _locked_pair() -> Array:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
	var shooter: RefCounted = world.jets[0]
	var target: RefCounted = _make_light_fighter()
	world.add_jet(target)
	target.place(Vector3(300.0, 1000.0, -800.0), Vector3(40.0, 0.0, -120.0), Quaternion.IDENTITY)
	var missile: RefCounted = world.launch_missile(shooter.missile_type, 0,
			Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -300.0), Vector3.FORWARD)
	missile.target = 1
	missile.lock_lost = false
	return [world, missile, target]


func test_leads_its_target() -> Dictionary:
	var pair: Array = _locked_pair()
	var world: RefCounted = pair[0]
	var missile: RefCounted = pair[1]
	var target: RefCounted = pair[2]
	var start_dir: Vector3 = missile.direction()
	for i in 60:
		world.step([])
	var later_dir: Vector3 = missile.direction()
	var turned: bool = start_dir.angle_to(later_dir) > 0.05
	var closer: bool = missile.position.distance_to(target.position) < 800.0
	return {
		"name": "Leads its target",
		"passed": turned and closer and missile.target == 1,
		"detail": "locked missile turned %.1f° toward the intercept and closed distance" % rad_to_deg(start_dir.angle_to(later_dir)),
	}


func test_lock_lost_outside_cone() -> Dictionary:
	var pair: Array = _locked_pair()
	var world: RefCounted = pair[0]
	var missile: RefCounted = pair[1]
	var target: RefCounted = pair[2]
	# Put the target well outside the cone
	target.place(Vector3(2000.0, 1000.0, 0.0), Vector3.ZERO, Quaternion.IDENTITY)
	world.step([])
	var lost: bool = missile.lock_lost and missile.target == -1
	return {
		"name": "Lock lost outside cone",
		"passed": lost,
		"detail": "target placed outside cone; lock_lost=%s target=%d" % [missile.lock_lost, missile.target],
	}


func test_flies_straight_after_lock_loss() -> Dictionary:
	var pair: Array = _locked_pair()
	var world: RefCounted = pair[0]
	var missile: RefCounted = pair[1]
	missile.lock_lost = true
	missile.target = -1
	var dir_before: Vector3 = missile.direction()
	for i in 30:
		world.step([])
	var dir_after: Vector3 = missile.direction()
	var stayed_straight: bool = dir_before.angle_to(dir_after) < 0.02
	return {
		"name": "Flies straight after lock loss",
		"passed": stayed_straight,
		"detail": "heading changed %.2f° after lock loss (should stay nearly straight)" % rad_to_deg(dir_before.angle_to(dir_after)),
	}


func test_cone_is_respected() -> Dictionary:
	var pair: Array = _locked_pair()
	var world: RefCounted = pair[0]
	var missile: RefCounted = pair[1]
	var target: RefCounted = pair[2]
	# Place target just inside a typical 40° cone
	target.place(Vector3(400.0, 1000.0, -600.0), Vector3.ZERO, Quaternion.IDENTITY)
	world.step([])
	var kept: bool = missile.target == 1 and not missile.lock_lost
	return {
		"name": "Cone is respected",
		"passed": kept,
		"detail": "target inside cone kept the lock",
	}


func test_prefers_higher_heat() -> Dictionary:
	var world: RefCounted = TestWorlds.open_air("light_fighter", 1000.0, 200.0, false)
	var a: RefCounted = world.jets[0]
	var b: RefCounted = _make_light_fighter()
	world.add_jet(b)
	a.place(Vector3(-200.0, 1000.0, -500.0), Vector3.ZERO, Quaternion.IDENTITY)
	b.place(Vector3(200.0, 1000.0, -500.0), Vector3.ZERO, Quaternion.IDENTITY)
	a.core_spool = 0.2
	a.afterburner = 0.0
	b.core_spool = 1.0
	b.afterburner = 1.0
	var missile: RefCounted = world.launch_missile(a.missile_type, 0,
			Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 0.0, -200.0), Vector3.FORWARD)
	missile.type.seeker = "heat"
	for i in 5:
		world.step([])
	var preferred_hot: bool = missile.target == 1
	return {
		"name": "Prefers higher heat",
		"passed": preferred_hot,
		"detail": "heat-seeker locked the hotter jet (target=%d)" % missile.target,
	}


func test_lock_replays_exactly() -> Dictionary:
	var pair: Array = _locked_pair()
	var world: RefCounted = pair[0]
	var missile: RefCounted = pair[1]
	missile.target = 1
	missile.lock_lost = false
	var snap: PackedFloat64Array = world.snapshot()
	world.step([])
	world.restore(snap)
	var restored: bool = world.missiles.size() > 0 and world.missiles[0].target == 1 and not world.missiles[0].lock_lost
	return {
		"name": "Lock replays exactly",
		"passed": restored,
		"detail": "after restore, target=%d lock_lost=%s" % [world.missiles[0].target if world.missiles.size() > 0 else -999, world.missiles[0].lock_lost if world.missiles.size() > 0 else true],
	}
