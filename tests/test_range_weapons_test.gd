## The test range's weapons, in the range itself (it needs a window, so it runs
## with the visual tests): the jet starts with a rocket pod under each wing and
## a heavy bomb on the centreline, every time; the truck drones are parked;
## each weapon key sets off its own weapon and nothing else; and the
## killcam's replays hold the same trucks, so they restore the range's state
## exactly.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")

const STAGE: String = "Test range"
const STEP_S: float = 1.0 / 60.0
## How long each key is held (s).
const HOLD_S: float = 0.5
## The keys, and what each should set off: rockets, a bomb, a flare, chaff.
const KEYS: Array = [
	["fire_rockets", "rockets"], ["release_store", "bombs"], ["drop_flare", "flares"], ["drop_chaff", "chaff"],
	["", ""],
]


func run(tree: SceneTree) -> Array:
	return [await test_weapon_keys(tree)]


static func _frames(tree: SceneTree, count: int) -> void:
	for k in count:
		await tree.process_frame


## What's in the air: rockets, bombs, flares and chaff.
static func _counts(world: RefCounted) -> Dictionary:
	return {"rockets": world.rockets.size(), "bombs": world.bombs.size(), "flares": world.flares.size(),
		"chaff": world.chaff.size()}


## The test range's weapon keys (not in a gate): from a fresh start each time,
## holding each key for half a second sets off its own weapon and nothing else
## (T rockets, V the bomb, X a flare, C chaff), and pressing none sets off
## nothing. Every start puts the loadout back and stands the trucks up whole.
## The killcam's replay world restores the range's state to the bit. Control:
## a replay world without the trucks doesn't, and is caught.
func test_weapon_keys(tree: SceneTree) -> Dictionary:
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	tree.root.add_child(scene)
	await _frames(tree, 2)
	var world: RefCounted = scene.world
	var jet: RefCounted = world.jets[0]
	var loadout: Array = []
	for pylon in jet.loads.size():
		loadout.append(jet.store_on(pylon))
	var armed: bool = loadout == ["rocket_pod", "rocket_pod", "heavy_bomb"]
	var parked: int = world.trucks.size()
	var results: Array = []
	var right: bool = true
	var rearmed: bool = true
	for key in KEYS:
		scene._fly_again(0)
		var again: Array = []
		for pylon in jet.loads.size():
			again.append(jet.store_on(pylon))
		rearmed = rearmed and again == loadout and jet.pod_rockets[0] == 7 and jet.pod_rockets[1] == 7
		if key[0] != "":
			Input.action_press(key[0])
		for k in roundi(HOLD_S / STEP_S):
			scene._process(STEP_S)
		if key[0] != "":
			Input.action_release(key[0])
		scene._process(STEP_S)
		var after: Dictionary = _counts(world)
		var only_its_own: bool = true
		for kind in after:
			only_its_own = only_its_own and (after[kind] > 0) == (kind == key[1])
		right = right and only_its_own
		results.append("%s: %s" % [key[0] if key[0] != "" else "nothing", str(after)])
	# The trucks stand up whole again after a start.
	world.trucks[0].take_hit(world.trucks[0].strength)
	var wrecked_before: bool = world.trucks[0].wrecked
	scene._fly_again(0)
	var stood_up: bool = wrecked_before and not world.trucks[0].wrecked and world.trucks[0].structure == world.trucks[0].strength
	# The killcam's replay world, and a control without the trucks.
	for k in 30:
		scene._process(STEP_S)
	var state: PackedFloat64Array = world.snapshot()
	var replay: RefCounted = scene._make_replay_world()
	replay.restore(state)
	var restored: bool = replay.snapshot() == state
	var bare: RefCounted = SimWorld.new()
	bare.terrain = world.terrain
	bare.structures = world.structures
	bare.wind = world.wind
	for each in world.jets:
		bare.add_jet(JetFactory.create(each.airframe_id))
	bare.restore(state)
	var caught: bool = bare.snapshot() != state
	scene.queue_free()
	await _frames(tree, 2)
	return {
		"name": "Test range weapon keys",
		"passed": armed and parked == 8 and right and rearmed and stood_up and restored and caught,
		"detail": "the jet starts carrying %s (wanted rocket pods on both wings and a heavy bomb on the centreline: %s), put back on every start (%s); %d trucks parked, a wreck standing up whole on the next start (%s); each key held %.1f s from a fresh start set off only its own weapon (%s): %s; the killcam's replay world restored the range's state %s; control: a replay world without the trucks restored it %s, and was %s" % [
			str(loadout), "right" if armed else "WRONG", "yes" if rearmed else "NO", parked, "yes" if stood_up else "NO",
			HOLD_S, "right" if right else "WRONG", "; ".join(results), "to the bit" if restored else "DIFFERENTLY",
			"differently" if caught else "to the bit", "caught" if caught else "NOT caught"],
	}
