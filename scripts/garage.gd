extends Node3D
## Premium 3D Military Desert Vehicle Garage.
## Features all 14 playable 4x4/6x6/8x8 military vehicles across 4 categories,
## 360-degree touch/mouse drag inspection, dynamic zoom framing, stat bars,
## military paint swatches, wheel finishes, Lv0..3 upgrades, and Test Drive.

const PAINT_SWATCHES: Array[Color] = [
	Color(0.76, 0.64, 0.42), # Desert Tan
	Color(0.36, 0.41, 0.27), # Olive Drab
	Color(0.68, 0.48, 0.28), # Sand Ochre
	Color(0.24, 0.25, 0.24), # Tactical Slate
	Color(0.49, 0.36, 0.24), # Coyote Brown
	Color(0.78, 0.78, 0.74), # Arctic Dust
]

@onready var turntable: Node3D = $Turntable
@onready var preview_car: SimCar = $Turntable/PreviewCar
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var drag_area: Control = $UI/DragArea

@onready var coins_label: Label = $UI/TopBar/Row/CoinsLabel
@onready var name_label: Label = $UI/VehicleBanner/NameLabel
@onready var sub_label: Label = $UI/VehicleBanner/SubLabel
@onready var desc_label: Label = $UI/CategoryPanel/VBox/DescLabel
@onready var cat_list: VBoxContainer = $UI/CategoryPanel/VBox/CatList
@onready var quick_label: Label = $UI/CenterControls/QuickLabel
@onready var auto_rotate_btn: Button = $UI/CenterControls/AutoRotateBtn

@onready var stats_tab_btn: Button = $UI/RightPanel/VBox/Tabs/StatsTabBtn
@onready var custom_tab_btn: Button = $UI/RightPanel/VBox/Tabs/CustomTabBtn
@onready var stats_box: VBoxContainer = $UI/RightPanel/VBox/StatsBox
@onready var custom_box: VBoxContainer = $UI/RightPanel/VBox/CustomBox
@onready var swatch_row: HBoxContainer = $UI/RightPanel/VBox/CustomBox/SwatchRow
@onready var color_picker: ColorPickerButton = $UI/RightPanel/VBox/CustomBox/PaintRow/ColorPicker
@onready var wheel_btn: Button = $UI/RightPanel/VBox/CustomBox/WheelRow/WheelBtn
@onready var eng_btn: Button = $UI/RightPanel/VBox/CustomBox/EngineRow/EngineBtn
@onready var tire_btn: Button = $UI/RightPanel/VBox/CustomBox/TireRow/TireBtn
@onready var susp_btn: Button = $UI/RightPanel/VBox/CustomBox/SuspRow/SuspBtn
@onready var ad_btn: Button = $UI/RightPanel/VBox/CustomBox/AdBtn
@onready var action_btn: Button = $UI/RightPanel/VBox/ActionBtn
@onready var test_drive_btn: Button = $UI/RightPanel/VBox/TestDriveBtn
@onready var card_row: HBoxContainer = $UI/BottomDock/Scroll/CardRow

var _all_vehicles: Array[VehicleData] = []
var _filtered: Array[VehicleData] = []
var _active_category := "All"
var _browse_idx := 0

var _auto_rotate := true
var _dragging := false
var _last_drag_pos := Vector2.ZERO
var _orbit_yaw := 0.58
var _orbit_pitch := -0.26
var _target_cam_dist := 9.8
var _cur_cam_dist := 9.8

