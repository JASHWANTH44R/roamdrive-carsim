extends Node3D
## Redesigned RoamDrive Military Desert Garage.
## Preserves real 3D Post-Apocalyptic UAZ, coins, ownership, upgrades & deploy flow.
## Adds functional Vehicle Settings directly wired to gameplay physics & camera:
##   Traction Control, Stability Assist, Auto/Manual Transmission, Camera Shake,
##   Steering Sensitivity, Brake Sensitivity, Suspension Setup (Soft/Balanced/Stiff),
##   360-degree drag orbit, Interior cabin preview, Sound preview & Missions modal.

const PAINT_SWATCHES: Array[Color] = [
	Color(0.46, 0.42, 0.28), # Post-Apoc Olive Tan
	Color(0.36, 0.41, 0.27), # Military Olive
	Color(0.76, 0.64, 0.42), # Desert Sand
	Color(0.24, 0.25, 0.24), # Tactical Slate
	Color(0.49, 0.36, 0.24), # Coyote Brown
	Color(0.78, 0.78, 0.74), # Arctic Dust
]

@onready var turntable: Node3D = $Turntable
@onready var preview_car: SimCar = $Turntable/PreviewCar
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var drag_area: Control = $UI/DragArea

@onready var nav_garage: Button = $UI/TopBar/Row/NavGarage
@onready var nav_missions: Button = $UI/TopBar/Row/NavMissions
@onready var nav_upgrade: Button = $UI/TopBar/Row/NavUpgrade
@onready var nav_customize: Button = $UI/TopBar/Row/NavCustomize
@onready var nav_settings: Button = $UI/TopBar/Row/NavSettings
@onready var coins_btn: Button = $UI/TopBar/Row/CoinsBtn

@onready var name_label: Label = $UI/VehicleBanner/TitleCol/NameLabel
@onready var sub_label: Label = $UI/VehicleBanner/TitleCol/SubLabel
@onready var desc_label: Label = $UI/CategoryPanel/VBox/DescLabel
@onready var cat_list: VBoxContainer = $UI/CategoryPanel/VBox/CatList
@onready var supply_ad_btn: Button = $UI/CategoryPanel/VBox/SupplyAdBtn

@onready var view360_btn: Button = $UI/CenterControls/View360Btn
@onready var interior_btn: Button = $UI/CenterControls/InteriorBtn
@onready var sound_btn: Button = $UI/CenterControls/SoundBtn
@onready var quick_label: Label = $UI/CenterControls/QuickLabel

@onready var stats_tab_btn: Button = $UI/RightPanel/VBox/Tabs/StatsTabBtn
@onready var custom_tab_btn: Button = $UI/RightPanel/VBox/Tabs/CustomTabBtn
@onready var settings_tab_btn: Button = $UI/RightPanel/VBox/Tabs/SettingsTabBtn
@onready var stats_box: VBoxContainer = $UI/RightPanel/VBox/StatsBox
@onready var quick_settings_box: VBoxContainer = $UI/RightPanel/VBox/QuickSettingsBox
@onready var qs_toggles: VBoxContainer = $UI/RightPanel/VBox/QuickSettingsBox/QSToggles
@onready var custom_box: VBoxContainer = $UI/RightPanel/VBox/CustomBox
@onready var settings_box: VBoxContainer = $UI/RightPanel/VBox/SettingsBox

@onready var swatch_row: HBoxContainer = $UI/RightPanel/VBox/CustomBox/SwatchRow
@onready var color_picker: ColorPickerButton = $UI/RightPanel/VBox/CustomBox/PaintRow/ColorPicker
@onready var wheel_btn: Button = $UI/RightPanel/VBox/CustomBox/WheelRow/WheelBtn
@onready var eng_btn: Button = $UI/RightPanel/VBox/CustomBox/EngineRow/EngineBtn
@onready var tire_btn: Button = $UI/RightPanel/VBox/CustomBox/TireRow/TireBtn
@onready var susp_btn: Button = $UI/RightPanel/VBox/CustomBox/SuspRow/SuspBtn
@onready var action_btn: Button = $UI/RightPanel/VBox/ActionBtn
@onready var card_row: HBoxContainer = $UI/BottomDock/Scroll/CardRow
@onready var missions_modal: Panel = $UI/MissionsModal

var _all_vehicles: Array[VehicleData] = []
var _filtered: Array[VehicleData] = []
var _active_category := "All"
var _browse_idx := 0
var _active_tab := 0 # 0=STATS, 1=CUSTOMIZE, 2=SETTINGS

