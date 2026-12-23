extends CanvasLayer
class_name DriveHud
## Stages 2–5 mobile touch HUD:
##   * Multi-touch steering/pedals/handbrake/camera/reset/pause.
##   * Speedometer cluster: speed, gear badge, RPM bar, compact damage bar.
##   * Drift cluster: total score, active points + combo badge + grace bar,
##     2x Drift Zone badge, and bank/jump popup toasts.
##   * Coins counter & pure-2D Minimap.
##   * Pause overlay with Resume / Reset & Repair / Garage / Settings / Menu.

signal camera_switch_pressed
signal reset_pressed
signal garage_requested
signal main_menu_requested

@onready var steer_left_btn: Panel = $Root/SteerLeft
@onready var steer_right_btn: Panel = $Root/SteerRight
@onready var brake_btn: Panel = $Root/BrakeButton
@onready var gas_btn: Panel = $Root/GasButton
@onready var handbrake_btn: Panel = $Root/HandbrakeButton
@onready var camera_btn: Panel = $Root/CameraButton
@onready var reset_btn: Panel = $Root/ResetButton
@onready var pause_btn: Panel = $Root/PauseButton
@onready var camera_label: Label = $Root/CameraButton/Label
@onready var hint_label: Label = $Root/HintLabel

@onready var speed_value_label: Label = $Root/SpeedCluster/SpeedValue
@onready var gear_label: Label = $Root/SpeedCluster/GearBadge/GearLabel
@onready var rpm_bar: ProgressBar = $Root/SpeedCluster/RpmBar
@onready var health_bar: ProgressBar = $Root/SpeedCluster/HealthBar
@onready var coins_label: Label = $Root/CoinsLabel
@onready var minimap: Minimap = $Root/Minimap

@onready var total_score_label: Label = $Root/DriftCluster/TotalScoreLabel
@onready var zone_badge: Label = $Root/DriftCluster/ZoneBadge
@onready var storm_badge: Label = $Root/DriftCluster/StormBadge
@onready var active_drift_box: Control = $Root/DriftCluster/ActiveDriftBox
@onready var active_points_label: Label = $Root/DriftCluster/ActiveDriftBox/PointsLabel
@onready var combo_label: Label = $Root/DriftCluster/ActiveDriftBox/ComboLabel
@onready var grace_bar: ProgressBar = $Root/DriftCluster/ActiveDriftBox/GraceBar
@onready var popup_label: Label = $Root/DriftCluster/PopupLabel

# Live control state (read by main.gd).
var steer_left_down := false
var steer_right_down := false
var gas_down := false
var brake_down := false
var handbrake_down := false

const MOUSE_POINTER := 100000

var _buttons: Dictionary = {}
var _action_order: Array[String] = []
var _normal_styles: Dictionary = {}
var _active_styles: Dictionary = {}
var _pointers: Dictionary = {}
var _active: Dictionary = {}

var _rpm_fill_style: StyleBoxFlat
var _health_fill_style: StyleBoxFlat
var _popup_timer := 0.0
var _last_combo := 1
var _paused := false

