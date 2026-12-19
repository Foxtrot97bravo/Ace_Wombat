## Builds jets from the airframe data files in res://data/airframes and the
## store catalog in res://data/stores.
extends RefCounted

const Jet = preload("res://sim/bodies/jet.gd")
const DataFiles = preload("res://sim/data_files.gd")

## The airframe test worlds use: the reference fighter the True Star's flight
## numbers are flown on.
const DEFAULT_AIRFRAME: String = "light_fighter"
const STORES_FILE: String = "res://data/stores/stores.json"


static func create(airframe_id: String = DEFAULT_AIRFRAME) -> RefCounted:
	return create_from_data(airframe_data(airframe_id))


static func airframe_data(airframe_id: String) -> Dictionary:
	return DataFiles.load_json("res://data/airframes/%s.json" % airframe_id)


## Builds a jet from airframe data that a caller may have changed, for tests
## that need a variant airframe (for example, one with drag switched off).
static func create_from_data(data: Dictionary) -> RefCounted:
	var model: String = data.get("model", "")
	match model:
		"rigid_body_jet":
			var jet: RefCounted = Jet.new()
			jet.configure(data, DataFiles.load_json(STORES_FILE))
			return jet
	push_error("Unknown airframe model '%s' in %s" % [model, data.get("id", "?")])
	return null
