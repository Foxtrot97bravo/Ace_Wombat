## An AI pilot's skill level and temperament, from data/pilots/ai_pilots.json.
## Skill changes how fast a pilot reacts, how well it aims, which tactics it
## knows, how it works with a team and how often it slips. Temperament shapes
## its choices. Neither changes anything its jet can do.
extends RefCounted

const DataFiles = preload("res://sim/data_files.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const AI_FILE: String = "res://data/pilots/ai_pilots.json"

enum Level { ROOKIE, VETERAN, ACE }
const LEVEL_NAMES: Array[String] = ["rookie", "veteran", "ace"]
const TEMPERAMENTS: Array[String] = ["turn_fighter", "boom_and_zoom", "missile_sniper", "loyal_wingman", "gun_duelist"]

var level: int = Level.VETERAN
var level_name: String = "veteran"
var temperament: String = "turn_fighter"

var reaction_s: float = 0.35
var reaction_ticks: int = 42
var aim_floor_mrad: float = 7.0
var fire_error_mrad: float = 14.0
var fire_range_m: float = 1100.0
var fire_settle_ticks: int = 12
var burst_ticks: int = 144
var predicts_acceleration: bool = true
var lead_judgement: float = 0.9
var tactics := PackedStringArray()
var teamwork: String = "calls_threats_and_covers"
var misjudge: float = 0.1
var commit_ticks: int = 300
var memory_ticks: int = 1800
var stick_lag_s: float = 0.1
var tremor: float = 0.015
var floor_agl_m: float = 180.0
var comfort_g: float = 8.0
## Missile shot discipline and decoys (drafts): the share of its missile's
## reach it fires at, how far off the nose it fires as a share of the
## seeker's view, how long it waits between shots, whether it holds fire for
## a friend or the sun in the seeker's view, and how often it presses for a
## decoy. `missile_numbers`: what every pilot knows of its missile's reach.
var missile_range_share: float = 0.8
var missile_cone_share: float = 0.6
var missile_hold_ticks: int = 360
var missile_minds_friends: bool = true
var missile_minds_sun: bool = false
var decoy_every_ticks: int = 60
var missile_numbers: Dictionary = {}

var aggression: float = 0.6
var caution: float = 0.5
var energy_patience: float = 0.5
var range_m: float = 800.0
var loyalty: float = 0.5
var low_morale: String = "regroup"
## When it fires its missiles: "any" good shot, or only "pressure" shots.
var missile_use: String = "any"

var decision_ticks: int = 24
var eyes: Dictionary = {}
var radio_call_s: float = 1.0


## A pilot of a skill level (Level) and temperament, with the numbers from
## `data` (the ai_pilots file when empty).
static func make(at_level: int, with_temperament: String, data: Dictionary = {}) -> RefCounted:
	var d: Dictionary = data if not data.is_empty() else DataFiles.load_json(AI_FILE)
	var s: RefCounted = new()
	s.level = at_level
	s.level_name = LEVEL_NAMES[at_level]
	s.temperament = with_temperament
	var k: Dictionary = d["skills"][s.level_name]
	s.reaction_s = float(k["reaction_s"])
	s.reaction_ticks = int(ceil(s.reaction_s * SimConstants.TICK_RATE - 1e-6))
	s.aim_floor_mrad = float(k["aim_floor_mrad"])
	s.fire_error_mrad = float(k["fire_error_mrad"])
	s.fire_range_m = float(k["fire_range_m"])
	s.fire_settle_ticks = int(round(float(k["fire_settle_s"]) * SimConstants.TICK_RATE))
	s.burst_ticks = int(round(float(k["burst_s"]) * SimConstants.TICK_RATE))
	s.predicts_acceleration = bool(k["predicts_acceleration"])
	s.lead_judgement = float(k["lead_judgement"])
	s.tactics = PackedStringArray(k["tactics"])
	s.teamwork = String(k["teamwork"])
	s.misjudge = float(k["misjudge"])
	s.commit_ticks = int(round(float(k["commit_s"]) * SimConstants.TICK_RATE))
	s.memory_ticks = int(round(float(k["memory_s"]) * SimConstants.TICK_RATE))
	s.stick_lag_s = float(k["stick_lag_s"])
	s.tremor = float(k["tremor"])
	s.floor_agl_m = float(k["floor_agl_m"])
	s.comfort_g = float(k["comfort_g"])
	s.missile_range_share = float(k["missile_range_share"])
	s.missile_cone_share = float(k["missile_cone_share"])
	s.missile_hold_ticks = int(round(float(k["missile_hold_s"]) * SimConstants.TICK_RATE))
	s.missile_minds_friends = bool(k["missile_minds_friends"])
	s.missile_minds_sun = bool(k["missile_minds_sun"])
	s.decoy_every_ticks = maxi(int(round(float(k["decoy_every_s"]) * SimConstants.TICK_RATE)), 2)
	s.missile_numbers = d["missiles"]
	var t: Dictionary = d["temperaments"][with_temperament]
	s.aggression = float(t["aggression"])
	s.caution = float(t["caution"])
	s.energy_patience = float(t["energy_patience"])
	s.range_m = float(t["range_m"])
	s.loyalty = float(t["loyalty"])
	s.low_morale = String(t["low_morale"])
	s.missile_use = String(t.get("missiles", "any"))
	s.decision_ticks = maxi(int(round(SimConstants.TICK_RATE / float(d["decisions_per_s"]))), 1)
	s.eyes = d["eyes"]
	s.radio_call_s = float(d["radio"]["call_s"])
	return s


func knows(tactic: String) -> bool:
	return tactics.has(tactic)
