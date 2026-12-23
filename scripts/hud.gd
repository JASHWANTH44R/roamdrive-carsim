extends CanvasLayer
class_name DriveHud
## ROAMDRIVE — Complete Military Desert Warfare In-Game HUD & Multi-Touch Controls.
## Includes: circular radar minimap (+ zoom & full-screen GPS map), live heading
## compass tape, Mission Card with timer & objectives, curved MilitaryDashboard
## (RPM/Speed/Fuel/Engine Temp/4x4), Terrain Mode selector (SAND/ROCK/MUD/AUTO),
## steering wheel, metallic pedals, D/N/R/P/M selector & aircraft attack warnings.

signal camera_switch_pressed
signal reset_pressed
signal repair_pressed
signal awd_toggled(enabled: bool)
signal diff_lock_toggled(enabled: bool)
signal drift_assist_toggled(enabled: bool)
signal headlights_pressed
signal high_beam_pressed
signal indicator_pressed(mode: int)
signal engine_toggle_pressed
signal horn_changed(active: bool)
signal gear_mode_selected(mode: String)
signal manual_shift_pressed(delta_gear: int)
signal garage_requested
signal main_menu_requested
signal restart_from_start_pressed
signal mission_completed(title: String, coins_reward: int)

const HudWidgets := preload("res://scripts/hud_widgets.gd")

const MISSIONS: Array[Dictionary] = [
	{"title": "Reach the Radar Base",  "pos": Vector2(124.0, 18.0),    "time": 180.0, "reward": 180},
	{"title": "Cross Canyon Bridge",   "pos": Vector2(-185.0, 66.0),   "time": 180.0, "reward": 200},
	{"title": "Scout Moon Craters",    "pos": Vector2(180.0, -142.0),  "time": 210.0, "reward": 220},
	{"title": "Enter the Cave Tunnel", "pos": Vector2(170.0, 162.0),   "time": 210.0, "reward": 250},
	{"title": "Conquer the Sand Dunes","pos": Vector2(-170.0, -145.0), "time": 210.0, "reward": 240},
]

@onready var pause_anchor: Control = $Root/BrandRow/PauseAnchor
@onready var mission_title: Label = $Root/MissionCard/VBox/MissionTitle
@onready var obj1_lbl: Label = $Root/MissionCard/VBox/Obj1
@onready var obj2_lbl: Label = $Root/MissionCard/VBox/Obj2
@onready var zone_label: Label = $Root/MissionCard/VBox/BottomRow/ZoneLabel
@onready var timer_label: Label = $Root/MissionCard/VBox/BottomRow/TimerLabel

@onready var compass_anchor: Control = $Root/CompassAnchor
@onready var gps_pill: Label = $Root/GpsPill
@onready var fuel_lbl: Label = $Root/TopStatusRow/FuelPill/Label
@onready var fuel_bar: ProgressBar = $Root/TopStatusRow/FuelPill/FuelBar
@onready var damage_lbl: Label = $Root/TopStatusRow/DamagePill/Label
@onready var health_bar: ProgressBar = $Root/TopStatusRow/DamagePill/HealthBar
@onready var coins_label: Label = $Root/TopStatusRow/CoinsPill/CoinsLabel

@onready var minimap: Minimap = $Root/MinimapWrap/Minimap
@onready var full_map_modal: Panel = $Root/FullMapModal
@onready var full_map: Minimap = $Root/FullMapModal/FullMap

@onready var right_quick_anchor: Control = $Root/RightQuickAnchor
@onready var left_buttons: Control = $Root/LeftButtons
@onready var awd_tile_btn: Button = $Root/AwdTileBtn
@onready var gear_box: VBoxContainer = $Root/GearSelectorPanel/GearBox
@onready var terrain_bar: HBoxContainer = $Root/TerrainBar
@onready var dash_anchor: Control = $Root/DashAnchor
@onready var bottom_center_buttons: Control = $Root/BottomCenterButtons
@onready var steer_wheel_anchor: Control = $Root/SteerWheelAnchor
@onready var fallback_steer: Control = $Root/FallbackSteer
@onready var fallback_left_btn: Panel = $Root/FallbackSteer/LeftBtn
@onready var fallback_right_btn: Panel = $Root/FallbackSteer/RightBtn
@onready var handbrake_anchor: Control = $Root/HandbrakeAnchor
@onready var pedals_anchor: Control = $Root/PedalsAnchor

