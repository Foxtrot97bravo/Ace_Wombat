## Every object's state, every tick, in a ring buffer.
## Gate tests, killcams, the telemetry card and server rewind all read it.
extends RefCounted

var capacity: int = 600
var _states: Array = []
var _inputs: Array = []
var _newest: int = -1
var _count: int = 0


func _init(capacity_ticks: int = 600) -> void:
	capacity = capacity_ticks
	_states.resize(capacity)
	_inputs.resize(capacity)


## Records the world state after a tick, with the packed inputs that produced it.
func record(state: PackedFloat64Array, inputs: PackedFloat32Array) -> void:
	var t: int = int(state[0])
	if _count > 0 and t != _newest + 1:
		# A jump in ticks, such as after a rewind, restarts the history here.
		_count = 0
	var slot: int = t % capacity
	_states[slot] = state.duplicate()
	_inputs[slot] = inputs.duplicate()
	_newest = t
	_count = mini(_count + 1, capacity)


func newest_tick() -> int:
	return _newest


func oldest_tick() -> int:
	return _newest - _count + 1


func has_tick(t: int) -> bool:
	return _count > 0 and t >= oldest_tick() and t <= _newest


func state_at(t: int) -> PackedFloat64Array:
	assert(has_tick(t), "Tick %d is not in the history" % t)
	return _states[t % capacity]


## The packed inputs that stepped the world from tick t - 1 to tick t.
func inputs_at(t: int) -> PackedFloat32Array:
	assert(has_tick(t), "Tick %d is not in the history" % t)
	return _inputs[t % capacity]
