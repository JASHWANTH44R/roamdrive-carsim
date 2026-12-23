extends Node3D
class_name AircraftEntity
## Autonomous 3D desert encounter aircraft (4 military/sci-fi types):
##   FIGHTER    : sleek swept-wing supersonic jet (long strafing passes)
##   HELI       : military attack gunship (dual spinning rotors, wide gunship orbit)
##   TRANSPORT  : heavy 4-turboprop cargo bomber (high-altitude carpet bomb passes)
##   FUTURISTIC : V-wing stealth strike craft (agile passes, plasma strikes)
##
## Uses smooth attack-pass waypoints, heavily damped altitude (zero terrain-spike
## jitter), Basis.looking_at() heading, banking roll, terrain shadows, and 3D audio.

enum Type { FIGHTER, HELI, TRANSPORT, FUTURISTIC }

signal attack_requested(aircraft: AircraftEntity, target_pos: Vector3, is_bomb_run: bool)

var aircraft_type: int = Type.FIGHTER
var desert_world: DesertWorld = null
var target_car: Node3D = null

var cruise_speed := 66.0
var cruise_altitude := 54.0
var attack_cooldown := 4.0
var has_los := false
var departing := false

var _vel := Vector3.ZERO
var _pass_target := Vector3.ZERO
var _smooth_alt := 60.0
var _ai_timer := 0.0
var _attack_timer := 2.2
var _pass_phase := 0 # 0 = inbound attack pass, 1 = outbound turn-around
var _pass_dir := Vector3(0, 0, -1)
var _orbit_angle := 0.0
var _depart_dir := Vector3(1, 0.25, 0)
var _life_after_depart := 6.0

var _visual_root: Node3D
var _spinners: Array[Dictionary] = []
var _shadow_blob: MeshInstance3D
var _audio_3d: AudioStreamPlayer3D


func setup(type_id: int, world: DesertWorld, player: Node3D, spawn_pos: Vector3, difficulty: int) -> void:
	aircraft_type = type_id
	desert_world = world
	target_car = player
	global_position = spawn_pos
	_smooth_alt = spawn_pos.y
	_orbit_angle = randf() * TAU

	match aircraft_type:
		Type.FIGHTER:
			cruise_speed = 70.0
			cruise_altitude = 52.0
			attack_cooldown = lerpf(4.2, 2.8, float(difficulty - 1) * 0.5)
		Type.HELI:
			cruise_speed = 34.0
			cruise_altitude = 36.0
			attack_cooldown = lerpf(3.8, 2.4, float(difficulty - 1) * 0.5)
		Type.TRANSPORT:
			cruise_speed = 46.0
			cruise_altitude = 76.0
			attack_cooldown = lerpf(4.8, 3.2, float(difficulty - 1) * 0.5)
		Type.FUTURISTIC:
			cruise_speed = 76.0
			cruise_altitude = 50.0
			attack_cooldown = lerpf(3.5, 2.2, float(difficulty - 1) * 0.5)

	_attack_timer = randf_range(1.6, 2.8)
	_build_visual()
	_build_shadow()
	_build_audio()

	if target_car != null:
		var to_car := target_car.global_position - global_position
		to_car.y = 0.0
		if to_car.length_squared() > 1.0:
			_pass_dir = to_car.normalized()
			_vel = _pass_dir * cruise_speed
			_pass_target = target_car.global_position + _pass_dir * 180.0
			_pass_target.y = _smooth_alt


func get_type_label() -> String:
	match aircraft_type:
		Type.FIGHTER: return "JET FIGHTER"
		Type.HELI: return "ATTACK HELI"
		Type.TRANSPORT: return "HEAVY BOMBER"
		Type.FUTURISTIC: return "STEALTH CRAFT"
	return "AIRCRAFT"


func start_depart() -> void:
	if departing:
		return
	departing = true
	var out := Vector3(_vel.x, 0.0, _vel.z)
	if out.length_squared() < 1.0:
		out = Vector3(1, 0, 1)
	_depart_dir = (out.normalized() + Vector3(0.0, 0.35, 0.0)).normalized()