@onready var total_score_label: Label = $Root/TelemetryStrip/TotalScoreLabel
@onready var storm_badge: Label = $Root/TelemetryStrip/StormBadge
@onready var active_drift_label: Label = $Root/TelemetryStrip/ActiveDriftLabel
@onready var popup_label: Label = $Root/TelemetryStrip/PopupLabel
@onready var attack_banner: Panel = $Root/AttackBanner
@onready var attack_title: Label = $Root/AttackBanner/TitleLabel
@onready var attack_sub: Label = $Root/AttackBanner/SubLabel
@onready var escape_bar: ProgressBar = $Root/AttackBanner/EscapeBar

# Live control outputs read by main.gd
var steer_value := 0.0
var steer_left_down := false
var steer_right_down := false
var gas_down := false
var brake_down := false
var handbrake_down := false
var horn_down := false

const MOUSE_POINTER := 100000

var _wheel_ctrl: HudWidgets.SteeringWheelControl
var _dashboard: HudWidgets.MilitaryDashboard
var _compass: HudWidgets.CompassTape
var _gas_pedal: HudWidgets.MetallicPedal
var _brake_pedal: HudWidgets.MetallicPedal
var _threat_overlay: HudWidgets.ThreatOverlay

var _icon_buttons: Dictionary = {}
var _touch_targets: Dictionary = {}
var _target_order: Array[String] = []
var _pointers: Dictionary = {}
var _active: Dictionary = {}
var _gear_btns: Dictionary = {}
var _terrain_btns: Array[Button] = []
var _manual_row: HBoxContainer

var _hp_fill_style: StyleBoxFlat
var _popup_timer := 0.0
var _paused := false
var _pause_overlay: Control
var _settings_panel: SettingsPanel
var _destroyed_overlay: Control
var _destroyed_sub: Label

var _cur_hp := 100.0
var _cur_fuel := 100.0
var _cur_temp := 0.30
var _cur_awd := true
var _mission_idx := 0
var _mission_time_left := 180.0
var _custom_waypoint := Vector2.ZERO
var _using_custom_wp := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_widgets()
	_build_gear_selector()
	_build_terrain_selector()
	_build_pause_menu()
	_build_destroyed_overlay()

	var hp_base := health_bar.get_theme_stylebox("fill")
	if hp_base is StyleBoxFlat:
		_hp_fill_style = (hp_base as StyleBoxFlat).duplicate() as StyleBoxFlat
		health_bar.add_theme_stylebox_override("fill", _hp_fill_style)

	$Root/MinimapWrap/ZoomInBtn.pressed.connect(func() -> void: minimap.zoom_in())
	$Root/MinimapWrap/ZoomOutBtn.pressed.connect(func() -> void: minimap.zoom_out())
	$Root/MinimapWrap/ExpandMapBtn.pressed.connect(func() -> void: full_map_modal.visible = true)
	$Root/FullMapModal/Header/CloseMapBtn.pressed.connect(func() -> void: full_map_modal.visible = false)
	full_map.waypoint_selected.connect(func(wp: Vector2, label_name: String) -> void:
		_custom_waypoint = wp
		_using_custom_wp = true
		minimap.set_mission_target(wp, true)
		full_map.set_mission_target(wp, true)
		show_race_toast("GPS SET: %s" % label_name.to_upper(), Color(1.0, 0.86, 0.20))
		full_map_modal.visible = false
	)
	awd_tile_btn.pressed.connect(func() -> void: awd_toggled.emit(true))

	_start_mission(0)
	SaveManager.settings_changed.connect(_apply_settings)
	_apply_settings()


func _exit_tree() -> void:
	if SaveManager.settings_changed.is_connected(_apply_settings):
		SaveManager.settings_changed.disconnect(_apply_settings)


