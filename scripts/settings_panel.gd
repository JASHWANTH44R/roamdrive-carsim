extends Panel
class_name SettingsPanel
## Reusable settings modal used from both Main Menu and Pause Menu.
## Exposes Graphics Quality, Sound, Volume, Steering Mode, Steering Sensitivity,
## Wheel Size (S/M/L), Pedal Size (S/M/L), HUD Scale (default 115%),
## Button Opacity, and Control Positioning (Compact/Standard/Wide).

signal closed

var _quality_btn: Button
var _sound_btn: Button
var _vol_slider: HSlider
var _ctrl_btn: Button
var _sens_slider: HSlider
var _wheel_sz_btn: Button
var _pedal_sz_btn: Button
var _hud_slider: HSlider
var _opacity_slider: HSlider
var _pos_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_refresh()


func _build_ui() -> void:
	custom_minimum_size = Vector2(720, 640)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.07, 0.10, 0.97)
	bg.border_color = Color(0.98, 0.78, 0.20, 0.75)
	bg.set_border_width_all(3)
	bg.set_corner_radius_all(22)
	add_theme_stylebox_override("panel", bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	margin.add_child(outer)

	var title := Label.new()
	title.text = "SETTINGS & CONTROLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22))
	title.add_theme_font_size_override("font_size", 32)
	outer.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(vbox)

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
	_sens_slider = _add_row_slider(vbox, "Steer Sensitivity", 0.5, 2.0, 0.05, func(v: float) -> void:
		SaveManager.set_steer_sensitivity(v)
	)
	_wheel_sz_btn = _add_row_button(vbox, "Steering Wheel Size", func() -> void:
		SaveManager.set_wheel_size((SaveManager.wheel_size + 1) % SaveManager.SIZE_NAMES.size())
		_refresh()
	)
	_pedal_sz_btn = _add_row_button(vbox, "Pedal Size", func() -> void:
		SaveManager.set_pedal_size((SaveManager.pedal_size + 1) % SaveManager.SIZE_NAMES.size())
		_refresh()
	)
	_hud_slider = _add_row_slider(vbox, "HUD Scale", 0.85, 1.30, 0.05, func(v: float) -> void:
		SaveManager.set_hud_scale(v)
	)
	_opacity_slider = _add_row_slider(vbox, "Button Opacity", 0.45, 1.0, 0.05, func(v: float) -> void:
		SaveManager.set_hud_opacity(v)
	)
	_pos_btn = _add_row_button(vbox, "Control Positioning", func() -> void:
		SaveManager.set_hud_pos_preset((SaveManager.hud_pos_preset + 1) % SaveManager.HUD_POS_NAMES.size())
		_refresh()
	)

	var close_btn := Button.new()
	close_btn.text = "DONE"
	close_btn.custom_minimum_size = Vector2(0, 54)
	close_btn.add_theme_font_size_override("font_size", 26)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.98, 0.78, 0.14, 1.0)
	sb.set_corner_radius_all(10)
	close_btn.add_theme_stylebox_override("normal", sb)
	close_btn.add_theme_stylebox_override("hover", sb)
	close_btn.add_theme_color_override("font_color", Color(0.08, 0.06, 0.02))
	close_btn.pressed.connect(func() -> void:
		visible = false
		closed.emit()
	)
	outer.add_child(close_btn)


func _add_row_button(parent: VBoxContainer, label_text: String, on_press: Callable) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 21)
	row.add_child(lbl)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(230, 44)
	btn.add_theme_font_size_override("font_size", 20)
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
	row.add_theme_constant_override("separation", 16)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 21)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.custom_minimum_size = Vector2(230, 38)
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
	_wheel_sz_btn.text = SaveManager.SIZE_NAMES[SaveManager.wheel_size]
	_pedal_sz_btn.text = SaveManager.SIZE_NAMES[SaveManager.pedal_size]
	_hud_slider.set_value_no_signal(SaveManager.hud_scale)
	_opacity_slider.set_value_no_signal(SaveManager.hud_opacity)
	_pos_btn.text = SaveManager.HUD_POS_NAMES[SaveManager.hud_pos_preset]
