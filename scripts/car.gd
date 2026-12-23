extends VehicleBody3D
class_name SimCar
## Full driving core (Stages 1–6) + Extreme Desert Off-Road Physics + GTA Vehicle Systems.
## Powered by the Audi R8 3D model (r8.fbx).

signal respawned
signal drift_banked(points: int, combo: int, is_new_best: bool)
signal jump_landed(distance_m: float, is_new_best: bool)
signal damage_changed(health: float)
signal fuel_changed(fuel_pct: float)
signal vehicle_destroyed

const DAMAGE_SHADER := preload("res://shaders/car_damage.gdshader")
const GEAR_THRESHOLDS := [0.0, 0.16, 0.30, 0.46, 0.63, 0.82, 1.05]
const MANUAL_SPEED_CAPS := [0.22, 0.36, 0.52, 0.70, 0.86, 1.00]
const MANUAL_TORQUE_MULTS := [1.55, 1.32, 1.15, 1.00, 0.88, 0.78]
const R8_TARGET_LENGTH_M := 4.424

@export_group("Engine and brakes")
@export var max_engine_force := 3200.0
@export var reverse_force := 1800.0
@export var top_speed_kmh := 172.0
@export var power_taper_start := 0.72
@export var brake_force := 84.0
@export var handbrake_force := 150.0

@export_group("Steering")
@export var low_speed_steer_deg := 22.0
@export var high_speed_steer_deg := 6.5
@export var steer_speed_deg := 130.0
@export var high_speed_steer_factor := 0.65
@export var steer_return_factor := 1.55

@export_group("Drift")
@export var drift_rear_friction := 1.15
@export var drift_friction_drop_rate := 12.0
@export var drift_friction_recover_rate := 4.5
@export var drift_throttle_factor := 0.74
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
@export var drag_coefficient := 0.42
@export var downforce_coefficient := 0.45
@export var flip_reset_delay := 2.5
@export var fall_reset_y := -45.0

@onready var wheel_fl: VehicleWheel3D = $WheelFL
@onready var wheel_fr: VehicleWheel3D = $WheelFR
@onready var wheel_rl: VehicleWheel3D = $WheelRL
@onready var wheel_rr: VehicleWheel3D = $WheelRR
@onready var body_visual: Node3D = $BodyVisual
@onready var r8_model: Node3D = get_node_or_null("BodyVisual/R8Model")
@onready var smoke_rl: GPUParticles3D = get_node_or_null("SmokeRL")
@onready var smoke_rr: GPUParticles3D = get_node_or_null("SmokeRR")
@onready var car_audio: CarAudio = get_node_or_null("CarAudio")
@onready var crash_system: CrashSystem = get_node_or_null("CrashSystem")
@onready var headlight_spot_l: SpotLight3D = get_node_or_null("HeadlightSpotL")
@onready var headlight_spot_r: SpotLight3D = get_node_or_null("HeadlightSpotR")

# --- Live input written by main.gd ------------------------------------------
var touch_steer := 0.0
var touch_throttle := 0.0
var touch_brake := 0.0
var touch_handbrake := false
var showcase_mode := false
var is_destroyed := false
var desert_world: DesertWorld = null

# --- GTA Vehicle Function States --------------------------------------------
var engine_running := true
var awd_enabled := true          # 4WD ON by default for extreme desert off-roading
var diff_lock := false
var drift_assist := false
var gear_mode := "D"             # "P", "R", "N", "D", "M"
var manual_gear := 1             # 1..6 when gear_mode == "M"
var headlight_mode := 0          # 0=OFF, 1=LOW, 2=HIGH
var indicator_mode := 0          # 0=OFF, -1=LEFT, 1=RIGHT, 2=HAZARD
var indicator_blink_on := false
var horn_active := false
var fuel := 100.0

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
var current_surface := "sand"

var _steer_angle := 0.0
var _spawn_transform := Transform3D.IDENTITY
var _flip_timer := 0.0
var _wheel_rig: Array[Dictionary] = []

var _base_front_friction := 3.0
var _base_rear_friction := 3.3
var _rear_friction := 3.3
var _drift_active_time := 0.0
var _drift_grace_timer := 0.0

var _airborne := false
var _air_time := 0.0
var _takeoff_pos := Vector3.ZERO
var _best_jump_m := 0.0