var _auto_rotate := true
var _interior_view := false
var _dragging := false
var _orbit_yaw := 0.56
var _orbit_pitch := -0.22
var _cur_cam_pos := Vector3(0.0, 0.4, 8.8)
var _cur_pivot_pos := Vector3(0.0, 1.55, 0.0)
var _target_cam_dist := 8.8

var _cat_buttons: Dictionary = {}
var _stat_bars: Array[Dictionary] = []
var _badge_labels: Array[Label] = []
var _qs_buttons: Array[Button] = []
var _set_buttons: Dictionary = {}
var _steer_val_lbl: Label
var _brake_val_lbl: Label
var _steer_slider: HSlider
var _brake_slider: HSlider
var _susp_preset_btn: Button


func _ready() -> void:
	_all_vehicles = SaveManager.get_vehicles()
	_filtered = _all_vehicles.duplicate()
	for i in range(_filtered.size()):
		if _filtered[i].id == SaveManager.selected_vehicle_id:
			_browse_idx = i
			break

	preview_car.set_showcase_mode(true)

	_build_category_buttons()
	_build_stat_widgets()
	_build_quick_settings()
	_build_paint_swatches()
	_build_settings_panel()
	_set_right_tab(0)

	drag_area.gui_input.connect(_on_drag_area_input)

	# Top nav bar
	nav_garage.pressed.connect(func() -> void: _set_right_tab(0); missions_modal.visible = false)
	nav_missions.pressed.connect(func() -> void: missions_modal.visible = true)
	nav_upgrade.pressed.connect(func() -> void: _set_right_tab(1); missions_modal.visible = false)
	nav_customize.pressed.connect(func() -> void: _set_right_tab(1); missions_modal.visible = false)
	nav_settings.pressed.connect(func() -> void: _set_right_tab(2); missions_modal.visible = false)
	$UI/TopBar/Row/BackBtn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	$UI/TopBar/Row/DriveBtn.pressed.connect(_on_deploy_pressed)
	coins_btn.pressed.connect(_request_ad_coins)
	supply_ad_btn.pressed.connect(_request_ad_coins)

	# Missions modal
	$UI/MissionsModal/VBox/Btns/CloseMissionsBtn.pressed.connect(func() -> void: missions_modal.visible = false)
	$UI/MissionsModal/VBox/Btns/LaunchMissionsBtn.pressed.connect(_on_deploy_pressed)

	# Center arrows & action bar
	$UI/SidePrevBtn.pressed.connect(_prev_vehicle)
	$UI/SideNextBtn.pressed.connect(_next_vehicle)
	view360_btn.pressed.connect(func() -> void:
		_interior_view = false
		_auto_rotate = not _auto_rotate
		_sync_center_btns()
	)
	interior_btn.pressed.connect(func() -> void:
		_interior_view = not _interior_view
		if _interior_view:
			_auto_rotate = false
			_orbit_yaw = 0.0
			_orbit_pitch = -0.05
		else:
			_orbit_yaw = 0.56
			_orbit_pitch = -0.22
		_sync_center_btns()
	)
	sound_btn.pressed.connect(func() -> void:
		SaveManager.set_sound_enabled(not SaveManager.sound_enabled)
		_sync_center_btns()
		if SaveManager.sound_enabled and preview_car.car_audio != null:
			preview_car.car_audio.play_horn_pulse(0.24, true)
	)
	$UI/CenterControls/TestDriveMiniBtn.pressed.connect(_on_deploy_pressed)
	$UI/CenterControls/DeployBtn.pressed.connect(_on_deploy_pressed)

	# Right panel tabs
	stats_tab_btn.pressed.connect(func() -> void: _set_right_tab(0))
	custom_tab_btn.pressed.connect(func() -> void: _set_right_tab(1))
	settings_tab_btn.pressed.connect(func() -> void: _set_right_tab(2))

	# Customization & upgrades
	color_picker.color_changed.connect(func(c: Color) -> void:
		var v := _current_vehicle()
		if v == null:
			return
		SaveManager.set_paint_color(v.id, c)
		preview_car.set_paint_color(c)
		_rebuild_cards()
	)
	wheel_btn.pressed.connect(func() -> void:
		var v := _current_vehicle()
		if v == null:
			return
		var nxt := (SaveManager.get_wheel_style(v.id) + 1) % SaveManager.WHEEL_STYLE_NAMES.size()
		SaveManager.set_wheel_style(v.id, nxt)
		_refresh()
	)
	eng_btn.pressed.connect(func() -> void:
		var v := _current_vehicle()
		if v != null:
			SaveManager.buy_upgrade(v.id, "engine")
			_refresh()
	)
	tire_btn.pressed.connect(func() -> void:
		var v := _current_vehicle()
		if v != null:
			SaveManager.buy_upgrade(v.id, "tires")
			_refresh()
	)
	susp_btn.pressed.connect(func() -> void:
		var v := _current_vehicle()
		if v != null:
			SaveManager.buy_upgrade(v.id, "suspension")
			_refresh()
	)
	action_btn.pressed.connect(_on_action_pressed)

	AdManager.ad_reward_earned.connect(_on_ad_reward)
	AdManager.ad_failed.connect(_on_ad_failed)
	SaveManager.coins_changed.connect(_on_coins_changed)
	SaveManager.settings_changed.connect(_sync_settings_ui)

	_apply_category("All", true)
	_sync_center_btns()
	_sync_settings_ui()


