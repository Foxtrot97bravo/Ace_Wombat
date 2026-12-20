## A control for the sight test: a crew that spots a target the instant it
## comes into sight, with no reaction time.
extends "res://sim/pilots/sight.gd"


func configure(kind: String, numbers: Dictionary) -> RefCounted:
	super.configure(kind, numbers)
	reaction = 0.0
	return self