var _blink_timer := 0.0
var _blinker_lights_l: Array[OmniLight3D] = []
var _blinker_lights_r: Array[OmniLight3D] = []

var _paint_shader_mat: ShaderMaterial
var _rim_mat: StandardMaterial3D
var _headlight_mat: StandardMaterial3D
var _taillight_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D
var _wreck_smoke: GPUParticles3D
var _current_paint := Color(0.86, 0.22, 0.16, 1.0)
var _is_night := false


func _ready() -> void:
	_spawn_transform = global_transform

	_apply_drivetrain()

	_paint_shader_mat = ShaderMaterial.new()
	_paint_shader_mat.shader = DAMAGE_SHADER
	_paint_shader_mat.set_shader_parameter("paint_color", _current_paint)

	_setup_r8_model()
	_init_dust_material()
	_init_blinker_lights()

	if crash_system != null:
		crash_system.set_body_material(_paint_shader_mat)
		crash_system.damage_changed.connect(_on_damage_changed)

	_wheel_rig = [
		_make_wheel_entry(wheel_fl, "VisualFL", true),
		_make_wheel_entry(wheel_fr, "VisualFR", true),
		_make_wheel_entry(wheel_rl, "VisualRL", false),
		_make_wheel_entry(wheel_rr, "VisualRR", false),
	]

	_base_front_friction = wheel_fl.wheel_friction_slip
	_base_rear_friction = wheel_rl.wheel_friction_slip
	_rear_friction = _base_rear_friction
	_set_smoke_emitting(smoke_rl, false)
	_set_smoke_emitting(smoke_rr, false)
	_update_lights()


func _apply_drivetrain() -> void:
	wheel_fl.use_as_steering = true
	wheel_fr.use_as_steering = true
	wheel_rl.use_as_steering = false
	wheel_rr.use_as_steering = false
	wheel_fl.use_as_traction = awd_enabled
	wheel_fr.use_as_traction = awd_enabled
	wheel_rl.use_as_traction = true
	wheel_rr.use_as_traction = true


func _init_blinker_lights() -> void:
	for side_x: float in [0.85, -0.85]:
		for end_z: float in [2.05, -2.05]:
			var ol := OmniLight3D.new()
			ol.position = Vector3(side_x, 0.72, end_z)
			ol.light_color = Color(1.0, 0.62, 0.08)
			ol.light_energy = 1.8
			ol.omni_range = 3.2
			ol.visible = false
			add_child(ol)
			if side_x > 0.0:
				_blinker_lights_l.append(ol)
			else:
				_blinker_lights_r.append(ol)


func _init_dust_material() -> void:
	if smoke_rl != null and smoke_rl.draw_pass_1 != null:
		var m := smoke_rl.draw_pass_1.surface_get_material(0)
		if m is StandardMaterial3D:
			_smoke_mat = (m as StandardMaterial3D).duplicate() as StandardMaterial3D
			smoke_rl.material_override = _smoke_mat
			if smoke_rr != null:
				smoke_rr.material_override = _smoke_mat

	# Thick dark wreck fire/smoke plume shown when car is destroyed by bombs
	_wreck_smoke = GPUParticles3D.new()
	_wreck_smoke.name = "WreckSmoke"
	_wreck_smoke.position = Vector3(0.0, 0.85, 1.1)
	_wreck_smoke.emitting = false
	_wreck_smoke.amount = 24
	_wreck_smoke.lifetime = 1.6
	_wreck_smoke.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 28.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 5.5
	pm.gravity = Vector3(0, 1.2, 0)
	_wreck_smoke.process_material = pm
	var qmat := StandardMaterial3D.new()
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.albedo_color = Color(0.12, 0.11, 0.11, 0.78)
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var qm := QuadMesh.new()
	qm.size = Vector2(2.2, 2.2)
	qm.material = qmat
	_wreck_smoke.draw_pass_1 = qm
	add_child(_wreck_smoke)