func _exit_tree() -> void:
	if AdManager.ad_reward_earned.is_connected(_on_ad_reward):
		AdManager.ad_reward_earned.disconnect(_on_ad_reward)
	if AdManager.ad_failed.is_connected(_on_ad_failed):
		AdManager.ad_failed.disconnect(_on_ad_failed)
	if SaveManager.coins_changed.is_connected(_on_coins_changed):
		SaveManager.coins_changed.disconnect(_on_coins_changed)
	if SaveManager.settings_changed.is_connected(_sync_settings_ui):
		SaveManager.settings_changed.disconnect(_sync_settings_ui)


func _process(delta: float) -> void:
	if _auto_rotate and not _dragging and not _interior_view:
		_orbit_yaw += 0.30 * delta
	if turntable != null:
		turntable.rotation.y = lerpf(turntable.rotation.y, _orbit_yaw, 1.0 - exp(-10.0 * delta))

	var t_pivot := Vector3(0.0, 1.98, 0.25) if _interior_view else Vector3(0.0, 1.55, 0.0)
	var t_cam := Vector3(0.0, 0.04, 1.25) if _interior_view else Vector3(0.0, 0.42, _target_cam_dist)
	var t_fov := 76.0 if _interior_view else 45.0

	_cur_pivot_pos = _cur_pivot_pos.lerp(t_pivot, 1.0 - exp(-6.5 * delta))
	_cur_cam_pos = _cur_cam_pos.lerp(t_cam, 1.0 - exp(-6.5 * delta))
	if camera_pivot != null:
		camera_pivot.position = _cur_pivot_pos
		camera_pivot.rotation.x = lerpf(camera_pivot.rotation.x, _orbit_pitch, 1.0 - exp(-8.0 * delta))
	if camera != null:
		camera.position = _cur_cam_pos
		camera.fov = lerpf(camera.fov, t_fov, 1.0 - exp(-6.0 * delta))


func _on_drag_area_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw += mm.relative.x * 0.0085
		var min_p := -0.25 if _interior_view else -0.50
		var max_p := 0.22 if _interior_view else -0.05
		_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.0045, min_p, max_p)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_dragging = st.pressed
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_orbit_yaw += sd.relative.x * 0.009
		var min_p := -0.25 if _interior_view else -0.50
		var max_p := 0.22 if _interior_view else -0.05
		_orbit_pitch = clampf(_orbit_pitch - sd.relative.y * 0.0045, min_p, max_p)


func _prev_vehicle() -> void:
	if _filtered.is_empty():
		return
	_browse_idx = (_browse_idx - 1 + _filtered.size()) % _filtered.size()
	_refresh()


func _next_vehicle() -> void:
	if _filtered.is_empty():
		return
	_browse_idx = (_browse_idx + 1) % _filtered.size()
	_refresh()


func _sync_center_btns() -> void:
	view360_btn.text = "360° VIEW: ON" if (_auto_rotate and not _interior_view) else "360° VIEW"
	interior_btn.text = "EXTERIOR" if _interior_view else "INTERIOR"
	sound_btn.text = "SOUND: ON" if SaveManager.sound_enabled else "SOUND: OFF"
	interior_btn.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22) if _interior_view else Color(0.95, 0.95, 0.96))


