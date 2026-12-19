## A whole flight's control inputs, tick by tick, for every jet.
## Replaying a recording through the sim reproduces the flight exactly.
extends RefCounted

const SimInput = preload("res://sim/sim_input.gd")

const MAGIC: int = 0x41574952
const FORMAT_VERSION: int = 1

var jet_count: int = 1
var data := PackedFloat32Array()


func _init(jets: int = 1) -> void:
	jet_count = jets


func width() -> int:
	return jet_count * SimInput.FIELDS


func tick_count() -> int:
	return data.size() / width()


## Appends one tick of packed inputs, as returned by SimWorld.step.
func append_flat(flat: PackedFloat32Array) -> void:
	data.append_array(flat)


## Packed inputs for step i, which moves the world from tick i to tick i + 1.
func flat_at(i: int) -> PackedFloat32Array:
	var w: int = width()
	return data.slice(i * w, (i + 1) * w)


func save(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_32(MAGIC)
	file.store_32(FORMAT_VERSION)
	file.store_32(jet_count)
	file.store_32(tick_count())
	file.store_buffer(data.to_byte_array())
	return OK


## Fills this recording from a file written by save().
func load_from(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	if file.get_32() != MAGIC or file.get_32() != FORMAT_VERSION:
		return ERR_FILE_UNRECOGNIZED
	jet_count = file.get_32()
	var ticks: int = file.get_32()
	data = file.get_buffer(ticks * width() * 4).to_float32_array()
	return OK
