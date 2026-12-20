## A control for the Stage 13 gate, never used in the game: a death cam that
## always chases the jet that died, looking where it was going, the way many
## games do. It never turns round to see what killed it. The killcam test
## must catch it.
extends "res://game/killcam.gd"


func _frame() -> void:
	camera = []
	_launched_by = []
	for frame in frames:
		_launched_by.append(true)
		var t: Transform3D = frame.jets[victim]
		var ahead: Vector3 = t.basis * Vector3.FORWARD
		camera.append([t.origin - ahead * GUN_BACK_M + Vector3.UP * CAMERA_UP_M, t.origin + ahead * 100.0])
