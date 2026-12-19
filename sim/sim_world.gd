## The simulation world: every body, stepped on one fixed 120 Hz tick.
## No rendering, no frame rate and no input devices live here.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")

var tick: int = 0
var jets: Array = []
var _flat_inputs := PackedFloat32Array()


func add_jet(jet: RefCounted) -> int:
	jets.append(jet)
	_flat_inputs.resize(jets.size() * SimInput.FIELDS)
	return jets.size() - 1


func input_width() -> int:
	return jets.size() * SimInput.FIELDS


## Steps one tick from live inputs: an Array with one SimInput per jet.
## Inputs are packed to 32-bit floats first, so a live flight and its replay
## match exactly. Returns the packed inputs that were applied.
func step(inputs: Array) -> PackedFloat32Array:
	for i in jets.size():
		var offset: int = i * SimInput.FIELDS
		if i < inputs.size() and inputs[i] != null:
			inputs[i].write_to(_flat_inputs, offset)
		else:
			for f in SimInput.FIELDS:
				_flat_inputs[offset + f] = 0.0
	step_flat(_flat_inputs)
	return _flat_inputs.duplicate()


## Steps one tick from packed inputs. Every replay and rewind uses this path.
func step_flat(flat: PackedFloat32Array) -> void:
	for i in jets.size():
		jets[i].step(flat, i * SimInput.FIELDS, SimConstants.DT)
	tick += 1


## The whole world's state as one array: the tick, then every body in order.
func snapshot() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.append(float(tick))
	for jet in jets:
		jet.write_state(out)
	return out


func restore(state: PackedFloat64Array) -> void:
	tick = int(state[0])
	var offset: int = 1
	for jet in jets:
		offset = jet.read_state(state, offset)