func _setup_r8_model() -> void:
	if r8_model == null:
		return

	var total_aabb := _get_aabb_in_root(r8_model, r8_model)
	if total_aabb.size.z <= 0.0001:
		return

	var s := R8_TARGET_LENGTH_M / total_aabb.size.z
	var raw_center := total_aabb.get_center()
	var center_offset := Vector3(raw_center.x, total_aabb.position.y, raw_center.z)

	_paint_shader_mat.set_shader_parameter("mesh_center", raw_center)

	r8_model.scale = Vector3(s, s, s)
	r8_model.position = -center_offset * s

	var wheel_specs := [
		{"group": "Group2", "caliper": "Group4", "wheel": wheel_fl, "visual": "VisualFL", "smoke": smoke_rl},
		{"group": "Group169", "caliper": "Group171", "wheel": wheel_fr, "visual": "VisualFR", "smoke": null},
		{"group": "Group11", "caliper": "Group13", "wheel": wheel_rl, "visual": "VisualRL", "smoke": null},
		{"group": "Group178", "caliper": "Group180", "wheel": wheel_rr, "visual": "VisualRR", "smoke": smoke_rr},
	]

	for spec in wheel_specs:
		var wg := r8_model.find_child(String(spec["group"]), true, false) as Node3D
		var visual := get_node_or_null("WheelVisuals/" + String(spec["visual"])) as Node3D
		var phys_wheel: VehicleWheel3D = spec["wheel"]
		if wg == null or visual == null or phys_wheel == null:
			continue

		var spin := visual.get_node_or_null("Spin") as Node3D
		var tyre_mesh := _find_mesh_by_material(wg, "tyre")
		var tyre_aabb := _get_aabb_in_root(tyre_mesh if tyre_mesh != null else wg, r8_model)
		var wheel_center_raw := tyre_aabb.get_center()
		var wheel_radius_m := clampf(tyre_aabb.size.y * 0.5 * s, 0.25, 0.45)
		var mount_m := (wheel_center_raw - center_offset) * s

		# Off-road desert clearance: prevent front tires from clipping up into R8 fenders
		phys_wheel.wheel_radius = wheel_radius_m
		phys_wheel.wheel_rest_length = 0.25
		phys_wheel.suspension_travel = 0.16
		var side_pad := 0.025 if mount_m.x > 0.0 else -0.025
		phys_wheel.position = Vector3(mount_m.x + side_pad, mount_m.y + phys_wheel.wheel_rest_length, mount_m.z)
		visual.position = Vector3(mount_m.x + side_pad, mount_m.y, mount_m.z)

		var smoke_node: GPUParticles3D = spec["smoke"]
		if smoke_node != null:
			smoke_node.position = Vector3(mount_m.x, 0.06, mount_m.z)

		var cal := wg.find_child(String(spec["caliper"]), true, false) as Node3D
		if cal != null:
			var cal_rel := _get_relative_transform(cal, r8_model)
			var cal_pivot := Node3D.new()
			cal_pivot.name = "CaliperPivot"
			cal_pivot.scale = Vector3(s, s, s)
			cal_pivot.position = -wheel_center_raw * s
			visual.add_child(cal_pivot)
			cal.get_parent().remove_child(cal)
			cal_pivot.add_child(cal)
			cal.transform = cal_rel

		if spin != null:
			var wg_rel := _get_relative_transform(wg, r8_model)
			var spin_pivot := Node3D.new()
			spin_pivot.name = "WheelMeshPivot"
			spin_pivot.scale = Vector3(s, s, s)
			spin_pivot.position = -wheel_center_raw * s
			spin.add_child(spin_pivot)
			wg.get_parent().remove_child(wg)
			spin_pivot.add_child(wg)
			wg.transform = wg_rel

	_setup_r8_materials()


