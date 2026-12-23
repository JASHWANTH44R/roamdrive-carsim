extends Node3D
## AAA Military Desert Garage for RoamDrive.
## Preserves the real 3D Post-Apocalyptic UAZ, coins, ownership, upgrades & deploy flow.
## Features:
##   * Procedural vector military icons & animated green/slate ToggleSwitch controls
##   * Top navigation bar (GARAGE / MISSIONS / UPGRADE / CUSTOMIZE / SETTINGS / PROFILE)
##   * Fullscreen toggle, Driver Profile modal, Missions modal
##   * Authentic Desert FOB 3D showroom with glowing dual-ring turntable & headlights
##   * Fixed forward-looking Interior preview + 360-degree touch/mouse orbit + Horn preview
##   * Real 3D SubViewport thumbnail in the bottom vehicle carousel (UPDATE_ONCE, 0ms/frame!)
##   * Live physics settings: Traction Control, Stability Assist, Auto/Manual Transmission,
##     Camera Shake, Steering Sensitivity, Brake Sensitivity, Soft/Balanced/Stiff Suspension.

const GarageWidgets := preload("res://scripts/garage_widgets.gd")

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
@onready var thumb_vp: SubViewport = $ThumbViewport
@onready var thumb_car: SimCar = $ThumbViewport/ThumbCar
@onready var drag_area: Control = $UI/DragArea

@onready var nav_garage: Button = $UI/TopBar/Row/NavGarage
@onready var nav_missions: Button = $UI/TopBar/Row/NavMissions
@onready var nav_upgrade: Button = $UI/TopBar/Row/NavUpgrade
@onready var nav_customize: Button = $UI/TopBar/Row/NavCustomize
@onready var nav_settings: Button = $UI/TopBar/Row/NavSettings
@onready var nav_profile: Button = $UI/TopBar/Row/NavProfile
@onready var coins_btn: Button = $UI/TopBar/Row/CoinsBtn
@onready var owned_pill: Button = $UI/TopBar/Row/OwnedPill
@onready var fullscreen_btn: Button = $UI/TopBar/Row/FullscreenBtn

@onready var star_slot: Control = $UI/VehicleBanner/StarSlot
@onready var name_label: Label = $UI/VehicleBanner/TitleCol/NameLabel
@onready var sub_label: Label = $UI/VehicleBanner/TitleCol/SubLabel
@onready var desc_label: Label = $UI/LeftColumn/CategoryPanel/VBox/DescLabel
@onready var cat_list: VBoxContainer = $UI/LeftColumn/CategoryPanel/VBox/CatList
@onready var emblem_slot: Control = $UI/LeftColumn/SupplyCard/VBox/EmblemSlot
@onready var supply_ad_btn: Button = $UI/LeftColumn/SupplyCard/VBox/SupplyAdBtn

@onready var view360_btn: Button = $UI/CenterControls/View360Btn
@onready var interior_btn: Button = $UI/CenterControls/InteriorBtn
@onready var sound_btn: Button = $UI/CenterControls/SoundBtn
@onready var quick_label: Label = $UI/CenterControls/QuickLabel
@onready var test_drive_btn: Button = $UI/CenterControls/TestDriveMiniBtn

@onready var stats_tab_btn: Button = $UI/RightPanel/VBox/Tabs/StatsTabBtn
@onready var custom_tab_btn: Button = $UI/RightPanel/VBox/Tabs/CustomTabBtn
@onready var settings_tab_btn: Button = $UI/RightPanel/VBox/Tabs/SettingsTabBtn
@onready var stats_box: VBoxContainer = $UI/RightPanel/VBox/StatsBox
@onready var quick_settings_card: Panel = $UI/RightPanel/VBox/QuickSettingsCard
@onready var qs_toggles: VBoxContainer = $UI/RightPanel/VBox/QuickSettingsCard/VBox/QSToggles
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
@onready var profile_modal: Panel = $UI/ProfileModal
@onready var profile_body: Label = $UI/ProfileModal/VBox/Body

var _all_vehicles: Array[VehicleData] = []
var _filtered: Array[VehicleData] = []
var _active_category := "All"
var _browse_idx := 0
var _active_tab := 0

var _auto_rotate := true
var _interior_view := false
var _dragging := false
var _orbit_yaw := 0.56
var _orbit_pitch := -0.20
var _cur_cam_pos := Vector3(0.0, 0.4, 8.8)
var _cur_pivot_pos := Vector3(0.0, 1.55, 0.0)
var _target_cam_dist := 8.8

