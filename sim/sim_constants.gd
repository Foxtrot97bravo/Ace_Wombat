## Fixed constants for the whole sim core.
## The sim steps on a fixed tick and never reads the frame rate.
extends RefCounted

const TICK_RATE: int = 120
const DT: float = 1.0 / 120.0
const GRAVITY: float = 9.80665