func _build_category_buttons() -> void:
	for ch in cat_list.get_children():
		ch.queue_free()
	_cat_buttons.clear()
	for cat: String in SaveManager.CATEGORIES:
		var count := SaveManager.get_vehicles_by_category(cat).size()
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 46)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 16)
		var label_cat := "All Vehicles" if cat == "All" else cat
		btn.text = "  %s  (%d)" % [label_cat, count]
		btn.pressed.connect(func() -> void: _apply_category(cat, false))
		cat_list.add_child(btn)
		_cat_buttons[cat] = btn


func _build_stat_widgets() -> void:
	for ch in stats_box.get_children():
		ch.queue_free()
	_stat_bars.clear()
	_badge_labels.clear()

	var stat_defs: Array[String] = ["Top Speed", "Acceleration", "Offroad Grip", "Durability", "Handling"]
	for label_txt: String in stat_defs:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		var top := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = label_txt
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(0.9, 0.92, 0.94))
		var val_lbl := Label.new()
		val_lbl.text = "0"
		val_lbl.add_theme_font_size_override("font_size", 14)
		val_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
		top.add_child(lbl)
		top.add_child(val_lbl)
		col.add_child(top)

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 12)
		pb.show_percentage = false
		pb.max_value = 100.0
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.14, 0.16, 0.2, 0.95)
		bg.corner_radius_top_left = 6
		bg.corner_radius_top_right = 6
		bg.corner_radius_bottom_left = 6
		bg.corner_radius_bottom_right = 6
		var fg := StyleBoxFlat.new()
		fg.bg_color = Color(0.32, 0.92, 0.36, 1.0)
		fg.corner_radius_top_left = 6
		fg.corner_radius_top_right = 6
		fg.corner_radius_bottom_left = 6
		fg.corner_radius_bottom_right = 6
		pb.add_theme_stylebox_override("background", bg)
		pb.add_theme_stylebox_override("fill", fg)
		col.add_child(pb)

		stats_box.add_child(col)
		_stat_bars.append({"bar": pb, "val": val_lbl, "fill": fg})

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	for i in range(4):
		var pan := PanelContainer.new()
		pan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.13, 0.16, 0.95)
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.border_color = Color(0.95, 0.76, 0.2, 0.42)
		sb.corner_radius_top_left = 8
		sb.corner_radius_top_right = 8
		sb.corner_radius_bottom_left = 8
		sb.corner_radius_bottom_right = 8
		pan.add_theme_stylebox_override("panel", sb)
		var b_lbl := Label.new()
		b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b_lbl.custom_minimum_size = Vector2(0, 44)
		b_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b_lbl.add_theme_font_size_override("font_size", 12)
		b_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.65))
		pan.add_child(b_lbl)
		grid.add_child(pan)
		_badge_labels.append(b_lbl)
	stats_box.add_child(grid)


