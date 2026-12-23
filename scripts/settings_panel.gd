extends Panel
class_name SettingsPanel
## Reusable settings modal used from both Main Menu and Pause Menu.
## Adjusts Graphics Quality, Sound, Volume, Steering Mode (Wheel/Buttons/Tilt),
## Steering Sensitivity, and HUD Scale.

signal closed

var _quality_btn: Button
var _sound_btn: Button
var _vol_slider: HSlider
var _ctrl_btn: Button
var _sens_slider: HSlider
var _hud_slider: HSlider


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_refresh()


func _build_ui() -> void:
	custom_minimum_size = Vector2(680, 560)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.09, 0.14, 0.96)
	bg.border_color = Color(0.45, 0.65, 0.95, 0.7)
	bg.border_width_left = 3
	bg.border_width_top = 3
	bg.border_width_right = 3
	bg.border_width_bottom = 3
	bg.corner_radius_top_left = 24
	bg.corner_radius_top_right = 24
	bg.corner_radius_bottom_right = 24
	bg.corner_radius_bottom_left = 24
	add_theme_stylebox_override("panel", bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 16)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	vbox.add_child(title)

	_quality_btn = _add_row_button(vbox, "Graphics Quality", func() -> void:
		SaveManager.set_graphics_quality((SaveManager.graphics_quality + 1) % 3)
		_refresh()
	)

	_sound_btn = _add_row_button(vbox, "Sound", func() -> void:
		SaveManager.set_sound_enabled(not SaveManager.sound_enabled)
		_refresh()
	)

	_vol_slider = _add_row_slider(vbox, "Volume", 0.0, 1.0, 0.05, func(v: float) -> void:
		SaveManager.set_master_volume(v)
	)

	_ctrl_btn = _add_row_button(vbox, "Steering Mode", func() -> void:
		SaveManager.set_control_mode((SaveManager.control_mode + 1) % SaveManager.CONTROL_NAMES.size())
		_refresh()
	)

	_sens_slider = _add_row_slider(vbox, "Steer Sensitivity", 0.5, 2.0, 0.1, func(v: float) -> void:
		SaveManager.set_steer_sensitivity(v)
	)

	_hud_slider = _add_row_slider(vbox, "Controls Size", 0.8, 1.2, 0.05, func(v: float) -> void:
		SaveManager.set_hud_scale(v)
	)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "DONE"
	close_btn.custom_minimum_size = Vector2(0, 58)
	close_btn.add_theme_font_size_override("font_size", 28)
	close_btn.pressed.connect(func() -> void:
		visible = false
		closed.emit()
	)
	vbox.add_child(close_btn)


func _add_row_button(parent: VBoxContainer, label_text: String, on_press: Callable) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 24)
	row.add_child(lbl)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(250, 52)
	btn.add_theme_font_size_override("font_size", 22)
	btn.pressed.connect(on_press)
	row.add_child(btn)
	parent.add_child(row)
	return btn


func _add_row_slider(
	parent: VBoxContainer,
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	on_change: Callable
) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 24)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.custom_minimum_size = Vector2(250, 42)
	sl.value_changed.connect(on_change)
	row.add_child(sl)
	parent.add_child(row)
	return sl


func _refresh() -> void:
	_quality_btn.text = SaveManager.QUALITY_NAMES[SaveManager.graphics_quality]
	_sound_btn.text = "ON" if SaveManager.sound_enabled else "OFF"
	_vol_slider.set_value_no_signal(SaveManager.master_volume)
	_ctrl_btn.text = SaveManager.CONTROL_NAMES[SaveManager.control_mode]
	_sens_slider.set_value_no_signal(SaveManager.steer_sensitivity)
	_hud_slider.set_value_no_signal(SaveManager.hud_scale)
