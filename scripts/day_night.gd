extends Node
class_name DayNightCycle
## Stage 3 smooth day-night cycle for Android Mobile renderer.
## Animates DirectionalLight3D rotation/color/energy, ProceduralSkyMaterial,
## ambient energy, fog tint, and emits night_mode_changed(is_night) so
## streetlights and car headlights flip automatically.

signal night_mode_changed(is_night: bool)

@export var sun_path: NodePath = ^"../Sun"
@export var env_path: NodePath = ^"../WorldEnvironment"
@export var day_duration_seconds := 180.0
## 0.0 = midnight, 0.25 = sunrise, 0.5 = noon, 0.75 = sunset.
@export_range(0.0, 1.0) var time_of_day := 0.42
@export var paused := false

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


func set_time(t: float) -> void:
	time_of_day = fposmod(t, 1.0)
	_apply(time_of_day)


func _process(delta: float) -> void:
	if paused or day_duration_seconds <= 1.0:
		return
	time_of_day = fposmod(time_of_day + delta / day_duration_seconds, 1.0)
	_apply(time_of_day)


func _apply(t: float) -> void:
	# sun_elev: -1 at midnight, 0 at dawn/dusk, +1 at noon.
	var sun_angle := (t - 0.25) * TAU
	var elev := sin(sun_angle)
	var day_f := smoothstep(-0.15, 0.22, elev)
	var dusk_f := clampf(1.0 - absf(elev) / 0.30, 0.0, 1.0)

	if _sun != null:
		_sun.rotation = Vector3(-lerpf(0.08, 1.15, maxf(elev, 0.0)) if elev > -0.1 else 0.15, 0.62, 0.0)
		var noon_col := Color(1.0, 0.96, 0.88)
		var dusk_col := Color(1.0, 0.56, 0.28)
		var moon_col := Color(0.45, 0.56, 0.82)
		var base_col := moon_col.lerp(noon_col, day_f)
		_sun.light_color = base_col.lerp(dusk_col, dusk_f * 0.7)
		_sun.light_energy = lerpf(0.18, 1.32, day_f)

	var sky_top_day := Color(0.20, 0.42, 0.80)
	var sky_top_dusk := Color(0.28, 0.24, 0.52)
	var sky_top_night := Color(0.03, 0.05, 0.12)
	var sky_top := sky_top_night.lerp(sky_top_day, day_f).lerp(sky_top_dusk, dusk_f * 0.55)

	var hor_day := Color(0.68, 0.80, 0.92)
	var hor_dusk := Color(0.95, 0.52, 0.28)
	var hor_night := Color(0.07, 0.09, 0.18)
	var hor := hor_night.lerp(hor_day, day_f).lerp(hor_dusk, dusk_f * 0.78)

	if _sky_mat != null:
		_sky_mat.sky_top_color = sky_top
		_sky_mat.sky_horizon_color = hor
		_sky_mat.ground_horizon_color = hor

	if _env != null:
		_env.fog_light_color = hor
		_env.ambient_light_energy = lerpf(0.28, 1.0, day_f)

	var night_now := elev < -0.02
	if night_now != _is_night:
		_is_night = night_now
		night_mode_changed.emit(_is_night)