func _build_quick_settings() -> void:
	for ch in qs_toggles.get_children():
		ch.queue_free()
	_qs_buttons.clear()

	var defs: Array[Dictionary] = [
		{"key": "tc",    "label": "Traction Control"},
		{"key": "stab",  "label": "Stability Assist"},
		{"key": "auto",  "label": "Auto Transmission"},
		{"key": "shake", "label": "Camera Shake"},
	]
	for d: Dictionary in defs:
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = String(d["label"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(0.9, 0.92, 0.94))
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(78, 28)
		btn.add_theme_font_size_override("font_size", 13)
		var k := String(d["key"])
		btn.pressed.connect(func() -> void: _toggle_setting(k))
		row.add_child(lbl)
		row.add_child(btn)
		qs_toggles.add_child(row)
		_qs_buttons.append(btn)


func _build_settings_panel() -> void:
	for ch in settings_box.get_children():
		ch.queue_free()
	_set_buttons.clear()

	var toggle_defs: Array[Dictionary] = [
		{"key": "tc",    "label": "Traction Control"},
		{"key": "stab",  "label": "Stability Assist"},
		{"key": "auto",  "label": "Transmission"},
		{"key": "shake", "label": "Camera Shake"},
	]
	for d: Dictionary in toggle_defs:
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = String(d["label"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 15)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(118, 36)
		btn.add_theme_font_size_override("font_size", 14)
		var k := String(d["key"])
		btn.pressed.connect(func() -> void: _toggle_setting(k))
		row.add_child(lbl)
		row.add_child(btn)
		settings_box.add_child(row)
		_set_buttons[k] = btn

	var sep := HSeparator.new()
	settings_box.add_child(sep)

	# Steering Sensitivity slider
	var st_top := HBoxContainer.new()
	var st_lbl := Label.new()
	st_lbl.text = "Steering Sensitivity"
	st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_lbl.add_theme_font_size_override("font_size", 15)
	_steer_val_lbl = Label.new()
	_steer_val_lbl.add_theme_font_size_override("font_size", 15)
	_steer_val_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.24))
	st_top.add_child(st_lbl)
	st_top.add_child(_steer_val_lbl)
	settings_box.add_child(st_top)

	_steer_slider = HSlider.new()
	_steer_slider.min_value = 0.5
	_steer_slider.max_value = 2.0
	_steer_slider.step = 0.05
	_steer_slider.value_changed.connect(func(val: float) -> void:
		SaveManager.set_steer_sensitivity(val)
	)
	settings_box.add_child(_steer_slider)

	# Brake Sensitivity slider
	var br_top := HBoxContainer.new()
	var br_lbl := Label.new()
	br_lbl.text = "Brake Sensitivity"
	br_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br_lbl.add_theme_font_size_override("font_size", 15)
	_brake_val_lbl = Label.new()
	_brake_val_lbl.add_theme_font_size_override("font_size", 15)
	_brake_val_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.24))
	br_top.add_child(br_lbl)
	br_top.add_child(_brake_val_lbl)
	settings_box.add_child(br_top)

	_brake_slider = HSlider.new()
	_brake_slider.min_value = 0.5
	_brake_slider.max_value = 1.8
	_brake_slider.step = 0.05
	_brake_slider.value_changed.connect(func(val: float) -> void:
		SaveManager.set_brake_sensitivity(val)
	)
	settings_box.add_child(_brake_slider)

	# Suspension Preset cycle
	var su_row := HBoxContainer.new()
	var su_lbl := Label.new()
	su_lbl.text = "Suspension Setup"
	su_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	su_lbl.add_theme_font_size_override("font_size", 15)
	_susp_preset_btn = Button.new()
	_susp_preset_btn.custom_minimum_size = Vector2(138, 38)
	_susp_preset_btn.add_theme_font_size_override("font_size", 14)
	_susp_preset_btn.pressed.connect(func() -> void:
		var nxt := (SaveManager.suspension_preset + 1) % SaveManager.SUSPENSION_NAMES.size()
		SaveManager.set_suspension_preset(nxt)
	)
	su_row.add_child(su_lbl)
	su_row.add_child(_susp_preset_btn)
	settings_box.add_child(su_row)


func _toggle_setting(key: String) -> void:
	match key:
		"tc": SaveManager.set_traction_control(not SaveManager.traction_control)
		"stab": SaveManager.set_stability_assist(not SaveManager.stability_assist)
		"auto": SaveManager.set_auto_transmission(not SaveManager.auto_transmission)
		"shake": SaveManager.set_camera_shake_enabled(not SaveManager.camera_shake_enabled)


func _style_toggle(btn: Button, on: bool, on_text: String = "ON", off_text: String = "OFF") -> void:
	btn.text = on_text if on else off_text
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.78, 0.28, 1.0) if on else Color(0.24, 0.26, 0.30, 1.0)
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", Color(1, 1, 1))


func _sync_settings_ui() -> void:
	if _qs_buttons.size() >= 4:
		_style_toggle(_qs_buttons[0], SaveManager.traction_control)
		_style_toggle(_qs_buttons[1], SaveManager.stability_assist)
		_style_toggle(_qs_buttons[2], SaveManager.auto_transmission)
		_style_toggle(_qs_buttons[3], SaveManager.camera_shake_enabled)

	if _set_buttons.has("tc"):
		_style_toggle(_set_buttons["tc"], SaveManager.traction_control)
	if _set_buttons.has("stab"):
		_style_toggle(_set_buttons["stab"], SaveManager.stability_assist)
	if _set_buttons.has("auto"):
		_style_toggle(_set_buttons["auto"], SaveManager.auto_transmission, "AUTO", "MANUAL")
	if _set_buttons.has("shake"):
		_style_toggle(_set_buttons["shake"], SaveManager.camera_shake_enabled)

	if _steer_slider != null:
		_steer_slider.set_value_no_signal(SaveManager.steer_sensitivity)
	if _steer_val_lbl != null:
		_steer_val_lbl.text = "%.2f×" % SaveManager.steer_sensitivity
	if _brake_slider != null:
		_brake_slider.set_value_no_signal(SaveManager.brake_sensitivity)
	if _brake_val_lbl != null:
		_brake_val_lbl.text = "%.2f×" % SaveManager.brake_sensitivity
	if _susp_preset_btn != null:
		_susp_preset_btn.text = SaveManager.SUSPENSION_NAMES[SaveManager.suspension_preset].to_upper()

	# Refresh stat bars so traction/suspension changes reflect immediately
	if not _filtered.is_empty():
		_update_stats_only()