func _setup_r8_materials() -> void:
	_rim_mat = StandardMaterial3D.new()
	_rim_mat.albedo_color = Color(0.82, 0.84, 0.88)
	_rim_mat.metallic = 0.72
	_rim_mat.roughness = 0.24

	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.albedo_color = Color(1.0, 0.97, 0.88)
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color(1.0, 0.95, 0.82)
	_headlight_mat.emission_energy_multiplier = 1.4

	_taillight_mat = StandardMaterial3D.new()
	_taillight_mat.albedo_color = Color(0.88, 0.08, 0.06)
	_taillight_mat.emission_enabled = true
	_taillight_mat.emission = Color(1.0, 0.08, 0.05)
	_taillight_mat.emission_energy_multiplier = 1.5

	var tyre_mat := StandardMaterial3D.new()
	tyre_mat.albedo_color = Color(0.05, 0.05, 0.06)
	tyre_mat.roughness = 0.88

	var glass_win_mat := StandardMaterial3D.new()
	glass_win_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_win_mat.albedo_color = Color(0.05, 0.08, 0.13, 0.76)
	glass_win_mat.metallic = 0.35
	glass_win_mat.roughness = 0.08

	var glass_lamp_mat := StandardMaterial3D.new()
	glass_lamp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_lamp_mat.albedo_color = Color(0.86, 0.92, 0.98, 0.30)
	glass_lamp_mat.roughness = 0.08

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.86, 0.88, 0.90)
	chrome_mat.metallic = 0.88
	chrome_mat.roughness = 0.16

	var gloss_black_mat := StandardMaterial3D.new()
	gloss_black_mat.albedo_color = Color(0.07, 0.07, 0.09)
	gloss_black_mat.metallic = 0.18
	gloss_black_mat.roughness = 0.18

	var roots: Array[Node] = []
	if body_visual != null:
		roots.append(body_visual)
	var wv := get_node_or_null("WheelVisuals")
	if wv != null:
		roots.append(wv)

	for root in roots:
		var stack: Array[Node] = [root]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				if mi.mesh != null:
					for idx in range(mi.mesh.get_surface_count()):
						var mat := mi.get_active_material(idx)
						var mname := mat.resource_name.to_lower() if mat != null else ""
						if mname == "":
							mname = mi.mesh.surface_get_name(idx).to_lower()
						if mname.contains("body_color"):
							mi.set_surface_override_material(idx, _paint_shader_mat)
						elif mname.contains("rims_1"):
							mi.set_surface_override_material(idx, _rim_mat)
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						elif mname.contains("tyre"):
							mi.set_surface_override_material(idx, tyre_mat)
						elif mname.contains("glass_window"):
							mi.set_surface_override_material(idx, glass_win_mat)
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						elif mname.contains("glass_lamp") or mname.contains("glass_projector"):
							mi.set_surface_override_material(idx, glass_lamp_mat)
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						elif mname == "light":
							mi.set_surface_override_material(idx, _headlight_mat)
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						elif mname.contains("tail_light"):
							mi.set_surface_override_material(idx, _taillight_mat)
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						elif mname.contains("chrome"):
							mi.set_surface_override_material(idx, chrome_mat)
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						elif mname.contains("black_gloss"):
							mi.set_surface_override_material(idx, gloss_black_mat)
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						elif mname.contains("interior") or mname.contains("metal_") or mname.contains("trim") or mname.contains("grille"):
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for ch in cur.get_children():
				stack.append(ch)


func _find_mesh_by_material(node: Node, mat_substr: String) -> MeshInstance3D:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				for idx in range(mi.mesh.get_surface_count()):
					var mat := mi.get_active_material(idx)
					var mname := mat.resource_name.to_lower() if mat != null else ""
					if mname == "":
						mname = mi.mesh.surface_get_name(idx).to_lower()
					if mname.contains(mat_substr):
						return mi
		for ch in cur.get_children():
			stack.append(ch)
	return null


func _get_relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform


func _get_aabb_in_root(node: Node3D, root: Node3D) -> AABB:
	var result := AABB()
	var has_box := false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var rel := _get_relative_transform(mi, root)
				var box := rel * mi.mesh.get_aabb()
				if not has_box:
					result = box
					has_box = true
				else:
					result = result.merge(box)
		for ch in cur.get_children():
			stack.append(ch)
	return result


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
# Vehicle Config & GTA Controls API
# ----------------------------------------------------------------------------