var _pause_overlay: Control
var _settings_panel: SettingsPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_action_order = [
		"steer_left",
		"steer_right",
		"brake",
		"gas",
		"handbrake",
		"camera",
		"reset",
		"pause",
	]
	_buttons = {
		"steer_left": steer_left_btn,
		"steer_right": steer_right_btn,
		"brake": brake_btn,
		"gas": gas_btn,
		"handbrake": handbrake_btn,
		"camera": camera_btn,
		"reset": reset_btn,
		"pause": pause_btn,
	}

	for action in _action_order:
		var btn: Panel = _buttons[action]
		_ignore_mouse_recursive(btn)
		_active[action] = false
		var base := btn.get_theme_stylebox("panel")
		_normal_styles[action] = base
		if base is StyleBoxFlat:
			var sb := (base as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.bg_color = sb.bg_color.lightened(0.35)
			sb.border_color = Color(1.0, 1.0, 1.0, 0.95)
			_active_styles[action] = sb
		else:
			_active_styles[action] = base

	var fill_base := rpm_bar.get_theme_stylebox("fill")
	if fill_base is StyleBoxFlat:
		_rpm_fill_style = (fill_base as StyleBoxFlat).duplicate() as StyleBoxFlat
		rpm_bar.add_theme_stylebox_override("fill", _rpm_fill_style)

	var hp_base := health_bar.get_theme_stylebox("fill")
	if hp_base is StyleBoxFlat:
		_health_fill_style = (hp_base as StyleBoxFlat).duplicate() as StyleBoxFlat
		health_bar.add_theme_stylebox_override("fill", _health_fill_style)

	active_drift_box.visible = false
	popup_label.visible = false
	zone_badge.visible = true
	storm_badge.visible = false

	_build_pause_menu()
	SaveManager.settings_changed.connect(_apply_control_mode_visibility)
	_apply_control_mode_visibility()

	if DisplayServer.is_touchscreen_available():
		hint_label.visible = false


func _exit_tree() -> void:
	if SaveManager.settings_changed.is_connected(_apply_control_mode_visibility):
		SaveManager.settings_changed.disconnect(_apply_control_mode_visibility)


func _apply_control_mode_visibility() -> void:
	var show_btns := SaveManager.control_mode == 0
	steer_left_btn.visible = show_btns
	steer_right_btn.visible = show_btns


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
	_add_menu_btn(vbox, "RESET / REPAIR", func() -> void:
		set_paused(false)
		reset_pressed.emit()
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


func _add_menu_btn(parent: VBoxContainer, text: String, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 58)
	btn.add_theme_font_size_override("font_size", 26)
	btn.pressed.connect(cb)
	parent.add_child(btn)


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


func _ignore_mouse_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse_recursive(child)


# ----------------------------------------------------------------------------
# Public API
# ----------------------------------------------------------------------------

func set_camera_mode(mode_name: String) -> void:
	camera_label.text = "CAM: %s" % mode_name


func set_speed(kmh: float) -> void:
	speed_value_label.text = "%d" % int(round(absf(kmh)))


func set_coins(amount: int) -> void:
	coins_label.text = "COINS: %d" % amount


func set_health(hp: float) -> void:
	health_bar.value = clampf(hp, 0.0, 100.0)
	if _health_fill_style != null:
		if hp > 60.0:
			_health_fill_style.bg_color = Color(0.24, 0.86, 0.48, 0.95)
		elif hp > 30.0:
			_health_fill_style.bg_color = Color(0.98, 0.72, 0.16, 0.95)
		else:
			_health_fill_style.bg_color = Color(0.96, 0.22, 0.18, 0.95)


func set_telemetry(kmh: float, gear: String, rpm_norm: float) -> void:
	set_speed(kmh)
	gear_label.text = gear
	var rpm_clamped := clampf(rpm_norm, 0.0, 1.0)
	rpm_bar.value = rpm_clamped * 100.0

	if _rpm_fill_style != null:
		if rpm_clamped > 0.84:
			_rpm_fill_style.bg_color = Color(0.96, 0.22, 0.18, 0.95)
		elif rpm_clamped > 0.62:
			_rpm_fill_style.bg_color = Color(0.98, 0.72, 0.16, 0.95)
		else:
			_rpm_fill_style.bg_color = Color(0.24, 0.86, 0.48, 0.95)

	if gear == "R":
		gear_label.add_theme_color_override("font_color", Color(1.0, 0.52, 0.46, 1.0))
	elif rpm_clamped > 0.86 and gear != "N":
		gear_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.28, 1.0))
	else:
		gear_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82, 1.0))


func set_drift_status(
	total_score: int,
	active_points: float,
	combo: int,
	grace_ratio: float,
	is_active: bool,
	_in_zone: bool = false
) -> void:
	total_score_label.text = "DRIFT SCORE: %d" % total_score
	var show_active := is_active or active_points >= 5.0
	active_drift_box.visible = show_active
	if show_active:
		active_points_label.text = "+%d" % int(round(active_points))
		combo_label.text = "x%d" % combo
		grace_bar.value = clampf(grace_ratio, 0.0, 1.0) * 100.0
		if combo != _last_combo:
			_last_combo = combo
			combo_label.scale = Vector2(1.28, 1.28)
			var tw := create_tween()
			tw.tween_property(combo_label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK)
		if combo >= 4:
			combo_label.add_theme_color_override("font_color", Color(1.0, 0.38, 0.22, 1.0))
		elif combo >= 2:
			combo_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.24, 1.0))
		else:
			combo_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	else:
		_last_combo = 1


