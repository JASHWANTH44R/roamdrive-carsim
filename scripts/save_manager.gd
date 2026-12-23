extends Node
## Autoload: SaveManager
## Manages the 14 Military Heavy-Desert Vehicles, coins, upgrades, customization,
## best scores, and HUD/control/graphics settings persisted to user://save.cfg.

signal coins_changed(total_coins: int)
signal garage_changed
signal settings_changed

const SAVE_PATH := "user://save.cfg"
const MAX_UPGRADE_LEVEL := 3

const VEHICLE_PATHS := [
	# Desert 4x4 (3)
	"res://resources/vehicles/post_apocalyptic_uaz.tres",
	"res://resources/vehicles/desert_patrol.tres",
	"res://resources/vehicles/sand_buggy.tres",
	# Armored (2)
	"res://resources/vehicles/armored_truck.tres",
	"res://resources/vehicles/heavy_armored.tres",
	# Tankers (1)
	"res://resources/vehicles/fuel_tanker.tres",
	# Heavy Trucks (2)
	"res://resources/vehicles/army_6x6.tres",
	"res://resources/vehicles/cargo_truck.tres",
]

const CATEGORIES := ["All", "Desert 4x4", "Armored", "Tankers", "Heavy Trucks"]
const UPGRADE_COSTS := [180, 420, 780]

const WHEEL_STYLE_NAMES := ["Tactical Dark", "Desert Tan", "Steel Silver"]
const BODY_KIT_NAMES := ["Stock", "Reinforced", "Heavy Spec"]
const QUALITY_NAMES := ["Low", "Medium", "High"]
const CONTROL_NAMES := ["Steering Wheel", "Buttons", "Tilt"]
const SUSPENSION_NAMES := ["Soft", "Balanced", "Stiff"]
const TERRAIN_NAMES := ["SAND", "ROCK", "MUD", "AUTO"]
const SIZE_NAMES := ["Small", "Medium", "Large"]
const HUD_POS_NAMES := ["Compact", "Standard", "Wide"]

var coins := 1500
var selected_vehicle_id := "post_apocalyptic_uaz"
var test_drive_vehicle_id := "" # Non-persisted: lets players test drive any rig!
var unlocked_vehicles: Array[String] = ["post_apocalyptic_uaz", "desert_patrol", "sand_buggy", "army_6x6"]
var best_drift_score := 0
var best_jump_meters := 0.0

var graphics_quality := 1
var sound_enabled := true
var master_volume := 0.85
var control_mode := 0
var steer_sensitivity := 1.0
var brake_sensitivity := 1.0
var hud_scale := 1.15      # Default 115% per mobile ergonomics update
var wheel_size := 1        # 0=Small, 1=Medium, 2=Large
var pedal_size := 1        # 0=Small, 1=Medium, 2=Large
var hud_opacity := 0.94    # 0.45..1.00
var hud_pos_preset := 1    # 0=Compact, 1=Standard, 2=Wide
var traction_control := true
var stability_assist := true
var auto_transmission := true
var camera_shake_enabled := true
var suspension_preset := 1 # 0 = Soft, 1 = Balanced, 2 = Stiff
var terrain_mode := 3      # 0 = SAND, 1 = ROCK, 2 = MUD, 3 = AUTO

var _paint_colors: Dictionary = {}
var _wheel_styles: Dictionary = {}
var _body_kits: Dictionary = {}
var _upgrades: Dictionary = {}

var _catalog: Array[VehicleData] = []
var _catalog_by_id: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_catalog()
	load_game()
	apply_global_settings()


func _load_catalog() -> void:
	_catalog.clear()
	_catalog_by_id.clear()
	for path in VEHICLE_PATHS:
		var res := load(path) as VehicleData
		if res != null:
			_catalog.append(res)
			_catalog_by_id[res.id] = res


func get_vehicles() -> Array[VehicleData]:
	return _catalog


func get_vehicles_by_category(cat: String) -> Array[VehicleData]:
	if cat == "All" or cat == "":
		return _catalog
	var filtered: Array[VehicleData] = []
	for v in _catalog:
		if v.category == cat:
			filtered.append(v)
	return filtered


func get_vehicle(id: String) -> VehicleData:
	if _catalog_by_id.has(id):
		return _catalog_by_id[id]
	if not _catalog.is_empty():
		return _catalog[0]
	return null


