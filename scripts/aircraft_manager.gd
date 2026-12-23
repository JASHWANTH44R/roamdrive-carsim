extends Node3D
class_name AircraftManager
## Dynamic Aircraft Attack & Vehicle Escape System (Levels 1–3).
## Spawns 3D aircraft outside player view, runs throttled AI pursuit & LoS cover
## checks, launches telegraphed missiles/bombs (avoiding unavoidable direct hits),
## triggers explosions/dust/shake/blast physics, and awards escape coins.

signal encounter_started(level: int)
signal encounter_escaped(level: int, reward_coins: int)

@export var first_encounter_delay := 18.0
@export var min_cooldown := 32.0
@export var max_cooldown := 52.0

var desert_world: DesertWorld = null
var car: SimCar = null
var camera_rig: CameraRig = null

var active := false
var difficulty_level := 1
var encounters_survived := 0
var escape_progress := 0.0
var in_cover := false

var _cooldown_timer := 18.0
var _escape_duration := 26.0
var _aircraft: Array[AircraftEntity] = []
var _projectiles: Array[Dictionary] = []
var _explosions: Array[Dictionary] = []

var _warning_player: AudioStreamPlayer
var _explosion_player: AudioStreamPlayer
var _warn_cooldown := 0.0

var _smoke_tex: GradientTexture2D
var _ring_mesh: CylinderMesh
var _proj_mesh: CylinderMesh


func _ready() -> void:
	_cooldown_timer = first_encounter_delay
	_build_shared_assets()
	_build_audio()


func _build_shared_assets() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(1, 0.9, 0.7, 0.8), Color(0.35, 0.3, 0.25, 0.45), Color(0.2, 0.18, 0.16, 0.0)])
	_smoke_tex = GradientTexture2D.new()
	_smoke_tex.gradient = grad
	_smoke_tex.width = 48
	_smoke_tex.height = 48
	_smoke_tex.fill = GradientTexture2D.FILL_RADIAL
	_smoke_tex.fill_from = Vector2(0.5, 0.5)
	_smoke_tex.fill_to = Vector2(0.5, 0.0)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.18, 0.12, 0.52)
	_ring_mesh = CylinderMesh.new()
	_ring_mesh.top_radius = 12.0
	_ring_mesh.bottom_radius = 12.0
	_ring_mesh.height = 0.2
	_ring_mesh.radial_segments = 24
	_ring_mesh.material = ring_mat

	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(1.0, 0.48, 0.12)
	pm.emission_enabled = true
	pm.emission = Color(1.0, 0.42, 0.08)
	pm.emission_energy_multiplier = 3.0
	_proj_mesh = CylinderMesh.new()
	_proj_mesh.top_radius = 0.18
	_proj_mesh.bottom_radius = 0.32
	_proj_mesh.height = 2.4
	_proj_mesh.radial_segments = 8
	_proj_mesh.material = pm


func _build_audio() -> void:
	_warning_player = AudioStreamPlayer.new()
	_warning_player.stream = _synth_warning_beep()
	_warning_player.volume_db = -10.0
	add_child(_warning_player)

	_explosion_player = AudioStreamPlayer.new()
	_explosion_player.stream = _synth_explosion()
	_explosion_player.volume_db = -3.0
	add_child(_explosion_player)


func _process(delta: float) -> void:
	if car == null or desert_world == null:
		return

	if _warn_cooldown > 0.0:
		_warn_cooldown -= delta

	# Clean up freed aircraft references
	var alive: Array[AircraftEntity] = []
	for ac in _aircraft:
		if is_instance_valid(ac) and not ac.departing:
			alive.append(ac)
	_aircraft = alive

	if not active:
		_cooldown_timer -= delta
		if _cooldown_timer <= 0.0:
			_start_encounter()
	else:
		_update_encounter(delta)

	_update_projectiles(delta)
	_update_explosions(delta)


func _start_encounter() -> void:
	active = true
	escape_progress = 0.0
	difficulty_level = 1 if encounters_survived < 2 else (2 if encounters_survived < 4 else 3)

	var types: Array[int] = []
	match difficulty_level:
		1:
			_escape_duration = 24.0
			types = [AircraftEntity.Type.FIGHTER if randf() < 0.55 else AircraftEntity.Type.HELI]
		2:
			_escape_duration = 32.0
			types = [AircraftEntity.Type.HELI, AircraftEntity.Type.FIGHTER if randf() < 0.6 else AircraftEntity.Type.TRANSPORT]
		_:
			_escape_duration = 40.0
			types = [AircraftEntity.Type.FUTURISTIC, AircraftEntity.Type.TRANSPORT, AircraftEntity.Type.HELI]

	for i in range(types.size()):
		_spawn_aircraft(types[i], i, types.size())

	if _warning_player != null:
		_warning_player.play()
	encounter_started.emit(difficulty_level)


