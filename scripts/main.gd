extends Node3D
## EXTREME DESERT ADVENTURE — Open World + GTA-Style Vehicle HUD Controller.

@onready var car: SimCar = $Car
@onready var camera_rig: CameraRig = $CameraRig
@onready var hud: DriveHud = $HUD
@onready var sun: DirectionalLight3D = $Sun
@onready var day_night: DayNightCycle = $DayNightCycle
@onready var desert_world: DesertWorld = $DesertWorld
@onready var aircraft_mgr: AircraftManager = $AircraftManager

var _spawn_transform := Transform3D.IDENTITY
var _minimap_timer := 0.0


func _ready() -> void:
	# 1. Build continuous 7-zone desert world first so spawn terrain height is known.
	desert_world.build_world()
	_spawn_transform = desert_world.get_spawn_transform()
	car.desert_world = desert_world
	car.reset_to(_spawn_transform)
	car._spawn_transform = _spawn_transform
	camera_rig.snap()

	# 2. Apply selected vehicle (or temporary test-drive vehicle from Garage).
	var drive_id := SaveManager.test_drive_vehicle_id if SaveManager.test_drive_vehicle_id != "" else SaveManager.selected_vehicle_id
	SaveManager.test_drive_vehicle_id = ""
	var cfg := SaveManager.get_vehicle_config(drive_id)
	car.apply_vehicle_config(cfg)

	# 2.5 Wire Dynamic Aircraft Attack & Escape Director
	aircraft_mgr.desert_world = desert_world
	aircraft_mgr.car = car
	aircraft_mgr.camera_rig = camera_rig
	aircraft_mgr.encounter_started.connect(func(lvl: int) -> void:
		hud.show_race_toast("AIRCRAFT PURSUIT LVL %d!" % lvl, Color(1.0, 0.32, 0.24, 1.0))
	)
	aircraft_mgr.encounter_escaped.connect(func(lvl: int, coins_won: int) -> void:
		hud.show_race_toast("ESCAPED LVL %d! (+%dc)" % [lvl, coins_won], Color(0.32, 0.98, 0.58, 1.0))
	)

	# 3. Wire GTA-style HUD controls -> SimCar.
	hud.camera_switch_pressed.connect(_on_camera_switch_pressed)
	hud.reset_pressed.connect(_on_reset_pressed)
	hud.repair_pressed.connect(_on_repair_pressed)
	hud.awd_toggled.connect(func(_v: bool) -> void:
		car.set_awd(not car.awd_enabled)
		hud.show_race_toast("4WD ON" if car.awd_enabled else "2WD (RWD)")
	)
	hud.diff_lock_toggled.connect(func(_v: bool) -> void:
		car.set_diff_lock(not car.diff_lock)
		hud.show_race_toast("DIFF LOCK ON" if car.diff_lock else "DIFF LOCK OFF")
	)
	hud.drift_assist_toggled.connect(func(_v: bool) -> void:
		car.set_drift_assist(not car.drift_assist)
		hud.show_race_toast("DRIFT MODE ON" if car.drift_assist else "DRIFT MODE OFF")
	)
	hud.headlights_pressed.connect(car.toggle_headlights)
	hud.high_beam_pressed.connect(car.toggle_high_beam)
	hud.indicator_pressed.connect(car.set_indicator_mode)
	hud.engine_toggle_pressed.connect(func() -> void:
		car.set_engine_running(not car.engine_running)
		hud.show_race_toast("ENGINE STARTED" if car.engine_running else "ENGINE STOPPED")
	)
	hud.horn_changed.connect(car.set_horn)
	hud.gear_mode_selected.connect(car.set_gear_mode)
	hud.manual_shift_pressed.connect(car.shift_manual)
	hud.mission_completed.connect(func(_title: String, coins_reward: int) -> void:
		SaveManager.add_coins(coins_reward)
	)

	hud.garage_requested.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/garage.tscn"))
	hud.main_menu_requested.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	hud.restart_from_start_pressed.connect(_restart_from_start)

	car.respawned.connect(camera_rig.snap)
	car.drift_banked.connect(_on_drift_banked)
	car.jump_landed.connect(_on_jump_landed)
	car.damage_changed.connect(hud.set_health)
	car.fuel_changed.connect(hud.set_fuel)
	car.vehicle_destroyed.connect(_on_vehicle_destroyed)

	desert_world.zone_changed.connect(hud.set_zone_name)
	desert_world.storm_state_changed.connect(func(active: bool, _int: float) -> void:
		hud.set_storm_active(active)
	)
	desert_world.race_started.connect(func() -> void:
		hud.show_race_toast("RALLY STARTED! HIT CHECKPOINTS")
	)
	desert_world.race_checkpoint_hit.connect(func(cur: int, tot: int) -> void:
		hud.show_race_toast("CHECKPOINT %d / %d" % [cur, tot])
	)
	desert_world.race_finished.connect(_on_race_finished)

	camera_rig.mode_changed.connect(hud.set_camera_mode)
	day_night.night_mode_changed.connect(_on_night_mode_changed)
	SaveManager.coins_changed.connect(hud.set_coins)
	SaveManager.settings_changed.connect(_apply_quality_settings)

	hud.set_camera_mode(camera_rig.get_mode_name())
	hud.set_coins(SaveManager.coins)
	hud.set_health(car.health)
	hud.set_fuel(car.fuel)
	hud.set_zone_name(desert_world.current_zone)
	hud.sync_vehicle_states(car)
	_apply_quality_settings()