func _process(delta: float) -> void:
	for sp in _spinners:
		var n: Node3D = sp["node"]
		if n != null:
			n.rotate_object_local(sp["axis"], float(sp["speed"]) * delta)

	_ai_timer -= delta
	if _ai_timer <= 0.0:
		_ai_timer = 0.25
		_ai_step(0.25)

	if departing:
		_vel = _vel.lerp(_depart_dir * (cruise_speed * 1.3), 1.0 - exp(-2.0 * delta))
		global_position += _vel * delta
		_life_after_depart -= delta
		if _life_after_depart <= 0.0:
			queue_free()
			return
	else:
		var to_dest := _pass_target - global_position
		var flat_dist := Vector2(to_dest.x, to_dest.z).length()
		var target_vel := to_dest.normalized() * cruise_speed if to_dest.length_squared() > 1.0 else _vel
		if aircraft_type == Type.HELI and flat_dist < 28.0:
			target_vel *= clampf(flat_dist / 28.0, 0.35, 1.0)
		var turn_rate := 2.4 if aircraft_type == Type.HELI else 1.35
		_vel = _vel.lerp(target_vel, 1.0 - exp(-turn_rate * delta))
		global_position += _vel * delta

	# Smooth upright heading + natural turn banking
	if _vel.length_squared() > 4.0:
		var fwd := _vel.normalized()
		if absf(fwd.dot(Vector3.UP)) < 0.96:
			var target_basis := Basis.looking_at(fwd, Vector3.UP)
			global_transform.basis = global_transform.basis.slerp(target_basis, 1.0 - exp(-4.5 * delta)).orthonormalized()

		if _visual_root != null:
			var right := global_transform.basis.x
			var desired_dir := (_pass_target - global_position).normalized()
			var side_pull := desired_dir.dot(right)
			var bank := clampf(-side_pull * 0.78, -0.62, 0.62)
			if aircraft_type == Type.HELI:
				_visual_root.rotation.x = lerpf(_visual_root.rotation.x, -0.14, 1.0 - exp(-2.5 * delta))
				bank *= 0.55
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, bank, 1.0 - exp(-3.5 * delta))

	if _shadow_blob != null and desert_world != null:
		var gy := desert_world.get_terrain_height(global_position.x, global_position.z)
		_shadow_blob.global_position = Vector3(global_position.x, gy + 0.14, global_position.z)
		_shadow_blob.global_rotation = Vector3.ZERO


func _ai_step(step_dt: float) -> void:
	if departing or target_car == null or not is_instance_valid(target_car):
		return

	var car_pos := target_car.global_position
	var in_cave := false
	if target_car is SimCar:
		in_cave = (target_car as SimCar).current_surface == "cave"

	has_los = false
	if not in_cave:
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(global_position, car_pos + Vector3(0.0, 1.4, 0.0), 1)
		var hit := space.intersect_ray(query)
		has_los = hit.is_empty()

	# Smooth altitude target (heavily damped so planes never bob over terrain spikes)
	var ground_here := desert_world.get_terrain_height(global_position.x, global_position.z) if desert_world != null else 0.0
	var desired_alt := maxf(car_pos.y, ground_here) + cruise_altitude
	_smooth_alt = lerpf(_smooth_alt, desired_alt, 0.18)

	if aircraft_type == Type.HELI:
		# Gunship orbits in a wide smooth circle
		_orbit_angle += 0.34 * step_dt
		var r := 96.0
		_pass_target = Vector3(car_pos.x + cos(_orbit_angle) * r, _smooth_alt, car_pos.z + sin(_orbit_angle) * r)
	else:
		# Jets / Bombers / Stealth fly long sweeping straight-through bombing passes!
		var flat_car := Vector2(car_pos.x, car_pos.z)
		var flat_me := Vector2(global_position.x, global_position.z)
		var flat_dest := Vector2(_pass_target.x, _pass_target.z)

		if flat_me.distance_to(flat_dest) < 55.0:
			if _pass_phase == 0:
				# Just passed over target -> extend 230m past before turning around
				_pass_phase = 1
				var out_pt := flat_car + Vector2(_pass_dir.x, _pass_dir.z) * 235.0
				_pass_target = Vector3(clampf(out_pt.x, -680.0, 680.0), _smooth_alt, clampf(out_pt.y, -680.0, 680.0))
			else:
				# Turn around for a fresh inbound attack run aimed across the player
				_pass_phase = 0
				var to_c := (flat_car - flat_me)
				var dir2 := to_c.normalized() if to_c.length_squared() > 1.0 else Vector2(0, -1)
				_pass_dir = Vector3(dir2.x, 0.0, dir2.y)
				var beyond := flat_car + dir2 * 120.0
				_pass_target = Vector3(clampf(beyond.x, -680.0, 680.0), _smooth_alt, clampf(beyond.y, -680.0, 680.0))
		else:
			_pass_target.y = _smooth_alt

	# Fire during inbound approach when within realistic strike range
	var dist_to_car := Vector2(global_position.x - car_pos.x, global_position.z - car_pos.z).length()
	if has_los and dist_to_car < 220.0:
		_attack_timer -= step_dt
		if _attack_timer <= 0.0:
			_attack_timer = attack_cooldown + randf_range(-0.3, 0.5)
			var is_bomb := (aircraft_type == Type.TRANSPORT or aircraft_type == Type.FIGHTER or aircraft_type == Type.FUTURISTIC)
			attack_requested.emit(self, car_pos, is_bomb)
	else:
		_attack_timer = maxf(_attack_timer, 1.0)


