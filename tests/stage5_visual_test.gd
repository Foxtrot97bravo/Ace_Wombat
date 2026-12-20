## Stage 5 gate, the part that needs pixels: at the deepest vignette, the
## heads-up display stays readable. Runs in a window (run_visual_tests.gd):
## it flies the real test range and measures the picture.
extends RefCounted

const TestPilot = preload("res://tests/test_pilot.gd")

const STAGE: String = "Stage 5: Pilot G"
const KMH: float = 1.0 / 3.6
## Text contrast against what's behind it, by the web's accessibility
## standard (WCAG 2): 4.5 to 1 for ordinary text.
const READABLE: float = 4.5
## The longest the 9 G turn is flown, in sim seconds, waiting for the deepest
## vignette.
const MAX_TURN_S: float = 60.0


func run(tree: SceneTree) -> Array:
	return [await test_hud_readable(tree)]


## Relative luminance of an sRGB colour, as WCAG defines it.
static func _luminance(r: int, g: int, b: int) -> float:
	var c := Vector3(r, g, b) / 255.0
	for k in 3:
		c[k] = c[k] / 12.92 if c[k] <= 0.04045 else pow((c[k] + 0.055) / 1.055, 2.4)
	return 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z


static func _grab(tree: SceneTree) -> Image:
	var image: Image = tree.root.get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


## Text contrast over a screen rectangle: the glyph pixels (bright in the
## picture with the display, and not in the one without) against what lies
## under them. Returns [median contrast, share of glyph pixels at 3:1 or
## better, glyph pixels].
static func _contrast(with_hud: Image, without: Image, area: Rect2i) -> Array:
	var a: PackedByteArray = with_hud.get_data()
	var b: PackedByteArray = without.get_data()
	var width: int = with_hud.get_width()
	var ratios: PackedFloat32Array = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i: int = (y * width + x) * 4
			var la: float = _luminance(a[i], a[i + 1], a[i + 2])
			var lb: float = _luminance(b[i], b[i + 1], b[i + 2])
			if la > 0.6 and la - lb > 0.2:
				ratios.append((la + 0.05) / (lb + 0.05))
	if ratios.is_empty():
		return [0.0, 0.0, 0]
	ratios.sort()
	var good: int = 0
	for r in ratios:
		good += 1 if r >= 3.0 else 0
	return [ratios[ratios.size() / 2], float(good) / ratios.size(), ratios.size()]


## Mean luminance of a screen rectangle.
static func _mean(image: Image, area: Rect2i) -> float:
	var data: PackedByteArray = image.get_data()
	var width: int = image.get_width()
	var total: float = 0.0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i: int = (y * width + x) * 4
			total += _luminance(data[i], data[i + 1], data[i + 2])
	return total / float(area.get_area())


static func _frames(tree: SceneTree, count: int) -> void:
	for k in count:
		await tree.process_frame


## At the deepest vignette, the heads-up display stays readable. A real 9 G
## turn is flown in the test range until the pilot's vignette is at its
## deepest, then the picture is taken with and without the display, and its
## text is measured against what lies under it. Control: the same picture with
## the vignette drawn over the display is caught.
func test_hud_readable(tree: SceneTree) -> Dictionary:
	var scene: Node = load("res://game/test_range/test_range.tscn").instantiate()
	tree.root.add_child(scene)
	await _frames(tree, 2)
	var jet: RefCounted = scene.world.jets[0]
	jet.place(Vector3(0.0, 1500.0, 0.0), Vector3(0.0, 0.0, -1100.0 * KMH), Quaternion(Vector3.RIGHT, 0.02))
	jet.core_spool = 1.0
	jet.afterburner = 1.0
	jet.measure(scene.world)
	var pilot := TestPilot.new(jet)
	pilot.level_turn(9.0, 1.0)
	pilot.throttle = 1.0
	scene.input_override = func(s: Node) -> void:
		var inputs: RefCounted = pilot.fly(jet, s.world)
		s.player.pitch = inputs.pitch
		s.player.roll = inputs.roll
		s.player.yaw = inputs.yaw
		s.player.throttle = inputs.throttle
	# Fly the turn in sim time, not wall time, so a slow renderer can't cut it
	# short: run the range's own frame a tenth of a second at a time (its
	# inputs, its ticks, its drawing updated) until the vignette is at its
	# deepest, or a minute of flight has passed.
	var flown: float = 0.0
	while jet.pilot.vignette() < 1.0 and flown < MAX_TURN_S:
		scene._process(0.1)
		flown += 0.1
	var deepest: float = jet.pilot.vignette()
	var g: float = jet.load_factor
	scene.frozen = true
	await _frames(tree, 4)
	var with_hud: Image = _grab(tree)
	scene._hud_layer.visible = false
	await _frames(tree, 4)
	var without: Image = _grab(tree)
	# Control: the vignette drawn over the display.
	scene._hud_layer.visible = true
	scene._vignette_layer.layer = scene._hud_layer.layer + 1
	await _frames(tree, 4)
	var covered: Image = _grab(tree)
	var label: Control = scene._hud
	var area := Rect2i(label.get_global_rect())
	area = area.intersection(Rect2i(Vector2i.ZERO, with_hud.get_size()))
	var readable: Array = _contrast(with_hud, without, area)
	var hidden: Array = _contrast(covered, without, area)
	var size: Vector2i = with_hud.get_size()
	var corner := Rect2i(Vector2i(size.x - 80, size.y - 80), Vector2i(60, 60))
	var centre := Rect2i(size / 2 - Vector2i(30, 30), Vector2i(60, 60))
	var corner_light: float = _mean(without, corner)
	var centre_light: float = _mean(without, centre)
	scene.queue_free()
	await _frames(tree, 2)
	var passed: bool = deepest >= 1.0 and readable[2] > 500 and readable[0] >= READABLE and readable[1] >= 0.9 \
		and corner_light < 0.02 and centre_light > 4.0 * corner_light + 0.01 \
		and (hidden[2] < readable[2] / 2 or hidden[0] < READABLE)
	return {
		"name": "Display readable at the deepest vignette",
		"passed": passed,
		"detail": "in a %.1f G turn flown in the test range, with the pilot's vignette at %.0f%% (the screen's corner %.3f luminance, its centre %.3f), the heads-up display's %d text pixels stood out from what lay under them at a median %.1f to 1 contrast (readable text needs 4.5 to 1), %.0f%% of them at 3 to 1 or better; control: with the vignette drawn over the display, only %d text pixels stood out, at a median %.1f to 1, and it was caught" % [
			g, deepest * 100.0, corner_light, centre_light, readable[2], readable[0], readable[1] * 100.0, hidden[2], hidden[0]],
	}