var _nav_icons: Array[GarageWidgets.VectorIcon] = []
var _cat_entries: Dictionary = {} # cat -> {"btn": Button, "icon": VectorIcon}
var _stat_bars: Array[Dictionary] = []
var _badge_labels: Array[Label] = []
var _qs_switches: Dictionary = {}
var _set_switches: Dictionary = {}
var _susp_btns: Array[Button] = []
var _thumb_cache: Dictionary = {} # vehicle_id -> ImageTexture
var _thumb_card_rects: Dictionary = {} # vehicle_id -> TextureRect
var _capturing_thumbs := false
var _sound_icon: GarageWidgets.VectorIcon
var _steer_val_lbl: Label
var _brake_val_lbl: Label
var _steer_slider: HSlider
var _brake_slider: HSlider
var _auto_lbl: Label


func _ready() -> void:
	_all_vehicles = SaveManager.get_vehicles()
	_filtered = _all_vehicles.duplicate()
	for i in range(_filtered.size()):
		if _filtered[i].id == SaveManager.selected_vehicle_id:
			_browse_idx = i
			break

	preview_car.set_showcase_mode(true)
	thumb_car.set_showcase_mode(true)

	_decorate_static_ui()
	_build_category_buttons()
	_build_stat_widgets()
	_build_quick_settings()
	_build_paint_swatches()
	_build_settings_panel()
	_set_right_tab(0)

	drag_area.gui_input.connect(_on_drag_area_input)

	# Top nav bar
	nav_garage.pressed.connect(func() -> void: _close_modals(); _set_right_tab(0))
	nav_missions.pressed.connect(func() -> void: _close_modals(); missions_modal.visible = true)
	nav_upgrade.pressed.connect(func() -> void: _close_modals(); _set_right_tab(1))
	nav_customize.pressed.connect(func() -> void: _close_modals(); _set_right_tab(1))
	nav_settings.pressed.connect(func() -> void: _close_modals(); _set_right_tab(2))
	nav_profile.pressed.connect(_open_profile)
	$UI/TopBar/Row/BackBtn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	fullscreen_btn.pressed.connect(_toggle_fullscreen)
	coins_btn.pressed.connect(_request_ad_coins)
	owned_pill.pressed.connect(_open_profile)
	supply_ad_btn.pressed.connect(_request_ad_coins)

	# Modals
	$UI/MissionsModal/VBox/Btns/CloseMissionsBtn.pressed.connect(func() -> void: missions_modal.visible = false)
	$UI/MissionsModal/VBox/Btns/LaunchMissionsBtn.pressed.connect(_on_deploy_pressed)
	$UI/ProfileModal/VBox/CloseProfileBtn.pressed.connect(func() -> void: profile_modal.visible = false)
	$UI/RightPanel/VBox/QuickSettingsCard/VBox/HeaderRow/InfoBtn.pressed.connect(func() -> void: _set_right_tab(2))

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
			# Rotate UAZ to face -Z (where Camera3D looks!) for forward cockpit view
			_orbit_yaw = PI
			_orbit_pitch = -0.04
		else:
			_orbit_yaw = 0.56
			_orbit_pitch = -0.20
		_sync_center_btns()
	)
	sound_btn.pressed.connect(func() -> void:
		SaveManager.set_sound_enabled(not SaveManager.sound_enabled)
		_sync_center_btns()
		if SaveManager.sound_enabled and preview_car.car_audio != null:
			preview_car.car_audio.play_horn_pulse(0.24, true)
	)
	test_drive_btn.pressed.connect(_on_test_drive_pressed)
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
		_recapture_single_thumb(v.id)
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
	call_deferred("_capture_all_thumbnails")


func _exit_tree() -> void:
	if AdManager.ad_reward_earned.is_connected(_on_ad_reward):
		AdManager.ad_reward_earned.disconnect(_on_ad_reward)
	if AdManager.ad_failed.is_connected(_on_ad_failed):
		AdManager.ad_failed.disconnect(_on_ad_failed)
	if SaveManager.coins_changed.is_connected(_on_coins_changed):
		SaveManager.coins_changed.disconnect(_on_coins_changed)
	if SaveManager.settings_changed.is_connected(_sync_settings_ui):
		SaveManager.settings_changed.disconnect(_sync_settings_ui)


func _fmt_int(n: int) -> String:
	var s := str(n)
	if s.length() <= 3:
		return s
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0:
			out = "," + out
		out = s[i] + out
		cnt += 1
	return out


func _close_modals() -> void:
	missions_modal.visible = false
	profile_modal.visible = false