# ----------------------------------------------------------------------------
# Sleek Multi-Part Military Aircraft Models (Tapered Fuselages, Wings, Cones)
# ----------------------------------------------------------------------------

func _build_visual() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	match aircraft_type:
		Type.FIGHTER:
			_build_fighter()
		Type.HELI:
			_build_heli()
		Type.TRANSPORT:
			_build_transport()
		Type.FUTURISTIC:
			_build_futuristic()


func _build_fighter() -> void:
	var hull := _mat(Color(0.36, 0.40, 0.44), 0.40, 0.55)
	var wing := _mat(Color(0.28, 0.31, 0.35), 0.48, 0.42)
	var glass := _mat(Color(0.10, 0.24, 0.38), 0.10, 0.78)
	var flame := _emissive_mat(Color(1.0, 0.52, 0.12), 3.0)

	# Sleek cylindrical fuselage + pointed nose cone (-Z forward)
	_cyl(Vector3(0, 0, 0.4), 0.72, 0.78, 9.5, hull, Vector3(PI * 0.5, 0, 0))
	_cyl(Vector3(0, -0.05, -6.1), 0.06, 0.72, 3.6, hull, Vector3(PI * 0.5, 0, 0))
	# Bubble canopy
	_cyl(Vector3(0, 0.56, -2.5), 0.40, 0.52, 2.8, glass, Vector3(PI * 0.5, 0, 0))
	# Swept delta wings (left & right angled!)
	_box(Vector3(-2.9, -0.05, 0.8), Vector3(5.4, 0.14, 2.6), wing, Vector3(0, 0.46, 0))
	_box(Vector3(2.9, -0.05, 0.8), Vector3(5.4, 0.14, 2.6), wing, Vector3(0, -0.46, 0))
	# Rear horizontal stabs + twin angled tail fins
	_box(Vector3(-1.7, 0.0, 4.4), Vector3(2.8, 0.12, 1.4), wing, Vector3(0, 0.35, 0))
	_box(Vector3(1.7, 0.0, 4.4), Vector3(2.8, 0.12, 1.4), wing, Vector3(0, -0.35, 0))
	_box(Vector3(-0.75, 1.05, 4.2), Vector3(0.14, 2.0, 1.6), wing, Vector3(0.28, 0, 0.24))
	_box(Vector3(0.75, 1.05, 4.2), Vector3(0.14, 2.0, 1.6), wing, Vector3(0.28, 0, -0.24))
	# Twin afterburners
	_cyl(Vector3(-0.38, 0, 5.4), 0.32, 0.26, 0.9, flame, Vector3(PI * 0.5, 0, 0))
	_cyl(Vector3(0.38, 0, 5.4), 0.32, 0.26, 0.9, flame, Vector3(PI * 0.5, 0, 0))


