extends CanvasLayer
class_name DriveHud
## GTA-style Realistic Off-Road Vehicle HUD & Multi-Touch Controls.
## Builds procedural SteeringWheel, AnalogSpeedometer, MetallicPedal (Gas/Brake),
## vertical P/R/N/D/M GearSelector, and black circular automotive icon buttons.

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

const HudWidgets := preload("res://scripts/hud_widgets.gd")

@onready var minimap: Minimap = $Root/TopLeftCard/Minimap
@onready var health_bar: ProgressBar = $Root/TopLeftCard/HealthBar
@onready var fuel_bar: ProgressBar = $Root/TopLeftCard/FuelBar
@onready var coins_label: Label = $Root/TopLeftCard/CoinsLabel
@onready var zone_label: Label = $Root/TopLeftCard/ZoneLabel

@onready var left_buttons: Control = $Root/LeftButtons
@onready var top_bar_buttons: Control = $Root/TopBarButtons
@onready var speedo_anchor: Control = $Root/SpeedoAnchor
@onready var right_quick_anchor: Control = $Root/RightQuickAnchor
@onready var gear_box: VBoxContainer = $Root/GearSelectorPanel/GearBox
@onready var steer_wheel_anchor: Control = $Root/SteerWheelAnchor
@onready var fallback_steer: Control = $Root/FallbackSteer
@onready var fallback_left_btn: Panel = $Root/FallbackSteer/LeftBtn
@onready var fallback_right_btn: Panel = $Root/FallbackSteer/RightBtn
@onready var pedals_anchor: Control = $Root/PedalsAnchor
@onready var bottom_center_buttons: Control = $Root/BottomCenterButtons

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
var _speedo: HudWidgets.AnalogSpeedometer
var _gas_pedal: HudWidgets.MetallicPedal
var _brake_pedal: HudWidgets.MetallicPedal
var _threat_overlay: HudWidgets.ThreatOverlay

var _icon_buttons: Dictionary = {}     # action -> CircleIconButton
var _touch_targets: Dictionary = {}    # action -> Control
var _target_order: Array[String] = []
var _pointers: Dictionary = {}         # pointer_id -> action ("__wheel__" for steering wheel)
var _active: Dictionary = {}           # action -> bool
var _gear_btns: Dictionary = {}        # "P","R","N","D","M" -> Panel/Button control
var _manual_row: HBoxContainer
var _manual_lbl: Label

var _hp_fill_style: StyleBoxFlat
var _popup_timer := 0.0
var _paused := false
var _pause_overlay: Control
var _settings_panel: SettingsPanel
var _destroyed_overlay: Control
var _destroyed_sub: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_widgets()
	_build_gear_selector()
	_build_pause_menu()
	_build_destroyed_overlay()

	var hp_base := health_bar.get_theme_stylebox("fill")
	if hp_base is StyleBoxFlat:
		_hp_fill_style = (hp_base as StyleBoxFlat).duplicate() as StyleBoxFlat
		health_bar.add_theme_stylebox_override("fill", _hp_fill_style)

	SaveManager.settings_changed.connect(_apply_settings)
	_apply_settings()


func _exit_tree() -> void:
	if SaveManager.settings_changed.is_connected(_apply_settings):
		SaveManager.settings_changed.disconnect(_apply_settings)