func _open_profile() -> void:
	_close_modals()
	var owned := 0
	for v: VehicleData in _all_vehicles:
		if SaveManager.is_unlocked(v.id):
			owned += 1
	var sel := SaveManager.get_selected_vehicle()
	var sel_name := sel.display_name if sel != null else "Post-Apocalyptic UAZ"
	var terrain_name: String = SaveManager.TERRAIN_NAMES[SaveManager.terrain_mode]
	var susp_name: String = SaveManager.SUSPENSION_NAMES[SaveManager.suspension_preset]
	profile_body.text = (
		"Coins Balance: %s\n" % _fmt_int(SaveManager.coins)
		+ "Vehicles Owned: %d / %d\n" % [owned, _all_vehicles.size()]
		+ "Active Vehicle: %s\n\n" % sel_name
		+ "Best Drift Score: %s\n" % _fmt_int(SaveManager.best_drift_score)
		+ "Best Jump Distance: %.1f m\n\n" % SaveManager.best_jump_meters
		+ "Terrain Mode: %s   |   Suspension: %s\n" % [terrain_name, susp_name]
		+ "Transmission: %s   |   TC: %s   |   Stab: %s" % [
			"AUTO" if SaveManager.auto_transmission else "MANUAL",
			"ON" if SaveManager.traction_control else "OFF",
			"ON" if SaveManager.stability_assist else "OFF",
		]
	)
	profile_modal.visible = true


func _toggle_fullscreen() -> void:
	var cur := DisplayServer.window_get_mode()
	if cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _decorate_static_ui() -> void:
	# Military star emblem beside title
	var star := GarageWidgets.VectorIcon.new()
	star.setup("star_emblem", Color(1.0, 0.82, 0.16), Vector2(54, 54))
	star.set_anchors_preset(Control.PRESET_FULL_RECT)
	star_slot.add_child(star)

	# Supply drop card emblem
	var emb := GarageWidgets.VectorIcon.new()
	emb.setup("coin", Color(1.0, 0.82, 0.16), Vector2(54, 54))
	emb.set_anchors_preset(Control.PRESET_FULL_RECT)
	emblem_slot.add_child(emb)

	# Top nav buttons (icon over label)
	var nav_defs: Array[Dictionary] = [
		{"btn": nav_garage,    "icon": "garage",    "lbl": "GARAGE"},
		{"btn": nav_missions,  "icon": "missions",  "lbl": "MISSIONS"},
		{"btn": nav_upgrade,   "icon": "upgrade",   "lbl": "UPGRADE"},
		{"btn": nav_customize, "icon": "customize", "lbl": "CUSTOMIZE"},
		{"btn": nav_settings,  "icon": "settings",  "lbl": "SETTINGS"},
		{"btn": nav_profile,   "icon": "profile",   "lbl": "PROFILE"},
	]
	_nav_icons.clear()
	for d: Dictionary in nav_defs:
		var b: Button = d["btn"]
		var col := VBoxContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 2)
		var ic := GarageWidgets.VectorIcon.new()
		ic.setup(String(d["icon"]), Color(0.95, 0.96, 0.98), Vector2(24, 24))
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var lb := Label.new()
		lb.text = String(d["lbl"])
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", 11)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(ic)
		col.add_child(lb)
		b.add_child(col)
		b.set_meta("nav_label", lb)
		_nav_icons.append(ic)

	# Fullscreen button icon
	var fs_ic := GarageWidgets.VectorIcon.new()
	fs_ic.setup("fullscreen", Color(0.95, 0.96, 0.98), Vector2(22, 22))
	fs_ic.set_anchors_preset(Control.PRESET_CENTER)
	fs_ic.offset_left = -11
	fs_ic.offset_top = -11
	fs_ic.offset_right = 11
	fs_ic.offset_bottom = 11
	fullscreen_btn.add_child(fs_ic)

	# Bottom center control pill icons
	_fill_pill_btn(view360_btn, "orbit", "360° VIEW")
	_fill_pill_btn(interior_btn, "interior", "INTERIOR")
	_sound_icon = _fill_pill_btn(sound_btn, "sound", "SOUND")
	_fill_pill_btn(test_drive_btn, "wheel", "TEST DRIVE")


func _fill_pill_btn(btn: Button, icon_id: String, text_str: String) -> GarageWidgets.VectorIcon:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	var ic := GarageWidgets.VectorIcon.new()
	ic.setup(icon_id, Color(0.96, 0.96, 0.98), Vector2(20, 20))
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lb := Label.new()
	lb.text = text_str
	lb.add_theme_font_size_override("font_size", 13)
	lb.add_theme_color_override("font_color", Color(0.96, 0.96, 0.98))
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	row.add_child(lb)
	btn.add_child(row)
	btn.set_meta("pill_lbl", lb)
	return ic