func _build_heli() -> void:
	var olive := _mat(Color(0.24, 0.28, 0.21), 0.62, 0.28)
	var dark := _mat(Color(0.10, 0.11, 0.12), 0.68, 0.35)
	var glass := _mat(Color(0.12, 0.22, 0.28), 0.10, 0.70)

	_cyl(Vector3(0, 0, -0.3), 0.85, 0.95, 5.2, olive, Vector3(PI * 0.5, 0, 0))
	_cyl(Vector3(0, -0.1, -3.7), 0.22, 0.82, 1.8, glass, Vector3(PI * 0.5, 0, 0))
	_cyl(Vector3(0, 0.32, 4.6), 0.26, 0.45, 5.6, olive, Vector3(PI * 0.5, 0, 0))
	_box(Vector3(0, 1.0, 7.2), Vector3(0.16, 1.8, 0.9), olive, Vector3(0.25, 0, 0))
	_box(Vector3(0, -0.15, -0.3), Vector3(4.8, 0.20, 1.1), dark)
	# Landing skids
	for sx: float in [-0.95, 0.95]:
		_cyl(Vector3(sx, -1.15, -0.4), 0.08, 0.08, 4.6, dark, Vector3(PI * 0.5, 0, 0))

	var main_rotor := Node3D.new()
	main_rotor.position = Vector3(0, 1.25, -0.3)
	_visual_root.add_child(main_rotor)
	_box_on(main_rotor, Vector3.ZERO, Vector3(11.4, 0.07, 0.42), dark)
	_box_on(main_rotor, Vector3.ZERO, Vector3(0.42, 0.07, 11.4), dark)
	_spinners.append({"node": main_rotor, "axis": Vector3.UP, "speed": 28.0})

	var tail_rotor := Node3D.new()
	tail_rotor.position = Vector3(0.35, 0.45, 7.2)
	_visual_root.add_child(tail_rotor)
	_box_on(tail_rotor, Vector3.ZERO, Vector3(0.08, 2.2, 0.22), dark)
	_spinners.append({"node": tail_rotor, "axis": Vector3.RIGHT, "speed": 36.0})


func _build_transport() -> void:
	var hull := _mat(Color(0.46, 0.45, 0.41), 0.65, 0.28)
	var dark := _mat(Color(0.16, 0.17, 0.19), 0.72, 0.25)
	var glass := _mat(Color(0.10, 0.18, 0.26), 0.12, 0.65)

	_cyl(Vector3(0, 0, 0.0), 1.65, 1.70, 15.5, hull, Vector3(PI * 0.5, 0, 0))
	_cyl(Vector3(0, -0.15, -9.2), 0.35, 1.65, 3.2, hull, Vector3(PI * 0.5, 0, 0))
	_box(Vector3(0, 0.85, -7.8), Vector3(1.9, 0.75, 1.8), glass)
	_box(Vector3(-5.8, 1.15, 0.6), Vector3(11.2, 0.38, 3.2), hull, Vector3(0, 0.18, 0))
	_box(Vector3(5.8, 1.15, 0.6), Vector3(11.2, 0.38, 3.2), hull, Vector3(0, -0.18, 0))
	_box(Vector3(0, 3.1, 7.5), Vector3(0.42, 4.4, 2.8), hull, Vector3(0.24, 0, 0))
	_box(Vector3(0, 2.2, 7.8), Vector3(7.4, 0.28, 1.8), hull)

	for px: float in [-7.2, -3.6, 3.6, 7.2]:
		_cyl(Vector3(px, 0.85, -0.4), 0.42, 0.38, 2.4, dark, Vector3(PI * 0.5, 0, 0))
		var prop := Node3D.new()
		prop.position = Vector3(px, 0.85, -1.7)
		_visual_root.add_child(prop)
		_box_on(prop, Vector3.ZERO, Vector3(2.4, 0.18, 0.08), dark)
		_box_on(prop, Vector3.ZERO, Vector3(0.18, 2.4, 0.08), dark)
		_spinners.append({"node": prop, "axis": Vector3.FORWARD, "speed": 28.0})


