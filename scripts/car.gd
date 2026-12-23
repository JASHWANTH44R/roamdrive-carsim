extends VehicleBody3D
class_name SimCar
## Full driving core (Stages 1–5):
##   * Stage 1: VehicleBody3D + 4 VehicleWheel3D (+Z forward / MODEL_FRONT),
##     speed-sensitive steering, handbrake, aero, auto-respawn, visual wheel rig.
##   * Stage 2: drift physics (lower rear friction on handbrake), drift score &
##     combo multiplier, rear tire smoke (GPUParticles3D), gears/RPM, CarAudio.
##   * Stage 3: stunt jump airborne distance tracking, drift zone multiplier,
##     night headlight toggle.
##   * Stage 4: CrashSystem (vertex-dent shader, detachable RigidBody3D parts,
##     sparks, impact sound, repair on reset).
##   * Stage 5: VehicleData application, paint/wheel/body-kit customization,
##     Lv 0..3 physics upgrades, optional Android tilt steering.

signal respawned
signal drift_banked(points: int, combo: int, is_new_best: bool)
signal jump_landed(distance_m: float, is_new_best: bool)
signal damage_changed(health: float)

const DAMAGE_SHADER := preload("res://shaders/car_damage.gdshader")
const GEAR_THRESHOLDS := [0.0, 0.16, 0.30, 0.46, 0.63, 0.82, 1.05]

@export_group("Engine and brakes")
@export var max_engine_force := 3000.0
@export var reverse_force := 1700.0
@export var top_speed_kmh := 165.0
@export var power_taper_start := 0.72
@export var brake_force := 80.0
@export var handbrake_force := 150.0

@export_group("Steering")
@export var low_speed_steer_deg := 34.0
@export var high_speed_steer_deg := 8.0
@export var steer_speed_deg := 115.0
@export var high_speed_steer_factor := 0.55
@export var steer_return_factor := 1.35

@export_group("Drift")
@export var drift_rear_friction := 1.15
@export var drift_friction_drop_rate := 12.0
@export var drift_friction_recover_rate := 4.5
@export var drift_throttle_factor := 0.72
@export var drift_handbrake_brake_factor := 0.32
@export var drift_max_yaw_rate := 2.85
@export var drift_min_speed_kmh := 22.0
@export var drift_min_angle_deg := 14.0
@export var drift_max_angle_deg := 105.0
@export var drift_score_per_sec := 120.0
@export var drift_combo_step_sec := 2.0
@export var drift_max_combo := 5
@export var drift_grace_duration := 1.6

@export_group("Aero and safety")
@export var drag_coefficient := 0.45
@export var downforce_coefficient := 0.45
@export var flip_reset_delay := 2.5
@export var fall_reset_y := -12.0

@onready var wheel_fl: VehicleWheel3D = $WheelFL
@onready var wheel_fr: VehicleWheel3D = $WheelFR
@onready var wheel_rl: VehicleWheel3D = $WheelRL
@onready var wheel_rr: VehicleWheel3D = $WheelRR
@onready var body_mesh: MeshInstance3D = $BodyMesh
@onready var body_shape: CollisionShape3D = $BodyShape
@onready var cabin_mesh: MeshInstance3D = $CabinMesh
@onready var smoke_rl: GPUParticles3D = get_node_or_null("SmokeRL")
@onready var smoke_rr: GPUParticles3D = get_node_or_null("SmokeRR")
@onready var car_audio: CarAudio = get_node_or_null("CarAudio")
@onready var crash_system: CrashSystem = get_node_or_null("CrashSystem")
@onready var kit_street: Node3D = get_node_or_null("BodyKitStreet")
@onready var kit_gt: Node3D = get_node_or_null("BodyKitGT")
@onready var detachable_parts: Node3D = get_node_or_null("DetachableParts")
@onready var headlight_l: MeshInstance3D = get_node_or_null("HeadlightL")
@onready var headlight_r: MeshInstance3D = get_node_or_null("HeadlightR")
@onready var headlight_spot_l: SpotLight3D = get_node_or_null("HeadlightSpotL")
@onready var headlight_spot_r: SpotLight3D = get_node_or_null("HeadlightSpotR")

