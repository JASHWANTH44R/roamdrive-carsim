extends Node
class_name CrashSystem
## Stage 4 crash & damage system attached as a child of SimCar.
##
## Features:
##   * Detects impacts from velocity change (reliable in both Jolt and GodotPhysics).
##   * Applies vertex-dent deformation to the body shader (car_damage.gdshader).
##   * Detaches bumpers, doors, and hood as tumbling RigidBody3D debris pieces.
##   * Bursts metallic sparks (GPUParticles3D) at the impact location.
##   * Plays a procedural metallic crunch/thud AudioStreamWAV (overridable).
##   * Fully repairs the car and clears debris on `repair()`.

signal damage_changed(health: float)
signal crashed(severity: float, hit_point: Vector3)

@export_group("Damage thresholds")
## Minimum velocity delta (m/s) in a single physics tick to register as a crash.
@export var min_impact_delta_mps := 4.2
## Impact delta (m/s) that corresponds to 100% single-hit severity.
@export var max_impact_delta_mps := 26.0
## Health lost at max single-hit severity.
@export var max_single_hit_damage := 58.0
## Seconds between registered crash sounds/sparks so scraping stays clean.
@export var impact_cooldown := 0.22
## How long detached RigidBody3D parts remain before auto-freeing (mobile memory).
@export var debris_lifetime := 14.0

@export_group("Audio (optional override)")
@export var impact_stream: AudioStream

var health := 100.0 # 100 = mint, 0 = wrecked
var damage_norm := 0.0 # 0..1

var _car: VehicleBody3D
var _body_mat: ShaderMaterial
var _sparks: GPUParticles3D
var _impact_player: AudioStreamPlayer
var _detachable: Array[Dictionary] = []
var _debris_list: Array[Node] = []

var _prev_velocity := Vector3.ZERO
var _cooldown_timer := 0.0
var _last_impact_dir := Vector3(0.0, 0.0, 1.0)
var _initialized := false

const PART_THRESHOLDS := {
	"FrontBumper": 20.0,
	"RearBumper": 34.0,
	"DoorL": 50.0,
	"DoorR": 64.0,
	"Hood": 78.0,
}


func _ready() -> void:
	_car = get_parent() as VehicleBody3D
	if _car == null:
		return

	_sparks = _car.get_node_or_null("CrashSparks") as GPUParticles3D
	_impact_player = get_node_or_null("ImpactPlayer") as AudioStreamPlayer
	if _impact_player == null:
		_impact_player = AudioStreamPlayer.new()
		_impact_player.name = "ImpactPlayer"
		add_child(_impact_player)
	_impact_player.stream = impact_stream if impact_stream != null else _build_impact_sound()

	var parts_root := _car.get_node_or_null("DetachableParts")
	if parts_root != null:
		for child in parts_root.get_children():
			if child is MeshInstance3D:
				_detachable.append({
					"name": child.name,
					"node": child,
					"threshold": float(PART_THRESHOLDS.get(child.name, 45.0)),
					"detached": false,
				})

	_prev_velocity = _car.linear_velocity
	_initialized = true


func set_body_material(mat: ShaderMaterial) -> void:
	_body_mat = mat
	_sync_shader()


func _physics_process(delta: float) -> void:
	if not _initialized or _car == null:
		return

	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta

	var vel := _car.linear_velocity
	var dv := vel - _prev_velocity
	var dv_len := dv.length()
	_prev_velocity = vel

	if dv_len >= min_impact_delta_mps and _cooldown_timer <= 0.0:
		# Ignore soft upward bounce from landing flat on wheels by checking horizontal
		# or large total impulse (hard roof/wall hits still count cleanly).
		var horiz_dv := Vector2(dv.x, dv.z).length()
		if horiz_dv >= min_impact_delta_mps * 0.72 or dv_len >= min_impact_delta_mps * 1.65:
			_handle_impact(dv, dv_len)


func _handle_impact(dv: Vector3, dv_len: float) -> void:
	_cooldown_timer = impact_cooldown
	var severity := clampf(
		(dv_len - min_impact_delta_mps) / maxf(max_impact_delta_mps - min_impact_delta_mps, 1.0),
		0.08,
		1.0
	)
	var dmg := severity * max_single_hit_damage
	health = maxf(0.0, health - dmg)
	damage_norm = 1.0 - (health / 100.0)

	# Local-space direction toward the crushed side of the car.
	var hit_dir_world := -dv.normalized()
	_last_impact_dir = (_car.global_transform.basis.inverse() * hit_dir_world).normalized()
	var hit_point := _car.global_position + Vector3(0.0, 0.75, 0.0) + hit_dir_world * 1.6

	_sync_shader()
	_spawn_sparks(hit_point, severity)
	_play_impact_sound(severity)
	_check_detach_parts(hit_dir_world, severity)

	damage_changed.emit(health)
	crashed.emit(severity, hit_point)