func _build_widgets() -> void:
	# 1. Bottom-left Steering Wheel
	_wheel_ctrl = HudWidgets.SteeringWheelControl.new()
	_wheel_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wheel_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheel_ctrl.steer_changed.connect(func(v: float) -> void: steer_value = v)
	steer_wheel_anchor.add_child(_wheel_ctrl)

	# 1.5 Full-screen aircraft threat markers & direction arcs (underneath HUD buttons)
	_threat_overlay = HudWidgets.ThreatOverlay.new()
	_threat_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_threat_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_threat_overlay.visible = false
	$Root.add_child(_threat_overlay)
	$Root.move_child(_threat_overlay, 0)

	# 2. Top-right Analog + Digital Speedometer
	_speedo = HudWidgets.AnalogSpeedometer.new()
	_speedo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_speedo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speedo_anchor.add_child(_speedo)

	# 3. Bottom-right Realistic Metallic Pedals
	_brake_pedal = HudWidgets.MetallicPedal.new()
	_brake_pedal.pedal_kind = "brake"
	_brake_pedal.position = Vector2(20, 74)
	_brake_pedal.size = Vector2(168, 250)
	_brake_pedal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pedals_anchor.add_child(_brake_pedal)

	_gas_pedal = HudWidgets.MetallicPedal.new()
	_gas_pedal.pedal_kind = "gas"
	_gas_pedal.position = Vector2(216, 4)
	_gas_pedal.size = Vector2(198, 320)
	_gas_pedal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pedals_anchor.add_child(_gas_pedal)

	# 4. Left-edge vertical 4 buttons
	var left_specs := [
		["drift", "drift", 0],
		["awd", "awd", 72],
		["headlight", "headlight", 144],
		["horn", "horn", 216],
	]
	for sp in left_specs:
		var btn := _make_icon_btn(sp[0], sp[1], Vector2(4, sp[2]), 66.0, left_buttons)
		_register_target(sp[0], btn)

	# 5. Top-center horizontal function bar (8 circular buttons)
	var top_specs := [
		["settings", "settings"],
		["camera", "camera"],
		["difflock", "difflock"],
		["highbeam", "highbeam"],
		["repair", "repair"],
		["recover", "recover"],
	]
	var total_w := top_specs.size() * 72 - 8
	var start_x := (720.0 - total_w) * 0.5
	for i in range(top_specs.size()):
		var sp: Array = top_specs[i]
		var btn := _make_icon_btn(sp[0], sp[1], Vector2(start_x + i * 72.0, 6.0), 64.0, top_bar_buttons)
		_register_target(sp[0], btn)

	# 6. Right quick buttons below speedometer (Handbrake + Pause)
	var hb := _make_icon_btn("handbrake", "handbrake", Vector2(28, 4), 68.0, right_quick_anchor)
	_register_target("handbrake", hb)
	var rst := _make_icon_btn("pause", "settings", Vector2(114, 4), 68.0, right_quick_anchor)
	_register_target("pause", rst)

	# 7. Bottom-center Indicators, Hazard & Engine Start/Stop
	var btm_specs := [
		["ind_left", "left"],
		["hazard", "hazard"],
		["ind_right", "right"],
		["engine", "engine"],
	]
	var b_start := (420.0 - (btm_specs.size() * 76 - 10)) * 0.5
	for i in range(btm_specs.size()):
		var sp: Array = btm_specs[i]
		var btn := _make_icon_btn(sp[0], sp[1], Vector2(b_start + i * 76.0, 6.0), 66.0, bottom_center_buttons)
		_register_target(sp[0], btn)

	# 8. Register hold targets for pedals & fallback steer buttons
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
	gear_normal.bg_color = Color(0.08, 0.10, 0.14, 0.92)
	gear_normal.border_color = Color(0.55, 0.60, 0.68, 0.45)
	gear_normal.set_border_width_all(1)
	gear_normal.set_corner_radius_all(8)

	var gear_pressed := gear_normal.duplicate() as StyleBoxFlat
	gear_pressed.bg_color = Color(0.20, 0.24, 0.30, 0.98)
	gear_pressed.border_color = Color(1.0, 0.84, 0.26, 0.95)

	for mode: String in ["P", "R", "N", "D", "M"]:
		var btn := Button.new()
		btn.text = mode
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 22)
		btn.add_theme_stylebox_override("normal", gear_normal)
		btn.add_theme_stylebox_override("hover", gear_normal)
		btn.add_theme_stylebox_override("pressed", gear_pressed)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func() -> void:
			gear_mode_selected.emit(mode)
		)
		gear_box.add_child(btn)
		_gear_btns[mode] = btn

	_manual_row = HBoxContainer.new()
	_manual_row.visible = false
	_manual_row.add_theme_constant_override("separation", 4)
	var minus_btn := Button.new()
	minus_btn.text = "-"
	minus_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	minus_btn.add_theme_stylebox_override("normal", gear_normal)
	minus_btn.add_theme_stylebox_override("pressed", gear_pressed)
	minus_btn.focus_mode = Control.FOCUS_NONE
	minus_btn.pressed.connect(func() -> void: manual_shift_pressed.emit(-1))
	var plus_btn := Button.new()
	plus_btn.text = "+"
	plus_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plus_btn.add_theme_stylebox_override("normal", gear_normal)
	plus_btn.add_theme_stylebox_override("pressed", gear_pressed)
	plus_btn.focus_mode = Control.FOCUS_NONE
	plus_btn.pressed.connect(func() -> void: manual_shift_pressed.emit(1))
	_manual_row.add_child(minus_btn)
	_manual_row.add_child(plus_btn)
	gear_box.add_child(_manual_row)