func get_selected_vehicle() -> VehicleData:
	return get_vehicle(selected_vehicle_id)


func is_unlocked(id: String) -> bool:
	var v := get_vehicle(id)
	if v != null and v.price <= 0:
		return true
	return unlocked_vehicles.has(id)


func unlock_vehicle(id: String) -> bool:
	var v := get_vehicle(id)
	if v == null or is_unlocked(id):
		return false
	if not spend_coins(v.price):
		return false
	unlocked_vehicles.append(id)
	selected_vehicle_id = id
	save_game()
	garage_changed.emit()
	return true


func select_vehicle(id: String) -> void:
	if not is_unlocked(id) or not _catalog_by_id.has(id):
		return
	selected_vehicle_id = id
	save_game()
	garage_changed.emit()


func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	coins += amount
	save_game()
	coins_changed.emit(coins)


func spend_coins(amount: int) -> bool:
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	save_game()
	coins_changed.emit(coins)
	return true


func record_drift_score(points: int) -> void:
	if points > best_drift_score:
		best_drift_score = points
		save_game()


func record_jump_distance(meters: float) -> void:
	if meters > best_jump_meters:
		best_jump_meters = meters
		save_game()


func get_paint_color(id: String) -> Color:
	if _paint_colors.has(id):
		return _paint_colors[id]
	var v := get_vehicle(id)
	return v.default_color if v != null else Color(0.76, 0.64, 0.42)


func set_paint_color(id: String, color: Color) -> void:
	_paint_colors[id] = color
	save_game()
	garage_changed.emit()


func get_wheel_style(id: String) -> int:
	return int(_wheel_styles.get(id, 0))


func set_wheel_style(id: String, style_idx: int) -> void:
	_wheel_styles[id] = clampi(style_idx, 0, WHEEL_STYLE_NAMES.size() - 1)
	save_game()
	garage_changed.emit()


func get_body_kit(id: String) -> int:
	return int(_body_kits.get(id, 0))


func set_body_kit(id: String, kit_idx: int) -> void:
	_body_kits[id] = clampi(kit_idx, 0, BODY_KIT_NAMES.size() - 1)
	save_game()
	garage_changed.emit()


func get_upgrade_level(id: String, stat: String) -> int:
	if not _upgrades.has(id):
		return 0
	return int((_upgrades[id] as Dictionary).get(stat, 0))


func get_upgrade_cost(id: String, stat: String) -> int:
	var lvl := get_upgrade_level(id, stat)
	if lvl >= MAX_UPGRADE_LEVEL:
		return -1
	return UPGRADE_COSTS[lvl]


func buy_upgrade(id: String, stat: String) -> bool:
	var cost := get_upgrade_cost(id, stat)
	if cost < 0 or not spend_coins(cost):
		return false
	if not _upgrades.has(id):
		_upgrades[id] = {"engine": 0, "tires": 0, "suspension": 0}
	var entry: Dictionary = _upgrades[id]
	entry[stat] = clampi(int(entry.get(stat, 0)) + 1, 0, MAX_UPGRADE_LEVEL)
	_upgrades[id] = entry
	save_game()
	garage_changed.emit()
	return true


func get_vehicle_config(id: String) -> Dictionary:
	return {
		"data": get_vehicle(id),
		"paint": get_paint_color(id),
		"wheel_style": get_wheel_style(id),
		"body_kit": get_body_kit(id),
		"engine_lvl": get_upgrade_level(id, "engine"),
		"tires_lvl": get_upgrade_level(id, "tires"),
		"suspension_lvl": get_upgrade_level(id, "suspension"),
	}


func set_graphics_quality(level: int) -> void:
	graphics_quality = clampi(level, 0, 2)
	apply_global_settings()
	save_game()
	settings_changed.emit()


func set_sound_enabled(enabled: bool) -> void:
	sound_enabled = enabled
	apply_global_settings()
	save_game()
	settings_changed.emit()


func set_master_volume(vol: float) -> void:
	master_volume = clampf(vol, 0.0, 1.0)
	apply_global_settings()
	save_game()
	settings_changed.emit()


func set_control_mode(mode: int) -> void:
	control_mode = clampi(mode, 0, CONTROL_NAMES.size() - 1)
	save_game()
	settings_changed.emit()


func set_steer_sensitivity(val: float) -> void:
	steer_sensitivity = clampf(val, 0.5, 2.0)
	save_game()
	settings_changed.emit()


