extends Panel
class_name SettingsPanel
## Reusable settings modal used from both Main Menu and Pause Menu.
## Reads and writes directly to SaveManager (persisted to user://save.cfg).

signal closed

var _quality_btn: Button
var _sound_btn: Button
var _vol_slider: HSlider
var _ctrl_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_refresh()


func _build_ui() -> void:
	custom_minimum_size = Vector2(620, 470)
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
	vbox.add_theme_constant_override("separation", 20)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	vbox.add_child(title)

	_quality_btn = _add_row_button(vbox, "Graphics Quality", func() -> void:
		SaveManager.set_graphics_quality((SaveManager.graphics_quality + 1) % 3)
		_refresh()
	)

	_sound_btn = _add_row_button(vbox, "Sound", func() -> void:
		SaveManager.set_sound_enabled(not SaveManager.sound_enabled)
		_refresh()
	)

	var vol_row := HBoxContainer.new()
	vol_row.add_theme_constant_override("separation", 18)
	var vol_lbl := Label.new()
	vol_lbl.text = "Volume"
	vol_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol_lbl.add_theme_font_size_override("font_size", 26)
	vol_row.add_child(vol_lbl)
	_vol_slider = HSlider.new()
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 1.0
	_vol_slider.step = 0.05
	_vol_slider.custom_minimum_size = Vector2(260, 42)
	_vol_slider.value_changed.connect(func(v: float) -> void:
		SaveManager.set_master_volume(v)
	)
	vol_row.add_child(_vol_slider)
	vbox.add_child(vol_row)

	_ctrl_btn = _add_row_button(vbox, "Steering Controls", func() -> void:
		SaveManager.set_control_mode((SaveManager.control_mode + 1) % 2)
		_refresh()
	)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "DONE"
	close_btn.custom_minimum_size = Vector2(0, 62)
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
	lbl.add_theme_font_size_override("font_size", 26)
	row.add_child(lbl)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(240, 56)
	btn.add_theme_font_size_override("font_size", 24)
	btn.pressed.connect(on_press)
	row.add_child(btn)
	parent.add_child(row)
	return btn


func _refresh() -> void:
	_quality_btn.text = SaveManager.QUALITY_NAMES[SaveManager.graphics_quality]
	_sound_btn.text = "ON" if SaveManager.sound_enabled else "OFF"
	_vol_slider.set_value_no_signal(SaveManager.master_volume)
	_ctrl_btn.text = SaveManager.CONTROL_NAMES[SaveManager.control_mode]