func _build_widgets() -> void:
	# 1. Full-screen aircraft threat markers & direction arcs (underneath HUD)
	_threat_overlay = HudWidgets.ThreatOverlay.new()
	_threat_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_threat_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_threat_overlay.visible = false
	$Root.add_child(_threat_overlay)
	$Root.move_child(_threat_overlay, 0)

	# 2. Top-left Pause button
	var pause_btn := _make_icon_btn("pause", "settings", Vector2(0, 0), 54.0, pause_anchor)
	_register_target("pause", pause_btn)

	# 3. Top-center Military Compass Tape
	_compass = HudWidgets.CompassTape.new()
	_compass.set_anchors_preset(Control.PRESET_FULL_RECT)
	_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass_anchor.add_child(_compass)

	# 4. Bottom-center Curved Military Dashboard
	_dashboard = HudWidgets.MilitaryDashboard.new()
	_dashboard.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dashboard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dash_anchor.add_child(_dashboard)

	# 5. Bottom-left Realistic Steering Wheel
	_wheel_ctrl = HudWidgets.SteeringWheelControl.new()
	_wheel_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wheel_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheel_ctrl.steer_changed.connect(func(v: float) -> void: steer_value = v)
	steer_wheel_anchor.add_child(_wheel_ctrl)

	# 6. Bottom-right Enlarged Metallic Pedals (generous 48px separation!)
	_brake_pedal = HudWidgets.MetallicPedal.new()
	_brake_pedal.pedal_kind = "brake"
	_brake_pedal.position = Vector2(10, 86)
	_brake_pedal.size = Vector2(182, 268)
	_brake_pedal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pedals_anchor.add_child(_brake_pedal)

	_gas_pedal = HudWidgets.MetallicPedal.new()
	_gas_pedal.pedal_kind = "gas"
	_gas_pedal.position = Vector2(240, 6)
	_gas_pedal.size = Vector2(212, 348)
	_gas_pedal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pedals_anchor.add_child(_gas_pedal)

	# 7. Enlarged Handbrake button tucked cleanly between Dashboard & Brake pedal
	var hb := _make_icon_btn("handbrake", "handbrake", Vector2(0, 0), 82.0, handbrake_anchor)
	_register_target("handbrake", hb)

	# 8. Left-edge vertical automotive icons (enlarged 74px touch buttons!)
	var left_specs := [
		["camera", "camera", 0],
		["horn", "horn", 80],
		["headlight", "headlight", 160],
		["highbeam", "highbeam", 240],
	]
	for sp in left_specs:
		var btn := _make_icon_btn(sp[0], sp[1], Vector2(2, sp[2]), 74.0, left_buttons)
		_register_target(sp[0], btn)

	# 9. Right-edge quick utility icons beside minimap (72px touch buttons!)
	var right_specs := [
		["difflock", "difflock", 0],
		["repair", "repair", 78],
		["recover", "recover", 156],
		["engine", "engine", 234],
	]
	for sp in right_specs:
		var btn := _make_icon_btn(sp[0], sp[1], Vector2(2, sp[2]), 72.0, right_quick_anchor)
		_register_target(sp[0], btn)

	# 10. Bottom-center Indicators & Hazard (70px buttons clear of wheel & dashboard!)
	var btm_specs := [
		["ind_left", "left"],
		["hazard", "hazard"],
		["ind_right", "right"],
	]
	for i in range(btm_specs.size()):
		var sp: Array = btm_specs[i]
		var btn := _make_icon_btn(sp[0], sp[1], Vector2(i * 76.0, 2.0), 70.0, bottom_center_buttons)
		_register_target(sp[0], btn)

	_register_target("brake", _brake_pedal)
	_register_target("gas", _gas_pedal)
	_register_target("steer_left", fallback_left_btn)
	_register_target("steer_right", fallback_right_btn)


func _make_icon_btn(action: String, icon_name: String, pos: Vector2, sz: float, parent: Control) -> HudWidgets.CircleIconButton:
	var btn := HudWidgets.CircleIconButton.new()
	btn.icon_name = icon_name
	btn.position = pos
	btn.size = Vector2(sz, sz)
	btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(btn)
	_icon_buttons[action] = btn
	return btn


func _register_target(action: String, ctrl: Control) -> void:
	_touch_targets[action] = ctrl
	_target_order.append(action)
	_active[action] = false


func _build_gear_selector() -> void:
	var gear_normal := StyleBoxFlat.new()
	gear_normal.bg_color = Color(0.08, 0.10, 0.13, 0.92)
	gear_normal.border_color = Color(0.60, 0.64, 0.70, 0.45)
	gear_normal.set_border_width_all(1)
	gear_normal.set_corner_radius_all(8)

	var gear_pressed := gear_normal.duplicate() as StyleBoxFlat
	gear_pressed.bg_color = Color(0.24, 0.22, 0.12, 0.98)
	gear_pressed.border_color = Color(1.0, 0.84, 0.22, 0.98)

	for mode: String in ["D", "N", "R", "P", "M"]:
		var btn := Button.new()
		btn.text = mode
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 25)
		btn.add_theme_stylebox_override("normal", gear_normal)
		btn.add_theme_stylebox_override("hover", gear_normal)
		btn.add_theme_stylebox_override("pressed", gear_pressed)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func() -> void: gear_mode_selected.emit(mode))
		gear_box.add_child(btn)
		_gear_btns[mode] = btn

	_manual_row = HBoxContainer.new()
	_manual_row.visible = false
	_manual_row.add_theme_constant_override("separation", 4)
	var minus_btn := Button.new()
	minus_btn.text = "-"
	minus_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	minus_btn.add_theme_stylebox_override("normal", gear_normal)
	minus_btn.focus_mode = Control.FOCUS_NONE
	minus_btn.pressed.connect(func() -> void: manual_shift_pressed.emit(-1))
	var plus_btn := Button.new()
	plus_btn.text = "+"
	plus_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plus_btn.add_theme_stylebox_override("normal", gear_normal)
	plus_btn.focus_mode = Control.FOCUS_NONE
	plus_btn.pressed.connect(func() -> void: manual_shift_pressed.emit(1))
	_manual_row.add_child(minus_btn)
	_manual_row.add_child(plus_btn)
	gear_box.add_child(_manual_row)