func _build_paint_swatches() -> void:
	for ch in swatch_row.get_children():
		ch.queue_free()
	for sw: Color in PAINT_SWATCHES:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 34)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = sw
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 2
		sb.border_color = Color(1, 1, 1, 0.48)
		sb.corner_radius_top_left = 6
		sb.corner_radius_top_right = 6
		sb.corner_radius_bottom_left = 6
		sb.corner_radius_bottom_right = 6
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		var chosen := sw
		btn.pressed.connect(func() -> void:
			var v := _current_vehicle()
			if v == null:
				return
			SaveManager.set_paint_color(v.id, chosen)
			color_picker.color = chosen
			preview_car.set_paint_color(chosen)
			_rebuild_cards()
		)
		swatch_row.add_child(btn)


func _set_right_tab(tab_idx: int) -> void:
	_active_tab = tab_idx
	stats_box.visible = (tab_idx == 0)
	quick_settings_box.visible = (tab_idx == 0)
	custom_box.visible = (tab_idx == 1)
	settings_box.visible = (tab_idx == 2)

	var tabs: Array[Button] = [stats_tab_btn, custom_tab_btn, settings_tab_btn]
	for i in range(tabs.size()):
		var act := (i == tab_idx)
		tabs[i].add_theme_stylebox_override("normal", _tab_style(act))
		tabs[i].add_theme_stylebox_override("hover", _tab_style(act))
		tabs[i].add_theme_color_override("font_color", Color(0.08, 0.06, 0.02) if act else Color(0.92, 0.94, 0.96))

	var navs: Array[Button] = [nav_garage, nav_upgrade, nav_customize, nav_settings]
	var nav_act: Array[bool] = [tab_idx == 0, tab_idx == 1, tab_idx == 1, tab_idx == 2]
	for i in range(navs.size()):
		navs[i].add_theme_stylebox_override("normal", _nav_style(nav_act[i]))
		navs[i].add_theme_stylebox_override("hover", _nav_style(nav_act[i]))
		navs[i].add_theme_color_override("font_color", Color(0.08, 0.06, 0.02) if nav_act[i] else Color(0.95, 0.95, 0.96))


func _tab_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.76, 0.14, 1.0) if active else Color(0.14, 0.16, 0.2, 0.94)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	return sb


func _nav_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.76, 0.14, 1.0) if active else Color(0.09, 0.10, 0.13, 0.0)
	sb.border_width_bottom = 3 if active else 0
	sb.border_color = Color(1.0, 0.9, 0.45, 1.0)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	return sb


func _cat_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.76, 0.14, 1.0) if active else Color(0.11, 0.13, 0.16, 0.88)
	sb.border_width_left = 3 if active else 1
	sb.border_width_top = 2 if active else 1
	sb.border_width_right = 2 if active else 1
	sb.border_width_bottom = 2 if active else 1
	sb.border_color = Color(1.0, 0.9, 0.48, 1.0) if active else Color(1, 1, 1, 0.16)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	return sb


func _apply_category(cat: String, keep_selected: bool) -> void:
	_active_category = cat
	_filtered = SaveManager.get_vehicles_by_category(cat)
	_browse_idx = 0
	if keep_selected:
		for i in range(_filtered.size()):
			if _filtered[i].id == SaveManager.selected_vehicle_id:
				_browse_idx = i
				break
	for k: Variant in _cat_buttons.keys():
		var ks := String(k)
		var btn: Button = _cat_buttons[k]
		var is_act := (ks == cat)
		btn.add_theme_stylebox_override("normal", _cat_style(is_act))
		btn.add_theme_stylebox_override("hover", _cat_style(is_act))
		btn.add_theme_color_override("font_color", Color(0.08, 0.06, 0.02) if is_act else Color(0.92, 0.94, 0.96))
	_refresh()


func _current_vehicle() -> VehicleData:
	if _filtered.is_empty():
		return null
	_browse_idx = clampi(_browse_idx, 0, _filtered.size() - 1)
	return _filtered[_browse_idx]


func _axle_label(axles: int) -> String:
	return "%dx%d" % [axles * 2, axles * 2]


func _on_action_pressed() -> void:
	var v := _current_vehicle()
	if v == null:
		return
	if not SaveManager.is_unlocked(v.id):
		if SaveManager.unlock_vehicle(v.id):
			_refresh()
	else:
		SaveManager.select_vehicle(v.id)
		_refresh()