# --- Live input written by main.gd ------------------------------------------
var touch_steer := 0.0          # +1 = left, -1 = right
var touch_throttle := 0.0       # 0..1
var touch_brake := 0.0          # 0..1
var touch_handbrake := false
var showcase_mode := false      # True in Garage/Menu turntable (no physics driving)

# --- Public telemetry / state -----------------------------------------------
var is_drifting := false
var drift_angle_deg := 0.0
var current_drift_points := 0.0
var drift_combo := 1
var drift_grace_ratio := 0.0
var total_drift_score := 0
var best_drift_score := 0
var drift_zone_multiplier := 1.0
var vehicle_drift_bonus := 1.0
var current_gear := "N"
var rpm_norm := 0.0
var skid_intensity := 0.0
var health := 100.0
var in_drift_zone := false

var _steer_angle := 0.0
var _spawn_transform := Transform3D.IDENTITY
var _flip_timer := 0.0
var _wheel_rig: Array[Dictionary] = []

var _base_rear_friction := 3.3
var _rear_friction := 3.3
var _drift_active_time := 0.0
var _drift_grace_timer := 0.0

var _airborne := false
var _air_time := 0.0
var _takeoff_pos := Vector3.ZERO
var _best_jump_m := 0.0

var _paint_shader_mat: ShaderMaterial
var _current_paint := Color(0.86, 0.22, 0.16, 1.0)


func _ready() -> void:
	_spawn_transform = global_transform

	wheel_fl.use_as_steering = true
	wheel_fl.use_as_traction = false
	wheel_fr.use_as_steering = true
	wheel_fr.use_as_traction = false
	wheel_rl.use_as_steering = false
	wheel_rl.use_as_traction = true
	wheel_rr.use_as_steering = false
	wheel_rr.use_as_traction = true

	_paint_shader_mat = ShaderMaterial.new()
	_paint_shader_mat.shader = DAMAGE_SHADER
	_paint_shader_mat.set_shader_parameter("paint_color", _current_paint)
	body_mesh.material_override = _paint_shader_mat

	if crash_system != null:
		crash_system.set_body_material(_paint_shader_mat)
		crash_system.damage_changed.connect(_on_damage_changed)

	_wheel_rig = [
		_make_wheel_entry(wheel_fl, "VisualFL", true),
		_make_wheel_entry(wheel_fr, "VisualFR", true),
		_make_wheel_entry(wheel_rl, "VisualRL", false),
		_make_wheel_entry(wheel_rr, "VisualRR", false),
	]

	_base_rear_friction = wheel_rl.wheel_friction_slip
	_rear_friction = _base_rear_friction
	_set_smoke_emitting(smoke_rl, false)
	_set_smoke_emitting(smoke_rr, false)
	set_night_lights(false)


func _make_wheel_entry(wheel: VehicleWheel3D, visual_name: String, steers: bool) -> Dictionary:
	var visual := get_node_or_null("WheelVisuals/" + visual_name) as Node3D
	var spin: Node3D = null
	if visual != null:
		spin = visual.get_node_or_null("Spin") as Node3D
	return {
		"wheel": wheel,
		"mount": wheel.position,
		"visual": visual,
		"spin": spin,
		"steers": steers,
	}


# ----------------------------------------------------------------------------
# Stage 5: VehicleData + customization + upgrades
# ----------------------------------------------------------------------------

