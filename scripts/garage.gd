extends Node3D
## Stage 5 Garage & Vehicle Select screen.
## Features live 3D rotating vehicle preview, 4 VehicleData vehicles,
## paint picker + swatches, wheel style, body kit, and Lv 0..3 physics upgrades.

@onready var turntable: Node3D = $Turntable
@onready var preview_car: SimCar = $Turntable/PreviewCar

@onready var coins_label: Label = $UI/TopBar/CoinsLabel
@onready var name_label: Label = $UI/InfoPanel/VBox/NameLabel
@onready var desc_label: Label = $UI/InfoPanel/VBox/DescLabel
@onready var stats_label: Label = $UI/InfoPanel/VBox/StatsLabel
@onready var action_btn: Button = $UI/InfoPanel/VBox/ActionBtn

@onready var color_picker: ColorPickerButton = $UI/CustomPanel/VBox/PaintRow/ColorPicker
@onready var wheel_btn: Button = $UI/CustomPanel/VBox/WheelRow/WheelBtn
@onready var kit_btn: Button = $UI/CustomPanel/VBox/KitRow/KitBtn
@onready var eng_btn: Button = $UI/CustomPanel/VBox/EngineRow/EngineBtn
@onready var tire_btn: Button = $UI/CustomPanel/VBox/TireRow/TireBtn
@onready var susp_btn: Button = $UI/CustomPanel/VBox/SuspRow/SuspBtn
@onready var ad_btn: Button = $UI/CustomPanel/VBox/AdBtn

var _vehicles: Array[VehicleData] = []
var _browse_idx := 0


func _ready() -> void:
	_vehicles = SaveManager.get_vehicles()
	for i in range(_vehicles.size()):
		if _vehicles[i].id == SaveManager.selected_vehicle_id:
			_browse_idx = i
			break

	preview_car.set_showcase_mode(true)

	$UI/InfoPanel/VBox/NavRow/PrevBtn.pressed.connect(func() -> void:
		_browse_idx = (_browse_idx - 1 + _vehicles.size()) % _vehicles.size()
		_refresh()
	)
	$UI/InfoPanel/VBox/NavRow/NextBtn.pressed.connect(func() -> void:
		_browse_idx = (_browse_idx + 1) % _vehicles.size()
		_refresh()
	)
	action_btn.pressed.connect(_on_action_pressed)

	$UI/TopBar/BackBtn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	$UI/TopBar/DriveBtn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	)

	color_picker.color_changed.connect(func(c: Color) -> void:
		var id := _current_vehicle().id
		SaveManager.set_paint_color(id, c)
		preview_car.set_paint_color(c)
	)

	wheel_btn.pressed.connect(func() -> void:
		var id := _current_vehicle().id
		var next := (SaveManager.get_wheel_style(id) + 1) % SaveManager.WHEEL_STYLE_NAMES.size()
		SaveManager.set_wheel_style(id, next)
		_refresh()
	)

	kit_btn.pressed.connect(func() -> void:
		var id := _current_vehicle().id
		var next := (SaveManager.get_body_kit(id) + 1) % SaveManager.BODY_KIT_NAMES.size()
		SaveManager.set_body_kit(id, next)
		_refresh()
	)

	eng_btn.pressed.connect(func() -> void:
		SaveManager.buy_upgrade(_current_vehicle().id, "engine")
		_refresh()
	)
	tire_btn.pressed.connect(func() -> void:
		SaveManager.buy_upgrade(_current_vehicle().id, "tires")
		_refresh()
	)
	susp_btn.pressed.connect(func() -> void:
		SaveManager.buy_upgrade(_current_vehicle().id, "suspension")
		_refresh()
	)

	ad_btn.pressed.connect(func() -> void:
		ad_btn.text = "LOADING..."
		AdManager.request_rewarded_coins(250)
	)
	AdManager.ad_reward_earned.connect(_on_ad_reward)
	AdManager.ad_failed.connect(_on_ad_failed)
	SaveManager.coins_changed.connect(_on_coins_changed)
	_refresh()


func _exit_tree() -> void:
	if AdManager.ad_reward_earned.is_connected(_on_ad_reward):
		AdManager.ad_reward_earned.disconnect(_on_ad_reward)
	if AdManager.ad_failed.is_connected(_on_ad_failed):
		AdManager.ad_failed.disconnect(_on_ad_failed)
	if SaveManager.coins_changed.is_connected(_on_coins_changed):
		SaveManager.coins_changed.disconnect(_on_coins_changed)


func _on_ad_reward(amount: int) -> void:
	ad_btn.text = "FREE +%d COINS (AD)" % amount
	_refresh()


func _on_ad_failed(reason: String) -> void:
	ad_btn.text = reason


func _on_coins_changed(_c: int) -> void:
	_refresh()


func _process(delta: float) -> void:
	if turntable != null:
		turntable.rotate_y(0.38 * delta)


func _current_vehicle() -> VehicleData:
	return _vehicles[_browse_idx]


func _on_action_pressed() -> void:
	var v := _current_vehicle()
	if not SaveManager.is_unlocked(v.id):
		if SaveManager.unlock_vehicle(v.id):
			_refresh()
	else:
		SaveManager.select_vehicle(v.id)
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _refresh() -> void:
	var v := _current_vehicle()
	var cfg := SaveManager.get_vehicle_config(v.id)
	preview_car.apply_vehicle_config(cfg)

	coins_label.text = "COINS: %d" % SaveManager.coins
	name_label.text = v.display_name
	desc_label.text = v.description

	var eng_lvl: int = cfg["engine_lvl"]
	var tire_lvl: int = cfg["tires_lvl"]
	var susp_lvl: int = cfg["suspension_lvl"]
	var eff_pwr := int(round(v.max_engine_force * (1.0 + eng_lvl * 0.14)))
	var eff_spd := int(round(v.top_speed_kmh * (1.0 + eng_lvl * 0.07)))
	var eff_grip := snappedf(v.rear_friction * (1.0 + tire_lvl * 0.09), 0.01)
	stats_label.text = (
		"Power: %d N   |   Top Speed: %d km/h\nGrip: %.2f   |   Mass: %d kg   |   Drift: %.1fx"
		% [eff_pwr, eff_spd, eff_grip, int(v.mass), v.drift_score_bonus]
	)

	var unlocked := SaveManager.is_unlocked(v.id)
	if not unlocked:
		action_btn.text = "BUY (%d COINS)" % v.price
		action_btn.disabled = SaveManager.coins < v.price
	else:
		action_btn.text = "SELECT & DRIVE"
		action_btn.disabled = false

	color_picker.color = cfg["paint"]
	wheel_btn.text = SaveManager.WHEEL_STYLE_NAMES[int(cfg["wheel_style"])]
	kit_btn.text = SaveManager.BODY_KIT_NAMES[int(cfg["body_kit"])]

	_update_upgrade_btn(eng_btn, v.id, "engine", eng_lvl)
	_update_upgrade_btn(tire_btn, v.id, "tires", tire_lvl)
	_update_upgrade_btn(susp_btn, v.id, "suspension", susp_lvl)


func _update_upgrade_btn(btn: Button, id: String, stat: String, lvl: int) -> void:
	var cost := SaveManager.get_upgrade_cost(id, stat)
	if cost < 0:
		btn.text = "MAX (Lv%d)" % lvl
		btn.disabled = true
	else:
		btn.text = "Lv%d -> %dc" % [lvl, cost]
		btn.disabled = SaveManager.coins < cost or not SaveManager.is_unlocked(id)
