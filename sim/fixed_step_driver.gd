## Turns variable frame times into fixed sim ticks.
## The sim's result never depends on the frame rate; only rendering does.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

## Most ticks one frame may run, so a long stall can't freeze the game.
const MAX_TICKS_PER_FRAME: int = 12

var world: RefCounted
var accumulator: float = 0.0


func _init(sim_world: RefCounted) -> void:
	world = sim_world


## Advances real time by frame_dt and steps the world as many whole ticks as fit.
## input_source(next_tick) returns packed inputs for the step into next_tick.
## on_tick(world, applied_inputs), if valid, runs after every tick.
func advance(frame_dt: float, input_source: Callable, on_tick: Callable = Callable()) -> int:
	accumulator += frame_dt
	var stepped: int = 0
	while accumulator >= SimConstants.DT and stepped < MAX_TICKS_PER_FRAME:
		var inputs: PackedFloat32Array = input_source.call(world.tick + 1)
		world.step_flat(inputs)
		accumulator -= SimConstants.DT
		stepped += 1
		if on_tick.is_valid():
			on_tick.call(world, inputs)
	if stepped == MAX_TICKS_PER_FRAME:
		accumulator = minf(accumulator, SimConstants.DT)
	return stepped


## How far rendering sits between the last two ticks, from 0 to 1.
func interpolation_alpha() -> float:
	return clampf(accumulator / SimConstants.DT, 0.0, 1.0)