var _cat_buttons: Dictionary = {}
var _stat_bars: Array[Dictionary] = []
var _badge_labels: Array[Label] = []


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
	_build_paint_swatches()
	_set_right_tab(true)

	drag_area.gui_input.connect(_on_drag_area_input)
	auto_rotate_btn.pressed.connect(func() -> void:
		_auto_rotate = not _auto_rotate
		auto_rotate_btn.text = "360° AUTO: ON" if _auto_rotate else "360° AUTO: OFF"
	)

	$UI/TopBar/Row/BackBtn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	$UI/TopBar/Row/DriveBtn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	)
	$UI/CenterControls/PrevBtn.pressed.connect(func() -> void:
		if _filtered.is_empty():
			return
		_browse_idx = (_browse_idx - 1 + _filtered.size()) % _filtered.size()
		_refresh()
	)
	$UI/CenterControls/NextBtn.pressed.connect(func() -> void:
		if _filtered.is_empty():
			return
		_browse_idx = (_browse_idx + 1) % _filtered.size()
		_refresh()
	)
	$UI/CenterControls/TestDriveMiniBtn.pressed.connect(_on_test_drive_pressed)
	test_drive_btn.pressed.connect(_on_test_drive_pressed)
	action_btn.pressed.connect(_on_action_pressed)

	stats_tab_btn.pressed.connect(func() -> void: _set_right_tab(true))
	custom_tab_btn.pressed.connect(func() -> void: _set_right_tab(false))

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
	ad_btn.pressed.connect(func() -> void:
		ad_btn.text = "LOADING..."
		AdManager.request_rewarded_coins(250)
	)

	AdManager.ad_reward_earned.connect(_on_ad_reward)
	AdManager.ad_failed.connect(_on_ad_failed)
	SaveManager.coins_changed.connect(_on_coins_changed)

	_apply_category("All", true)


func _exit_tree() -> void:
	if AdManager.ad_reward_earned.is_connected(_on_ad_reward):
		AdManager.ad_reward_earned.disconnect(_on_ad_reward)
	if AdManager.ad_failed.is_connected(_on_ad_failed):
		AdManager.ad_failed.disconnect(_on_ad_failed)
	if SaveManager.coins_changed.is_connected(_on_coins_changed):
		SaveManager.coins_changed.disconnect(_on_coins_changed)


func _process(delta: float) -> void:
	if _auto_rotate and not _dragging:
		_orbit_yaw += 0.34 * delta
	if turntable != null:
		turntable.rotation.y = _orbit_yaw
	_cur_cam_dist = lerpf(_cur_cam_dist, _target_cam_dist, 1.0 - exp(-6.0 * delta))
	if camera_pivot != null:
		camera_pivot.rotation.x = _orbit_pitch
	if camera != null:
		camera.position = Vector3(0.0, 0.5, _cur_cam_dist)


func _on_drag_area_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_drag_pos = mb.position
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw += mm.relative.x * 0.0085
		_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.0045, -0.52, -0.06)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_dragging = st.pressed
		_last_drag_pos = st.position
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_orbit_yaw += sd.relative.x * 0.009
		_orbit_pitch = clampf(_orbit_pitch - sd.relative.y * 0.0045, -0.52, -0.06)