func _on_deploy_pressed() -> void:
	var v := _current_vehicle()
	if v != null and SaveManager.is_unlocked(v.id):
		SaveManager.select_vehicle(v.id)
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _request_ad_coins() -> void:
	supply_ad_btn.text = "LOADING..."
	AdManager.request_rewarded_coins(250)


func _on_ad_reward(amount: int) -> void:
	supply_ad_btn.text = "★ FREE +%d COINS (AD)" % amount
	_refresh()


func _on_ad_failed(reason: String) -> void:
	supply_ad_btn.text = reason


func _on_coins_changed(_c: int) -> void:
	coins_btn.text = "%d  +" % SaveManager.coins
	_refresh()


func _update_stats_only() -> void:
	var v := _current_vehicle()
	if v == null:
		return
	var cfg := SaveManager.get_vehicle_config(v.id)
	var eng_lvl: int = int(cfg["engine_lvl"])
	var tire_lvl: int = int(cfg["tires_lvl"])

	var eff_spd := v.top_speed_kmh * (1.0 + eng_lvl * 0.07)
	var eff_pwr := v.max_engine_force * (1.0 + eng_lvl * 0.14)
	var accel_score := clampf((eff_pwr / maxf(v.mass, 500.0)) / 3.8 * 100.0, 22.0, 100.0)
	var tc_bonus := 8.0 if SaveManager.traction_control else -6.0
	var grip_score := clampf((v.rear_friction * (1.0 + tire_lvl * 0.09)) / 4.6 * 100.0 + tc_bonus, 28.0, 100.0)
	var armor_score := clampf((1.25 - v.armor_mult) / 1.0 * 100.0, 28.0, 100.0)
	var stab_bonus := 6.0 if SaveManager.stability_assist else -4.0
	var susp_bonus := 5.0 if SaveManager.suspension_preset == 2 else (-2.0 if SaveManager.suspension_preset == 0 else 2.0)
	var hand_score := clampf((v.low_speed_steer_deg / 30.0) * 100.0 + stab_bonus + susp_bonus, 30.0, 100.0)
	var spd_score := clampf(eff_spd / 165.0 * 100.0, 30.0, 100.0)

	var vals: Array[float] = [spd_score, accel_score, grip_score, armor_score, hand_score]
	var texts: Array[String] = [
		"%d km/h" % int(round(eff_spd)),
		"%d%%" % int(round(accel_score)),
		"%d%%" % int(round(grip_score)),
		"%d%%" % int(round(armor_score)),
		"%d%%" % int(round(hand_score)),
	]
	for i in range(mini(_stat_bars.size(), 5)):
		var pb: ProgressBar = _stat_bars[i]["bar"]
		var vl: Label = _stat_bars[i]["val"]
		var fg: StyleBoxFlat = _stat_bars[i]["fill"]
		pb.value = vals[i]
		vl.text = texts[i]
		fg.bg_color = Color(0.28, 0.90, 0.34) if vals[i] >= 72.0 else (Color(0.95, 0.78, 0.16) if vals[i] >= 52.0 else Color(0.95, 0.45, 0.22))

	if _badge_labels.size() >= 4:
		var drive_txt := "AWD" if v.awd_default else "RWD"
		var armor_pct := clampi(int(round((1.0 - v.armor_mult) * 100.0 + 35.0)), 25, 100)
		_badge_labels[0].text = _axle_label(v.axle_count)
		_badge_labels[1].text = drive_txt
		_badge_labels[2].text = "Armor\n%d%%" % armor_pct
		_badge_labels[3].text = "Weight\n%.1fT" % (v.mass / 1000.0)


