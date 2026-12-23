extends Node
class_name CarAudio
## Stage 2 car audio controller.
##
## Plays continuous looping engine and tire-screech sounds driven by RPM,
## throttle, speed, and drift/skid intensity.
##
## If no AudioStream is assigned in the Inspector, lightweight seamless 16-bit
## mono AudioStreamWAV loops are synthesized once at startup so Stage 2 works
## immediately with zero external assets. Replace them later by dragging your
## own looping .ogg/.wav files onto `engine_stream` / `screech_stream`.

@export_group("Audio Streams (optional overrides)")
@export var engine_stream: AudioStream
@export var screech_stream: AudioStream

@export_group("Engine")
@export var engine_idle_pitch := 0.62
@export var engine_redline_pitch := 2.15
@export var engine_idle_db := -17.0
@export var engine_load_db := -5.0

@export_group("Tire Screech")
@export var screech_min_db := -48.0
@export var screech_max_db := -8.0
@export var screech_base_pitch := 0.92
@export var screech_speed_pitch_add := 0.28

@export_group("Master")
@export var master_volume_db := 0.0
@export var muted := false

@onready var engine_player: AudioStreamPlayer = $EnginePlayer
@onready var screech_player: AudioStreamPlayer = $ScreechPlayer

var _engine_pitch := 0.62
var _engine_db := -17.0
var _screech_db := -48.0
var _screech_pitch := 0.92


func _ready() -> void:
	if engine_player == null:
		engine_player = AudioStreamPlayer.new()
		engine_player.name = "EnginePlayer"
		add_child(engine_player)
	if screech_player == null:
		screech_player = AudioStreamPlayer.new()
		screech_player.name = "ScreechPlayer"
		add_child(screech_player)

	engine_player.stream = engine_stream if engine_stream != null else _build_engine_loop()
	screech_player.stream = screech_stream if screech_stream != null else _build_screech_loop()

	engine_player.volume_db = engine_idle_db + master_volume_db
	engine_player.pitch_scale = engine_idle_pitch
	screech_player.volume_db = screech_min_db
	screech_player.pitch_scale = screech_base_pitch

	if not muted:
		engine_player.play()
		screech_player.play()


func set_muted(value: bool) -> void:
	muted = value
	if engine_player != null:
		engine_player.stream_paused = muted
	if screech_player != null:
		screech_player.stream_paused = muted


## Called every physics frame by SimCar.
## rpm_norm: 0..1 (idle..redline)
## throttle: 0..1
## speed_ratio: 0..1 (0..top speed)
## skid_intensity: 0..1 (0 = full grip, 1 = heavy drift / locked rear tires)
func update_audio(
	delta: float,
	rpm_norm: float,
	throttle: float,
	speed_ratio: float,
	skid_intensity: float
) -> void:
	if engine_player == null or screech_player == null:
		return
	if muted:
		return

	if not engine_player.playing:
		engine_player.play()
	if not screech_player.playing:
		screech_player.play()

	var target_e_pitch := lerpf(engine_idle_pitch, engine_redline_pitch, clampf(rpm_norm, 0.0, 1.0))
	target_e_pitch += speed_ratio * 0.14
	var load_factor := clampf(throttle * 0.75 + rpm_norm * 0.25, 0.0, 1.0)
	var target_e_db := lerpf(engine_idle_db, engine_load_db, load_factor) + master_volume_db

	_engine_pitch = lerpf(_engine_pitch, target_e_pitch, 1.0 - exp(-10.0 * delta))
	_engine_db = lerpf(_engine_db, target_e_db, 1.0 - exp(-8.0 * delta))
	engine_player.pitch_scale = maxf(_engine_pitch, 0.25)
	engine_player.volume_db = _engine_db

	var skid := clampf(skid_intensity, 0.0, 1.0)
	var target_s_db := (
		lerpf(screech_min_db, screech_max_db, sqrt(skid)) + master_volume_db
		if skid > 0.02
		else -80.0
	)
	var target_s_pitch := screech_base_pitch + speed_ratio * screech_speed_pitch_add + skid * 0.06

	var fade_rate := 12.0 if skid > 0.02 else 7.5
	_screech_db = lerpf(_screech_db, target_s_db, 1.0 - exp(-fade_rate * delta))
	_screech_pitch = lerpf(_screech_pitch, target_s_pitch, 1.0 - exp(-8.0 * delta))
	screech_player.volume_db = _screech_db
	screech_player.pitch_scale = maxf(_screech_pitch, 0.5)


# ----------------------------------------------------------------------------
# Procedural seamless 1-second mono loops (fallback when no stream is assigned)
# ----------------------------------------------------------------------------

func _build_engine_loop() -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	const SAMPLES := SAMPLE_RATE # 1.0 s -> integer Hz freqs loop seamlessly.
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)

	var base_hz := 64.0
	for i in range(SAMPLES):
		var t := float(i) / float(SAMPLE_RATE)
		# Harmonic blend reminiscent of a sporty 4-cylinder exhaust note.
		var sig := (
			0.38 * sin(TAU * base_hz * t)
			+ 0.28 * sin(TAU * (base_hz * 2.0) * t)
			+ 0.16 * sin(TAU * (base_hz * 3.0) * t + 0.4)
			+ 0.09 * sin(TAU * (base_hz * 4.0) * t + 1.1)
			+ 0.11 * sin(TAU * (base_hz * 0.5) * t)
		)
		# Slight soft clipping for warmth/grit.
		sig = tanh(sig * 1.35) * 0.72
		# Subtle 16 Hz engine pulse modulation (exact integer cycles per second).
		sig *= 0.86 + 0.14 * sin(TAU * 16.0 * t)
		data.encode_s16(i * 2, clampi(int(sig * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = SAMPLES
	wav.data = data
	return wav


func _build_screech_loop() -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	const SAMPLES := SAMPLE_RATE # 1.0 s loop.
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)

	var rng := RandomNumberGenerator.new()
	rng.seed = 42024
	var raw := PackedFloat32Array()
	raw.resize(SAMPLES)

	# Band-passed noise state for rubber-on-asphalt hiss.
	var lp := 0.0
	var hp := 0.0
	for i in range(SAMPLES):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.72 + white * 0.28
		hp = lp - (hp * 0.65)
		var noise := clampf(hp * 1.15, -1.0, 1.0)

		# Resonant tire squeal partials with subtle wobble.
		var wobble := 0.78 + 0.22 * sin(TAU * 7.0 * t)
		var squeal := (
			0.34 * sin(TAU * 1240.0 * t + 0.9 * sin(TAU * 11.0 * t))
			+ 0.24 * sin(TAU * 1790.0 * t + 0.6 * sin(TAU * 5.0 * t))
			+ 0.14 * sin(TAU * 2380.0 * t)
		) * wobble

		raw[i] = clampf((squeal * 0.65 + noise * 0.45) * 0.78, -1.0, 1.0)

	# Cross-fade the last 512 samples into the start for a seamless loop seam.
	var fade := 512
	for i in range(fade):
		var w := float(i) / float(fade)
		var idx := SAMPLES - fade + i
		raw[idx] = lerpf(raw[idx], raw[i], w)

	for i in range(SAMPLES):
		data.encode_s16(i * 2, clampi(int(raw[i] * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = SAMPLES
	wav.data = data
	return wav