func _sync_shader() -> void:
	if _body_mat != null:
		_body_mat.set_shader_parameter("damage_amount", damage_norm)
		_body_mat.set_shader_parameter("impact_dir", _last_impact_dir)


func _spawn_sparks(world_pos: Vector3, severity: float) -> void:
	if _sparks == null:
		return
	_sparks.global_position = world_pos
	_sparks.amount = clampi(int(lerpf(12.0, 32.0, severity)), 8, 32)
	_sparks.restart()
	_sparks.emitting = true


func _play_impact_sound(severity: float) -> void:
	if _impact_player == null:
		return
	_impact_player.pitch_scale = lerpf(1.18, 0.72, severity) + randf_range(-0.06, 0.06)
	_impact_player.volume_db = lerpf(-16.0, -2.0, severity)
	_impact_player.play()


func _check_detach_parts(hit_dir_world: Vector3, severity: float) -> void:
	var dmg_pct := 100.0 - health
	for entry in _detachable:
		if bool(entry["detached"]):
			continue
		if dmg_pct >= float(entry["threshold"]):
			_detach_part(entry, hit_dir_world, severity)


func _detach_part(entry: Dictionary, hit_dir_world: Vector3, severity: float) -> void:
	var src := entry["node"] as MeshInstance3D
	if src == null or src.mesh == null:
		return
	entry["detached"] = true
	src.visible = false

	var body := RigidBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 1
	body.mass = 18.0
	body.global_transform = src.global_transform
	body.linear_velocity = _car.linear_velocity * 0.7

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = src.mesh
	mesh_inst.material_override = src.get_active_material(0)
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = src.mesh.get_aabb().size
	col.shape = shape
	body.add_child(col)

	var root := _car.get_tree().current_scene
	if root == null:
		root = _car.get_parent()
	root.add_child(body)
	_debris_list.append(body)

	var pop := (hit_dir_world * -1.0 + Vector3(randf_range(-0.5, 0.5), 0.75, randf_range(-0.5, 0.5))).normalized()
	body.apply_central_impulse(pop * lerpf(65.0, 145.0, severity))
	body.apply_torque_impulse(Vector3(randf_range(-18, 18), randf_range(-18, 18), randf_range(-18, 18)))

	# Auto-cleanup after debris_lifetime seconds to keep Android memory flat.
	var timer := _car.get_tree().create_timer(debris_lifetime)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(body):
			_debris_list.erase(body)
			body.queue_free()
	)


func repair() -> void:
	health = 100.0
	damage_norm = 0.0
	_last_impact_dir = Vector3(0.0, 0.0, 1.0)
	_sync_shader()

	for entry in _detachable:
		entry["detached"] = false
		var node := entry["node"] as MeshInstance3D
		if node != null:
			node.visible = true

	for debris in _debris_list:
		if is_instance_valid(debris):
			debris.queue_free()
	_debris_list.clear()

	if _car != null:
		_prev_velocity = _car.linear_velocity
	damage_changed.emit(health)


# ----------------------------------------------------------------------------
# Procedural metallic crunch + low thud (one-shot WAV, 0.42s)
# ----------------------------------------------------------------------------

func _build_impact_sound() -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	const DURATION := 0.42
	var samples := int(SAMPLE_RATE * DURATION)
	var data := PackedByteArray()
	data.resize(samples * 2)

	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var lp := 0.0

	for i in range(samples):
		var t := float(i) / float(SAMPLE_RATE)
		var env_thud := exp(-t * 14.0)
		var env_crunch := exp(-t * 9.0)
		var thud := sin(TAU * lerpf(95.0, 38.0, minf(t * 4.0, 1.0)) * t) * env_thud * 0.72
		var white := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.62 + white * 0.38
		var clang := (sin(TAU * 420.0 * t) * 0.25 + sin(TAU * 690.0 * t) * 0.18) * exp(-t * 18.0)
		var sig := clampf((thud + lp * env_crunch * 0.85 + clang) * 0.9, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sig * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = data
	return wav
