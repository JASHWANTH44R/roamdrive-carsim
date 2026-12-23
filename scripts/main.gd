extends Node3D
## Stages 1–6 Open-World main scene controller.
## Wires HUD touch controls, CameraRig, DayNightCycle, WorldBuilder,
## SaveManager (selected vehicle/customization/upgrades/coins/settings),
## and Pause/Garage/Menu transitions.

@onready var car: SimCar = $Car
@onready var camera_rig: CameraRig = $CameraRig
@onready var hud: DriveHud = $HUD
@onready var sun: DirectionalLight3D = $Sun
@onready var day_night: DayNightCycle = $DayNightCycle
@onready var world_builder: WorldBuilder = $WorldBuilder

var _spawn_transform := Transform3D.IDENTITY
var _minimap_timer := 0.0


func _ready() -> void:
	_spawn_transform = car.global_transform

	# Apply selected vehicle, paint, wheels, body kit, and physics upgrades.
	var cfg := SaveManager.get_vehicle_config(SaveManager.selected_vehicle_id)
	car.apply_vehicle_config(cfg)

	# Build open world, drift zone, crash arena, and AI traffic loop.
	world_builder.build_world()

	# Wire signals.
	hud.camera_switch_pressed.connect(_on_camera_switch_pressed)
	hud.reset_pressed.connect(_on_reset_pressed)
	hud.garage_requested.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/garage.tscn"))
	hud.main_menu_requested.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))

	car.respawned.connect(camera_rig.snap)
	car.drift_banked.connect(_on_drift_banked)
	car.jump_landed.connect(_on_jump_landed)
	car.damage_changed.connect(hud.set_health)

	camera_rig.mode_changed.connect(hud.set_camera_mode)
	day_night.night_mode_changed.connect(_on_night_mode_changed)
	SaveManager.coins_changed.connect(hud.set_coins)
	SaveManager.settings_changed.connect(_apply_quality_settings)

	hud.set_camera_mode(camera_rig.get_mode_name())
	hud.set_coins(SaveManager.coins)
	hud.set_health(car.health)
	_apply_quality_settings()
	_build_runway_marks()


func _exit_tree() -> void:
	if SaveManager.coins_changed.is_connected(hud.set_coins):
		SaveManager.coins_changed.disconnect(hud.set_coins)
	if SaveManager.settings_changed.is_connected(_apply_quality_settings):
		SaveManager.settings_changed.disconnect(_apply_quality_settings)


func _physics_process(_delta: float) -> void:
	var steer := 0.0
	if hud.steer_left_down:
		steer += 1.0
	if hud.steer_right_down:
		steer -= 1.0
	car.set_touch_input(
		steer,
		1.0 if hud.gas_down else 0.0,
		1.0 if hud.brake_down else 0.0,
		hud.handbrake_down
	)

	if Input.is_action_just_pressed("camera_switch"):
		camera_rig.cycle_mode()
	if Input.is_action_just_pressed("reset_car"):
		_reset_car()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		hud.set_paused(not hud.is_paused())


func _process(delta: float) -> void:
	hud.set_telemetry(car.get_speed_kmh(), car.get_gear_label(), car.get_rpm_normalized())
	hud.set_drift_status(
		car.total_drift_score,
		car.current_drift_points,
		car.drift_combo,
		car.drift_grace_ratio,
		car.is_drifting,
		car.in_drift_zone
	)

	# Update 2D minimap at ~20 Hz to save mobile CPU.
	_minimap_timer += delta
	if _minimap_timer >= 0.05:
		_minimap_timer = 0.0
		hud.update_minimap(car.global_position, car.global_transform.basis.z, world_builder.get_traffic_positions())


func _on_drift_banked(points: int, combo: int, is_new_best: bool) -> void:
	var earned := maxi(5, int(points / 15.0))
	SaveManager.add_coins(earned)
	SaveManager.record_drift_score(points)
	hud.show_drift_banked(points, combo, is_new_best, earned)


func _on_jump_landed(distance_m: float, is_new_best: bool) -> void:
	var earned := maxi(10, int(round(distance_m * 1.5)))
	SaveManager.add_coins(earned)
	SaveManager.record_jump_distance(distance_m)
	hud.show_jump_toast(distance_m, earned, is_new_best)


func _on_night_mode_changed(is_night: bool) -> void:
	world_builder.set_night_mode(is_night)
	car.set_night_lights(is_night)


func _apply_quality_settings() -> void:
	var q := SaveManager.graphics_quality
	if sun != null:
		match q:
			0: # Low: no dynamic shadows for oldest Android devices
				sun.shadow_enabled = false
			1: # Medium: single-split fast shadows
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun.directional_shadow_max_distance = 75.0
			2: # High: crisp 2-split shadows
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 135.0
	if car.smoke_rl != null and car.smoke_rr != null:
		var amt := 14 if q == 0 else (24 if q == 1 else 32)
		car.smoke_rl.amount = amt
		car.smoke_rr.amount = amt


func _on_camera_switch_pressed() -> void:
	camera_rig.cycle_mode()


func _on_reset_pressed() -> void:
	_reset_car()


func _reset_car() -> void:
	car.reset_to(_spawn_transform)
	camera_rig.snap()


func _build_runway_marks() -> void:
	var marks := Node3D.new()
	marks.name = "RunwayMarks"
	add_child(marks)

	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.93, 0.93, 0.88)
	paint.roughness = 0.9

	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.3, 0.02, 3.8)
	dash_mesh.material = paint

	var z := -10.0
	while z > -146.0:
		var dash := MeshInstance3D.new()
		dash.mesh = dash_mesh
		dash.position = Vector3(0.0, 0.05, z)
		dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marks.add_child(dash)
		z -= 12.0

	var edge_mesh := BoxMesh.new()
	edge_mesh.size = Vector3(0.22, 0.02, 148.0)
	edge_mesh.material = paint
	for side in [-1.0, 1.0]:
		var edge := MeshInstance3D.new()
		edge.mesh = edge_mesh
		edge.position = Vector3(side * 6.5, 0.05, -74.0)
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marks.add_child(edge)