func _build_category_buttons() -> void:
	for ch in cat_list.get_children():
		ch.queue_free()
	_cat_buttons.clear()
	for cat: String in SaveManager.CATEGORIES:
		var count := SaveManager.get_vehicles_by_category(cat).size()
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 48)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 17)
		btn.text = "  %s  (%d)" % [cat, count]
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
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_color", Color(0.88, 0.9, 0.92))
		var val_lbl := Label.new()
		val_lbl.text = "0"
		val_lbl.add_theme_font_size_override("font_size", 15)
		val_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
		top.add_child(lbl)
		top.add_child(val_lbl)
		col.add_child(top)

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 14)
		pb.show_percentage = false
		pb.max_value = 100.0
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.14, 0.16, 0.2, 0.95)
		bg.corner_radius_top_left = 6
		bg.corner_radius_top_right = 6
		bg.corner_radius_bottom_left = 6
		bg.corner_radius_bottom_right = 6
		var fg := StyleBoxFlat.new()
		fg.bg_color = Color(0.35, 0.92, 0.38, 1.0)
		fg.corner_radius_top_left = 6
		fg.corner_radius_top_right = 6
		fg.corner_radius_bottom_left = 6
		fg.corner_radius_bottom_right = 6
		pb.add_theme_stylebox_override("background", bg)
		pb.add_theme_stylebox_override("fill", fg)
		col.add_child(pb)

		stats_box.add_child(col)
		_stat_bars.append({"bar": pb, "val": val_lbl, "fill": fg})

	# 2x2 Tactical spec badges row
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for i in range(4):
		var pan := PanelContainer.new()
		pan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.13, 0.16, 0.95)
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.border_color = Color(0.92, 0.72, 0.22, 0.42)
		sb.corner_radius_top_left = 8
		sb.corner_radius_top_right = 8
		sb.corner_radius_bottom_left = 8
		sb.corner_radius_bottom_right = 8
		pan.add_theme_stylebox_override("panel", sb)
		var b_lbl := Label.new()
		b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b_lbl.custom_minimum_size = Vector2(0, 34)
		b_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b_lbl.add_theme_font_size_override("font_size", 15)
		b_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.65))
		pan.add_child(b_lbl)
		grid.add_child(pan)
		_badge_labels.append(b_lbl)
	stats_box.add_child(grid)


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
		sb.border_color = Color(1, 1, 1, 0.45)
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


func _set_right_tab(show_stats: bool) -> void:
	stats_box.visible = show_stats
	custom_box.visible = not show_stats
	stats_tab_btn.add_theme_stylebox_override("normal", _tab_style(show_stats))
	stats_tab_btn.add_theme_stylebox_override("hover", _tab_style(show_stats))
	stats_tab_btn.add_theme_color_override("font_color", Color(0.08, 0.06, 0.02) if show_stats else Color(0.92, 0.94, 0.96))
	custom_tab_btn.add_theme_stylebox_override("normal", _tab_style(not show_stats))
	custom_tab_btn.add_theme_stylebox_override("hover", _tab_style(not show_stats))
	custom_tab_btn.add_theme_color_override("font_color", Color(0.08, 0.06, 0.02) if not show_stats else Color(0.92, 0.94, 0.96))


func _tab_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.92, 0.72, 0.16, 0.92) if active else Color(0.14, 0.16, 0.2, 0.92)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	return sb


func _cat_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.24, 0.19, 0.08, 0.95) if active else Color(0.11, 0.13, 0.16, 0.85)
	sb.border_width_left = 4 if active else 1
	sb.border_width_top = 2 if active else 1
	sb.border_width_right = 2 if active else 1
	sb.border_width_bottom = 2 if active else 1
	sb.border_color = Color(1.0, 0.78, 0.18, 1.0) if active else Color(1, 1, 1, 0.16)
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
		btn.add_theme_color_override("font_color", Color(1.0, 0.88, 0.34) if is_act else Color(0.9, 0.92, 0.95))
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


func _on_test_drive_pressed() -> void:
	var v := _current_vehicle()
	if v == null:
		return
	if SaveManager.is_unlocked(v.id):
		SaveManager.select_vehicle(v.id)
	else:
		# Allow preview test drive of locked vehicle by keeping selected unless bought;
		# if user can afford nothing, still deploy with currently active unlocked rig.
		action_btn.grab_focus()
		return
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_ad_reward(amount: int) -> void:
	ad_btn.text = "FREE +%d COINS (AD)" % amount
	_refresh()


func _on_ad_failed(reason: String) -> void:
	ad_btn.text = reason


func _on_coins_changed(_c: int) -> void:
	_refresh()