func set_zone_name(zone_name: String) -> void:
	zone_badge.text = zone_name


func set_storm_active(active: bool) -> void:
	storm_badge.visible = active


func show_race_toast(msg: String, col: Color = Color(0.32, 0.96, 0.58, 1.0)) -> void:
	popup_label.visible = true
	popup_label.modulate.a = 1.0
	_popup_timer = 2.2
	popup_label.text = msg
	popup_label.add_theme_color_override("font_color", col)


func show_drift_banked(points: int, combo: int, is_new_best: bool, coins_earned: int = 0) -> void:
	popup_label.visible = true
	popup_label.modulate.a = 1.0
	_popup_timer = 1.8
	var suffix := " (+%dc)" % coins_earned if coins_earned > 0 else ""
	if is_new_best:
		popup_label.text = "+%d (x%d) BEST!%s" % [points, combo, suffix]
		popup_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.24, 1.0))
	else:
		popup_label.text = "+%d (x%d)%s" % [points, combo, suffix]
		popup_label.add_theme_color_override("font_color", Color(0.65, 1.0, 0.72, 1.0))


func show_jump_toast(distance_m: float, coins_earned: int, is_best: bool) -> void:
	popup_label.visible = true
	popup_label.modulate.a = 1.0
	_popup_timer = 2.0
	var tag := " BEST!" if is_best else ""
	popup_label.text = "JUMP %.1fm!%s (+%dc)" % [distance_m, tag, coins_earned]
	popup_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0, 1.0))


func update_minimap(pos: Vector3, forward_dir: Vector3, traffic: Array[Vector3] = []) -> void:
	if minimap != null:
		minimap.update_map(pos, forward_dir, traffic)


func release_all() -> void:
	_pointers.clear()
	_refresh()


# ----------------------------------------------------------------------------
# Pointer tracking (touch + mouse)
# ----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _paused:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_pointer_moved(touch.index, touch.position)
		else:
			_pointer_released(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_pointer_moved(drag.index, drag.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if DisplayServer.is_touchscreen_available():
			return
		if mb.pressed:
			_pointer_moved(MOUSE_POINTER, mb.position)
		else:
			_pointer_released(MOUSE_POINTER)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pointers.has(MOUSE_POINTER):
			_pointer_moved(MOUSE_POINTER, mm.position)


func _pointer_moved(id: int, pos: Vector2) -> void:
	_pointers[id] = _hit_test(pos)
	_refresh()


func _pointer_released(id: int) -> void:
	_pointers.erase(id)
	_refresh()


func _hit_test(pos: Vector2) -> String:
	for i in range(_action_order.size() - 1, -1, -1):
		var action: String = _action_order[i]
		var btn: Panel = _buttons[action]
		if btn.visible and btn.get_global_rect().has_point(pos):
			return action
	return ""


func _refresh() -> void:
	var now: Dictionary = {}
	for action in _action_order:
		now[action] = false
	for id in _pointers.keys():
		var action: String = _pointers[id]
		if action != "" and now.has(action):
			now[action] = true

	for action in _action_order:
		var is_down: bool = now[action]
		var was_down: bool = _active[action]
		if is_down != was_down:
			_active[action] = is_down
			var btn: Panel = _buttons[action]
			var style: StyleBox = _active_styles[action] if is_down else _normal_styles[action]
			btn.add_theme_stylebox_override("panel", style)
		if is_down and not was_down:
			if action == "camera":
				camera_switch_pressed.emit()
			elif action == "reset":
				reset_pressed.emit()
			elif action == "pause":
				set_paused(true)

	steer_left_down = bool(now["steer_left"])
	steer_right_down = bool(now["steer_right"])
	gas_down = bool(now["gas"])
	brake_down = bool(now["brake"])
	handbrake_down = bool(now["handbrake"])