func _build_terrain_selector() -> void:
	for ch in terrain_bar.get_children():
		ch.queue_free()
	_terrain_btns.clear()
	var icons: Array[String] = ["SAND", "ROCK", "MUD", "AUTO"]
	for i in range(icons.size()):
		var btn := Button.new()
		btn.text = icons[i]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 15)
		btn.focus_mode = Control.FOCUS_NONE
		var mode_i := i
		btn.pressed.connect(func() -> void:
			SaveManager.set_terrain_mode(mode_i)
			show_race_toast("TERRAIN MODE: %s" % icons[mode_i], Color(1.0, 0.84, 0.22))
			_sync_terrain_ui()
		)
		terrain_bar.add_child(btn)
		_terrain_btns.append(btn)
	_sync_terrain_ui()


func _sync_terrain_ui() -> void:
	var cur := SaveManager.terrain_mode
	for i in range(_terrain_btns.size()):
		var act := (i == cur)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.28, 0.22, 0.08, 0.96) if act else Color(0.06, 0.07, 0.09, 0.86)
		sb.border_width_left = 2 if act else 1
		sb.border_width_top = 2 if act else 1
		sb.border_width_right = 2 if act else 1
		sb.border_width_bottom = 3 if act else 1
		sb.border_color = Color(1.0, 0.82, 0.18, 1.0) if act else Color(1, 1, 1, 0.22)
		sb.corner_radius_top_left = 8
		sb.corner_radius_top_right = 8
		sb.corner_radius_bottom_left = 8
		sb.corner_radius_bottom_right = 8
		_terrain_btns[i].add_theme_stylebox_override("normal", sb)
		_terrain_btns[i].add_theme_stylebox_override("hover", sb)
		_terrain_btns[i].add_theme_color_override("font_color", Color(1.0, 0.86, 0.22) if act else Color(0.92, 0.94, 0.96))


func _start_mission(idx: int) -> void:
	_mission_idx = idx % MISSIONS.size()
	var m: Dictionary = MISSIONS[_mission_idx]
	_mission_time_left = float(m["time"])
	_using_custom_wp = false
	mission_title.text = String(m["title"])
	if minimap != null:
		minimap.set_mission_target(m["pos"], true)
	if full_map != null:
		full_map.set_mission_target(m["pos"], true)


func _build_pause_menu() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_pause_overlay as ColorRect).color = Color(0.02, 0.04, 0.08, 0.74)
	_pause_overlay.visible = false
	_pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	$Root.add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := Panel.new()
	card.custom_minimum_size = Vector2(460, 480)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.11, 0.96)
	sb.border_color = Color(1, 0.82, 0.2, 0.72)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(20)
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1, 0.84, 0.22))
	title.add_theme_font_size_override("font_size", 38)
	vbox.add_child(title)

	_add_menu_btn(vbox, "RESUME", func() -> void: set_paused(false))
	_add_menu_btn(vbox, "REPAIR & REFUEL", func() -> void:
		set_paused(false)
		repair_pressed.emit()
	)
	_add_menu_btn(vbox, "GARAGE", func() -> void:
		set_paused(false)
		garage_requested.emit()
	)
	_add_menu_btn(vbox, "SETTINGS", func() -> void:
		card.visible = false
		_settings_panel.visible = true
	)
	_add_menu_btn(vbox, "MAIN MENU", func() -> void:
		set_paused(false)
		main_menu_requested.emit()
	)

	_settings_panel = SettingsPanel.new()
	_settings_panel.visible = false
	_settings_panel.closed.connect(func() -> void: card.visible = true)
	center.add_child(_settings_panel)


