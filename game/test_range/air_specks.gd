## Specks of moisture and dust in the air around the camera, so speed shows as
## things rushing past. Each speck hangs in the air and drifts with the wind,
## so it goes by at the jet's true airspeed, and is drawn as a short streak
## along the way the air moves past: as long as the distance the air moves in
## a thirtieth of a second, so the streaks lengthen with speed. They fade in
## from 150 to 400 km/h, and toward the edge of the box they live in, which
## moves with the camera: a speck that falls out of one side comes back in on
## the other. Drawing only; nothing here touches the sim.
extends MultiMeshInstance3D

const COUNT: int = 1400
const BOX: float = 200.0  # m, each side of the box around the camera
const STREAK_S: float = 1.0 / 30.0
const THICKNESS: float = 0.1  # m
const NEAREST: float = 4.0  # m: closer than this, a speck fades out
const SHOW_FROM_MS: float = 150.0 / 3.6
const SHOW_FULL_MS: float = 400.0 / 3.6
const COLOUR := Color(0.95, 0.97, 1.0, 0.65)

var _points := PackedVector3Array()


func _init() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = COUNT
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221
	for i in COUNT:
		_points.append((Vector3(rng.randf(), rng.randf(), rng.randf()) - Vector3.ONE * 0.5) * BOX)
	visible = false


## Drifts the specks with the wind for this frame and draws them around the
## camera. air_velocity: the jet's velocity through the air; wind: the wind
## where the jet is (both m/s).
func draw(camera_position: Vector3, air_velocity: Vector3, wind: Vector3, delta: float) -> void:
	var speed: float = air_velocity.length()
	var show: float = smoothstep(SHOW_FROM_MS, SHOW_FULL_MS, speed)
	visible = show > 0.0
	if not visible:
		return
	var along: Vector3 = air_velocity / speed
	var side: Vector3 = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var length: float = speed * STREAK_S
	var shape := Basis(side * THICKNESS, along.cross(side) * THICKNESS, along * length)
	var half: float = BOX * 0.5
	for i in COUNT:
		var d: Vector3 = _points[i] + wind * delta - camera_position
		d = Vector3(wrapf(d.x, -half, half), wrapf(d.y, -half, half), wrapf(d.z, -half, half))
		_points[i] = camera_position + d
		var distance: float = d.length()
		var fade: float = smoothstep(NEAREST, 2.0 * NEAREST, distance) * (1.0 - smoothstep(0.55 * half, half, distance))
		multimesh.set_instance_transform(i, Transform3D(shape, _points[i] + air_velocity * (0.5 * STREAK_S)))
		multimesh.set_instance_color(i, Color(COLOUR, COLOUR.a * show * fade))