func _refresh() -> void:
	var v := _current_vehicle()
	if v == null:
		return
	var cfg := SaveManager.get_vehicle_config(v.id)
	preview_car.apply_vehicle_config(cfg)

	_target_cam_dist = clampf(v.chassis_length * 1.42 + 1.65, 8.2, 13.8)
	coins_btn.text = "%d  +" % SaveManager.coins
	name_label.text = v.display_name
	var drive_txt := "AWD" if v.awd_default else "RWD"
	sub_label.text = "%s  ·  OFF-ROAD  ·  %s" % [v.category.to_upper(), drive_txt]
	desc_label.text = v.description
	quick_label.text = "%d / %d" % [_browse_idx + 1, _filtered.size()]

	_update_stats_only()

	var eng_lvl: int = int(cfg["engine_lvl"])
	var tire_lvl: int = int(cfg["tires_lvl"])
	var susp_lvl: int = int(cfg["suspension_lvl"])

	var unlocked := SaveManager.is_unlocked(v.id)
	var is_equipped := (v.id == SaveManager.selected_vehicle_id)
	if not unlocked:
		action_btn.text = "BUY (%d COINS)" % v.price
		action_btn.disabled = SaveManager.coins < v.price
	elif is_equipped:
		action_btn.text = "EQUIPPED ✓"
		action_btn.disabled = false
	else:
		action_btn.text = "SELECT VEHICLE"
		action_btn.disabled = false

	color_picker.color = cfg["paint"]
	wheel_btn.text = SaveManager.WHEEL_STYLE_NAMES[int(cfg["wheel_style"])]
	_update_upgrade_btn(eng_btn, v.id, "engine", eng_lvl)
	_update_upgrade_btn(tire_btn, v.id, "tires", tire_lvl)
	_update_upgrade_btn(susp_btn, v.id, "suspension", susp_lvl)

	_rebuild_cards()


func _update_upgrade_btn(btn: Button, id: String, stat: String, lvl: int) -> void:
	var cost := SaveManager.get_upgrade_cost(id, stat)
	if cost < 0:
		btn.text = "MAX (Lv%d)" % lvl
		btn.disabled = true
	else:
		btn.text = "Lv%d -> %dc" % [lvl, cost]
		btn.disabled = SaveManager.coins < cost or not SaveManager.is_unlocked(id)


func _rebuild_cards() -> void:
	for ch in card_row.get_children():
		card_row.remove_child(ch)
		ch.queue_free()

	for i in range(_filtered.size()):
		var v := _filtered[i]
		var is_cur := (i == _browse_idx)
		var unlocked := SaveManager.is_unlocked(v.id)
		var equipped := (v.id == SaveManager.selected_vehicle_id)
		var paint := SaveManager.get_paint_color(v.id)

		var card := Button.new()
		card.custom_minimum_size = Vector2(228, 118)
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.18, 0.16, 0.10, 0.96) if is_cur else Color(0.09, 0.11, 0.14, 0.92)
		sb.border_width_left = 3 if is_cur else 1
		sb.border_width_top = 3 if is_cur else 1
		sb.border_width_right = 3 if is_cur else 1
		sb.border_width_bottom = 3 if is_cur else 1
		sb.border_color = Color(1.0, 0.80, 0.18, 1.0) if is_cur else (Color(0.32, 0.88, 0.45, 0.6) if equipped else Color(1, 1, 1, 0.18))
		sb.corner_radius_top_left = 10
		sb.corner_radius_top_right = 10
		sb.corner_radius_bottom_left = 10
		sb.corner_radius_bottom_right = 10
		card.add_theme_stylebox_override("normal", sb)
		card.add_theme_stylebox_override("hover", sb)
		card.add_theme_stylebox_override("pressed", sb)

		var vbox := VBoxContainer.new()
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.offset_left = 10
		vbox.offset_right = -10
		vbox.offset_top = 8
		vbox.offset_bottom = -8
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 4)

		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(0, 38)
		swatch.color = paint
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pips := Label.new()
		pips.set_anchors_preset(Control.PRESET_FULL_RECT)
		pips.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pips.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pips.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
		pips.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		pips.add_theme_constant_override("outline_size", 4)
		pips.add_theme_font_size_override("font_size", 16)
		pips.text = "%s  %s" % [_axle_label(v.axle_count), "●".repeat(v.axle_count)]
		pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatch.add_child(pips)
		vbox.add_child(swatch)

		var nm := Label.new()
		nm.text = v.display_name
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 15)
		nm.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62) if is_cur else Color(0.95, 0.95, 0.96))
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(nm)

		var st := Label.new()
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st.add_theme_font_size_override("font_size", 13)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if equipped:
			st.text = "EQUIPPED ✓"
			st.add_theme_color_override("font_color", Color(0.36, 0.98, 0.52))
		elif unlocked:
			st.text = "OWNED · %s" % v.category
			st.add_theme_color_override("font_color", Color(0.62, 0.86, 1.0))
		else:
			st.text = "%d COINS" % v.price
			st.add_theme_color_override("font_color", Color(1.0, 0.82, 0.24))
		vbox.add_child(st)

		card.add_child(vbox)
		var idx := i
		card.pressed.connect(func() -> void:
			_browse_idx = idx
			_refresh()
		)
		card_row.add_child(card)