func _process(delta: float) -> void:
	if _auto_rotate and not _dragging and not _interior_view:
		_orbit_yaw += 0.28 * delta
	if turntable != null:
		turntable.rotation.y = lerpf(turntable.rotation.y, _orbit_yaw, 1.0 - exp(-9.0 * delta))

	# Dynamic interior driver-seat camera tailored per vehicle archetype
	var cv := _current_vehicle()
	var t_pivot := Vector3(0.0, 1.55, 0.0)
	if _interior_view and cv != null:
		if cv.archetype == "uaz_glb":
			t_pivot = Vector3(-0.38, 2.12, -0.72)
		elif cv.archetype == "buggy":
			t_pivot = Vector3(0.0, 1.58, -0.05)
		elif cv.archetype == "patrol":
			t_pivot = Vector3(0.0, 1.95, -0.35)
		else:
			t_pivot = Vector3(0.0, 2.48, -cv.chassis_length * 0.24)
	var t_cam := Vector3(0.0, 0.0, 0.0) if _interior_view else Vector3(0.0, 0.42, _target_cam_dist)
	var t_fov := 74.0 if _interior_view else 45.0

	_cur_pivot_pos = _cur_pivot_pos.lerp(t_pivot, 1.0 - exp(-6.5 * delta))
	_cur_cam_pos = _cur_cam_pos.lerp(t_cam, 1.0 - exp(-6.5 * delta))
	if camera_pivot != null:
		camera_pivot.position = _cur_pivot_pos
		camera_pivot.rotation.x = lerpf(camera_pivot.rotation.x, _orbit_pitch, 1.0 - exp(-8.0 * delta))
	if camera != null:
		camera.position = _cur_cam_pos
		camera.fov = lerpf(camera.fov, t_fov, 1.0 - exp(-6.0 * delta))


func _on_drag_area_input(event: InputEvent) -> void:
	if missions_modal.visible or profile_modal.visible:
		return
	var dx := 0.0
	var dy := 0.0
	var moved := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		dx = mm.relative.x
		dy = mm.relative.y
		moved = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_dragging = st.pressed
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		dx = sd.relative.x
		dy = sd.relative.y
		moved = true

	if moved:
		_orbit_yaw += dx * 0.0085
		if _interior_view:
			_orbit_yaw = clampf(_orbit_yaw, PI - 0.72, PI + 0.72)
			_orbit_pitch = clampf(_orbit_pitch - dy * 0.004, -0.22, 0.24)
		else:
			_orbit_pitch = clampf(_orbit_pitch - dy * 0.0045, -0.50, -0.05)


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
	var v_lbl := view360_btn.get_meta("pill_lbl") as Label
	if v_lbl != null:
		v_lbl.text = "360° ON" if (_auto_rotate and not _interior_view) else "360° VIEW"
		v_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.22) if (_auto_rotate and not _interior_view) else Color(0.96, 0.96, 0.98))
	var i_lbl := interior_btn.get_meta("pill_lbl") as Label
	if i_lbl != null:
		i_lbl.text = "EXTERIOR" if _interior_view else "INTERIOR"
		i_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.22) if _interior_view else Color(0.96, 0.96, 0.98))
	var s_lbl := sound_btn.get_meta("pill_lbl") as Label
	if s_lbl != null:
		s_lbl.text = "SOUND" if SaveManager.sound_enabled else "MUTED"
		s_lbl.add_theme_color_override("font_color", Color(0.96, 0.96, 0.98) if SaveManager.sound_enabled else Color(1.0, 0.44, 0.36))
	if _sound_icon != null:
		_sound_icon.icon_id = "sound" if SaveManager.sound_enabled else "sound_off"
		_sound_icon.queue_redraw()


func _build_category_buttons() -> void:
	for ch in cat_list.get_children():
		ch.queue_free()
	_cat_entries.clear()

	for cat: String in SaveManager.CATEGORIES:
		var count := SaveManager.get_vehicles_by_category(cat).size()
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 48)
		btn.focus_mode = Control.FOCUS_NONE
		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12
		row.offset_right = -12
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		var ic := GarageWidgets.VectorIcon.new()
		var ic_id := "all_grid" if cat == "All" else ("armored" if cat.contains("Armor") else ("tanker" if cat.contains("Tank") else ("truck" if cat.contains("Truck") else "suv")))
		ic.setup(ic_id, Color(0.95, 0.96, 0.98), Vector2(22, 22))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var lbl := Label.new()
		lbl.text = "All Vehicles" if cat == "All" else cat
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cnt_lbl := Label.new()
		cnt_lbl.text = "(%d)" % count
		cnt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cnt_lbl.add_theme_font_size_override("font_size", 15)
		cnt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		row.add_child(lbl)
		row.add_child(cnt_lbl)
		btn.add_child(row)
		var captured_cat := cat
		btn.pressed.connect(func() -> void: _apply_category(captured_cat, false))
		cat_list.add_child(btn)
		_cat_entries[cat] = {"btn": btn, "icon": ic, "lbl": lbl, "cnt": cnt_lbl}