func _build_destroyed_overlay() -> void:
	_destroyed_overlay = ColorRect.new()
	_destroyed_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_destroyed_overlay as ColorRect).color = Color(0.18, 0.02, 0.02, 0.65)
	_destroyed_overlay.visible = false
	$Root.add_child(_destroyed_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_destroyed_overlay.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "VEHICLE DESTROYED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.28, 0.20, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	title.add_theme_constant_override("outline_size", 12)
	title.add_theme_font_size_override("font_size", 64)
	vbox.add_child(title)

	_destroyed_sub = Label.new()
	_destroyed_sub.text = "Direct bomb hit! Restarting from start..."
	_destroyed_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_destroyed_sub.add_theme_color_override("font_color", Color(1.0, 0.94, 0.88, 1.0))
	_destroyed_sub.add_theme_font_size_override("font_size", 28)
	vbox.add_child(_destroyed_sub)

	var btn := Button.new()
	btn.text = "RESTART FROM START"
	btn.custom_minimum_size = Vector2(320, 68)
	btn.add_theme_font_size_override("font_size", 26)
	btn.pressed.connect(func() -> void:
		hide_destroyed()
		restart_from_start_pressed.emit()
	)
	vbox.add_child(btn)


func show_destroyed(msg: String = "Hit by military air strike! Restarting...") -> void:
	if _destroyed_sub != null:
		_destroyed_sub.text = msg
	if _destroyed_overlay != null:
		_destroyed_overlay.visible = true
	release_all()


func hide_destroyed() -> void:
	if _destroyed_overlay != null:
		_destroyed_overlay.visible = false


func _add_menu_btn(parent: VBoxContainer, text: String, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 58)
	btn.add_theme_font_size_override("font_size", 24)
	btn.pressed.connect(cb)
	parent.add_child(btn)


func _apply_settings() -> void:
	var mode := SaveManager.control_mode
	steer_wheel_anchor.visible = (mode == 0)
	fallback_steer.visible = (mode == 1)
	if _wheel_ctrl != null:
		_wheel_ctrl.sensitivity = lerpf(0.78, 1.32, (SaveManager.steer_sensitivity - 0.5) / 1.5)
		if mode != 0:
			_wheel_ctrl.reset_wheel()
			steer_value = 0.0

	var sc := SaveManager.hud_scale # Default 1.15 (115%)
	var ws_mult := 0.85 if SaveManager.wheel_size == 0 else (1.16 if SaveManager.wheel_size == 2 else 1.0)
	var ps_mult := 0.85 if SaveManager.pedal_size == 0 else (1.12 if SaveManager.pedal_size == 2 else 1.0)
	var w_scale := clampf(sc * ws_mult, 0.72, 1.35)
	var p_scale := clampf(sc * ps_mult, 0.72, 1.28)
	var d_scale := clampf(sc, 0.90, 1.06)

	steer_wheel_anchor.scale = Vector2(w_scale, w_scale)
	pedals_anchor.scale = Vector2(p_scale, p_scale)
	dash_anchor.scale = Vector2(d_scale, d_scale)

	# Control positioning preset (0=Compact inward, 1=Standard, 2=Wide edge)
	var pos_shift := 24.0 if SaveManager.hud_pos_preset == 0 else (-12.0 if SaveManager.hud_pos_preset == 2 else 0.0)
	var safe_l := 0.0
	var safe_r := 0.0
	if OS.has_feature("android"):
		var win_sz := DisplayServer.window_get_size()
		var safe := DisplayServer.get_display_safe_area()
		if win_sz.x > 0 and safe.size.x > 0:
			var ratio := 1920.0 / float(win_sz.x)
			safe_l = clampf(float(safe.position.x) * ratio, 0.0, 56.0)
			safe_r = clampf(float(win_sz.x - safe.end.x) * ratio, 0.0, 56.0)

	steer_wheel_anchor.offset_left = 26.0 + safe_l + pos_shift
	steer_wheel_anchor.offset_right = steer_wheel_anchor.offset_left + 336.0
	left_buttons.offset_left = 20.0 + safe_l
	left_buttons.offset_right = left_buttons.offset_left + 82.0
	pedals_anchor.offset_right = -22.0 - safe_r - pos_shift
	pedals_anchor.offset_left = pedals_anchor.offset_right - 464.0
	terrain_bar.offset_right = -20.0 - safe_r
	terrain_bar.offset_left = terrain_bar.offset_right - 436.0

	# Button opacity (applies to controls without dimming alerts/modals)
	var op := SaveManager.hud_opacity
	for ctrl: Control in [steer_wheel_anchor, pedals_anchor, left_buttons, right_quick_anchor, bottom_center_buttons, handbrake_anchor, awd_tile_btn, terrain_bar, dash_anchor]:
		ctrl.modulate.a = op
	_sync_terrain_ui()


func set_paused(value: bool) -> void:
	_paused = value
	get_tree().paused = _paused
	_pause_overlay.visible = _paused
	if _paused:
		release_all()
		_settings_panel.visible = false


func is_paused() -> bool:
	return _paused


func _process(delta: float) -> void:
	if _popup_timer > 0.0:
		_popup_timer -= delta
		popup_label.modulate.a = clampf(_popup_timer / 0.55, 0.0, 1.0)
		if _popup_timer <= 0.0:
			popup_label.visible = false

	if not _paused:
		_mission_time_left = maxf(0.0, _mission_time_left - delta)
		var mins := int(_mission_time_left) / 60
		var secs := int(_mission_time_left) % 60
		timer_label.text = "%02d:%02d" % [mins, secs]
		if _mission_time_left <= 0.1:
			_start_mission(_mission_idx)


# ----------------------------------------------------------------------------
# Public Telemetry & State Sync API
# ----------------------------------------------------------------------------

func set_camera_mode(_mode_name: String) -> void:
	pass


func set_coins(amount: int) -> void:
	coins_label.text = "%d" % amount


func set_zone_name(zone_name: String) -> void:
	zone_label.text = zone_name.to_upper()


func set_storm_active(active: bool) -> void:
	storm_badge.visible = active


func set_health(hp: float) -> void:
	_cur_hp = clampf(hp, 0.0, 100.0)
	health_bar.value = _cur_hp
	var dmg_pct := int(round(100.0 - _cur_hp))
	damage_lbl.text = "DMG %d%%" % dmg_pct
	obj2_lbl.text = "✓  Vehicle Integrity: %d%%" % int(round(_cur_hp))
	if _hp_fill_style != null:
		if _cur_hp > 60.0:
			_hp_fill_style.bg_color = Color(0.24, 0.88, 0.44, 0.96)
		elif _cur_hp > 30.0:
			_hp_fill_style.bg_color = Color(0.98, 0.72, 0.16, 0.96)
		else:
			_hp_fill_style.bg_color = Color(0.96, 0.22, 0.18, 0.96)


func set_fuel(fuel_pct: float) -> void:
	_cur_fuel = clampf(fuel_pct, 0.0, 100.0)
	fuel_bar.value = _cur_fuel
	fuel_lbl.text = "FUEL %d%%" % int(round(_cur_fuel))


func set_telemetry(kmh: float, gear: String, rpm_norm: float) -> void:
	if _dashboard != null:
		_dashboard.set_values(kmh, gear, rpm_norm, _cur_fuel, _cur_temp, _cur_hp, _cur_awd)


func sync_vehicle_states(car: SimCar) -> void:
	_cur_temp = car.engine_temp
	_cur_awd = car.awd_enabled
	awd_tile_btn.text = "2WD  |  [4WD]" if car.awd_enabled else "[2WD]  |  4WD"
	awd_tile_btn.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22) if car.awd_enabled else Color(0.84, 0.86, 0.90))

	_set_icon_active("difflock", car.diff_lock, "LOCK" if car.diff_lock else "")
	_set_icon_active("headlight", car.headlight_mode == 1)
	_set_icon_active("highbeam", car.headlight_mode == 2)
	_set_icon_active("engine", car.engine_running)
	_set_icon_active("handbrake", handbrake_down or car.gear_mode == "P")
	_set_icon_active("ind_left", car.indicator_blink_on and car.indicator_mode == -1)
	_set_icon_active("ind_right", car.indicator_blink_on and car.indicator_mode == 1)
	_set_icon_active("hazard", car.indicator_blink_on and car.indicator_mode == 2)

	_manual_row.visible = (car.gear_mode == "M")
	for m: String in _gear_btns.keys():
		var b: Button = _gear_btns[m]
		var is_sel := (car.gear_mode == m)
		b.text = ("M%d" % car.manual_gear) if (m == "M" and is_sel) else m
		b.modulate = Color(1.0, 0.86, 0.18, 1.0) if is_sel else Color(0.85, 0.88, 0.92, 0.85)


