## The pilot's body under G. A hidden G meter builds while the pull stays
## above the pilot's tolerance, faster the harder the pull, and drains when
## the pilot eases off. It drives what the pilot sees (the vignette) and
## hears (breathing and the suit straining), and, for AI pilots, how much
## they take in. It never touches the controls: the pilot never loses
## control, there is no blackout timeout and no stamina bar.
##
## The meter counts in seconds at the onset G: the vignette starts when it
## passes onset_s and is at its deepest creep_s later.
extends RefCounted

var onset_g: float = 7.0
var onset_s: float = 3.0
var creep_s: float = 4.0
var build_per_g: float = 0.1  # extra build per second for each G past the onset
var clear_s: float = 1.0  # the deepest vignette clears within this of easing off

var meter: float = 0.0


func configure(data: Dictionary) -> void:
	var tolerance: Dictionary = data["g_tolerance"]
	onset_g = float(tolerance["onset_g"])
	onset_s = float(tolerance["onset_s"])
	creep_s = float(tolerance["creep_s"])
	build_per_g = float(tolerance["build_per_g"])
	clear_s = float(tolerance["clear_s"])


func reset() -> void:
	meter = 0.0


## One tick of G on the pilot.
func update(g: float, dt: float) -> void:
	if g > onset_g:
		meter = minf(meter + (1.0 + build_per_g * (g - onset_g)) * dt, onset_s + creep_s)
	else:
		# Easing off drains the meter from full to clear vision in half of
		# clear_s, then on to nothing: the other half is the jet unloading
		# after the stick comes forward.
		meter = maxf(meter - creep_s / (0.5 * clear_s) * dt, 0.0)


## How deep the vignette is: 0 clear to 1 the deepest.
func vignette() -> float:
	return clampf((meter - onset_s) / creep_s, 0.0, 1.0)


## How hard the pilot is straining against the pull, 0 to 1: the breathing
## and the suit follow it. It builds with the meter before the vignette does.
func strain() -> float:
	return clampf(meter / (onset_s + creep_s), 0.0, 1.0)