func _build_stat_widgets() -> void:
	for ch in stats_box.get_children():
		ch.queue_free()
	_stat_bars.clear()
	_badge_labels.clear()

	var stat_defs: Array[Dictionary] = [
		{"lbl": "Top Speed",    "icon": "speed"},
		{"lbl": "Acceleration", "icon": "accel"},
		{"lbl": "Offroad Grip", "icon": "grip"},
		{"lbl": "Durability",   "icon": "shield"},
		{"lbl": "Handling",     "icon": "wheel"},
	]
	for sd: Dictionary in stat_defs:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		var ic := GarageWidgets.VectorIcon.new()
		ic.setup(String(sd["icon"]), Color(0.96, 0.84, 0.34), Vector2(18, 18))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var lbl := Label.new()
		lbl.text = String(sd["lbl"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
		var val_lbl := Label.new()
		val_lbl.text = "0"
		val_lbl.add_theme_font_size_override("font_size", 14)
		val_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.24))
		top.add_child(ic)
		top.add_child(lbl)
		top.add_child(val_lbl)
		col.add_child(top)

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 12)
		pb.show_percentage = false
		pb.max_value = 100.0
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.14, 0.16, 0.20, 0.95)
		bg.set_corner_radius_all(6)
		var fg := StyleBoxFlat.new()
		fg.bg_color = Color(0.32, 0.92, 0.36, 1.0)
		fg.set_corner_radius_all(6)
		pb.add_theme_stylebox_override("background", bg)
		pb.add_theme_stylebox_override("fill", fg)
		col.add_child(pb)

		stats_box.add_child(col)
		_stat_bars.append({"bar": pb, "val": val_lbl, "fill": fg})

	var badge_icons: Array[String] = ["axle", "grip", "shield", "weight"]
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	for i in range(4):
		var pan := PanelContainer.new()
		pan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.11, 0.12, 0.15, 0.96)
		sb.border_color = Color(0.95, 0.78, 0.2, 0.38)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		pan.add_theme_stylebox_override("panel", sb)
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 2)
		var ic := GarageWidgets.VectorIcon.new()
		ic.setup(badge_icons[i], Color(0.96, 0.84, 0.34), Vector2(20, 20))
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var b_lbl := Label.new()
		b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b_lbl.custom_minimum_size = Vector2(0, 32)
		b_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b_lbl.add_theme_font_size_override("font_size", 11)
		b_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
		vb.add_child(ic)
		vb.add_child(b_lbl)
		pan.add_child(vb)
		grid.add_child(pan)
		_badge_labels.append(b_lbl)
	stats_box.add_child(grid)


func _build_quick_settings() -> void:
	for ch in qs_toggles.get_children():
		ch.queue_free()
	_qs_switches.clear()

	var defs: Array[Dictionary] = [
		{"key": "tc",    "label": "Traction Control", "icon": "traction"},
		{"key": "stab",  "label": "Stability Assist", "icon": "stability"},
		{"key": "auto",  "label": "Auto Transmission","icon": "transmission"},
		{"key": "shake", "label": "Camera Shake",     "icon": "shake"},
	]
	for d: Dictionary in defs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := GarageWidgets.VectorIcon.new()
		ic.setup(String(d["icon"]), Color(0.86, 0.88, 0.90), Vector2(18, 18))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var lbl := Label.new()
		lbl.text = String(d["label"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
		var sw := GarageWidgets.ToggleSwitch.new()
		var k := String(d["key"])
		sw.toggled.connect(func(v: bool) -> void: _set_setting_val(k, v))
		row.add_child(ic)
		row.add_child(lbl)
		row.add_child(sw)
		qs_toggles.add_child(row)
		_qs_switches[k] = sw


func _build_settings_panel() -> void:
	for ch in settings_box.get_children():
		ch.queue_free()
	_set_switches.clear()
	_susp_btns.clear()

	var toggle_defs: Array[Dictionary] = [
		{"key": "tc",    "label": "Traction Control", "icon": "traction"},
		{"key": "stab",  "label": "Stability Assist", "icon": "stability"},
		{"key": "auto",  "label": "Transmission",     "icon": "transmission"},
		{"key": "shake", "label": "Camera Shake",     "icon": "shake"},
	]
	for d: Dictionary in toggle_defs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := GarageWidgets.VectorIcon.new()
		ic.setup(String(d["icon"]), Color(0.96, 0.84, 0.34), Vector2(18, 18))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var lbl := Label.new()
		lbl.text = String(d["label"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 15)
		row.add_child(ic)
		row.add_child(lbl)
		if String(d["key"]) == "auto":
			_auto_lbl = Label.new()
			_auto_lbl.add_theme_font_size_override("font_size", 13)
			_auto_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.24))
			row.add_child(_auto_lbl)
		var sw := GarageWidgets.ToggleSwitch.new()
		var k := String(d["key"])
		sw.toggled.connect(func(v: bool) -> void: _set_setting_val(k, v))
		row.add_child(sw)
		settings_box.add_child(row)
		_set_switches[k] = sw

	settings_box.add_child(HSeparator.new())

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

	# Suspension segmented buttons (SOFT | BALANCED | STIFF)
	var su_lbl := Label.new()
	su_lbl.text = "Suspension Configuration"
	su_lbl.add_theme_font_size_override("font_size", 15)
	su_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22))
	settings_box.add_child(su_lbl)

	var su_row := HBoxContainer.new()
	su_row.add_theme_constant_override("separation", 6)
	for i in range(SaveManager.SUSPENSION_NAMES.size()):
		var sb := Button.new()
		sb.text = SaveManager.SUSPENSION_NAMES[i].to_upper()
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 38)
		sb.focus_mode = Control.FOCUS_NONE
		sb.add_theme_font_size_override("font_size", 13)
		var preset_i := i
		sb.pressed.connect(func() -> void: SaveManager.set_suspension_preset(preset_i))
		su_row.add_child(sb)
		_susp_btns.append(sb)
	settings_box.add_child(su_row)

	var reset_btn := Button.new()
	reset_btn.text = "RESET HANDLING TUNING"
	reset_btn.custom_minimum_size = Vector2(0, 38)
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.add_theme_font_size_override("font_size", 13)
	reset_btn.pressed.connect(func() -> void:
		SaveManager.set_traction_control(true)
		SaveManager.set_stability_assist(true)
		SaveManager.set_auto_transmission(true)
		SaveManager.set_camera_shake_enabled(true)
		SaveManager.set_steer_sensitivity(1.0)
		SaveManager.set_brake_sensitivity(1.0)
		SaveManager.set_suspension_preset(1)
	)
	settings_box.add_child(reset_btn)