func _spawn_aircraft(type_id: int, idx: int, total: int) -> void:
	var ac := AircraftEntity.new()
	var car_pos := car.global_position
	var cam_fwd := Vector3(0, 0, -1)
	if camera_rig != null and camera_rig.camera != null:
		cam_fwd = -camera_rig.camera.global_transform.basis.z
		cam_fwd.y = 0.0
		if cam_fwd.length_squared() < 0.01:
			cam_fwd = Vector3(0, 0, -1)
		cam_fwd = cam_fwd.normalized()

	# Spawn behind / to the sides (outside immediate forward camera view)
	var base_ang := atan2(cam_fwd.z, cam_fwd.x) + PI
	var spread := (float(idx) - float(total - 1) * 0.5) * 0.95 + randf_range(-0.35, 0.35)
	var ang := base_ang + spread
	var dist := randf_range(255.0, 330.0)
	var sx := clampf(car_pos.x + cos(ang) * dist, -690.0, 690.0)
	var sz := clampf(car_pos.z + sin(ang) * dist, -690.0, 690.0)
	var sy := desert_world.get_terrain_height(sx, sz) + 72.0

	add_child(ac)
	ac.setup(type_id, desert_world, car, Vector3(sx, sy, sz), difficulty_level)
	ac.attack_requested.connect(_on_aircraft_attack)
	_aircraft.append(ac)


func _update_encounter(delta: float) -> void:
	var any_los := false
	for ac in _aircraft:
		if ac.has_los:
			any_los = true
			break
	in_cover = (not any_los) or car.current_surface == "cave"

	var rate := 1.0 / maxf(_escape_duration, 10.0)
	if in_cover:
		rate *= 3.2 # Taking cover in caves/canyons/rocks breaks lock fast!
	elif car.get_speed_kmh() > 95.0 or car.is_drifting:
		rate *= 1.6 # High speed / drifting shakes pursuit faster!

	escape_progress = clampf(escape_progress + rate * delta, 0.0, 1.0)
	if escape_progress >= 1.0:
		_finish_encounter()


func _finish_encounter() -> void:
	active = false
	for ac in _aircraft:
		if is_instance_valid(ac):
			ac.start_depart()
	_aircraft.clear()

	encounters_survived += 1
	var reward := 150 + (difficulty_level - 1) * 100
	SaveManager.add_coins(reward)
	encounter_escaped.emit(difficulty_level, reward)

	var cd_scale := 1.0 if difficulty_level == 1 else (0.85 if difficulty_level == 2 else 0.72)
	_cooldown_timer = randf_range(min_cooldown, max_cooldown) * cd_scale


# ----------------------------------------------------------------------------
# Telegraphed Missiles & Aerial Bomb Drops (Fair Avoidance)
# ----------------------------------------------------------------------------

func _on_aircraft_attack(ac: AircraftEntity, car_pos: Vector3, is_bomb_run: bool) -> void:
	if not active or not is_instance_valid(ac):
		return

	if _warn_cooldown <= 0.0 and _warning_player != null:
		_warning_player.play()
		_warn_cooldown = 1.6

	var count := 3 if is_bomb_run else 1
	var car_vel := car.linear_velocity
	var lead := Vector3(car_vel.x, 0.0, car_vel.z) * 0.72

	for i in range(count):
		# First bomb targets near predicted road ahead (dodgeable in 1.55s);
		# subsequent bombs carpet-scatter along the line of flight.
		var ang := randf() * TAU
		var offset_r := randf_range(4.5, 11.5) if i == 0 else randf_range(10.0, 22.0)
		var tx := clampf(car_pos.x + lead.x + cos(ang) * offset_r + float(i) * 12.0, -690.0, 690.0)
		var tz := clampf(car_pos.z + lead.z + sin(ang) * offset_r, -690.0, 690.0)
		var ty := desert_world.get_terrain_height(tx, tz)
		_spawn_projectile(ac.global_position + Vector3(0, -2, 0), Vector3(tx, ty, tz), 1.55 + float(i) * 0.28)