func _set_icon_active(action: String, is_active: bool, badge: String = "") -> void:
	if _icon_buttons.has(action):
		var btn: HudWidgets.CircleIconButton = _icon_buttons[action]
		btn.set_state(is_active, bool(_active.get(action, false)), badge)


func set_drift_status(
	total_score: int,
	active_points: float,
	combo: int,
	_grace_ratio: float,
	is_active: bool,
	_in_zone: bool = false
) -> void:
	total_score_label.text = "DRIFT SCORE: %d" % total_score
	var show_active := is_active or active_points >= 5.0
	active_drift_label.visible = show_active
	if show_active:
		active_drift_label.text = "+%d (x%d)" % [int(round(active_points)), combo]


func show_drift_banked(points: int, combo: int, is_new_best: bool, coins_earned: int = 0) -> void:
	popup_label.visible = true
	popup_label.modulate.a = 1.0
	_popup_timer = 1.8
	var suffix := " (+%dc)" % coins_earned if coins_earned > 0 else ""
	popup_label.text = ("+%d (x%d) BEST!%s" if is_new_best else "+%d (x%d)%s") % [points, combo, suffix]
	popup_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.24, 1.0) if is_new_best else Color(0.65, 1.0, 0.72, 1.0))


func show_jump_toast(distance_m: float, coins_earned: int, is_best: bool) -> void:
	popup_label.visible = true
	popup_label.modulate.a = 1.0
	_popup_timer = 2.0
	var tag := " BEST!" if is_best else ""
	popup_label.text = "JUMP %.1fm!%s (+%dc)" % [distance_m, tag, coins_earned]
	popup_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0, 1.0))