func apply_vehicle_config(cfg: Dictionary) -> void:
	var data := cfg.get("data") as VehicleData
	if data == null:
		return

	var paint: Color = cfg.get("paint", data.default_color)
	var wheel_style: int = int(cfg.get("wheel_style", 0))
	var body_kit: int = int(cfg.get("body_kit", 0))
	var eng_lvl: int = int(cfg.get("engine_lvl", 0))
	var tire_lvl: int = int(cfg.get("tires_lvl", 0))
	var susp_lvl: int = int(cfg.get("suspension_lvl", 0))

	# Real physics upgrades (Lv 0..3)
	mass = data.mass
	center_of_mass = Vector3(0.0, data.center_of_mass_y - susp_lvl * 0.025, 0.0)
	max_engine_force = data.max_engine_force * (1.0 + eng_lvl * 0.14)
	reverse_force = data.reverse_force * (1.0 + eng_lvl * 0.10)
	top_speed_kmh = data.top_speed_kmh * (1.0 + eng_lvl * 0.07)
	brake_force = data.brake_force * (1.0 + tire_lvl * 0.10)
	handbrake_force = data.handbrake_force
	drift_rear_friction = maxf(0.65, data.drift_rear_friction - tire_lvl * 0.04)
	vehicle_drift_bonus = data.drift_score_bonus

	var front_grip := data.front_friction * (1.0 + tire_lvl * 0.09)
	var rear_grip := data.rear_friction * (1.0 + tire_lvl * 0.09)
	var stiff := data.suspension_stiffness * (1.0 + susp_lvl * 0.12)
	var roll := maxf(0.03, data.roll_influence - susp_lvl * 0.012)

	wheel_fl.wheel_friction_slip = front_grip
	wheel_fr.wheel_friction_slip = front_grip
	wheel_rl.wheel_friction_slip = rear_grip
	wheel_rr.wheel_friction_slip = rear_grip
	_base_rear_friction = rear_grip
	_rear_friction = rear_grip

	for w in [wheel_fl, wheel_fr, wheel_rl, wheel_rr]:
		w.wheel_radius = data.wheel_radius
		w.wheel_rest_length = data.wheel_rest_length
		w.suspension_travel = data.suspension_travel
		w.suspension_stiffness = stiff
		w.wheel_roll_influence = roll

	# Body & cabin proportions
	if body_mesh != null:
		var bm := BoxMesh.new()
		bm.size = data.body_size
		body_mesh.mesh = bm
		body_mesh.position.y = data.body_y
	if body_shape != null:
		var bs := BoxShape3D.new()
		bs.size = Vector3(data.body_size.x * 0.98, data.body_size.y + 0.04, data.body_size.z * 0.98)
		body_shape.shape = bs
		body_shape.position.y = data.body_y
	if cabin_mesh != null:
		var cm := BoxMesh.new()
		cm.size = data.cabin_size
		var glass_mat := StandardMaterial3D.new()
		glass_mat.albedo_color = Color(0.07, 0.11, 0.17, 1.0)
		glass_mat.metallic = 0.45
		glass_mat.roughness = 0.12
		cm.material = glass_mat
		cabin_mesh.mesh = cm
		cabin_mesh.position = data.cabin_offset

	set_paint_color(paint)
	set_wheel_style(wheel_style)
	set_body_kit(body_kit, data.has_spoiler)


func set_paint_color(color: Color) -> void:
	_current_paint = color
	if _paint_shader_mat != null:
		_paint_shader_mat.set_shader_parameter("paint_color", color)
	if detachable_parts != null:
		for part in detachable_parts.get_children():
			if part is MeshInstance3D and part.name in ["DoorL", "DoorR", "Hood"]:
				var mat := StandardMaterial3D.new()
				mat.albedo_color = color
				mat.metallic = 0.28
				mat.roughness = 0.30
				part.material_override = mat


func set_wheel_style(style_idx: int) -> void:
	var rim_color := Color(0.82, 0.84, 0.87)
	var metallic := 0.6
	match style_idx:
		1: # Sport Gold
			rim_color = Color(0.95, 0.74, 0.22)
			metallic = 0.78
		2: # Deep Dark
			rim_color = Color(0.14, 0.15, 0.18)
			metallic = 0.7
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = rim_color
	rim_mat.metallic = metallic
	rim_mat.roughness = 0.28

	for entry in _wheel_rig:
		var spin: Node3D = entry["spin"]
		if spin == null:
			continue
		var hub := spin.get_node_or_null("Hubcap") as MeshInstance3D
		var spoke := spin.get_node_or_null("Spoke") as MeshInstance3D
		if hub != null:
			hub.material_override = rim_mat
		if spoke != null:
			spoke.material_override = rim_mat
			spoke.visible = style_idx != 2 # Deep dish hides single spoke bar


