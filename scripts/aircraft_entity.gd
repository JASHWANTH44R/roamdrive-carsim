extends Node3D
class_name AircraftEntity
## Autonomous 3D desert encounter aircraft (4 types):
##   FIGHTER    : swept-wing supersonic jet (fast strafing runs, missiles)
##   HELI       : military attack helicopter (circling gunship, dual rotors, rockets)
##   TRANSPORT  : heavy 4-prop cargo plane (high-altitude carpet bomb passes)
##   FUTURISTIC : stealth V-wing plasma attacker (agile pursuit, plasma strikes)
##
## Features smooth banking/pitching, rotor/prop animation, terrain shadow blob,
## spatial 3D engine sound, and 0.25s throttled AI updates.

enum Type { FIGHTER, HELI, TRANSPORT, FUTURISTIC }

signal attack_requested(aircraft: AircraftEntity, target_pos: Vector3, is_bomb_run: bool)

var aircraft_type: int = Type.FIGHTER
var desert_world: DesertWorld = null
var target_car: Node3D = null

var cruise_speed := 68.0
var orbit_altitude := 55.0
var attack_cooldown := 4.0
var has_los := false
var departing := false

var _vel := Vector3.ZERO
var _desired_pos := Vector3.ZERO
var _ai_timer := 0.0
var _attack_timer := 2.4
var _orbit_angle := 0.0
var _orbit_dir := 1.0
var _depart_dir := Vector3(1, 0.25, 0)
var _life_after_depart := 6.0

var _visual_root: Node3D
var _spinners: Array[Dictionary] = [] # { "node": Node3D, "axis": Vector3, "speed": float }
var _shadow_blob: MeshInstance3D
var _audio_3d: AudioStreamPlayer3D


func setup(type_id: int, world: DesertWorld, player: Node3D, spawn_pos: Vector3, difficulty: int) -> void:
	aircraft_type = type_id
	desert_world = world
	target_car = player
	global_position = spawn_pos
	_orbit_angle = randf() * TAU
	_orbit_dir = -1.0 if randf() < 0.5 else 1.0

	match aircraft_type:
		Type.FIGHTER:
			cruise_speed = 74.0
			orbit_altitude = 62.0
			attack_cooldown = lerpf(4.4, 2.8, float(difficulty - 1) * 0.5)
		Type.HELI:
			cruise_speed = 36.0
			orbit_altitude = 36.0
			attack_cooldown = lerpf(3.8, 2.4, float(difficulty - 1) * 0.5)
		Type.TRANSPORT:
			cruise_speed = 46.0
			orbit_altitude = 82.0
			attack_cooldown = lerpf(5.2, 3.4, float(difficulty - 1) * 0.5)
		Type.FUTURISTIC:
			cruise_speed = 82.0
			orbit_altitude = 56.0
			attack_cooldown = lerpf(3.4, 2.2, float(difficulty - 1) * 0.5)

	_attack_timer = randf_range(1.6, 2.8)
	_build_visual()
	_build_shadow()
	_build_audio()

	if target_car != null:
		var to_car := (target_car.global_position - global_position)
		to_car.y = 0.0
		if to_car.length_squared() > 1.0:
			_vel = to_car.normalized() * cruise_speed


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
	# Animate rotors / propellers
	for sp in _spinners:
		var n: Node3D = sp["node"]
		if n != null:
			n.rotate_object_local(sp["axis"], float(sp["speed"]) * delta)

	# Optimized 0.25s AI guidance + LoS interval
	_ai_timer -= delta
	if _ai_timer <= 0.0:
		_ai_timer = 0.25
		_ai_step(0.25)

	# Smooth flight integration
	if departing:
		_vel = _vel.lerp(_depart_dir * (cruise_speed * 1.3), 1.0 - exp(-2.0 * delta))
		global_position += _vel * delta
		_life_after_depart -= delta
		if _life_after_depart <= 0.0:
			queue_free()
			return
	else:
		var to_dest := _desired_pos - global_position
		var dist := to_dest.length()
		var target_vel := to_dest.normalized() * cruise_speed if dist > 1.0 else _vel
		if aircraft_type == Type.HELI and dist < 24.0:
			target_vel *= clampf(dist / 24.0, 0.25, 1.0)
		var turn_rate := 3.2 if aircraft_type in [Type.HELI, Type.FUTURISTIC] else 1.9
		_vel = _vel.lerp(target_vel, 1.0 - exp(-turn_rate * delta))
		global_position += _vel * delta

	# Natural banking + nose orientation
	if _vel.length_squared() > 4.0:
		var fwd := _vel.normalized()
		var right := fwd.cross(Vector3.UP)
		if right.length_squared() < 0.001:
			right = Vector3.RIGHT
		else:
			right = right.normalized()
		var up := right.cross(fwd).normalized()
		var target_basis := Basis(right, up, -fwd)
		global_transform.basis = global_transform.basis.slerp(target_basis, 1.0 - exp(-5.0 * delta)).orthonormalized()

		if _visual_root != null:
			var side_acc := (_desired_pos - global_position).normalized().dot(right)
			var bank := clampf(-side_acc * 0.72, -0.68, 0.68)
			if aircraft_type == Type.HELI:
				_visual_root.rotation.x = lerpf(_visual_root.rotation.x, -0.18, 1.0 - exp(-3.0 * delta))
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, bank, 1.0 - exp(-4.0 * delta))

	# Update terrain shadow blob directly below aircraft
	if _shadow_blob != null and desert_world != null:
		var gy := desert_world.get_terrain_height(global_position.x, global_position.z)
		_shadow_blob.global_position = Vector3(global_position.x, gy + 0.12, global_position.z)
		_shadow_blob.global_rotation = Vector3.ZERO