func show_race_toast(msg: String, col: Color = Color(0.32, 0.96, 0.58, 1.0)) -> void:
	popup_label.visible = true
	popup_label.modulate.a = 1.0
	_popup_timer = 2.2
	popup_label.text = msg
	popup_label.add_theme_color_override("font_color", col)


func update_minimap(
	pos: Vector3,
	forward_dir: Vector3,
	air_pts: Array[Vector3] = [],
	danger_pts: Array[Vector3] = []
) -> void:
	if minimap != null:
		minimap.update_map(pos, forward_dir, air_pts, danger_pts)
	if full_map != null and full_map_modal.visible:
		full_map.update_map(pos, forward_dir, air_pts, danger_pts)

	# Compass + live GPS distance + Mission completion check
	var yaw_deg := rad_to_deg(atan2(forward_dir.x, -forward_dir.z))
	var target: Vector2 = _custom_waypoint if _using_custom_wp else MISSIONS[_mission_idx]["pos"]
	var dx := target.x - pos.x
	var dz := target.y - pos.z
	var dist := Vector2(dx, dz).length()
	var bearing_deg := rad_to_deg(atan2(dx, -dz))

	if _compass != null:
		_compass.set_heading(yaw_deg, bearing_deg, true)
	gps_pill.text = "▼  GPS %d m" % int(round(dist))
	obj1_lbl.text = "□  %dm to objective (0/1)" % int(round(dist))

	if dist < 24.0:
		if _using_custom_wp:
			_using_custom_wp = false
			show_race_toast("WAYPOINT REACHED!", Color(1.0, 0.86, 0.22))
			minimap.set_mission_target(MISSIONS[_mission_idx]["pos"], true)
		else:
			var m: Dictionary = MISSIONS[_mission_idx]
			var reward := int(m["reward"])
			var m_name := String(m["title"])
			show_race_toast("MISSION COMPLETE: %s (+%dc)" % [m_name.to_upper(), reward], Color(0.32, 0.98, 0.56))
			mission_completed.emit(m_name, reward)
			_start_mission(_mission_idx + 1)


func update_aircraft_hud(state: Dictionary) -> void:
	var is_active: bool = bool(state.get("active", false))
	attack_banner.visible = is_active
	var markers: Array[Dictionary] = state.get("markers", [])
	var cover: bool = bool(state.get("in_cover", false))
	if _threat_overlay != null:
		_threat_overlay.set_threats(is_active, cover, markers)
	if not is_active:
		return

	var lvl: int = int(state.get("level", 1))
	var ratio: float = float(state.get("escape_ratio", 0.0))
	var incoming: bool = bool(state.get("incoming", false))
	escape_bar.value = clampf(ratio * 100.0, 0.0, 100.0)

	if cover:
		attack_title.text = "IN COVER - BREAKING LOCK (LVL %d)" % lvl
		attack_title.add_theme_color_override("font_color", Color(0.32, 0.96, 0.58, 1.0))
		attack_sub.text = "Stay hidden in canyon/cave/rocks! Escape: %d%%" % int(round(ratio * 100.0))
	elif incoming:
		attack_title.text = "INCOMING AIR STRIKE! (LVL %d)" % lvl
		attack_title.add_theme_color_override("font_color", Color(1.0, 0.24, 0.18, 1.0))
		attack_sub.text = "Drift, boost, or take cover! Escape: %d%%" % int(round(ratio * 100.0))
	else:
		attack_title.text = "AIRCRAFT ATTACK! (LVL %d)" % lvl
		attack_title.add_theme_color_override("font_color", Color(1.0, 0.52, 0.22, 1.0))
		attack_sub.text = "Speed away or hide in canyons/caves (%d%%)" % int(round(ratio * 100.0))


