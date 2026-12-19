## The pilot under G, heard: the anti-G strain breathing (a sharp inhale, a
## held strain, a forced "hick" out, every few seconds, quicker and harder as
## the G meter fills) and the G-suit (a hiss as it inflates, a creak as it
## squeezes). Made on the fly from noise, so there are no sound files.
## Reads the pilot's strain and the G; changes nothing in the sim.
extends AudioStreamPlayer

const RATE: float = 22050.0

var strain: float = 0.0  # set each frame: 0 relaxed to 1 the deepest pull
var g: float = 1.0

var _phase: float = 0.0  # through one breath, 0 to 1
var _voice: float = 0.0
var _rng := RandomNumberGenerator.new()
var _low: float = 0.0
var _band_a: float = 0.0
var _band_b: float = 0.0
var _creak: float = 0.0
var _last_g: float = 1.0
var _hiss: float = 0.0


func _ready() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = RATE
	generator.buffer_length = 0.2
	stream = generator
	volume_db = -6.0
	_rng.seed = 7
	play()


func _process(delta: float) -> void:
	var playback := get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	playback.push_buffer(render(playback.get_frames_available(), delta))


## The next frames of sound, for the strain and G as they are now. `delta` is
## the time since the last call, for the suit's hiss.
func render(frames: int, delta: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frames)
	# The suit inflates as the G comes on.
	_hiss = maxf(_hiss - delta * 2.0, 0.0) + maxf(g - _last_g, 0.0) * 0.25
	_hiss = minf(_hiss, 1.0)
	_last_g = g
	var breath_s: float = lerpf(4.0, 2.2, strain)
	var effort: float = smoothstep(0.05, 0.6, strain)
	var squeeze: float = clampf((g - 3.0) / 6.0, 0.0, 1.0)
	for i in frames:
		_phase = fmod(_phase + 1.0 / (breath_s * RATE), 1.0)
		var noise: float = _rng.randf_range(-1.0, 1.0)
		# Shaped noise: a bright band for air through the teeth, a low one
		# for the chest and the suit.
		_band_a += 0.35 * (noise - _band_a)
		_band_b += 0.08 * (_band_a - _band_b)
		var bright: float = _band_a - _band_b
		_low += 0.02 * (noise - _low)
		var sample: float = 0.0
		if effort > 0.0:
			# Inhale (0 to 0.15), strained hold, forced exhale (0.85 to 0.95).
			var inhale: float = sin(PI * clampf(_phase / 0.15, 0.0, 1.0)) if _phase < 0.15 else 0.0
			var exhale: float = sin(PI * clampf((_phase - 0.85) / 0.1, 0.0, 1.0)) if _phase > 0.85 and _phase < 0.95 else 0.0
			var hold: float = 1.0 if _phase >= 0.15 and _phase <= 0.85 else 0.0
			_voice = fmod(_voice + 95.0 / RATE, 1.0)
			var grunt: float = (_voice * 2.0 - 1.0) * 0.25
			sample += effort * 1.6 * (0.35 * inhale * bright + exhale * (0.7 * bright + grunt) + 0.08 * hold * grunt)
		# The suit: a low creak as it squeezes, under the breathing.
		_creak += 0.01 * (noise - _creak)
		sample += squeeze * 1.2 * _creak + _hiss * 0.3 * bright
		out[i] = Vector2(sample, sample) * 0.6
	return out
