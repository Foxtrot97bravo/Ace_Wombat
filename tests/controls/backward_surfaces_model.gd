## Control for the model's moving parts: every control surface turns the
## wrong way. The parts test must catch it.
extends "res://game/models/jet_model.gd"


func build(airframe_id: String) -> bool:
	if not super.build(airframe_id):
		return false
	for surface in _surfaces:
		surface.turn = -surface.turn
	return true