func _spawn_projectile(start_pos: Vector3, target_pos: Vector3, travel_time: float) -> void:
	var proj_node := Node3D.new()
	proj_node.position = start_pos
	add_child(proj_node)

	var body := MeshInstance3D.new()
	body.mesh = _proj_mesh
	body.rotation.x = PI * 0.5
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	proj_node.add_child(body)

	var trail := GPUParticles3D.new()
	trail.amount = 14
	trail.lifetime = 0.55
	trail.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 22.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0, 1.5, 0)
	trail.process_material = pm
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = _smoke_tex
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var qm := QuadMesh.new()
	qm.size = Vector2(1.4, 1.4)
	qm.material = sm
	trail.draw_pass_1 = qm
	proj_node.add_child(trail)

	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.position = target_pos + Vector3(0.0, 0.16, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	_projectiles.append({
		"node": proj_node,
		"ring": ring,
		"start": start_pos,
		"target": target_pos,
		"t": 0.0,
		"dur": travel_time,
	})


func _update_projectiles(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for p in _projectiles:
		p["t"] = float(p["t"]) + delta
		var frac := clampf(float(p["t"]) / float(p["dur"]), 0.0, 1.0)
		var node: Node3D = p["node"]
		var ring: MeshInstance3D = p["ring"]
		var start_pos: Vector3 = p["start"]
		var target_pos: Vector3 = p["target"]

		if is_instance_valid(node):
			var pos := start_pos.lerp(target_pos, frac)
			# Slight ballistic arc
			pos.y += sin(frac * PI) * 8.0
			var dir := (target_pos - node.global_position).normalized()
			if dir.length_squared() > 0.01:
				node.look_at(node.global_position + dir, Vector3.UP)
			node.global_position = pos

		if is_instance_valid(ring):
			var pulse := 0.8 + 0.25 * sin(frac * 18.0)
			ring.scale = Vector3(pulse, 1.0, pulse)

		if frac >= 1.0:
			if is_instance_valid(node):
				node.queue_free()
			if is_instance_valid(ring):
				ring.queue_free()
			_detonate(target_pos)
		else:
			kept.append(p)
	_projectiles = kept


func _detonate(pos: Vector3) -> void:
	# 1. Cinematic Fireball + Sand/Smoke Plume + Flash Light
	var root := Node3D.new()
	root.position = pos
	add_child(root)

	var ball_mat := StandardMaterial3D.new()
	ball_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ball_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball_mat.albedo_color = Color(1.0, 0.56, 0.14, 0.92)
	var sm := SphereMesh.new()
	sm.radius = 2.0
	sm.height = 4.0
	sm.radial_segments = 12
	sm.rings = 8
	sm.material = ball_mat
	var ball := MeshInstance3D.new()
	ball.mesh = sm
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ball)

	var flash := OmniLight3D.new()
	flash.position = Vector3(0, 4.0, 0)
	flash.light_color = Color(1.0, 0.62, 0.20)
	flash.light_energy = 7.5
	flash.omni_range = 48.0
	root.add_child(flash)

	var smoke := GPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.92
	smoke.amount = 24
	smoke.lifetime = 1.45
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 58.0
	pm.initial_velocity_min = 6.0
	pm.initial_velocity_max = 18.0
	pm.gravity = Vector3(0, -6.0, 0)
	smoke.process_material = pm
	var qmat := StandardMaterial3D.new()
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.albedo_texture = _smoke_tex
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var qm := QuadMesh.new()
	qm.size = Vector2(5.2, 5.2)
	qm.material = qmat
	smoke.draw_pass_1 = qm
	smoke.emitting = true
	root.add_child(smoke)

	_explosions.append({"root": root, "ball": ball, "mat": ball_mat, "flash": flash, "t": 0.0, "dur": 1.55})

	# 2. Explosion sound, camera shake & shockwave on player vehicle
	if car != null:
		var dist := car.global_position.distance_to(pos)
		if dist < 170.0 and _explosion_player != null:
			_explosion_player.volume_db = lerpf(-2.0, -24.0, clampf(dist / 170.0, 0.0, 1.0))
			_explosion_player.pitch_scale = randf_range(0.88, 1.12)
			_explosion_player.play()

		if dist < 85.0 and camera_rig != null:
			camera_rig.add_shake(lerpf(1.25, 0.15, dist / 85.0))

		if dist < 17.5 and car.current_surface != "cave":
			var push_dir := (car.global_position - pos + Vector3(0, 2.2, 0)).normalized()
			var dmg := 100.0 if dist < 8.5 else lerpf(75.0, 20.0, (dist - 8.5) / 9.0)
			var impulse_str := 8.5 if dist < 8.5 else 5.0
			car.apply_blast_damage(dmg, pos, push_dir * (car.mass * impulse_str))


func clear_encounter() -> void:
	active = false
	escape_progress = 0.0
	_cooldown_timer = first_encounter_delay
	for ac in _aircraft:
		if is_instance_valid(ac):
			ac.queue_free()
	_aircraft.clear()
	for p in _projectiles:
		if is_instance_valid(p["node"]):
			(p["node"] as Node).queue_free()
		if is_instance_valid(p["ring"]):
			(p["ring"] as Node).queue_free()
	_projectiles.clear()


func _update_explosions(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for e in _explosions:
		e["t"] = float(e["t"]) + delta
		var t: float = float(e["t"])
		var dur: float = float(e["dur"])
		var root: Node3D = e["root"]
		if t >= dur:
			if is_instance_valid(root):
				root.queue_free()
			continue
		var frac := t / dur
		var ball: MeshInstance3D = e["ball"]
		var mat: StandardMaterial3D = e["mat"]
		var flash: OmniLight3D = e["flash"]
		if is_instance_valid(ball):
			var sc := lerpf(0.8, 4.8, minf(frac * 3.0, 1.0))
			ball.scale = Vector3(sc, sc, sc)
			mat.albedo_color.a = clampf(1.0 - frac * 2.2, 0.0, 0.92)
		if is_instance_valid(flash):
			flash.light_energy = lerpf(7.5, 0.0, minf(frac * 2.8, 1.0))
		kept.append(e)
	_explosions = kept


# ----------------------------------------------------------------------------
# HUD Telemetry Query
# ----------------------------------------------------------------------------

func get_hud_state(cam: Camera3D, viewport_size: Vector2) -> Dictionary:
	var markers: Array[Dictionary] = []
	var danger_pts: Array[Vector3] = []

	for p in _projectiles:
		danger_pts.append(p["target"])

	for ac in _aircraft:
		if not is_instance_valid(ac):
			continue
		var wpos := ac.global_position
		var dist_m := int(round(car.global_position.distance_to(wpos))) if car != null else 0
		var on_screen := false
		var screen_pos := viewport_size * 0.5
		var dir_angle := 0.0

		if cam != null:
			var behind := cam.is_position_behind(wpos)
			var proj := cam.unproject_position(wpos)
			if behind:
				proj = viewport_size - proj
			var pad := 72.0
			on_screen = (not behind) and proj.x >= pad and proj.x <= viewport_size.x - pad and proj.y >= pad and proj.y <= viewport_size.y - pad
			screen_pos = Vector2(
				clampf(proj.x, pad, viewport_size.x - pad),
				clampf(proj.y, pad, viewport_size.y - pad)
			)
			var center := viewport_size * 0.5
			dir_angle = (screen_pos - center).angle()

		markers.append({
			"label": ac.get_type_label(),
			"dist_m": dist_m,
			"screen_pos": screen_pos,
			"on_screen": on_screen,
			"angle": dir_angle,
			"world_pos": wpos,
			"has_los": ac.has_los,
		})

	return {
		"active": active,
		"level": difficulty_level,
		"in_cover": in_cover,
		"escape_ratio": escape_progress,
		"incoming": not _projectiles.is_empty(),
		"markers": markers,
		"danger_points": danger_pts,
	}


# ----------------------------------------------------------------------------
# Synthesized Warning Siren & Explosion WAVs
# ----------------------------------------------------------------------------

func _synth_warning_beep() -> AudioStreamWAV:
	const SR := 22050
	const SAMPLES := 9000 # ~0.41s urgent two-tone radar lock beep
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	for i in range(SAMPLES):
		var t := float(i) / float(SR)
		var pulse := 1.0 if (int(t * 10.0) % 2 == 0) else 0.25
		var freq := 880.0 if t < 0.20 else 1180.0
		var sig := sin(TAU * freq * t) * pulse * exp(-t * 2.0) * 0.55
		data.encode_s16(i * 2, clampi(int(sig * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	wav.data = data
	return wav


func _synth_explosion() -> AudioStreamWAV:
	const SR := 22050
	const SAMPLES := 28000 # ~1.27s deep cinematic boom
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9912
	var lp := 0.0
	for i in range(SAMPLES):
		var t := float(i) / float(SR)
		var env := exp(-t * 3.4)
		var sub := sin(TAU * lerpf(85.0, 26.0, minf(t * 2.2, 1.0)) * t) * exp(-t * 4.5) * 0.78
		lp = lp * 0.80 + rng.randf_range(-1.0, 1.0) * 0.20
		var sig := clampf((sub + lp * 1.15) * env, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sig * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	wav.data = data
	return wav
