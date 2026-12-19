## Builds jets from the airframe data files in res://data/airframes.
extends RefCounted

const PlaceholderJet = preload("res://sim/bodies/placeholder_jet.gd")
const DataFiles = preload("res://sim/data_files.gd")

## The airframe test worlds use until Stage 2 brings the flight solver.
const DEFAULT_AIRFRAME: String = "placeholder_jet"


static func create(airframe_id: String = DEFAULT_AIRFRAME) -> RefCounted:
	var data: Dictionary = DataFiles.load_json("res://data/airframes/%s.json" % airframe_id)
	var model: String = data.get("model", "")
	match model:
		"placeholder":
			var jet: RefCounted = PlaceholderJet.new()
			jet.configure(data)
			return jet
	push_error("Unknown airframe model '%s' in %s" % [model, airframe_id])
	return null