func set_brake_sensitivity(val: float) -> void:
	brake_sensitivity = clampf(val, 0.5, 1.8)
	save_game()
	settings_changed.emit()


func set_traction_control(enabled: bool) -> void:
	traction_control = enabled
	save_game()
	settings_changed.emit()


func set_stability_assist(enabled: bool) -> void:
	stability_assist = enabled
	save_game()
	settings_changed.emit()


func set_auto_transmission(enabled: bool) -> void:
	auto_transmission = enabled
	save_game()
	settings_changed.emit()


func set_camera_shake_enabled(enabled: bool) -> void:
	camera_shake_enabled = enabled
	save_game()
	settings_changed.emit()


func set_suspension_preset(preset: int) -> void:
	suspension_preset = clampi(preset, 0, SUSPENSION_NAMES.size() - 1)
	save_game()
	settings_changed.emit()


func set_terrain_mode(mode: int) -> void:
	terrain_mode = clampi(mode, 0, TERRAIN_NAMES.size() - 1)
	save_game()
	settings_changed.emit()


func set_hud_scale(val: float) -> void:
	hud_scale = clampf(val, 0.85, 1.30)
	save_game()
	settings_changed.emit()


func set_wheel_size(sz: int) -> void:
	wheel_size = clampi(sz, 0, SIZE_NAMES.size() - 1)
	save_game()
	settings_changed.emit()


func set_pedal_size(sz: int) -> void:
	pedal_size = clampi(sz, 0, SIZE_NAMES.size() - 1)
	save_game()
	settings_changed.emit()


func set_hud_opacity(val: float) -> void:
	hud_opacity = clampf(val, 0.45, 1.0)
	save_game()
	settings_changed.emit()


func set_hud_pos_preset(preset: int) -> void:
	hud_pos_preset = clampi(preset, 0, HUD_POS_NAMES.size() - 1)
	save_game()
	settings_changed.emit()


func apply_global_settings() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, not sound_enabled or master_volume <= 0.005)
		AudioServer.set_bus_volume_db(master_idx, linear_to_db(maxf(master_volume, 0.001)))
	var vp := get_viewport()
	if vp != null:
		match graphics_quality:
			0:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.scaling_3d_scale = 0.75
			1:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.scaling_3d_scale = 0.90
			2:
				vp.msaa_3d = Viewport.MSAA_2X
				vp.scaling_3d_scale = 1.0


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "coins", coins)
	cfg.set_value("progress", "selected_vehicle", selected_vehicle_id)
	cfg.set_value("progress", "unlocked_vehicles", unlocked_vehicles)
	cfg.set_value("progress", "best_drift_score", best_drift_score)
	cfg.set_value("progress", "best_jump_meters", best_jump_meters)
	cfg.set_value("settings", "graphics_quality", graphics_quality)
	cfg.set_value("settings", "sound_enabled", sound_enabled)
	cfg.set_value("settings", "master_volume", master_volume)
	cfg.set_value("settings", "control_mode", control_mode)
	cfg.set_value("settings", "steer_sensitivity", steer_sensitivity)
	cfg.set_value("settings", "brake_sensitivity", brake_sensitivity)
	cfg.set_value("settings", "hud_scale", hud_scale)
	cfg.set_value("settings", "wheel_size", wheel_size)
	cfg.set_value("settings", "pedal_size", pedal_size)
	cfg.set_value("settings", "hud_opacity", hud_opacity)
	cfg.set_value("settings", "hud_pos_preset", hud_pos_preset)
	cfg.set_value("settings", "traction_control", traction_control)
	cfg.set_value("settings", "stability_assist", stability_assist)
	cfg.set_value("settings", "auto_transmission", auto_transmission)
	cfg.set_value("settings", "camera_shake_enabled", camera_shake_enabled)
	cfg.set_value("settings", "suspension_preset", suspension_preset)
	cfg.set_value("settings", "terrain_mode", terrain_mode)
	for v in _catalog:
		var section := "vehicle_" + v.id
		cfg.set_value(section, "paint", get_paint_color(v.id))
		cfg.set_value(section, "wheel_style", get_wheel_style(v.id))
		cfg.set_value(section, "body_kit", get_body_kit(v.id))
		cfg.set_value(section, "engine", get_upgrade_level(v.id, "engine"))
		cfg.set_value(section, "tires", get_upgrade_level(v.id, "tires"))
		cfg.set_value(section, "suspension", get_upgrade_level(v.id, "suspension"))
	cfg.save(SAVE_PATH)