func apply_vehicle_config(cfg: Dictionary) -> void:
	var data := cfg.get("data") as VehicleData
	if data == null:
		return

	var paint: Color = cfg.get("paint", data.default_color)
	var wheel_style: int = int(cfg.get("wheel_style", 0))
	var eng_lvl: int = int(cfg.get("engine_lvl", 0))
	var tire_lvl: int = int(cfg.get("tires_lvl", 0))
	var susp_lvl: int = int(cfg.get("suspension_lvl", 0))

	mass = data.mass
	center_of_mass = Vector3(0.0, maxf(0.24, data.center_of_mass_y - susp_lvl * 0.025), 0.0)
	max_engine_force = data.max_engine_force * (1.0 + eng_lvl * 0.14)
	reverse_force = data.reverse_force * (1.0 + eng_lvl * 0.10)
	top_speed_kmh = data.top_speed_kmh * (1.0 + eng_lvl * 0.07)
	brake_force = data.brake_force * (1.0 + tire_lvl * 0.10)
	handbrake_force = data.handbrake_force
	drift_rear_friction = maxf(0.65, data.drift_rear_friction - tire_lvl * 0.04)
	vehicle_drift_bonus = data.drift_score_bonus

	_base_front_friction = data.front_friction * (1.0 + tire_lvl * 0.09)
	_base_rear_friction = data.rear_friction * (1.0 + tire_lvl * 0.09)
	wheel_fl.wheel_friction_slip = _base_front_friction
	wheel_fr.wheel_friction_slip = _base_front_friction
	wheel_rl.wheel_friction_slip = _base_rear_friction
	wheel_rr.wheel_friction_slip = _base_rear_friction
	_rear_friction = _base_rear_friction

	var stiff := data.suspension_stiffness * (1.0 + susp_lvl * 0.12)
	var roll := maxf(0.03, data.roll_influence - susp_lvl * 0.012)
	for w: VehicleWheel3D in [wheel_fl, wheel_fr, wheel_rl, wheel_rr]:
		w.suspension_stiffness = stiff
		w.wheel_roll_influence = roll

	set_paint_color(paint)
	set_wheel_style(wheel_style)


func set_paint_color(color: Color) -> void:
	_current_paint = color
	if _paint_shader_mat != null:
		_paint_shader_mat.set_shader_parameter("paint_color", color)


func set_wheel_style(style_idx: int) -> void:
	if _rim_mat == null:
		return
	match style_idx:
		1:
			_rim_mat.albedo_color = Color(0.95, 0.74, 0.22)
			_rim_mat.metallic = 0.80
		2:
			_rim_mat.albedo_color = Color(0.14, 0.15, 0.18)
			_rim_mat.metallic = 0.72
		_:
			_rim_mat.albedo_color = Color(0.82, 0.84, 0.88)
			_rim_mat.metallic = 0.72


func set_showcase_mode(enabled: bool) -> void:
	showcase_mode = enabled
	freeze = enabled
	if car_audio != null:
		car_audio.set_muted(enabled)
	if smoke_rl != null:
		smoke_rl.emitting = false
	if smoke_rr != null:
		smoke_rr.emitting = false


func set_awd(enabled: bool) -> void:
	awd_enabled = enabled
	_apply_drivetrain()


func set_diff_lock(enabled: bool) -> void:
	diff_lock = enabled


func set_drift_assist(enabled: bool) -> void:
	drift_assist = enabled


func set_engine_running(running: bool) -> void:
	if fuel <= 0.1:
		engine_running = false
	else:
		engine_running = running


func set_gear_mode(mode: String) -> void:
	gear_mode = mode


func shift_manual(delta_gear: int) -> void:
	gear_mode = "M"
	manual_gear = clampi(manual_gear + delta_gear, 1, 6)


func toggle_headlights() -> void:
	headlight_mode = 1 if headlight_mode == 0 else 0
	_update_lights()


func toggle_high_beam() -> void:
	headlight_mode = 0 if headlight_mode == 2 else 2
	_update_lights()


func set_indicator_mode(mode: int) -> void:
	indicator_mode = 0 if indicator_mode == mode else mode
	_blink_timer = 0.0
	indicator_blink_on = indicator_mode != 0
	_sync_blinker_lights()
	if indicator_mode != 0 and car_audio != null:
		car_audio.play_blinker_click()


func set_horn(active: bool) -> void:
	horn_active = active
	if car_audio != null:
		car_audio.set_horn_active(active)


func set_night_lights(is_night: bool) -> void:
	_is_night = is_night
	_update_lights()


func _update_lights() -> void:
	var mode := headlight_mode
	if mode == 0 and (_is_night or current_surface == "cave"):
		mode = 1
	var on := mode > 0
	var high := mode == 2
	for spot: SpotLight3D in [headlight_spot_l, headlight_spot_r]:
		if spot != null:
			spot.visible = on
			spot.light_energy = 5.2 if high else 2.8
			spot.spot_range = 78.0 if high else 40.0
			spot.spot_angle = 40.0 if high else 33.0
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = 4.5 if high else (2.8 if on else 0.9)