func _exit_tree() -> void:
	if SaveManager.coins_changed.is_connected(hud.set_coins):
		SaveManager.coins_changed.disconnect(hud.set_coins)
	if SaveManager.settings_changed.is_connected(_apply_quality_settings):
		SaveManager.settings_changed.disconnect(_apply_quality_settings)


func _physics_process(_delta: float) -> void:
	var steer := 0.0
	if SaveManager.control_mode == 0:
		steer = hud.steer_value
	elif SaveManager.control_mode == 1:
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
	desert_world.update_environment(delta, car)
	day_night.set_storm_intensity(desert_world.storm_intensity)

	hud.set_telemetry(car.get_speed_kmh(), car.get_gear_label(), car.get_rpm_normalized())
	hud.set_drift_status(
		car.total_drift_score,
		car.current_drift_points,
		car.drift_combo,
		car.drift_grace_ratio,
		car.is_drifting
	)
	hud.sync_vehicle_states(car)

	var air_state := aircraft_mgr.get_hud_state(camera_rig.camera, get_viewport().get_visible_rect().size)
	hud.update_aircraft_hud(air_state)

	_minimap_timer += delta
	if _minimap_timer >= 0.05:
		_minimap_timer = 0.0
		var air_pts: Array[Vector3] = []
		for m: Dictionary in air_state.get("markers", []):
			air_pts.append(m["world_pos"])
		var danger_pts: Array[Vector3] = air_state.get("danger_points", [])
		hud.update_minimap(car.global_position, car.global_transform.basis.z, air_pts, danger_pts)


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


func _on_race_finished(lap_sec: float, is_best: bool) -> void:
	var reward := 120 if is_best else 80
	SaveManager.add_coins(reward)
	var tag := " NEW RECORD!" if is_best else ""
	hud.show_race_toast("LAP %.1fs!%s (+%dc)" % [lap_sec, tag, reward], Color(1.0, 0.88, 0.24, 1.0))


func _on_night_mode_changed(is_night: bool) -> void:
	desert_world.set_night_mode(is_night)
	car.set_night_lights(is_night)


func _apply_quality_settings() -> void:
	var q := SaveManager.graphics_quality
	if sun != null:
		match q:
			0:
				sun.shadow_enabled = false
			1:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun.directional_shadow_max_distance = 90.0
			2:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 160.0
	if car.smoke_rl != null and car.smoke_rr != null:
		var amt := 14 if q == 0 else (24 if q == 1 else 32)
		car.smoke_rl.amount = amt
		car.smoke_rr.amount = amt


func _on_camera_switch_pressed() -> void:
	camera_rig.cycle_mode()


func _on_repair_pressed() -> void:
	car.repair_only()
	hud.show_race_toast("REPAIRED & REFUELED!", Color(0.32, 0.96, 0.58, 1.0))


func _on_reset_pressed() -> void:
	_reset_car()


func _reset_car() -> void:
	car.recover_nearest_road()
	camera_rig.snap()


func _on_vehicle_destroyed() -> void:
	camera_rig.add_shake(1.4)
	hud.show_destroyed("Destroyed by air strike! Restarting from start...")
	await get_tree().create_timer(3.2).timeout
	if is_inside_tree() and car.is_destroyed:
		_restart_from_start()


func _restart_from_start() -> void:
	hud.hide_destroyed()
	aircraft_mgr.clear_encounter()
	car.set_engine_running(true)
	car.reset_to(_spawn_transform)
	camera_rig.snap()
