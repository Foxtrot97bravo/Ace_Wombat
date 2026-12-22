## Prototype missions, Front Line: each side's tickets (waves.json,
## base_command.gd) pay for its waves, one per vehicle and one per squad of
## its platoon as each leaves its base, and for its pilots' respawns; out of
## tickets, no wave leaves and no pilot respawns.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const FreeBaseCommand = preload("res://tests/controls/free_base_command.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_tickets_pay_for_waves_and_respawns",
]

const WAVES_FILE: String = "res://data/ground/waves.json"
const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const HOPE_FILE: String = "res://data/ground/hope.json"
## The war is watched this long, the clock alone moving, every wave knocked
## out as soon as it leaves so the roads stay clear.
const WAR_MINUTES: int = 31
## Tickets given: the airbase enough for this many waves and some over, the
## carrier likewise.
const AIRBASE_WAVES: int = 3
const AIRBASE_OVER: int = 7
const CARRIER_WAVES: int = 2
const CARRIER_OVER: int = 1


## Both bases' commands from a script, with the tickets above, through the
## war's first minutes, then spending respawns until they can't. Returns
## {"sent": waves each sent, "left": tickets each had left after the war,
## "respawns": respawns each could pay, "after": tickets left at the end,
## "cost": a wave's cost, "due": waves each would send with tickets to spare}.
static func _war(script: GDScript) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	var waves: Dictionary = DataFiles.load_json(WAVES_FILE).duplicate(true)
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var cost: int = march.wave.size() + march.get("platoon", []).size()
	waves.bases.airbase.tickets = AIRBASE_WAVES * cost + AIRBASE_OVER
	waves.bases.carrier.tickets = CARRIER_WAVES * cost + CARRIER_OVER
	var bases: Array = []
	for name in ["airbase", "carrier"]:
		bases.append(script.new().configure(name, waves, map, march, DataFiles.load_json(SIGHTS_FILE),
			DataFiles.load_json(HOPE_FILE)))
	for tick in WAR_MINUTES * 60 * 120:
		world.tick = tick
		for base in bases:
			base.update(world)
			for column in base.columns:
				for vehicle in column.vehicles:
					if not vehicle.wrecked:
						vehicle.take_hit(1.0e9)
				for squad in column.squads:
					squad.lose(float(squad.men))
	var out: Dictionary = {"sent": [], "left": [], "respawns": [], "after": [], "cost": cost, "due": []}
	for base in bases:
		out.sent.append(base.columns.size())
		out.left.append(base.tickets)
		var respawns: int = 0
		while base.can_respawn() and base.spend(int(waves.respawn_tickets)) and respawns < 1000:
			respawns += 1
		out.respawns.append(respawns)
		out.after.append(base.tickets)
		out.due.append(base.times_due * base.routes.size())
	return out


## Tickets pay for waves and respawns: on the Front Line map, with every wave
## knocked out as it leaves so the roads stay clear, the airbase, given
## tickets for 3 waves and 7 over, sends 3 and keeps 7, then pays for 2
## respawns of 3 and can't pay a third; the carrier, given 2 waves' and 1
## over, sends 2 and can't pay one respawn. Control: a base that never pays
## sends every wave due, and is caught.
func test_tickets_pay_for_waves_and_respawns() -> Dictionary:
	var respawn: int = int(DataFiles.load_json(WAVES_FILE).respawn_tickets)
	var r: Dictionary = _war(BaseCommand)
	var c: Dictionary = _war(FreeBaseCommand)
	var ok: bool = r.sent == [AIRBASE_WAVES, CARRIER_WAVES] and r.left == [AIRBASE_OVER, CARRIER_OVER] \
		and r.respawns == [AIRBASE_OVER / respawn, CARRIER_OVER / respawn] \
		and r.after == [AIRBASE_OVER % respawn, CARRIER_OVER % respawn] and r.due[0] > AIRBASE_WAVES
	return {
		"name": "Tickets pay for waves and respawns",
		"passed": ok and c.sent[0] > AIRBASE_WAVES and c.sent[1] > CARRIER_WAVES,
		"detail": "on the Front Line map for %d minutes, every wave knocked out as it left: the airbase, with %d tickets (a wave costs %d), sent %d of the %d waves due and kept %d, then paid for %d respawns of %d and kept %d; the carrier, with %d, sent %d and kept %d, then paid for %d respawns and kept %d; control: a base that never pays sent %d and %d, caught" % [
			WAR_MINUTES, AIRBASE_WAVES * r.cost + AIRBASE_OVER, r.cost, r.sent[0], r.due[0], r.left[0], r.respawns[0],
			respawn, r.after[0], CARRIER_WAVES * r.cost + CARRIER_OVER, r.sent[1], r.left[1], r.respawns[1],
			r.after[1], c.sent[0], c.sent[1]],
	}
