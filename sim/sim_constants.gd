## Fixed constants for the whole sim core.
## The sim steps on a fixed tick and never reads the frame rate.
extends RefCounted

const TICK_RATE: int = 120
const DT: float = 1.0 / 120.0
const GRAVITY: float = 9.80665
## Toward the sun: the test range's directional light, 50° up in the
## south-south-east. Heat-seekers and the pilots' eyes use the same sun.
const SUN := Vector3(0.321394, 0.766044, 0.55667)