func _ai_step(step_dt: float) -> void:
	if departing or target_car == null or not is_instance_valid(target_car):
		return

	var car_pos := target_car.global_position
	var in_cave := false
	if target_car is SimCar:
		in_cave = (target_car as SimCar).current_surface == "cave"

	# Line-of-sight raycast to check Canyon / Mountain / Rock / Cave cover
	has_los = false
	if not in_cave:
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(global_position, car_pos + Vector3(0.0, 1.4, 0.0), 1)
		var hit := space.intersect_ray(query)
		has_los = hit.is_empty()

	# Orbit / strafe flight path calculation
	var orbit_r := 130.0
	if aircraft_type == Type.HELI:
		orbit_r = 78.0
		_orbit_angle += _orbit_dir * 0.42 * step_dt
	elif aircraft_type == Type.TRANSPORT:
		orbit_r = 165.0
		_orbit_angle += _orbit_dir * 0.24 * step_dt
	else:
		orbit_r = 145.0
		_orbit_angle += _orbit_dir * 0.36 * step_dt

	var ox := car_pos.x + cos(_orbit_angle) * orbit_r
	var oz := car_pos.z + sin(_orbit_angle) * orbit_r
	var ground_h := desert_world.get_terrain_height(ox, oz) if desert_world != null else 0.0
	var min_clear := maxf(ground_h, car_pos.y) + orbit_altitude
	_desired_pos = Vector3(ox, min_clear, oz)

	# Attack cooldown (only fires if aircraft has clear Line of Sight!)
	if has_los:
		_attack_timer -= step_dt
		if _attack_timer <= 0.0:
			_attack_timer = attack_cooldown + randf_range(-0.4, 0.6)
			var is_bomb := (aircraft_type == Type.TRANSPORT or (aircraft_type == Type.FUTURISTIC and randf() < 0.45))
			attack_requested.emit(self, car_pos, is_bomb)
	else:
		_attack_timer = maxf(_attack_timer, 1.2)


# ----------------------------------------------------------------------------
# Procedural 3D Models (Optimized Low-Poly Mobile LOD)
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
	var hull := _mat(Color(0.32, 0.36, 0.40), 0.45, 0.45)
	var wing := _mat(Color(0.24, 0.28, 0.32), 0.50, 0.35)
	var glass := _mat(Color(0.12, 0.24, 0.36), 0.12, 0.70)
	var flame := _emissive_mat(Color(1.0, 0.55, 0.12), 2.8)

	_part(Vector3(0, 0, 0), Vector3(1.5, 1.3, 12.5), hull) # Fuselage (-Z is nose)
	_part(Vector3(0, 0.65, -2.5), Vector3(1.0, 0.7, 3.2), glass) # Canopy
	_part(Vector3(0, -0.05, 0.8), Vector3(10.5, 0.22, 3.6), wing) # Delta wings
	_part(Vector3(-0.7, 1.2, 4.8), Vector3(0.18, 2.1, 1.8), wing, Vector3(0, 0, 0.25))
	_part(Vector3(0.7, 1.2, 4.8), Vector3(0.18, 2.1, 1.8), wing, Vector3(0, 0, -0.25))
	_part(Vector3(0, 0, 6.4), Vector3(0.8, 0.8, 1.2), flame) # Afterburner