func _set_setting_val(key: String, val: bool) -> void:
	match key:
		"tc": SaveManager.set_traction_control(val)
		"stab": SaveManager.set_stability_assist(val)
		"auto": SaveManager.set_auto_transmission(val)
		"shake": SaveManager.set_camera_shake_enabled(val)


func _sync_settings_ui() -> void:
	var state_map: Dictionary = {
		"tc": SaveManager.traction_control,
		"stab": SaveManager.stability_assist,
		"auto": SaveManager.auto_transmission,
		"shake": SaveManager.camera_shake_enabled,
	}
	for k: String in ["tc", "stab", "auto", "shake"]:
		if _qs_switches.has(k):
			(_qs_switches[k] as GarageWidgets.ToggleSwitch).set_state(bool(state_map[k]))
		if _set_switches.has(k):
			(_set_switches[k] as GarageWidgets.ToggleSwitch).set_state(bool(state_map[k]))
	if _auto_lbl != null:
		_auto_lbl.text = "AUTO" if SaveManager.auto_transmission else "MANUAL"
	if _steer_slider != null:
		_steer_slider.set_value_no_signal(SaveManager.steer_sensitivity)
	if _steer_val_lbl != null:
		_steer_val_lbl.text = "%.2f×" % SaveManager.steer_sensitivity
	if _brake_slider != null:
		_brake_slider.set_value_no_signal(SaveManager.brake_sensitivity)
	if _brake_val_lbl != null:
		_brake_val_lbl.text = "%.2f×" % SaveManager.brake_sensitivity
	for i in range(_susp_btns.size()):
		var act := (i == SaveManager.suspension_preset)
		_susp_btns[i].add_theme_stylebox_override("normal", _tab_style(act))
		_susp_btns[i].add_theme_stylebox_override("hover", _tab_style(act))
		_susp_btns[i].add_theme_color_override("font_color", Color(0.08, 0.06, 0.02) if act else Color(0.92, 0.94, 0.96))
	if not _filtered.is_empty():
		_update_stats_only()


func _build_paint_swatches() -> void:
	for ch in swatch_row.get_children():
		ch.queue_free()
	for sw: Color in PAINT_SWATCHES:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 36)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = sw
		sb.border_color = Color(1, 1, 1, 0.5)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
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
			_recapture_single_thumb(v.id)
			_rebuild_cards()
		)
		swatch_row.add_child(btn)