func _sync_blinker_lights() -> void:
	var show_l := indicator_blink_on and (indicator_mode == -1 or indicator_mode == 2)
	var show_r := indicator_blink_on and (indicator_mode == 1 or indicator_mode == 2)
	for l in _blinker_lights_l:
		l.visible = show_l
	for r in _blinker_lights_r:
		r.visible = show_r


func repair_only() -> void:
	is_destroyed = false
	fuel = 100.0
	fuel_changed.emit(fuel)
	if _wreck_smoke != null:
		_wreck_smoke.emitting = false
	if crash_system != null:
		crash_system.repair()


func apply_blast_damage(dmg: float, blast_center: Vector3, impulse: Vector3) -> void:
	apply_central_impulse(impulse)
	if is_destroyed:
		return
	if crash_system != null and dmg > 0.5:
		var hit_dir := (blast_center - global_position).normalized()
		if hit_dir.length_squared() < 0.01:
			hit_dir = Vector3.UP
		crash_system.apply_external_damage(dmg, global_position + Vector3(0.0, 0.7, 0.0), hit_dir)
		if crash_system.health <= 0.0:
			destroy_vehicle()


func destroy_vehicle() -> void:
	if is_destroyed:
		return
	is_destroyed = true
	engine_running = false
	engine_force = 0.0
	set_horn(false)
	for entry in _wheel_rig:
		var w: VehicleWheel3D = entry["wheel"]
		w.brake = handbrake_force
	if _wreck_smoke != null:
		_wreck_smoke.emitting = true
	vehicle_destroyed.emit()


func recover_nearest_road() -> void:
	if desert_world != null:
		reset_to(desert_world.get_nearest_road_transform(global_position))
	else:
		reset_to(Transform3D(global_transform.basis, global_position))
	respawned.emit()


# ----------------------------------------------------------------------------
# Public Telemetry & Reset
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
	global_transform = Transform3D(yaw_basis, xform.origin + Vector3(0.0, 0.45, 0.0))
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
	repair_only()


func respawn() -> void:
	reset_to(_spawn_transform)
	respawned.emit()


func _on_damage_changed(new_health: float) -> void:
	health = new_health
	damage_changed.emit(new_health)
	if health <= 0.0 and not is_destroyed:
		destroy_vehicle()


