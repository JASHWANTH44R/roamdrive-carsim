extends Node
class_name DayNightCycle
## Cinematic desert day-night cycle with dynamic sandstorm fog blending.

signal night_mode_changed(is_night: bool)

@export var sun_path: NodePath = ^"../Sun"
@export var env_path: NodePath = ^"../WorldEnvironment"
@export var day_duration_seconds := 210.0
@export_range(0.0, 1.0) var time_of_day := 0.43
@export var paused := false

var storm_intensity := 0.0

var _sun: DirectionalLight3D
var _sky_mat: ProceduralSkyMaterial
var _env: Environment
var _is_night := false


func _ready() -> void:
	_sun = get_node_or_null(sun_path) as DirectionalLight3D
	var we := get_node_or_null(env_path) as WorldEnvironment
	if we != null and we.environment != null:
		_env = we.environment
		if _env.sky != null and _env.sky.sky_material is ProceduralSkyMaterial:
			_sky_mat = _env.sky.sky_material as ProceduralSkyMaterial
	_apply(time_of_day)


func is_night() -> bool:
	return _is_night


func set_storm_intensity(val: float) -> void:
	storm_intensity = clampf(val, 0.0, 1.0)


func _process(delta: float) -> void:
	if not paused and day_duration_seconds > 1.0:
		time_of_day = fposmod(time_of_day + delta / day_duration_seconds, 1.0)
	_apply(time_of_day)


func _apply(t: float) -> void:
	var sun_angle := (t - 0.25) * TAU
	var elev := sin(sun_angle)
	var day_f := smoothstep(-0.15, 0.22, elev)
	var dusk_f := clampf(1.0 - absf(elev) / 0.30, 0.0, 1.0)

	if _sun != null:
		_sun.rotation = Vector3(-lerpf(0.10, 1.08, maxf(elev, 0.0)) if elev > -0.1 else 0.18, 0.65, 0.0)
		var noon_col := Color(1.0, 0.94, 0.84)
		var dusk_col := Color(1.0, 0.54, 0.26)
		var moon_col := Color(0.45, 0.56, 0.82)
		var base_col := moon_col.lerp(noon_col, day_f)
		_sun.light_color = base_col.lerp(dusk_col, dusk_f * 0.72)
		var clear_energy := lerpf(0.22, 1.38, day_f)
		_sun.light_energy = lerpf(clear_energy, clear_energy * 0.58, storm_intensity)

	var sky_top_day := Color(0.22, 0.45, 0.82)
	var sky_top_dusk := Color(0.32, 0.24, 0.50)
	var sky_top_night := Color(0.03, 0.05, 0.12)
	var sky_top := sky_top_night.lerp(sky_top_day, day_f).lerp(sky_top_dusk, dusk_f * 0.55)

	var hor_day := Color(0.86, 0.76, 0.62)
	var hor_dusk := Color(0.96, 0.54, 0.28)
	var hor_night := Color(0.07, 0.09, 0.16)
	var hor := hor_night.lerp(hor_day, day_f).lerp(hor_dusk, dusk_f * 0.75)

	var storm_col := Color(0.76, 0.52, 0.28).lerp(Color(0.18, 0.14, 0.12), 1.0 - day_f)
	sky_top = sky_top.lerp(storm_col, storm_intensity * 0.78)
	hor = hor.lerp(storm_col, storm_intensity * 0.85)

	if _sky_mat != null:
		_sky_mat.sky_top_color = sky_top
		_sky_mat.sky_horizon_color = hor
		_sky_mat.ground_horizon_color = hor

	if _env != null:
		_env.fog_light_color = hor
		_env.fog_density = lerpf(0.00055, 0.0092, storm_intensity)
		_env.ambient_light_energy = lerpf(0.32, 1.05, day_f)

	var night_now := elev < -0.02
	if night_now != _is_night:
		_is_night = night_now
		night_mode_changed.emit(_is_night)