func load_game() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	coins = maxi(int(cfg.get_value("progress", "coins", coins)), 0)
	selected_vehicle_id = String(cfg.get_value("progress", "selected_vehicle", "post_apocalyptic_uaz"))
	var saved_unlocked: Variant = cfg.get_value("progress", "unlocked_vehicles", ["post_apocalyptic_uaz"])
	if saved_unlocked is Array:
		unlocked_vehicles.clear()
		for item in saved_unlocked:
			var sid := String(item)
			if _catalog_by_id.has(sid):
				unlocked_vehicles.append(sid)
	for free_id: String in ["post_apocalyptic_uaz", "desert_patrol", "sand_buggy", "army_6x6"]:
		if not unlocked_vehicles.has(free_id):
			unlocked_vehicles.append(free_id)
	# Migrate any removed vehicle IDs cleanly to the Post-Apocalyptic UAZ
	if not _catalog_by_id.has(selected_vehicle_id) or not is_unlocked(selected_vehicle_id):
		selected_vehicle_id = "post_apocalyptic_uaz"

	best_drift_score = int(cfg.get_value("progress", "best_drift_score", 0))
	best_jump_meters = float(cfg.get_value("progress", "best_jump_meters", 0.0))
	graphics_quality = clampi(int(cfg.get_value("settings", "graphics_quality", 1)), 0, 2)
	sound_enabled = bool(cfg.get_value("settings", "sound_enabled", true))
	master_volume = clampf(float(cfg.get_value("settings", "master_volume", 0.85)), 0.0, 1.0)
	control_mode = clampi(int(cfg.get_value("settings", "control_mode", 0)), 0, CONTROL_NAMES.size() - 1)
	steer_sensitivity = clampf(float(cfg.get_value("settings", "steer_sensitivity", 1.0)), 0.5, 2.0)
	brake_sensitivity = clampf(float(cfg.get_value("settings", "brake_sensitivity", 1.0)), 0.5, 1.8)
	hud_scale = clampf(float(cfg.get_value("settings", "hud_scale", 1.15)), 0.85, 1.30)
	wheel_size = clampi(int(cfg.get_value("settings", "wheel_size", 1)), 0, SIZE_NAMES.size() - 1)
	pedal_size = clampi(int(cfg.get_value("settings", "pedal_size", 1)), 0, SIZE_NAMES.size() - 1)
	hud_opacity = clampf(float(cfg.get_value("settings", "hud_opacity", 0.94)), 0.45, 1.0)
	hud_pos_preset = clampi(int(cfg.get_value("settings", "hud_pos_preset", 1)), 0, HUD_POS_NAMES.size() - 1)
	traction_control = bool(cfg.get_value("settings", "traction_control", true))
	stability_assist = bool(cfg.get_value("settings", "stability_assist", true))
	auto_transmission = bool(cfg.get_value("settings", "auto_transmission", true))
	camera_shake_enabled = bool(cfg.get_value("settings", "camera_shake_enabled", true))
	suspension_preset = clampi(int(cfg.get_value("settings", "suspension_preset", 1)), 0, SUSPENSION_NAMES.size() - 1)
	terrain_mode = clampi(int(cfg.get_value("settings", "terrain_mode", 3)), 0, TERRAIN_NAMES.size() - 1)

	for v in _catalog:
		var section := "vehicle_" + v.id
		if not cfg.has_section(section):
			continue
		var p: Variant = cfg.get_value(section, "paint", v.default_color)
		if p is Color:
			_paint_colors[v.id] = p
		_wheel_styles[v.id] = int(cfg.get_value(section, "wheel_style", 0))
		_body_kits[v.id] = int(cfg.get_value(section, "body_kit", 0))
		_upgrades[v.id] = {
			"engine": clampi(int(cfg.get_value(section, "engine", 0)), 0, MAX_UPGRADE_LEVEL),
			"tires": clampi(int(cfg.get_value(section, "tires", 0)), 0, MAX_UPGRADE_LEVEL),
			"suspension": clampi(int(cfg.get_value(section, "suspension", 0)), 0, MAX_UPGRADE_LEVEL),
		}
