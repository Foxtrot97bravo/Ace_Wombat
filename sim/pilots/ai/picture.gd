## Everything an AI pilot knows about the world at one tick: its own
## instruments, the contacts its eyes and radar give it, the radio calls it
## heard and the gunsight on its HUD. The senses build it; nothing else in
## the pilot ever looks at the world.
extends RefCounted

var tick: int = 0
## Instruments: the pilot's own jet.
var own: RefCounted
## Contacts in sight or on radar this tick.
var contacts: Array = []
## Radio calls finished this tick.
var calls: Array = []
## Ground units the eyes picked up at their last look at the ground
## (Contacts of kind GROUND), kept apart from the sky's.
var ground: Array = []

## The gunsight: the contact it ranges on (-1 for none), the line the gun
## must point along for a round fired now to meet it, how long a round takes
## to get there, and the tick the sight last solved.
var hud_target: int = -1
var hud_aim := Vector3.ZERO
var hud_time: float = 0.0
var hud_tick: int = -1
var hud_range: float = 0.0
## How fast the pipper's line is swinging, from its last two solutions on
## the same target (a world rotation, rad/s), as a pilot sees it drift;
## `hud_rate_ok` once there are two.
var hud_rate := Vector3.ZERO
var hud_rate_ok: bool = false