func _build_pause_menu() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_pause_overlay as ColorRect).color = Color(0.02, 0.04, 0.08, 0.72)
	_pause_overlay.visible = false
	_pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	$Root.add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := Panel.new()
	card.custom_minimum_size = Vector2(460, 480)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.10, 0.16, 0.96)
	sb.border_color = Color(1, 1, 1, 0.35)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 24
	sb.corner_radius_top_right = 24
	sb.corner_radius_bottom_right = 24
	sb.corner_radius_bottom_left = 24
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
	title.add_theme_font_size_override("font_size", 40)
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
	(_destroyed_overlay as ColorRect).color = Color(0.18, 0.02, 0.02, 0.62)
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
	btn.add_theme_font_size_override("font_size", 26)
	btn.pressed.connect(cb)
	parent.add_child(btn)


func _apply_settings() -> void:
	var mode := SaveManager.control_mode
	steer_wheel_anchor.visible = (mode == 0)
	fallback_steer.visible = (mode == 1)
	if _wheel_ctrl != null:
		_wheel_ctrl.sensitivity = SaveManager.steer_sensitivity
		if mode != 0:
			_wheel_ctrl.reset_wheel()
			steer_value = 0.0
	var sc := SaveManager.hud_scale
	steer_wheel_anchor.scale = Vector2(sc, sc)
	pedals_anchor.scale = Vector2(sc, sc)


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


# ----------------------------------------------------------------------------
# Public Telemetry & State Sync API
# ----------------------------------------------------------------------------

func set_camera_mode(_mode_name: String) -> void:
	pass


func set_coins(amount: int) -> void:
	coins_label.text = "COINS: %d" % amount


func set_zone_name(zone_name: String) -> void:
	zone_label.text = zone_name


func set_storm_active(active: bool) -> void:
	storm_badge.visible = active


func set_health(hp: float) -> void:
	health_bar.value = clampf(hp, 0.0, 100.0)
	if _hp_fill_style != null:
		if hp > 60.0:
			_hp_fill_style.bg_color = Color(0.24, 0.86, 0.44, 0.95)
		elif hp > 30.0:
			_hp_fill_style.bg_color = Color(0.98, 0.72, 0.16, 0.95)
		else:
			_hp_fill_style.bg_color = Color(0.96, 0.22, 0.18, 0.95)


func set_fuel(fuel_pct: float) -> void:
	fuel_bar.value = clampf(fuel_pct, 0.0, 100.0)


func set_telemetry(kmh: float, gear: String, rpm_norm: float) -> void:
	if _speedo != null:
		_speedo.set_values(kmh, gear, rpm_norm)


func sync_vehicle_states(car: SimCar) -> void:
	_set_icon_active("awd", car.awd_enabled, "4WD" if car.awd_enabled else "2WD")
	_set_icon_active("difflock", car.diff_lock, "LOCK" if car.diff_lock else "")
	_set_icon_active("drift", car.drift_assist)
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
		b.modulate = Color(1.0, 0.86, 0.26, 1.0) if is_sel else Color(0.85, 0.88, 0.94, 0.85)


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
	if _paused:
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
		if ctrl.is_visible_in_tree() and ctrl.get_global_rect().has_point(pos):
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
		"settings", "pause":
			set_paused(true)
		"camera":
			camera_switch_pressed.emit()
		"repair":
			repair_pressed.emit()
		"recover":
			reset_pressed.emit()
		"awd":
			awd_toggled.emit(true)
		"difflock":
			diff_lock_toggled.emit(true)
		"drift":
			drift_assist_toggled.emit(true)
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