# ----------------------------------------------------------------------------
# Driving loop + Terrain Physics
# ----------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if showcase_mode:
		return
	if is_destroyed:
		engine_force = 0.0
		for w: VehicleWheel3D in [wheel_fl, wheel_fr, wheel_rl, wheel_rr]:
			w.brake = handbrake_force
		if car_audio != null:
			car_audio.update_audio(delta, 0.0, 0.0, 0.0, 0.0, false)
		return

	# Indicator blinking timer
	if indicator_mode != 0:
		_blink_timer += delta
		if _blink_timer >= 0.42:
			_blink_timer = 0.0
			indicator_blink_on = not indicator_blink_on
			_sync_blinker_lights()
			if indicator_blink_on and car_audio != null:
				car_audio.play_blinker_click()

	var kb_steer := Input.get_axis("steer_right", "steer_left")
	var tilt_steer := 0.0
	if SaveManager.control_mode == 2:
		var accel := Input.get_accelerometer()
		tilt_steer = clampf(-accel.y / 4.2 * SaveManager.steer_sensitivity, -1.0, 1.0)
		if absf(tilt_steer) < 0.07:
			tilt_steer = 0.0
	var steer_in := clampf(kb_steer + touch_steer + tilt_steer, -1.0, 1.0)
	var throttle := clampf(Input.get_action_strength("accelerate") + touch_throttle, 0.0, 1.0)
	var brake_in := clampf(Input.get_action_strength("brake_reverse") + touch_brake, 0.0, 1.0)
	var handbrake := Input.is_action_pressed("handbrake") or touch_handbrake

	var top_mps := top_speed_kmh / 3.6
	var fwd_speed := get_forward_speed()
	var speed := linear_velocity.length()
	var speed_kmh := speed * 3.6

	# Terrain physics query
	var grip_mult := 1.0
	var surface_drag := 0.0
	var low_grav := false
	if desert_world != null:
		var sinfo := desert_world.get_surface_info(global_position)
		var prev_surf := current_surface
		current_surface = String(sinfo["surface"])
		grip_mult = float(sinfo["grip"])
		surface_drag = float(sinfo["drag"])
		low_grav = bool(sinfo["low_grav"])
		if (prev_surf == "cave") != (current_surface == "cave"):
			_update_lights()

	if diff_lock:
		grip_mult *= 1.18

	# Steering (slightly wider lock under diff lock)
	var speed_t := clampf(speed / top_mps, 0.0, 1.0)
	var max_steer := deg_to_rad(lerpf(low_speed_steer_deg, high_speed_steer_deg, sqrt(speed_t)))
	if diff_lock:
		max_steer *= 0.85
	var target_angle := steer_in * max_steer
	var steer_rate := deg_to_rad(steer_speed_deg) * lerpf(1.0, high_speed_steer_factor, speed_t)
	if absf(steer_in) < 0.01:
		steer_rate *= steer_return_factor
	_steer_angle = move_toward(_steer_angle, target_angle, steer_rate * delta)
	steering = _steer_angle

	# Grip + drift mode
	wheel_fl.wheel_friction_slip = _base_front_friction * grip_mult
	wheel_fr.wheel_friction_slip = _base_front_friction * grip_mult
	var drift_grip := drift_rear_friction if (handbrake or drift_assist) else _base_rear_friction
	var target_rear_friction := drift_grip * grip_mult
	var friction_rate := drift_friction_drop_rate if (handbrake or drift_assist) else drift_friction_recover_rate
	_rear_friction = lerpf(_rear_friction, target_rear_friction, 1.0 - exp(-friction_rate * delta))
	wheel_rl.wheel_friction_slip = _rear_friction
	wheel_rr.wheel_friction_slip = _rear_friction

	# Fuel consumption
	if engine_running and fuel > 0.0:
		var burn := (0.012 + 0.14 * throttle) * delta
		fuel = maxf(0.0, fuel - burn)
		fuel_changed.emit(fuel)
		if fuel <= 0.01:
			engine_running = false

	# Engine, gear mode (P/R/N/D/M), brake, handbrake
	var drive := 0.0
	var foot_brake := brake_force * brake_in
	var active_power := max_engine_force * (1.24 if diff_lock else 1.0)
	if awd_enabled:
		# Split force slightly across 4 driven wheels so total acceleration stays balanced
		active_power *= 0.62

	if engine_running:
		match gear_mode:
			"P":
				drive = 0.0
				foot_brake = maxf(foot_brake, handbrake_force)
			"N":
				drive = 0.0
			"R":
				if throttle > 0.001:
					var rev_ratio := clampf(-fwd_speed / (top_mps * 0.42), 0.0, 1.0)
					drive = -reverse_force * (1.0 - smoothstep(0.75, 1.0, rev_ratio)) * throttle
			"M":
				if throttle > 0.001:
					var g_idx := clampi(manual_gear - 1, 0, 5)
					var g_cap: float = top_mps * float(MANUAL_SPEED_CAPS[g_idx])
					var g_mult: float = float(MANUAL_TORQUE_MULTS[g_idx])
					var ratio := clampf(fwd_speed / maxf(g_cap, 1.0), 0.0, 1.0)
					drive = active_power * g_mult * (1.0 - smoothstep(0.72, 1.0, ratio)) * throttle
			_: # "D" automatic
				if throttle > 0.001:
					if fwd_speed < -1.0:
						foot_brake = maxf(foot_brake, brake_force * throttle)
					else:
						var ratio := clampf(fwd_speed / top_mps, 0.0, 1.0)
						drive = active_power * (1.0 - smoothstep(power_taper_start, 1.0, ratio)) * throttle
				if brake_in > 0.001 and fwd_speed <= 1.0:
					foot_brake = 0.0
					var rev_ratio := clampf(-fwd_speed / (top_mps * 0.4), 0.0, 1.0)
					drive = -reverse_force * (1.0 - smoothstep(0.75, 1.0, rev_ratio)) * brake_in

	var rear_brake := foot_brake
	if handbrake:
		if throttle > 0.1 and fwd_speed > 3.0 and gear_mode in ["D", "M"]:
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

	if _taillight_mat != null:
		var braking_now := foot_brake > 1.0 or handbrake or gear_mode == "P"
		_taillight_mat.emission_energy_multiplier = 3.6 if braking_now else (2.2 if _is_night else 1.2)

	# Aero + sand rolling resistance + sandstorm wind + lunar low-grav hangtime
	var planar := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var planar_speed := planar.length()
	if planar_speed > 0.05:
		apply_central_force(-planar * (drag_coefficient * planar_speed))
		if surface_drag > 0.0 and (wheel_rl.is_in_contact() or wheel_rr.is_in_contact()):
			apply_central_force(-planar.normalized() * (surface_drag * mass * 0.65))
	var downforce := downforce_coefficient * planar_speed * planar_speed
	if downforce > 0.0:
		apply_central_force(-global_transform.basis.y.normalized() * downforce)
	if desert_world != null and desert_world.storm_intensity > 0.1:
		apply_central_force(desert_world.wind_vector * (mass * 0.06))
	if low_grav and _airborne:
		apply_central_force(Vector3.UP * (mass * 2.8))

	_update_drift_state(delta, fwd_speed, speed_kmh, handbrake, planar)
	if is_drifting and absf(angular_velocity.y) > drift_max_yaw_rate:
		angular_velocity.y = lerpf(
			angular_velocity.y,
			signf(angular_velocity.y) * drift_max_yaw_rate,
			1.0 - exp(-6.0 * delta)
		)
	_update_jump_tracking(delta)
	_update_dust_and_tracks(handbrake, speed_kmh)
	_update_transmission(delta, fwd_speed, speed_kmh, throttle, handbrake)
	if car_audio != null:
		car_audio.update_audio(delta, rpm_norm, throttle, speed_t, skid_intensity, engine_running)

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