func _refresh() -> void:
	var v := _current_vehicle()
	if v == null:
		return
	var cfg := SaveManager.get_vehicle_config(v.id)
	preview_car.apply_vehicle_config(cfg)

	# Dynamic camera zoom so compact buggies AND 8.0m 8x8 trucks frame heroically!
	_target_cam_dist = clampf(v.chassis_length * 1.48 + 2.4, 8.2, 14.5)

	coins_label.text = "COINS: %d" % SaveManager.coins
	name_label.text = v.display_name
	var drive_txt := "AWD" if v.awd_default else "RWD"
	sub_label.text = "%s  ·  %s  ·  %s" % [v.category.to_upper(), _axle_label(v.axle_count), drive_txt]
	desc_label.text = v.description
	quick_label.text = "%d / %d  %s" % [_browse_idx + 1, _filtered.size(), _axle_label(v.axle_count)]

	var eng_lvl: int = int(cfg["engine_lvl"])
	var tire_lvl: int = int(cfg["tires_lvl"])
	var susp_lvl: int = int(cfg["suspension_lvl"])

	var eff_spd := v.top_speed_kmh * (1.0 + eng_lvl * 0.07)
	var eff_pwr := v.max_engine_force * (1.0 + eng_lvl * 0.14)
	var accel_score := clampf((eff_pwr / maxf(v.mass, 500.0)) / 3.8 * 100.0, 22.0, 100.0)
	var grip_score := clampf((v.rear_friction * (1.0 + tire_lvl * 0.09)) / 4.5 * 100.0, 30.0, 100.0)
	var armor_score := clampf((1.25 - v.armor_mult) / 1.0 * 100.0, 28.0, 100.0)
	var hand_score := clampf((v.low_speed_steer_deg / 30.0) * 100.0, 32.0, 100.0)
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
		fg.bg_color = Color(0.32, 0.92, 0.42) if vals[i] >= 75.0 else (Color(0.95, 0.78, 0.18) if vals[i] >= 52.0 else Color(0.95, 0.45, 0.22))

	if _badge_labels.size() >= 4:
		_badge_labels[0].text = _axle_label(v.axle_count)
		_badge_labels[1].text = drive_txt
		var armor_pct := clampi(int(round((1.0 - v.armor_mult) * 100.0 + 35.0)), 25, 100)
		_badge_labels[2].text = "ARMOR %d%%" % armor_pct
		_badge_labels[3].text = "%.1f TONS" % (v.mass / 1000.0)

	var unlocked := SaveManager.is_unlocked(v.id)
	var is_equipped := (v.id == SaveManager.selected_vehicle_id)
	if not unlocked:
		action_btn.text = "BUY (%d COINS)" % v.price
		action_btn.disabled = SaveManager.coins < v.price
		test_drive_btn.text = "LOCKED · BUY TO DRIVE"
		test_drive_btn.disabled = true
	elif is_equipped:
		action_btn.text = "SELECTED ✓"
		action_btn.disabled = false
		test_drive_btn.text = "TEST DRIVE IN DESERT"
		test_drive_btn.disabled = false
	else:
		action_btn.text = "SELECT VEHICLE"
		action_btn.disabled = false
		test_drive_btn.text = "TEST DRIVE IN DESERT"
		test_drive_btn.disabled = false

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
		card.custom_minimum_size = Vector2(212, 118)
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.18, 0.16, 0.10, 0.96) if is_cur else Color(0.09, 0.11, 0.14, 0.92)
		sb.border_width_left = 3 if is_cur else 1
		sb.border_width_top = 3 if is_cur else 1
		sb.border_width_right = 3 if is_cur else 1
		sb.border_width_bottom = 3 if is_cur else 1
		sb.border_color = Color(1.0, 0.80, 0.18, 1.0) if is_cur else (Color(0.32, 0.88, 0.45, 0.55) if equipped else Color(1, 1, 1, 0.18))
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

		# Color bar + axle pips representing vehicle silhouette
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(0, 34)
		swatch.color = paint
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pips := Label.new()
		pips.set_anchors_preset(Control.PRESET_FULL_RECT)
		pips.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pips.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pips.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
		pips.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		pips.add_theme_constant_override("outline_size", 4)
		pips.add_theme_font_size_override("font_size", 15)
		pips.text = "%s  %s" % [_axle_label(v.axle_count), ("●".repeat(v.axle_count))]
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
			st.text = "EQUIPPED"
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
