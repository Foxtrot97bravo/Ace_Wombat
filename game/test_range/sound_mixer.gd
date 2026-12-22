## What the player's pilot hears, played from the feedback the sim's state
## makes (game/feedback). Every sound is made on the fly from noise and
## tones, so there are no sound files. This only plays: what to play and
## when comes from the feedback each tick, and nothing here changes the sim.
##
## All the time: wind roar that follows airspeed and how hard the air pushes,
## the buffet near the stall, the engine and afterburner, the gun, the pilot
## straining under G and the G-suit, and the jets nearby. On their ticks: a
## missile's snap, a Mach cone's boom, the clang of a round hitting, the
## rattle of fragments and the blast of a fuse.
extends AudioStreamPlayer

const Feedback = preload("res://game/feedback/feedback.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const RATE: float = 22050.0

## Whose pilot this is.
var listener: int = 0
## Quiet: during the killcam, and once the jet is down.
var muted: bool = false

var _cockpit: Dictionary = {}
var _tick: int = 0
var _waiting: Array = []  # events not yet reached
var _voices: Array = []  # one-off sounds playing: {"kind", "age" (samples), ...}

# Smoothed levels, so a change from one tick to the next never clicks.
var _roar: float = 0.0
var _airspeed: float = 0.0
var _buffet: float = 0.0
var _core: float = 0.0
var _burner: float = 0.0
var _gun_rate: float = 0.0
var _effort: float = 0.0
var _squeeze: float = 0.0
var _hiss: float = 0.0
var _master: float = 0.0
var _others: Array = [0.0, 0.0, 0.0]
var _other_pitch: Array = [1.0, 1.0, 1.0]

# Oscillators and filters.
var _seed: int = 0x2545F491
var _phase_core: float = 0.0
var _phase_shudder: float = 0.0
var _phase_gun: float = 0.0
var _breath: float = 0.0
var _breath_rate: float = 0.25
var _voice_phase: float = 0.0
var _wind_low: float = 0.0
var _wind_band: float = 0.0
var _rumble: float = 0.0
var _core_noise: float = 0.0
var _burner_noise: float = 0.0
var _gun_burst: float = 0.0
var _band_a: float = 0.0
var _band_b: float = 0.0
var _creak: float = 0.0
var _other_noise: Array = [0.0, 0.0, 0.0]


func _ready() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = RATE
	generator.buffer_length = 0.15
	stream = generator
	volume_db = -4.0
	play()


## After each sim tick: what the feedback found for this pilot.
func hear(feedback: RefCounted, tick: int) -> void:
	_tick = tick
	if listener < feedback.cockpits.size():
		_cockpit = feedback.cockpits[listener]
	for event in feedback.events:
		if event.jet == listener:
			_waiting.append(event)
	# The breathing keeps time with the pilot's breath in the feedback: nudge
	# this player's breath toward it.
	if not _cockpit.is_empty():
		var behind: float = wrapf(float(_cockpit.breath) - _breath, -0.5, 0.5)
		_breath = fposmod(_breath + 0.2 * behind, 1.0)
		_breath_rate = 1.0 / lerpf(Feedback.BREATH_RELAXED_S, Feedback.BREATH_STRAINED_S, float(_cockpit.strain))


## Forget everything waiting or playing: flying again.
func clear() -> void:
	_waiting.clear()
	_voices.clear()
	_cockpit = {}


func _process(_frame_time: float) -> void:
	var playback := get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	# One-off sounds start once the sim reaches the tick their sound arrives.
	var still: Array = []
	for event in _waiting:
		if event.arrives <= _tick:
			_voices.append(_voice_for(event))
		else:
			still.append(event)
	_waiting = still
	var frames: int = playback.get_frames_available()
	if frames > 0:
		playback.push_buffer(_render(frames))


func _voice_for(event: Dictionary) -> Dictionary:
	var voice: Dictionary = {"kind": event.kind, "age": 0}
	match event.kind:
		Feedback.Kind.SNAP:
			voice["gain"] = clampf(pow(3.0 / maxf(event.distance, 3.0), 0.75), 0.2, 1.0)
			voice["sharp"] = clampf(event.mach, 0.6, 3.0)
		Feedback.Kind.BOOM:
			voice["gain"] = clampf(pow(300.0 / maxf(event.distance, 300.0), 0.75), 0.05, 1.0)
		Feedback.Kind.CLANG:
			voice["gain"] = 0.55
			voice["pitch"] = 1.0 / sqrt(maxf(event.damage, 0.3))
		Feedback.Kind.RATTLE:
			voice["gain"] = 0.4
			voice["pings"] = clampi(int(12.0 + 40.0 * minf(event.amount / 5.0, 1.0)), 12, 52)
			voice["seed"] = int(event.tick) * 31 + int(event.part)
		Feedback.Kind.BLAST:
			voice["gain"] = clampf(120.0 / maxf(event.distance, 120.0), 0.02, 1.0)
		Feedback.Kind.CLOUD:
			voice["gain"] = clampf(float(event.speed) / 300.0, 0.25, 1.0) * (1.0 if event.into else 0.6)
			voice["low"] = 0.0
	return voice


func _noise() -> float:
	_seed ^= (_seed << 13) & 0xFFFFFFFF
	_seed ^= _seed >> 17
	_seed ^= (_seed << 5) & 0xFFFFFFFF
	return float(_seed & 0xFFFF) / 32767.5 - 1.0


func _render(frames: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frames)
	var c: Dictionary = _cockpit
	var alive: bool = not c.is_empty() and bool(c.alive) and not muted
	# Where each level is heading this buffer.
	var to_roar: float = sqrt(float(c.roar)) if alive else 0.0
	var to_airspeed: float = float(c.airspeed) if alive else 0.0
	var to_buffet: float = float(c.buffet) if alive else 0.0
	var to_core: float = float(c.core) if alive else 0.0
	var to_burner: float = float(c.burner) if alive else 0.0
	var to_gun: float = float(c.gun_rate) if alive else 0.0
	var to_effort: float = smoothstep(0.05, 0.6, float(c.strain)) if alive else 0.0
	var to_squeeze: float = clampf((float(c.g) - 3.0) / 6.0, 0.0, 1.0) if alive else 0.0
	var to_hiss: float = float(c.hiss) if alive else 0.0
	var to_master: float = 1.0 if alive else 0.0
	var to_others: Array = [0.0, 0.0, 0.0]
	var to_pitch: Array = [1.0, 1.0, 1.0]
	if alive:
		var heard: Array = c.others
		for k in mini(heard.size(), 3):
			var other: Dictionary = heard[k]
			if other.audible:
				to_others[k] = (0.25 + other.core + 1.5 * other.burner) * 0.22 * (80.0 / maxf(other.distance, 80.0))
				to_pitch[k] = other.pitch
	var glide: float = 1.0 - exp(-float(frames) / (0.03 * RATE))
	_gun_rate = to_gun
	var wind_cut: float = clampf(TAU * (250.0 + 7.0 * _airspeed) / RATE, 0.0, 1.0)
	var low_cut: float = TAU * 35.0 / RATE
	var core_cut: float = TAU * 120.0 / RATE
	var burner_cut: float = TAU * 500.0 / RATE
	var core_step: float = (90.0 + 240.0 * _core) / RATE
	var gun_step: float = _gun_rate / RATE
	var gun_decay: float = exp(-1.0 / (RATE * (0.0015 + 0.3 / maxf(_gun_rate, 1.0) * 0.1)))
	var shudder_step: float = 9.0 / RATE
	var breath_step: float = _breath_rate / RATE
	var other_cut: Array = []
	for k in 3:
		other_cut.append(clampf(TAU * 300.0 * float(_other_pitch[k]) / RATE, 0.0, 1.0))
	for i in frames:
		var t: float = float(i) / float(frames)
		var roar: float = lerpf(_roar, to_roar, t * glide)
		var buffet: float = lerpf(_buffet, to_buffet, t * glide)
		var core: float = lerpf(_core, to_core, t * glide)
		var burner: float = lerpf(_burner, to_burner, t * glide)
		var master: float = lerpf(_master, to_master, t * glide)
		var noise: float = _noise()
		# Wind: noise coloured by airspeed, as loud as the air pushes.
		_wind_low += wind_cut * (noise - _wind_low)
		_wind_band += 0.5 * wind_cut * (_wind_low - _wind_band)
		var sample: float = 0.32 * roar * (_wind_low - 0.6 * _wind_band)
		# Buffet: a low shudder near the stall.
		_rumble += low_cut * (noise - _rumble)
		_phase_shudder = fmod(_phase_shudder + shudder_step, 1.0)
		sample += 2.2 * buffet * _rumble * (0.6 + 0.4 * sin(TAU * _phase_shudder))
		# Engine: the core's whine and rumble, and the afterburner's roar.
		_phase_core = fmod(_phase_core + core_step, 1.0)
		_core_noise += core_cut * (noise - _core_noise)
		_burner_noise += burner_cut * (noise - _burner_noise)
		sample += (0.03 + 0.05 * core) * (sin(TAU * _phase_core) + 0.3 * sin(2.0 * TAU * _phase_core))
		sample += 0.5 * core * _core_noise + 0.55 * burner * _burner_noise
		# Gun: a burst of noise for every round, at the gun's rate.
		if _gun_rate > 0.0:
			_phase_gun += gun_step
			if _phase_gun >= 1.0:
				_phase_gun -= 1.0
				_gun_burst = 1.0
		_gun_burst *= gun_decay
		sample += 0.45 * _gun_burst * noise
		# The pilot: strain breathing in, a held strain, a forced breath out;
		# the suit's creak as it squeezes and its hiss as it fills.
		var effort: float = lerpf(_effort, to_effort, t * glide)
		var squeeze: float = lerpf(_squeeze, to_squeeze, t * glide)
		var hiss: float = lerpf(_hiss, to_hiss, t * glide)
		_breath = fmod(_breath + breath_step, 1.0)
		_band_a += 0.35 * (noise - _band_a)
		_band_b += 0.08 * (_band_a - _band_b)
		var bright: float = _band_a - _band_b
		if effort > 0.0:
			var inhale: float = sin(PI * _breath / 0.15) if _breath < 0.15 else 0.0
			var exhale: float = sin(PI * (_breath - 0.85) / 0.1) if _breath > 0.85 and _breath < 0.95 else 0.0
			var hold: float = 1.0 if _breath >= 0.15 and _breath <= 0.85 else 0.0
			_voice_phase = fmod(_voice_phase + 95.0 / RATE, 1.0)
			var grunt: float = (_voice_phase * 2.0 - 1.0) * 0.25
			sample += effort * 1.0 * (0.35 * inhale * bright + exhale * (0.7 * bright + grunt) + 0.08 * hold * grunt)
		_creak += 0.01 * (noise - _creak)
		sample += squeeze * 0.7 * _creak + hiss * 0.2 * bright
		# Jets nearby, their roar shifted by Doppler.
		for k in 3:
			var level: float = lerpf(float(_others[k]), float(to_others[k]), t * glide)
			if level > 0.0005:
				_other_noise[k] = float(_other_noise[k]) + float(other_cut[k]) * (noise - float(_other_noise[k]))
				sample += level * float(_other_noise[k]) * 2.0
		sample *= master
		sample += _voices_now()
		var shaped: float = tanh(0.9 * sample)
		out[i] = Vector2(shaped, shaped)
	_roar = lerpf(_roar, to_roar, glide)
	_airspeed = lerpf(_airspeed, to_airspeed, glide)
	_buffet = lerpf(_buffet, to_buffet, glide)
	_core = lerpf(_core, to_core, glide)
	_burner = lerpf(_burner, to_burner, glide)
	_effort = lerpf(_effort, to_effort, glide)
	_squeeze = lerpf(_squeeze, to_squeeze, glide)
	_hiss = lerpf(_hiss, to_hiss, glide)
	_master = lerpf(_master, to_master, glide)
	for k in 3:
		_others[k] = lerpf(float(_others[k]), float(to_others[k]), glide)
		_other_pitch[k] = to_pitch[k]
	return out


## This sample of every one-off sound playing; finished ones drop out.
func _voices_now() -> float:
	if _voices.is_empty():
		return 0.0
	var sum: float = 0.0
	var keep: Array = []
	for voice in _voices:
		var s: float = float(voice.age) / RATE
		var value: float = 0.0
		var done: bool = false
		match voice.kind:
			Feedback.Kind.SNAP:
				# An N-wave a few milliseconds long, then the crack's ring.
				var n: float = 0.003 / float(voice.sharp)
				value = (1.0 - 2.0 * s / n) if s < n else 0.0
				value += 0.5 * _noise() * exp(-s / 0.012)
				done = s > 0.08
			Feedback.Kind.BOOM:
				# The double bang: up at the bow shock, down through the N-wave,
				# back up at the tail shock.
				var length: float = 0.11
				value = (1.0 - 2.0 * s / length) if s < length else 0.0
				value *= 1.0 - exp(-s / 0.0015)
				value += 0.15 * _noise() * exp(-s / 0.25)
				done = s > 0.9
			Feedback.Kind.CLANG:
				var p: float = float(voice.pitch)
				value = exp(-s / 0.11) * (0.6 * sin(TAU * 520.0 * p * s) + 0.3 * sin(TAU * 1310.0 * p * s) + 0.2 * sin(TAU * 2460.0 * p * s))
				value += 0.6 * _noise() * exp(-s / 0.004)
				done = s > 0.5
			Feedback.Kind.RATTLE:
				# Fragments striking all over the airframe for 80 ms.
				var pings: int = int(voice.pings)
				var h: int = int(voice.seed)
				for k in pings:
					h = (h * 1103515245 + 12345) & 0x7FFFFFFF
					var at: float = float(h % 1000) / 1000.0 * 0.08
					if s >= at and s < at + 0.02:
						var f: float = 2000.0 + float((h >> 10) % 3000)
						value += 0.35 * sin(TAU * f * (s - at)) * exp(-(s - at) / 0.004)
				done = s > 0.12
			Feedback.Kind.BLAST:
				value = exp(-s / 0.35) * sin(TAU * (70.0 - 30.0 * minf(s, 1.0)) * s) + 0.5 * _noise() * exp(-s / 0.5)
				done = s > 2.0
			Feedback.Kind.CLOUD:
				# Punching through cloud: a dull rush of air that swells in and
				# dies away.
				voice.low = float(voice.low) + 0.08 * (_noise() - float(voice.low))
				value = 1.6 * float(voice.low) * (1.0 - exp(-s / 0.03)) * exp(-s / 0.28)
				done = s > 1.0
		sum += float(voice.gain) * value
		voice.age = int(voice.age) + 1
		if not done:
			keep.append(voice)
	_voices = keep
	return sum
