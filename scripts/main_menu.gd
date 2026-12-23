extends Node3D
## Stage 5 Main Menu with live 3D showcase turntable of the selected vehicle.

@onready var turntable: Node3D = $Turntable
@onready var car: SimCar = $Turntable/ShowcaseCar
@onready var coins_label: Label = $UI/TopBar/CoinsLabel
@onready var best_label: Label = $UI/TopBar/BestLabel
@onready var menu_box: Control = $UI/MenuPanel
@onready var settings_panel: SettingsPanel = $UI/SettingsPanel


func _ready() -> void:
	var cfg := SaveManager.get_vehicle_config(SaveManager.selected_vehicle_id)
	car.apply_vehicle_config(cfg)
	car.set_showcase_mode(true)

	SaveManager.coins_changed.connect(_refresh_header)
	settings_panel.closed.connect(func() -> void: menu_box.visible = true)
	_refresh_header(SaveManager.coins)

	$UI/MenuPanel/VBox/PlayBtn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	)
	$UI/MenuPanel/VBox/GarageBtn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/garage.tscn")
	)
	$UI/MenuPanel/VBox/SettingsBtn.pressed.connect(func() -> void:
		menu_box.visible = false
		settings_panel.visible = true
	)
	$UI/MenuPanel/VBox/AdBtn.pressed.connect(_on_watch_ad)

	AdManager.ad_reward_earned.connect(_on_ad_reward)
	AdManager.ad_failed.connect(_on_ad_failed)


func _exit_tree() -> void:
	if SaveManager.coins_changed.is_connected(_refresh_header):
		SaveManager.coins_changed.disconnect(_refresh_header)
	if AdManager.ad_reward_earned.is_connected(_on_ad_reward):
		AdManager.ad_reward_earned.disconnect(_on_ad_reward)
	if AdManager.ad_failed.is_connected(_on_ad_failed):
		AdManager.ad_failed.disconnect(_on_ad_failed)


func _on_ad_failed(msg: String) -> void:
	$UI/MenuPanel/VBox/AdBtn.text = msg


func _process(delta: float) -> void:
	if turntable != null:
		turntable.rotate_y(0.32 * delta)


func _refresh_header(total_coins: int) -> void:
	coins_label.text = "COINS: %d" % total_coins
	best_label.text = "BEST DRIFT: %d   |   BEST JUMP: %.1fm" % [
		SaveManager.best_drift_score,
		SaveManager.best_jump_meters,
	]


func _on_watch_ad() -> void:
	$UI/MenuPanel/VBox/AdBtn.text = "LOADING..."
	AdManager.request_rewarded_coins(250)


func _on_ad_reward(amount: int) -> void:
	$UI/MenuPanel/VBox/AdBtn.text = "WATCH AD (+%d COINS)" % amount