func _set_right_tab(tab_idx: int) -> void:
	_active_tab = tab_idx
	stats_box.visible = (tab_idx == 0)
	quick_settings_card.visible = (tab_idx == 0)
	custom_box.visible = (tab_idx == 1)
	settings_box.visible = (tab_idx == 2)

	var tabs: Array[Button] = [stats_tab_btn, custom_tab_btn, settings_tab_btn]
	for i in range(tabs.size()):
		var act := (i == tab_idx)
		tabs[i].add_theme_stylebox_override("normal", _tab_style(act))
		tabs[i].add_theme_stylebox_override("hover", _tab_style(act))
		tabs[i].add_theme_color_override("font_color", Color(0.08, 0.06, 0.02) if act else Color(0.92, 0.94, 0.96))

	var navs: Array[Button] = [nav_garage, nav_missions, nav_upgrade, nav_customize, nav_settings, nav_profile]
	var nav_act: Array[bool] = [tab_idx == 0, false, tab_idx == 1, tab_idx == 1, tab_idx == 2, false]
	for i in range(navs.size()):
		var a := nav_act[i]
		navs[i].add_theme_stylebox_override("normal", _nav_style(a))
		navs[i].add_theme_stylebox_override("hover", _nav_style(a))
		var fg := Color(0.08, 0.06, 0.02) if a else Color(0.95, 0.96, 0.98)
		if i < _nav_icons.size():
			_nav_icons[i].set_tint(fg)
		var lb := navs[i].get_meta("nav_label") as Label
		if lb != null:
			lb.add_theme_color_override("font_color", fg)


func _tab_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.98, 0.78, 0.14, 1.0) if active else Color(0.14, 0.16, 0.20, 0.94)
	sb.set_corner_radius_all(8)
	return sb


func _nav_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.98, 0.78, 0.14, 1.0) if active else Color(0.0, 0.0, 0.0, 0.0)
	sb.border_width_bottom = 3 if active else 0
	sb.border_color = Color(1.0, 0.92, 0.48, 1.0)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	return sb


func _cat_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.98, 0.78, 0.14, 1.0) if active else Color(0.10, 0.12, 0.15, 0.9)
	sb.border_color = Color(1.0, 0.92, 0.52, 1.0) if active else Color(1, 1, 1, 0.16)
	sb.border_width_left = 3 if active else 1
	sb.border_width_top = 2 if active else 1
	sb.border_width_right = 2 if active else 1
	sb.border_width_bottom = 2 if active else 1
	sb.set_corner_radius_all(8)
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
	for k: Variant in _cat_entries.keys():
		var ks := String(k)
		var entry: Dictionary = _cat_entries[k]
		var is_act := (ks == cat)
		var b: Button = entry["btn"]
		b.add_theme_stylebox_override("normal", _cat_style(is_act))
		b.add_theme_stylebox_override("hover", _cat_style(is_act))
		var fg := Color(0.08, 0.06, 0.02) if is_act else Color(0.92, 0.94, 0.96)
		(entry["icon"] as GarageWidgets.VectorIcon).set_tint(fg)
		(entry["lbl"] as Label).add_theme_color_override("font_color", fg)
		(entry["cnt"] as Label).add_theme_color_override("font_color", fg)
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
		SaveManager.test_drive_vehicle_id = ""
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_test_drive_pressed() -> void:
	var v := _current_vehicle()
	if v != null:
		if SaveManager.is_unlocked(v.id):
			SaveManager.select_vehicle(v.id)
			SaveManager.test_drive_vehicle_id = ""
		else:
			SaveManager.test_drive_vehicle_id = v.id
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _request_ad_coins() -> void:
	supply_ad_btn.text = "LOADING..."
	AdManager.request_rewarded_coins(250)


func _on_ad_reward(amount: int) -> void:
	supply_ad_btn.text = "FREE +%d COINS" % amount
	_refresh()


func _on_ad_failed(reason: String) -> void:
	supply_ad_btn.text = reason


func _on_coins_changed(_c: int) -> void:
	coins_btn.text = "%s  +" % _fmt_int(SaveManager.coins)
	_refresh()


func _capture_all_thumbnails() -> void:
	if _capturing_thumbs or thumb_vp == null or thumb_car == null:
		return
	_capturing_thumbs = true
	var thumb_cam := thumb_vp.get_node_or_null("ThumbCam") as Camera3D
	for v: VehicleData in _all_vehicles:
		if not is_inside_tree():
			break
		var cfg := SaveManager.get_vehicle_config(v.id)
		thumb_car.apply_vehicle_config(cfg)
		if thumb_cam != null:
			var d := clampf(v.chassis_length * 1.15 + 1.4, 5.8, 10.6)
			thumb_cam.position = Vector3(0.0, d * 0.40, d)
		thumb_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			break
		var img := thumb_vp.get_texture().get_image()
		if img != null and not img.is_empty():
			var tex := ImageTexture.create_from_image(img)
			_thumb_cache[v.id] = tex
			if _thumb_card_rects.has(v.id):
				var tr := _thumb_card_rects[v.id] as TextureRect
				if is_instance_valid(tr):
					tr.texture = tex
	_capturing_thumbs = false