func _build_futuristic() -> void:
	var stealth := _mat(Color(0.12, 0.14, 0.19), 0.26, 0.78)
	var plasma := _emissive_mat(Color(0.16, 0.88, 1.0), 3.0)

	_cyl(Vector3(0, 0, 0.2), 0.65, 0.95, 9.6, stealth, Vector3(PI * 0.5, 0, 0))
	_cyl(Vector3(0, 0, -5.8), 0.08, 0.65, 2.8, stealth, Vector3(PI * 0.5, 0, 0))
	_box(Vector3(-3.6, 0, -0.4), Vector3(7.2, 0.18, 2.8), stealth, Vector3(0, -0.42, 0))
	_box(Vector3(3.6, 0, -0.4), Vector3(7.2, 0.18, 2.8), stealth, Vector3(0, 0.42, 0))
	_box(Vector3(0, 0.42, -1.5), Vector3(0.95, 0.35, 3.2), plasma)
	_cyl(Vector3(-1.3, 0, 5.0), 0.32, 0.28, 0.9, plasma, Vector3(PI * 0.5, 0, 0))
	_cyl(Vector3(1.3, 0, 5.0), 0.32, 0.28, 0.9, plasma, Vector3(PI * 0.5, 0, 0))


func _cyl(pos: Vector3, top_r: float, bot_r: float, h: float, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = 12
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	mi.visibility_range_end = 440.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(mi)


func _box(pos: Vector3, sz: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	_box_on(_visual_root, pos, sz, mat, rot)


func _box_on(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.visibility_range_end = 440.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_shadow() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.50), Color(0, 0, 0, 0.24), Color(0, 0, 0, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 32
	tex.height = 32
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex

	var qm := QuadMesh.new()
	var scale_sz := 18.0 if aircraft_type == Type.TRANSPORT else 12.0
	qm.size = Vector2(scale_sz, scale_sz)
	qm.orientation = PlaneMesh.FACE_Y
	qm.material = mat

	_shadow_blob = MeshInstance3D.new()
	_shadow_blob.mesh = qm
	_shadow_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_blob.visibility_range_end = 360.0
	add_child(_shadow_blob)


func _build_audio() -> void:
	_audio_3d = AudioStreamPlayer3D.new()
	_audio_3d.unit_size = 45.0
	_audio_3d.max_distance = 360.0
	_audio_3d.volume_db = -6.0
	_audio_3d.stream = _synth_aircraft_loop()
	add_child(_audio_3d)
	_audio_3d.play()


func _synth_aircraft_loop() -> AudioStreamWAV:
	const SR := 16000
	const SAMPLES := SR
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + aircraft_type
	var lp := 0.0
	for i in range(SAMPLES):
		var t := float(i) / float(SR)
		var sig := 0.0
		match aircraft_type:
			Type.HELI:
				var blade := pow(maxf(0.0, sin(TAU * 11.0 * t)), 3.0)
				lp = lp * 0.75 + rng.randf_range(-1.0, 1.0) * 0.25
				sig = (blade * 0.65 + sin(TAU * 55.0 * t) * 0.3) * 0.8 + lp * 0.35
			Type.TRANSPORT:
				sig = (sin(TAU * 68.0 * t) * 0.45 + sin(TAU * 136.0 * t) * 0.28 + sin(TAU * 204.0 * t) * 0.16) * (0.85 + 0.15 * sin(TAU * 14.0 * t))
			Type.FUTURISTIC:
				sig = (sin(TAU * 180.0 * t + sin(TAU * 6.0 * t) * 1.4) * 0.45 + sin(TAU * 360.0 * t) * 0.22)
			_:
				lp = lp * 0.62 + rng.randf_range(-1.0, 1.0) * 0.38
				sig = lp * 0.65 + sin(TAU * 140.0 * t) * 0.22 + sin(TAU * 280.0 * t) * 0.14
		data.encode_s16(i * 2, clampi(int(clampf(sig, -1.0, 1.0) * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = SAMPLES
	wav.data = data
	return wav


func _mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m