func _build_heli() -> void:
	var olive := _mat(Color(0.22, 0.26, 0.20), 0.65, 0.25)
	var dark := _mat(Color(0.10, 0.11, 0.12), 0.7, 0.3)
	var glass := _mat(Color(0.12, 0.20, 0.26), 0.12, 0.65)

	_part(Vector3(0, 0, -0.6), Vector3(1.8, 1.9, 6.4), olive) # Body
	_part(Vector3(0, 0.25, -2.6), Vector3(1.5, 1.1, 2.4), glass) # Cockpit
	_part(Vector3(0, 0.3, 4.8), Vector3(0.55, 0.65, 5.8), olive) # Tail boom
	_part(Vector3(0, -0.25, -0.4), Vector3(4.6, 0.25, 1.2), dark) # Rocket pods wings

	# Main Rotor
	var main_rotor := Node3D.new()
	main_rotor.position = Vector3(0, 1.35, -0.4)
	_visual_root.add_child(main_rotor)
	_part_on(main_rotor, Vector3.ZERO, Vector3(11.0, 0.08, 0.45), dark)
	_part_on(main_rotor, Vector3.ZERO, Vector3(0.45, 0.08, 11.0), dark)
	_spinners.append({"node": main_rotor, "axis": Vector3.UP, "speed": 26.0})

	# Tail Rotor
	var tail_rotor := Node3D.new()
	tail_rotor.position = Vector3(0.42, 0.4, 7.4)
	_visual_root.add_child(tail_rotor)
	_part_on(tail_rotor, Vector3.ZERO, Vector3(0.08, 2.2, 0.24), dark)
	_spinners.append({"node": tail_rotor, "axis": Vector3.RIGHT, "speed": 34.0})


func _build_transport() -> void:
	var hull := _mat(Color(0.48, 0.46, 0.42), 0.68, 0.25)
	var dark := _mat(Color(0.16, 0.17, 0.19), 0.72, 0.25)
	var glass := _mat(Color(0.10, 0.18, 0.26), 0.14, 0.6)

	_part(Vector3(0, 0, 0), Vector3(3.4, 3.3, 18.0), hull) # Wide cargo fuselage
	_part(Vector3(0, 0.9, -7.2), Vector3(2.2, 1.0, 2.4), glass) # Flight deck
	_part(Vector3(0, 1.25, 0.5), Vector3(22.0, 0.45, 3.6), hull) # High wings
	_part(Vector3(0, 3.2, 7.8), Vector3(0.45, 4.2, 2.8), hull) # Tail fin
	_part(Vector3(0, 2.6, 8.2), Vector3(7.6, 0.3, 1.8), hull) # H-stab

	for px: float in [-7.2, -3.6, 3.6, 7.2]:
		var prop := Node3D.new()
		prop.position = Vector3(px, 0.9, -1.6)
		_visual_root.add_child(prop)
		_part_on(prop, Vector3.ZERO, Vector3(2.4, 0.2, 0.1), dark)
		_part_on(prop, Vector3.ZERO, Vector3(0.2, 2.4, 0.1), dark)
		_spinners.append({"node": prop, "axis": Vector3.FORWARD, "speed": 28.0})


func _build_futuristic() -> void:
	var stealth := _mat(Color(0.11, 0.13, 0.18), 0.28, 0.75)
	var plasma := _emissive_mat(Color(0.16, 0.88, 1.0), 3.0)

	_part(Vector3(0, 0, 0), Vector3(2.2, 0.85, 11.2), stealth) # Core hull
	_part(Vector3(-3.6, 0, -0.4), Vector3(7.2, 0.2, 3.2), stealth, Vector3(0, 0.38, 0))
	_part(Vector3(3.6, 0, -0.4), Vector3(7.2, 0.2, 3.2), stealth, Vector3(0, -0.38, 0))
	_part(Vector3(0, 0.42, -1.4), Vector3(1.1, 0.4, 3.4), plasma) # Glowing visor strip
	_part(Vector3(-1.4, 0, 5.2), Vector3(0.65, 0.45, 1.2), plasma)
	_part(Vector3(1.4, 0, 5.2), Vector3(0.65, 0.45, 1.2), plasma)


func _part(pos: Vector3, sz: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	_part_on(_visual_root, pos, sz, mat, rot)


func _part_on(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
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
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.48), Color(0, 0, 0, 0.22), Color(0, 0, 0, 0.0)])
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
	var scale_sz := 18.0 if aircraft_type == Type.TRANSPORT else 11.0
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
	_audio_3d.unit_size = 42.0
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
			_: # FIGHTER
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
