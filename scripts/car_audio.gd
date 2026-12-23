extends Node
class_name CarAudio
## Stage 2–6 car audio controller:
##   * Continuous engine loop (pitch/volume driven by RPM, throttle, engine_running)
##   * Continuous tire/sand screech loop
##   * Dual-tone automotive Horn loop
##   * Subtle turn-signal / hazard blinker relay click

@export_group("Audio Streams (optional overrides)")
@export var engine_stream: AudioStream
@export var screech_stream: AudioStream
@export var horn_stream: AudioStream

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

var _horn_player: AudioStreamPlayer
var _click_player: AudioStreamPlayer

var _engine_pitch := 0.62
var _engine_pitch_mult := 1.0
var _engine_db := -17.0


func set_engine_pitch_multiplier(mult: float) -> void:
	_engine_pitch_mult = clampf(mult, 0.45, 1.35)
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

	_horn_player = AudioStreamPlayer.new()
	_horn_player.name = "HornPlayer"
	_horn_player.stream = horn_stream if horn_stream != null else _build_horn_loop()
	_horn_player.volume_db = -8.0
	add_child(_horn_player)

	_click_player = AudioStreamPlayer.new()
	_click_player.name = "BlinkerPlayer"
	_click_player.stream = _build_blinker_click()
	_click_player.volume_db = -12.0
	add_child(_click_player)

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
	if _horn_player != null and muted and _horn_player.playing:
		_horn_player.stop()


func set_horn_active(active: bool) -> void:
	if _horn_player == null or muted:
		return
	if active and not _horn_player.playing:
		_horn_player.play()
	elif not active and _horn_player.playing:
		_horn_player.stop()


func play_blinker_click() -> void:
	if _click_player != null and not muted:
		_click_player.play()


func play_horn_pulse(duration_sec: float = 0.25, force: bool = false) -> void:
	if _horn_player == null or (muted and not force):
		return
	_horn_player.stream_paused = false
	_horn_player.play()
	await get_tree().create_timer(duration_sec).timeout
	if is_instance_valid(_horn_player) and _horn_player.playing:
		_horn_player.stop()


func update_audio(
	delta: float,
	rpm_norm: float,
	throttle: float,
	speed_ratio: float,
	skid_intensity: float,
	engine_running: bool = true
) -> void:
	if engine_player == null or screech_player == null or muted:
		return

	if not engine_player.playing:
		engine_player.play()
	if not screech_player.playing:
		screech_player.play()

	var target_e_pitch := lerpf(engine_idle_pitch, engine_redline_pitch, clampf(rpm_norm, 0.0, 1.0)) * _engine_pitch_mult
	target_e_pitch += speed_ratio * 0.14 * _engine_pitch_mult
	if not engine_running:
		target_e_pitch = 0.25
	var load_factor := clampf(throttle * 0.75 + rpm_norm * 0.25, 0.0, 1.0)
	var target_e_db := (lerpf(engine_idle_db, engine_load_db, load_factor) + master_volume_db) if engine_running else -72.0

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


func _build_engine_loop() -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	const SAMPLES := SAMPLE_RATE
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	var base_hz := 64.0
	for i in range(SAMPLES):
		var t := float(i) / float(SAMPLE_RATE)
		var sig := (
			0.38 * sin(TAU * base_hz * t)
			+ 0.28 * sin(TAU * (base_hz * 2.0) * t)
			+ 0.16 * sin(TAU * (base_hz * 3.0) * t + 0.4)
			+ 0.09 * sin(TAU * (base_hz * 4.0) * t + 1.1)
			+ 0.11 * sin(TAU * (base_hz * 0.5) * t)
		)
		sig = tanh(sig * 1.35) * 0.72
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
	const SAMPLES := SAMPLE_RATE
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42024
	var raw := PackedFloat32Array()
	raw.resize(SAMPLES)
	var lp := 0.0
	var hp := 0.0
	for i in range(SAMPLES):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.72 + white * 0.28
		hp = lp - (hp * 0.65)
		var noise := clampf(hp * 1.15, -1.0, 1.0)
		var wobble := 0.78 + 0.22 * sin(TAU * 7.0 * t)
		var squeal := (
			0.34 * sin(TAU * 1240.0 * t + 0.9 * sin(TAU * 11.0 * t))
			+ 0.24 * sin(TAU * 1790.0 * t + 0.6 * sin(TAU * 5.0 * t))
			+ 0.14 * sin(TAU * 2380.0 * t)
		) * wobble
		raw[i] = clampf((squeal * 0.65 + noise * 0.45) * 0.78, -1.0, 1.0)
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


func _build_horn_loop() -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	const SAMPLES := SAMPLE_RATE # Integer Hz loops seamlessly
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	for i in range(SAMPLES):
		var t := float(i) / float(SAMPLE_RATE)
		# Classic dual-tone car horn (F#4 + A#4 / ~370 Hz + ~466 Hz)
		var s1 := tanh(1.6 * sin(TAU * 370.0 * t))
		var s2 := tanh(1.6 * sin(TAU * 466.0 * t))
		var sig := clampf((s1 * 0.5 + s2 * 0.5) * 0.62, -1.0, 1.0)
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


func _build_blinker_click() -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	const SAMPLES := 900 # ~40 ms crisp mechanical relay tick
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	for i in range(SAMPLES):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 140.0)
		var sig := clampf((sin(TAU * 1150.0 * t) * 0.6 + sin(TAU * 2100.0 * t) * 0.4) * env * 0.75, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sig * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = data
	return wav
