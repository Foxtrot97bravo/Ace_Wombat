## Scratch (Operation Poseidon's wip/): runs the Pulling back pays gate's
## pieces on a few fights, to see it runs end to end before the full gate.
## Run: godot --headless --path . --script res://wip/gate_dry_run.gd
extends SceneTree

const Gate = preload("res://tests/front_line_pull_back_gate_test.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const HopeOnlyColumn = preload("res://tests/controls/hope_only_column.gd")
const ChargingJoinBaseCommand = preload("res://tests/controls/charging_join_base_command.gd")


func _initialize() -> void:
	var main: Dictionary = Gate.gate([1, 5], Column, BaseCommand)
	print("main: fights %d twins %d pulled %d won %d passed %s" % [main.fights, main.twins, main.pulled, main.won, main.passed])
	var hope_only: Dictionary = Gate.against(Gate.gate([1, 5], HopeOnlyColumn, BaseCommand, true).records, main.records)
	print("hope only: won_pulled %d, ratio %.2f %.2f over %d" % [hope_only.won_pulled, hope_only.ratio_vehicles,
			hope_only.ratio_men, hope_only.twins])
	var charging: Dictionary = Gate._sum(Gate.gate([0], Column, ChargingJoinBaseCommand, true).records, [0])
	print("charging: pulled %d joined %d cost %d" % [charging.pulled, charging.joined, charging.join_cost])
	print(Gate._by_kind(main))
	quit()