func set_body_kit(kit_idx: int, vehicle_has_spoiler: bool = false) -> void:
	if kit_street != null:
		kit_street.visible = kit_idx >= 1
	if kit_gt != null:
		kit_gt.visible = kit_idx >= 2 or vehicle_has_spoiler


func set_showcase_mode(enabled: bool) -> void:
	showcase_mode = enabled
	freeze = enabled
	if car_audio != null:
		car_audio.set_muted(enabled)
	if smoke_rl != null:
		smoke_rl.emitting = false
	if smoke_rr != null:
		smoke_rr.emitting = false


func set_night_lights(is_night: bool) -> void:
	if headlight_spot_l != null:
		headlight_spot_l.visible = is_night
	if headlight_spot_r != null:
		headlight_spot_r.visible = is_night
	for hl: MeshInstance3D in [headlight_l, headlight_r]:
		if hl != null and hl.mesh != null:
			var mat: Material = hl.get_active_material(0)
			if mat is StandardMaterial3D:
				(mat as StandardMaterial3D).emission_energy_multiplier = 3.2 if is_night else 1.4


func set_in_drift_zone(active: bool, multiplier: float = 2.0) -> void:
	in_drift_zone = active
	drift_zone_multiplier = multiplier if active else 1.0


# ----------------------------------------------------------------------------
# Public API
# ----------------------------------------------------------------------------

func set_touch_input(steer: float, throttle: float, brake: float, handbrake: bool) -> void:
	touch_steer = clampf(steer, -1.0, 1.0)
	touch_throttle = clampf(throttle, 0.0, 1.0)
	touch_brake = clampf(brake, 0.0, 1.0)
	touch_handbrake = handbrake


func get_speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func get_forward_speed() -> float:
	return linear_velocity.dot(global_transform.basis.z)


func get_gear_label() -> String:
	return current_gear


func get_rpm_normalized() -> float:
	return rpm_norm