func _recapture_single_thumb(vid: String) -> void:
	if _capturing_thumbs or thumb_vp == null or thumb_car == null:
		return
	var v := SaveManager.get_vehicle(vid)
	if v == null:
		return
	_capturing_thumbs = true
	var thumb_cam := thumb_vp.get_node_or_null("ThumbCam") as Camera3D
	thumb_car.apply_vehicle_config(SaveManager.get_vehicle_config(vid))
	if thumb_cam != null:
		var d := clampf(v.chassis_length * 1.15 + 1.4, 5.8, 10.6)
		thumb_cam.position = Vector3(0.0, d * 0.40, d)
	thumb_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if is_inside_tree():
		var img := thumb_vp.get_texture().get_image()
		if img != null and not img.is_empty():
			var tex := ImageTexture.create_from_image(img)
			_thumb_cache[vid] = tex
			if _thumb_card_rects.has(vid):
				var tr := _thumb_card_rects[vid] as TextureRect
				if is_instance_valid(tr):
					tr.texture = tex
	_capturing_thumbs = false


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

	var owned := 0
	for av: VehicleData in _all_vehicles:
		if SaveManager.is_unlocked(av.id):
			owned += 1
	owned_pill.text = "%d / %d" % [owned, _all_vehicles.size()]

	_target_cam_dist = clampf(v.chassis_length * 1.42 + 1.65, 8.2, 13.8)
	coins_btn.text = "%s  +" % _fmt_int(SaveManager.coins)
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
		action_btn.text = "BUY (%s COINS)" % _fmt_int(v.price)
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
	_thumb_card_rects.clear()

	for i in range(_filtered.size()):
		var v := _filtered[i]
		var is_cur := (i == _browse_idx)
		var unlocked := SaveManager.is_unlocked(v.id)
		var equipped := (v.id == SaveManager.selected_vehicle_id)
		var paint := SaveManager.get_paint_color(v.id)

		var card := Button.new()
		card.custom_minimum_size = Vector2(226, 128)
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.focus_mode = Control.FOCUS_NONE

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.16, 0.14, 0.08, 0.98) if is_cur else Color(0.08, 0.10, 0.13, 0.94)
		sb.border_color = Color(1.0, 0.82, 0.16, 1.0) if is_cur else (Color(0.32, 0.88, 0.45, 0.65) if equipped else Color(1, 1, 1, 0.2))
		sb.set_border_width_all(3 if is_cur else 1)
		sb.set_corner_radius_all(12)
		card.add_theme_stylebox_override("normal", sb)
		card.add_theme_stylebox_override("hover", sb)
		card.add_theme_stylebox_override("pressed", sb)

		var vbox := VBoxContainer.new()
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.offset_left = 7
		vbox.offset_right = -7
		vbox.offset_top = 7
		vbox.offset_bottom = -6
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 3)

		# Real unique per-vehicle 3D thumbnail preview!
		var preview_wrap := Control.new()
		preview_wrap.custom_minimum_size = Vector2(0, 74)
		preview_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var bg_tint := ColorRect.new()
		bg_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_tint.color = Color(paint.r * 0.55, paint.g * 0.55, paint.b * 0.55, 1.0)
		bg_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview_wrap.add_child(bg_tint)

		var tr := TextureRect.new()
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		if _thumb_cache.has(v.id):
			tr.texture = _thumb_cache[v.id]
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview_wrap.add_child(tr)
		_thumb_card_rects[v.id] = tr

		if equipped:
			var chk := GarageWidgets.VectorIcon.new()
			chk.setup("check", Color(1, 1, 1), Vector2(22, 22))
			chk.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			chk.offset_left = -26
			chk.offset_top = 4
			chk.offset_right = -4
			chk.offset_bottom = 26
			preview_wrap.add_child(chk)
		vbox.add_child(preview_wrap)

		var nm := Label.new()
		nm.text = v.display_name
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 14)
		nm.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68) if is_cur else Color(0.95, 0.95, 0.96))
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(nm)

		var st := Label.new()
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st.add_theme_font_size_override("font_size", 12)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if equipped:
			st.text = "EQUIPPED"
			st.add_theme_color_override("font_color", Color(0.36, 0.98, 0.52))
		elif unlocked:
			st.text = "OWNED · %s" % v.category
			st.add_theme_color_override("font_color", Color(0.62, 0.86, 1.0))
		else:
			st.text = "%s COINS" % _fmt_int(v.price)
			st.add_theme_color_override("font_color", Color(1.0, 0.82, 0.24))
		vbox.add_child(st)

		card.add_child(vbox)
		var idx := i
		card.pressed.connect(func() -> void:
			_browse_idx = idx
			_refresh()
		)
		card_row.add_child(card)
