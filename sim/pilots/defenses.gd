## A side's defenses (Prototype missions: Front Line,
## res://data/ground/defenses.json): its sites, built where it holds ground
## (site.gd), with their crews, and its base's core buildings. Each armed
## site's crew looks out through its sight (sight.gd) and its gunner lays and
## fires its gun (gunner.gd, used as it is, as a ground vehicle's): anti-air
## sites at jets, coastal guns at ships, landing craft and anything ashore
## they see.
##
## Its radars see the enemy's jets far out, wherever their line to them is
## clear of the ground, cloud or no cloud, and a raid they see calls its base's
## alert fighters to scramble (the True Star: an airbase keeps a pair of
## fighters on alert that scramble when its radar sees a raid). With no radar
## left, a raid is seen only when the crew of a site close around the base
## (one of the group its core stands in) sees it by eye, later: kill the radar
## first and they launch late. A raid is over once no enemy jet has been seen
## for raid_over_s; the next one seen is a new raid.
##
## Its base falls once every one of its core buildings is wrecked.
##
## Not yet in the world's state, as the base's waves aren't: a replay or
## rewind of a match needs the world to build the same sites (Bases and the
## win).
extends RefCounted

const Sight = preload("res://sim/pilots/sight.gd")
const Gunner = preload("res://sim/pilots/gunner.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const DataFiles = preload("res://sim/data_files.gd")

const SITES_FILE: String = "res://data/ground/sites.json"

var side: int = 0
## Its sites' places in the world's vehicles, its core buildings' among
## them, and its radars'.
var sites := PackedInt32Array()
var core := PackedInt32Array()
var radars := PackedInt32Array()
## The sites close around its base: those of the group its core stands in.
var around_base := PackedInt32Array()
## Each armed site's crew, by its place: {"sight", "gunner", "drive": its
## controls}.
var crews: Dictionary = {}
## How far each radar sees jets, m, by its place.
var radar_reach: Dictionary = {}
## The raid now on: when it was first seen (world tick, -1 for none), whether
## a radar saw it then, and when an enemy jet was last seen.
var raid_since: int = -1
var raid_by_radar: bool = false
var raid_last_seen: int = -1
var raid_over_ticks: int = 0


## Builds its sites where a map's defenses for it stand (each group's "core"
## and "sites", [kind, x, z, heading in degrees]), on its side, with a crew at
## every armed site seeing as the sight numbers say.
func configure(world: RefCounted, placements: Dictionary, defense_side: int, sight_numbers: Dictionary,
		raid_over_s: float) -> RefCounted:
	side = defense_side
	raid_over_ticks = roundi(raid_over_s * SimConstants.TICK_RATE)
	var catalog: Dictionary = DataFiles.load_json(SITES_FILE)
	for group in placements.values():
		var base_group: bool = not group.get("core", []).is_empty()
		for entry in group.get("core", []):
			var k: int = world.add_site(entry[0], float(entry[1]), float(entry[2]), deg_to_rad(float(entry[3])), side)
			core.append(k)
			sites.append(k)
			around_base.append(k)
		for entry in group.get("sites", []):
			var k: int = world.add_site(entry[0], float(entry[1]), float(entry[2]), deg_to_rad(float(entry[3])), side)
			sites.append(k)
			if base_group:
				around_base.append(k)
			if catalog[entry[0]].has("sees_jets_m"):
				radars.append(k)
				radar_reach[k] = float(catalog[entry[0]].sees_jets_m)
	var own: Array = []
	for k in sites:
		own.append(world.vehicles[k])
	for k in sites:
		var site: RefCounted = world.vehicles[k]
		if not site.has_gun:
			continue
		var sight: RefCounted = Sight.new().configure(site.id, sight_numbers)
		sight.unit = own
		sight.phase = k % Sight.LOOK_TICKS
		var gunner: RefCounted = Gunner.new()
		gunner.take_post(site, sight, world.bomb_types[site.shell_type] if site.fires_shells else null,
				null if site.fires_shells else world.gun_types[site.gun_type], 52711 + k)
		crews[k] = {"sight": sight, "gunner": gunner, "drive": DriveInput.new()}
	return self


## Its armed sites' crews look out, each through a native view of the world
## if it's handed one (sight.gd's view_of), and its radars watch the sky.
## Call once a tick, before its controls.
func look(world: RefCounted, view: Object = null) -> void:
	for k in crews:
		var site: RefCounted = world.vehicles[k]
		if site.wrecked:
			continue
		var crew: Dictionary = crews[k]
		crew.sight.view = view
		crew.sight.look(world, site, side)
		crew.sight.view = null
	_watch_for_raids(world)


## Whether an enemy jet is seen now: by a radar, on its look of every
## Sight.LOOK_TICKS, or by the crew of a site close around the base. Starts a
## raid, or keeps one on.
func _watch_for_raids(world: RefCounted) -> void:
	var by_radar: bool = false
	for k in radars:
		var radar: RefCounted = world.vehicles[k]
		if radar.wrecked or (world.tick + k) % Sight.LOOK_TICKS != 0:
			continue
		if radar_sees(world, k):
			by_radar = true
			break
	var seen: bool = by_radar
	if not seen:
		for k in crews:
			if world.vehicles[k].wrecked or not around_base.has(k):
				continue
			for contact in crews[k].sight.spotted():
				if contact.kind == "jet" and contact.in_sight:
					seen = true
					break
			if seen:
				break
	if seen:
		raid_last_seen = world.tick
		if raid_since < 0:
			raid_since = world.tick
			raid_by_radar = by_radar
	elif raid_since >= 0 and world.tick - raid_last_seen > raid_over_ticks:
		raid_since = -1
		raid_by_radar = false


## Whether the radar at place k sees an enemy jet in the sky: one within its
## reach, its line from the top of the radar to it clear of the ground and of
## anything built, whatever the cloud.
func radar_sees(world: RefCounted, k: int) -> bool:
	var radar: RefCounted = world.vehicles[k]
	var antenna: Vector3 = radar.position + Vector3(0.0, 2.0 * radar.half.y, 0.0)
	var reach: float = float(radar_reach[k])
	for j in world.jets.size():
		if world.jet_sides.size() <= j or world.jet_sides[j] == side or world.jet_sides[j] < 0:
			continue
		var jet: RefCounted = world.jets[j]
		if jet.crashed:
			continue
		var at: Vector3 = jet.position
		if antenna.distance_to(at) > reach:
			continue
		if world.terrain.first_hit(antenna, at) < 0.0 and world.structures.first_hit(antenna, at, 0.0) < 0.0:
			return true
	return false


## When its base's alert fighters were called to scramble, for the raid now
## on (a world tick), or -1 with no raid on.
func scramble_called() -> int:
	return raid_since


## Works out this tick's controls for its armed sites, into `drives` at their
## places in the world's vehicles: their gunners lay and fire.
func control(drives: Array) -> void:
	for k in crews:
		if k >= drives.size():
			continue
		var crew: Dictionary = crews[k]
		if crew.gunner.vehicle.wrecked:
			continue
		if drives[k] == null or drives[k] == crew.drive:
			crew.drive.clear()
			drives[k] = crew.drive
		crew.gunner.control(crew.sight.now, drives[k])


## Whether its base has fallen: every one of its core buildings wrecked.
func fallen(world: RefCounted) -> bool:
	if core.is_empty():
		return false
	for k in core:
		if not world.vehicles[k].wrecked:
			return false
	return true