func reset_to(xform: Transform3D) -> void:
	var fwd := xform.basis.z
	fwd.y = 0.0
	var yaw_basis := Basis.IDENTITY
	if fwd.length_squared() > 0.0001:
		yaw_basis = Basis.looking_at(-fwd.normalized(), Vector3.UP)
	global_transform = Transform3D(yaw_basis, xform.origin + Vector3(0.0, 0.35, 0.0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_steer_angle = 0.0
	steering = 0.0
	engine_force = 0.0
	_rear_friction = _base_rear_friction
	wheel_rl.wheel_friction_slip = _base_rear_friction
	wheel_rr.wheel_friction_slip = _base_rear_friction
	for entry in _wheel_rig:
		var w: VehicleWheel3D = entry["wheel"]
		w.brake = 0.0
	_flip_timer = 0.0
	_airborne = false
	_air_time = 0.0
	_clear_active_drift()
	_set_smoke_emitting(smoke_rl, false)
	_set_smoke_emitting(smoke_rr, false)
	if crash_system != null:
		crash_system.repair()


func respawn() -> void:
	reset_to(_spawn_transform)
	respawned.emit()


func _on_damage_changed(new_health: float) -> void:
	health = new_health
	damage_changed.emit(new_health)


# ----------------------------------------------------------------------------
# Driving loop
# ----------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if showcase_mode:
		return

	# --- 1. Gather keyboard + touch + optional tilt input ------------------
	var kb_steer := Input.get_axis("steer_right", "steer_left")
	var tilt_steer := 0.0
	if SaveManager.control_mode == 1:
		var accel := Input.get_accelerometer()
		# Landscape phone tilt around X/Y (inverted for intuitive steering).
		tilt_steer = clampf(-accel.y / 4.2, -1.0, 1.0)
		if absf(tilt_steer) < 0.08:
			tilt_steer = 0.0
	var steer_in := clampf(kb_steer + touch_steer + tilt_steer, -1.0, 1.0)
	var throttle := clampf(Input.get_action_strength("accelerate") + touch_throttle, 0.0, 1.0)
	var brake_in := clampf(Input.get_action_strength("brake_reverse") + touch_brake, 0.0, 1.0)
	var handbrake := Input.is_action_pressed("handbrake") or touch_handbrake

	var top_mps := top_speed_kmh / 3.6
	var fwd_speed := get_forward_speed()
	var speed := linear_velocity.length()
	var speed_kmh := speed * 3.6

	# --- 2. Speed-sensitive steering ---------------------------------------
	var speed_t := clampf(speed / top_mps, 0.0, 1.0)
	var max_steer := deg_to_rad(lerpf(low_speed_steer_deg, high_speed_steer_deg, sqrt(speed_t)))
	var target_angle := steer_in * max_steer
	var steer_rate := deg_to_rad(steer_speed_deg) * lerpf(1.0, high_speed_steer_factor, speed_t)
	if absf(steer_in) < 0.01:
		steer_rate *= steer_return_factor
	_steer_angle = move_toward(_steer_angle, target_angle, steer_rate * delta)
	steering = _steer_angle

	# --- 3. Rear grip modulation (drift mode on handbrake) -----------------
	var target_rear_friction := drift_rear_friction if handbrake else _base_rear_friction
	var friction_rate := drift_friction_drop_rate if handbrake else drift_friction_recover_rate
	_rear_friction = lerpf(_rear_friction, target_rear_friction, 1.0 - exp(-friction_rate * delta))
	wheel_rl.wheel_friction_slip = _rear_friction
	wheel_rr.wheel_friction_slip = _rear_friction

	# --- 4. Engine, foot brake, reverse, handbrake ---------------------------
	var drive := 0.0
	var foot_brake := 0.0

	if throttle > 0.001:
		if fwd_speed < -1.0:
			foot_brake = maxf(foot_brake, brake_force * throttle)
		else:
			var ratio := clampf(fwd_speed / top_mps, 0.0, 1.0)
			drive += max_engine_force * (1.0 - smoothstep(power_taper_start, 1.0, ratio)) * throttle

	if brake_in > 0.001:
		if fwd_speed > 1.0:
			foot_brake = maxf(foot_brake, brake_force * brake_in)
		else:
			var rev_ratio := clampf(-fwd_speed / (top_mps * 0.4), 0.0, 1.0)
			drive -= reverse_force * (1.0 - smoothstep(0.75, 1.0, rev_ratio)) * brake_in

	var rear_brake := foot_brake
	if handbrake:
		if throttle > 0.1 and fwd_speed > 3.0:
			drive *= drift_throttle_factor
			rear_brake = maxf(foot_brake, handbrake_force * drift_handbrake_brake_factor)
		else:
			drive = 0.0
			rear_brake = maxf(foot_brake, handbrake_force)

	engine_force = drive
	wheel_fl.brake = foot_brake
	wheel_fr.brake = foot_brake
	wheel_rl.brake = rear_brake
	wheel_rr.brake = rear_brake

	# --- 5. Aero: drag + downforce -------------------------------------------
	var planar := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var planar_speed := planar.length()
	if planar_speed > 0.05:
		apply_central_force(-planar * (drag_coefficient * planar_speed))
	var downforce := downforce_coefficient * planar_speed * planar_speed
	if downforce > 0.0:
		apply_central_force(-global_transform.basis.y.normalized() * downforce)

	# --- 6. Drift scoring, stunt jump tracking, smoke, gears, audio ----------
	_update_drift_state(delta, fwd_speed, speed_kmh, handbrake, planar)
	if is_drifting and absf(angular_velocity.y) > drift_max_yaw_rate:
		angular_velocity.y = lerpf(
			angular_velocity.y,
			signf(angular_velocity.y) * drift_max_yaw_rate,
			1.0 - exp(-6.0 * delta)
		)
	_update_jump_tracking(delta)
	_update_smoke_particles(handbrake, speed_kmh)
	_update_transmission(delta, fwd_speed, speed_kmh, throttle, handbrake)
	if car_audio != null:
		car_audio.update_audio(delta, rpm_norm, throttle, speed_t, skid_intensity)

	# --- 7. Safety net: flip / fall auto-respawn -----------------------------
	var up_y := global_transform.basis.y.normalized().y
	if up_y < 0.25 and speed < 3.0:
		_flip_timer += delta
		if _flip_timer >= flip_reset_delay:
			respawn()
			return
	else:
		_flip_timer = 0.0
	if global_position.y < fall_reset_y:
		respawn()
		return

	# --- 8. Cosmetic wheels ---------------------------------------------------
	_update_wheel_visuals(delta)


func _update_jump_tracking(delta: float) -> void:
	var any_grounded := (
		wheel_fl.is_in_contact()
		or wheel_fr.is_in_contact()
		or wheel_rl.is_in_contact()
		or wheel_rr.is_in_contact()
	)
	if not any_grounded:
		if not _airborne:
			_airborne = true
			_air_time = 0.0
			_takeoff_pos = global_position
		_air_time += delta
	elif _airborne:
		if _air_time >= 0.45:
			var flat_dist := Vector2(
				global_position.x - _takeoff_pos.x,
				global_position.z - _takeoff_pos.z
			).length()
			if flat_dist >= 6.0:
				var is_best := flat_dist > _best_jump_m
				if is_best:
					_best_jump_m = flat_dist
				jump_landed.emit(flat_dist, is_best)
		_airborne = false
		_air_time = 0.0


func _update_drift_state(
	delta: float,
	fwd_speed: float,
	speed_kmh: float,
	handbrake: bool,
	planar_vel: Vector3
) -> void:
	var rear_grounded := wheel_rl.is_in_contact() or wheel_rr.is_in_contact()
	var fwd_flat := Vector3(global_transform.basis.z.x, 0.0, global_transform.basis.z.z)
	if fwd_flat.length_squared() > 0.0001 and planar_vel.length_squared() > 1.0:
		drift_angle_deg = rad_to_deg(fwd_flat.normalized().angle_to(planar_vel.normalized()))
	else:
		drift_angle_deg = 0.0

	is_drifting = (
		rear_grounded
		and fwd_speed > 2.0
		and speed_kmh >= drift_min_speed_kmh
		and drift_angle_deg >= drift_min_angle_deg
		and drift_angle_deg <= drift_max_angle_deg
	)

	var angle_skid := 0.0
	if rear_grounded and speed_kmh >= 14.0 and fwd_speed > 1.0:
		angle_skid = clampf((drift_angle_deg - 10.0) / 38.0, 0.0, 1.0)
	var handbrake_skid := 0.0
	if rear_grounded and handbrake and speed_kmh >= 10.0:
		handbrake_skid = clampf((speed_kmh - 10.0) / 45.0, 0.0, 1.0)
	skid_intensity = maxf(angle_skid, handbrake_skid)

	if is_drifting:
		_drift_active_time += delta
		_drift_grace_timer = drift_grace_duration
		drift_combo = mini(1 + int(_drift_active_time / maxf(drift_combo_step_sec, 0.5)), drift_max_combo)
		var angle_factor := clampf(drift_angle_deg / 35.0, 0.45, 2.2)
		var speed_factor := clampf(speed_kmh / 75.0, 0.4, 2.0)
		current_drift_points += (
			drift_score_per_sec
			* angle_factor
			* speed_factor
			* drift_zone_multiplier
			* vehicle_drift_bonus
			* delta
		)
	elif current_drift_points > 0.0:
		_drift_grace_timer -= delta
		if _drift_grace_timer <= 0.0:
			_bank_drift()

	drift_grace_ratio = (
		clampf(_drift_grace_timer / maxf(drift_grace_duration, 0.1), 0.0, 1.0)
		if current_drift_points > 0.0
		else 0.0
	)


func _bank_drift() -> void:
	var banked := int(round(current_drift_points)) * drift_combo
	var is_new_best := false
	if banked >= 25:
		total_drift_score += banked
		if banked > best_drift_score:
			best_drift_score = banked
			is_new_best = true
		drift_banked.emit(banked, drift_combo, is_new_best)
	_clear_active_drift()


func _clear_active_drift() -> void:
	is_drifting = false
	current_drift_points = 0.0
	drift_combo = 1
	_drift_active_time = 0.0
	_drift_grace_timer = 0.0
	drift_grace_ratio = 0.0


func _update_smoke_particles(handbrake: bool, speed_kmh: float) -> void:
	var should_smoke := is_drifting or (handbrake and speed_kmh >= 12.0)
	_update_single_smoke(smoke_rl, wheel_rl, should_smoke)
	_update_single_smoke(smoke_rr, wheel_rr, should_smoke)


func _update_single_smoke(particles: GPUParticles3D, wheel: VehicleWheel3D, emit: bool) -> void:
	if particles == null:
		return
	var active := emit and wheel.is_in_contact()
	if active:
		particles.global_position = wheel.get_contact_point() + Vector3(0.0, 0.06, 0.0)
	_set_smoke_emitting(particles, active)


func _set_smoke_emitting(particles: GPUParticles3D, active: bool) -> void:
	if particles != null and particles.emitting != active:
		particles.emitting = active


func _update_transmission(
	delta: float,
	fwd_speed: float,
	speed_kmh: float,
	throttle: float,
	handbrake: bool
) -> void:
	var target_rpm := 0.08 * throttle

	if fwd_speed < -0.8:
		current_gear = "R"
		var rev_top := top_speed_kmh * 0.4
		target_rpm = clampf(speed_kmh / maxf(rev_top, 1.0), 0.12, 0.96)
	elif speed_kmh < 2.0 and throttle < 0.05:
		current_gear = "N"
		target_rpm = 0.0
	else:
		var ratio := clampf(speed_kmh / maxf(top_speed_kmh, 1.0), 0.0, 1.0)
		var gear_idx := 1
		for i in range(1, GEAR_THRESHOLDS.size() - 1):
			if ratio >= GEAR_THRESHOLDS[i]:
				gear_idx = i + 1
		current_gear = str(clampi(gear_idx, 1, 6))
		var low: float = GEAR_THRESHOLDS[gear_idx - 1]
		var high: float = GEAR_THRESHOLDS[gear_idx]
		var gear_span := maxf(high - low, 0.01)
		var in_gear := clampf((ratio - low) / gear_span, 0.0, 1.0)
		target_rpm = lerpf(0.28, 0.96, in_gear)
		if is_drifting and throttle > 0.2:
			target_rpm = clampf(target_rpm + 0.14, 0.0, 1.0)
		elif handbrake and throttle > 0.2:
			target_rpm = clampf(target_rpm + 0.18, 0.0, 1.0)
		if throttle < 0.05:
			target_rpm *= 0.85

	rpm_norm = lerpf(rpm_norm, clampf(target_rpm, 0.0, 1.0), 1.0 - exp(-9.0 * delta))


func _update_wheel_visuals(delta: float) -> void:
	if _wheel_rig.is_empty():
		return
	var space := get_world_3d().direct_space_state
	var rest := wheel_fl.wheel_rest_length
	var radius := wheel_fl.wheel_radius
	var max_travel := wheel_fl.suspension_travel
	var droop_extra := 0.08
	var up := global_transform.basis.y.normalized()
	var down := -up

	for entry in _wheel_rig:
		var wheel: VehicleWheel3D = entry["wheel"]
		var mount: Vector3 = entry["mount"]
		var visual: Node3D = entry["visual"]
		var spin: Node3D = entry["spin"]
		if visual == null:
			continue

		var from: Vector3 = global_transform * mount
		var to: Vector3 = from + down * (rest + radius + droop_extra)
		var query := PhysicsRayQueryParameters3D.create(from, to, 1)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)

		var susp_len := rest + droop_extra
		if not hit.is_empty():
			var normal: Vector3 = hit["normal"]
			if normal.dot(up) > 0.5:
				var point: Vector3 = hit["position"]
				var dist := from.distance_to(point)
				susp_len = clampf(dist - radius, rest - max_travel, rest + droop_extra)

		visual.position = Vector3(mount.x, mount.y - susp_len, mount.z)
		if bool(entry["steers"]):
			visual.rotation.y = steering

		if spin != null:
			var rpm := wheel.get_rpm()
			spin.rotate_x(rpm * TAU / 60.0 * delta)