func release_all() -> void:
	_pointers.clear()
	if _wheel_ctrl != null:
		_wheel_ctrl.reset_wheel()
	steer_value = 0.0
	_refresh()


# ----------------------------------------------------------------------------
# Multi-Touch & Mouse Hit-Testing
# ----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _paused or full_map_modal.visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_pointer_down(touch.index, touch.position)
		else:
			_pointer_up(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_pointer_move(drag.index, drag.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if DisplayServer.is_touchscreen_available():
			return
		if mb.pressed:
			_pointer_down(MOUSE_POINTER, mb.position)
		else:
			_pointer_up(MOUSE_POINTER)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pointers.has(MOUSE_POINTER):
			_pointer_move(MOUSE_POINTER, mm.position)


func _pointer_down(id: int, pos: Vector2) -> void:
	if SaveManager.control_mode == 0 and steer_wheel_anchor.visible and _wheel_ctrl != null:
		if _wheel_ctrl.handle_pointer_down(id, pos):
			_pointers[id] = "__wheel__"
			return
	_pointers[id] = _hit_test(pos)
	_refresh()


func _pointer_move(id: int, pos: Vector2) -> void:
	if _pointers.get(id, "") == "__wheel__":
		if _wheel_ctrl != null:
			_wheel_ctrl.handle_pointer_move(id, pos)
		return
	_pointers[id] = _hit_test(pos)
	_refresh()


func _pointer_up(id: int) -> void:
	if _pointers.get(id, "") == "__wheel__":
		if _wheel_ctrl != null:
			_wheel_ctrl.handle_pointer_up(id)
	_pointers.erase(id)
	_refresh()


func _hit_test(pos: Vector2) -> String:
	for i in range(_target_order.size() - 1, -1, -1):
		var action: String = _target_order[i]
		var ctrl: Control = _touch_targets[action]
		if not ctrl.is_visible_in_tree():
			continue
		var rect := ctrl.get_global_rect()
		# Slightly padded hitboxes on circular buttons for reliable thumb taps!
		var pad := 10.0 if _icon_buttons.has(action) else 4.0
		if rect.grow(pad).has_point(pos):
			return action
	return ""


func _refresh() -> void:
	var now: Dictionary = {}
	for action in _target_order:
		now[action] = false
	for id in _pointers.keys():
		var action: String = _pointers[id]
		if action != "" and action != "__wheel__" and now.has(action):
			now[action] = true

	for action in _target_order:
		var is_down: bool = now[action]
		var was_down: bool = _active[action]
		_active[action] = is_down
		if is_down and not was_down:
			_on_action_pressed(action)

	steer_left_down = bool(now["steer_left"])
	steer_right_down = bool(now["steer_right"])
	gas_down = bool(now["gas"])
	brake_down = bool(now["brake"])
	handbrake_down = bool(now["handbrake"])

	var new_horn := bool(now["horn"])
	if new_horn != horn_down:
		horn_down = new_horn
		horn_changed.emit(horn_down)

	if _gas_pedal != null:
		_gas_pedal.set_pressed(gas_down)
	if _brake_pedal != null:
		_brake_pedal.set_pressed(brake_down)


func _on_action_pressed(action: String) -> void:
	match action:
		"pause":
			set_paused(true)
		"camera":
			camera_switch_pressed.emit()
		"repair":
			repair_pressed.emit()
		"recover":
			reset_pressed.emit()
		"difflock":
			diff_lock_toggled.emit(true)
		"headlight":
			headlights_pressed.emit()
		"highbeam":
			high_beam_pressed.emit()
		"ind_left":
			indicator_pressed.emit(-1)
		"ind_right":
			indicator_pressed.emit(1)
		"hazard":
			indicator_pressed.emit(2)
		"engine":
			engine_toggle_pressed.emit()
