## Turbulence: gusts frozen into the air. Three noise fields, one for each way
## the air can move (right, up and back), each a sum of eddies from the
## biggest size down to a thirty-second of it, the smaller eddies weaker.
## Scaled so the gusts' root-mean-square speed is 1 m/s; a weather feature
## multiplies by its own strength and fades it at its edges.
##
## A gust is a pure function of where in the air it is. Weather features read
## the field in their own frame, which drifts with them, so the eddies ride
## along with the air they're in. Nothing in here changes with time.
extends RefCounted

## Eddies: the biggest, and five sizes below it, each half the size of the
## last and this much as strong.
const OCTAVES: int = 6
const GAIN: float = 0.7937
## The spread of the raw noise is measured once, on its own seed, so 1.0 here
## always means 1 m/s RMS, whatever seed a map uses.
const CALIBRATION_SEED: int = 0
const CALIBRATION_SAMPLES: int = 8192

static var _scale: float = 0.0

var _noise: Array[FastNoiseLite] = []


func configure(seed: int) -> RefCounted:
	_noise.clear()
	for axis in 3:
		_noise.append(_make_noise(seed * 3 + axis))
	if _scale == 0.0:
		_scale = 1.0 / _measure_rms()
	return self


## The gust at a point of the air, m/s at 1 m/s RMS. The point is in units of
## the biggest eddy's size.
func gust(point: Vector3) -> Vector3:
	return Vector3(_noise[0].get_noise_3dv(point), _noise[1].get_noise_3dv(point), _noise[2].get_noise_3dv(point)) * _scale


static func _make_noise(seed: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = OCTAVES
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = GAIN
	noise.frequency = 1.0
	return noise


## The raw noise's root-mean-square value, from points spread over a block of
## air 400 eddies across: the same points every time.
static func _measure_rms() -> float:
	var noise: FastNoiseLite = _make_noise(CALIBRATION_SEED)
	var sum: float = 0.0
	for i in CALIBRATION_SAMPLES:
		# A low-discrepancy walk through the block (golden-ratio steps).
		var point := Vector3(fposmod(i * 0.6180339887, 1.0), fposmod(i * 0.7548776662, 1.0), fposmod(i * 0.5698402910, 1.0))
		var value: float = noise.get_noise_3dv(point * 400.0 - Vector3(200.0, 200.0, 200.0))
		sum += value * value
	return sqrt(sum / CALIBRATION_SAMPLES)