func _update_dust_and_tracks(handbrake: bool, speed_kmh: float) -> void:
	if _smoke_mat != null:
		match current_surface:
			"sand", "road":
				_smoke_mat.albedo_color = Color(0.88, 0.68, 0.42, 0.72)
			"moon":
				_smoke_mat.albedo_color = Color(0.70, 0.73, 0.78, 0.72)
			_:
				_smoke_mat.albedo_color = Color(0.92, 0.92, 0.94, 0.68)

	var kicking_dust := (
		is_drifting
		or (handbrake and speed_kmh >= 12.0)
		or ((current_surface == "sand" or current_surface == "moon") and speed_kmh >= 24.0)
	)
	_update_single_smoke(smoke_rl, wheel_rl, kicking_dust)
	_update_single_smoke(smoke_rr, wheel_rr, kicking_dust)

	if desert_world != null and speed_kmh > 4.0:
		var fwd := global_transform.basis.z
		if wheel_rl.is_in_contact():
			desert_world.stamp_tire_track(0, wheel_rl.get_contact_point(), wheel_rl.get_contact_normal(), fwd, current_surface)
		if wheel_rr.is_in_contact():
			desert_world.stamp_tire_track(1, wheel_rr.get_contact_point(), wheel_rr.get_contact_normal(), fwd, current_surface)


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
	var target_rpm := 0.0
	if not engine_running:
		current_gear = gear_mode if gear_mode in ["P", "N", "R"] else "D"
		rpm_norm = lerpf(rpm_norm, 0.0, 1.0 - exp(-6.0 * delta))
		return

	if gear_mode == "P":
		current_gear = "P"
		target_rpm = throttle * 0.75
	elif gear_mode == "N":
		current_gear = "N"
		target_rpm = throttle * 0.85
	elif gear_mode == "R" or fwd_speed < -0.8:
		current_gear = "R"
		var rev_top := top_speed_kmh * 0.4
		target_rpm = clampf(maxf(speed_kmh / maxf(rev_top, 1.0), throttle * 0.35), 0.12, 0.96)
	elif gear_mode == "M":
		current_gear = "M%d" % manual_gear
		var cap: float = top_speed_kmh * float(MANUAL_SPEED_CAPS[clampi(manual_gear - 1, 0, 5)])
		target_rpm = clampf(maxf(speed_kmh / maxf(cap, 1.0), throttle * 0.28), 0.14, 0.98)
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
	var droop_extra := 0.06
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
				# Clamp compression so tire never clips upward into the R8 fenders/hood!
				susp_len = clampf(dist - radius, rest - minf(max_travel, 0.11), rest + droop_extra)

		visual.position = Vector3(mount.x, mount.y - susp_len, mount.z)
		if bool(entry["steers"]):
			visual.rotation.y = steering

		if spin != null:
			var rpm := wheel.get_rpm()
			spin.rotate_x(rpm * TAU / 60.0 * delta)
