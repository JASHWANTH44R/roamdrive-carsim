extends Node3D
class_name CameraRig
## Third-person chase camera for Stage 1.
##
## * The rig is a sibling of the car: it follows the car's position, swings to
##   match its heading and a SpringArm3D keeps the camera from clipping into
##   ramps / the ground.
## * "Swings out" with speed: at high speed the spring arm gets longer and the
##   FOV widens (speed-rush feel).
## * Three modes cycled by the camera button / C key:
##     0 CHASE - classic chase camera behind and above the car
##     1 CLOSE - lower, tighter camera for drifting and close-up driving
##     2 ROOF  - bonnet/roof view looking straight ahead

signal mode_changed(label: String)

@export var target_path: NodePath = ^"../Car"
## Speed (m/s) at which the speed swing / FOV boost reaches 100 %.
@export var top_speed_ref := 42.0

const MODES := [
	{
		"name": "CHASE",
		"pivot": Vector3(0.0, 1.5, 0.0),
		"pitch": -10.0, # degrees, negative = camera sits higher and looks down
		"arm": 6.2,
		"swing": 1.8, # extra arm length (m) at top speed
		"fov": 64.0,
		"fov_add": 10.0, # extra FOV at top speed
		"follow": 9.0,
		"rot": 5.5,
	},
	{
		"name": "CLOSE",
		"pivot": Vector3(0.0, 1.2, 0.0),
		"pitch": -6.0,
		"arm": 4.0,
		"swing": 0.9,
		"fov": 70.0,
		"fov_add": 8.0,
		"follow": 13.0,
		"rot": 8.0,
	},
	{
		"name": "ROOF",
		"pivot": Vector3(0.0, 1.62, 0.25),
		"pitch": -3.5,
		"arm": 0.20,
		"swing": 0.0,
		"fov": 74.0,
		"fov_add": 6.0,
		"follow": 26.0,
		"rot": 14.0,
	},
]

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

var target: Node3D
var mode_index := 0

var _yaw := 0.0
var _pitch := 0.0
var _speed_ratio := 0.0
var _shake := 0.0


func add_shake(amount: float) -> void:
	if not SaveManager.camera_shake_enabled:
		_shake = 0.0
		return
	_shake = clampf(maxf(_shake, amount), 0.0, 1.5)


func _ready() -> void:
	target = get_node_or_null(target_path)
	if target != null:
		snap()


## Jump the camera straight to its ideal pose (used on start and after a reset).
func snap() -> void:
	if target == null:
		return
	var m: Dictionary = MODES[mode_index]
	_speed_ratio = 0.0
	_yaw = _target_yaw()
	_pitch = deg_to_rad(float(m["pitch"]))
	var pivot: Vector3 = m["pivot"]
	global_position = target.global_position + pivot
	rotation = Vector3(_pitch, _yaw, 0.0)
	_apply_zoom(m)


## Switch to the next camera mode (CHASE -> CLOSE -> ROOF -> CHASE ...).
func cycle_mode() -> void:
	mode_index = (mode_index + 1) % MODES.size()
	mode_changed.emit(get_mode_name())


func get_mode_name() -> String:
	return String(MODES[mode_index]["name"])


func _target_yaw() -> float:
	if target == null:
		return _yaw
	# VehicleBody3D forward is local +Z (Vector3.MODEL_FRONT).
	var fwd := target.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		return _yaw
	fwd = fwd.normalized()
	# For a rig rotated by yaw around Y, its -Z axis points to (-sin(yaw), 0, -cos(yaw)).
	return atan2(-fwd.x, -fwd.z)


func _apply_zoom(m: Dictionary) -> void:
	var arm_len: float = float(m["arm"]) + float(m["swing"]) * _speed_ratio
	spring_arm.spring_length = maxf(arm_len, 0.05)
	camera.fov = float(m["fov"]) + float(m["fov_add"]) * _speed_ratio


func _physics_process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var m: Dictionary = MODES[mode_index]
	var pivot: Vector3 = m["pivot"]

	# Smooth position follow.
	var pivot_world: Vector3 = target.global_position + pivot
	global_position = global_position.lerp(pivot_world, 1.0 - exp(-float(m["follow"]) * delta))

	# Smooth heading follow (shortest way around).
	_yaw = lerp_angle(_yaw, _target_yaw(), 1.0 - exp(-float(m["rot"]) * delta))
	_pitch = lerpf(_pitch, deg_to_rad(float(m["pitch"])), 1.0 - exp(-6.0 * delta))
	rotation = Vector3(_pitch, _yaw, 0.0)

	# Speed-driven swing-out (smoothed so it does not snap when accelerating).
	var target_ratio := 0.0
	if target is RigidBody3D:
		var body := target as RigidBody3D
		target_ratio = clampf(body.linear_velocity.length() / top_speed_ref, 0.0, 1.0)
	_speed_ratio = lerpf(_speed_ratio, target_ratio, 1.0 - exp(-2.5 * delta))
	_apply_zoom(m)

	if SaveManager.camera_shake_enabled and _shake > 0.002:
		camera.h_offset = randf_range(-_shake, _shake) * 0.42
		camera.v_offset = randf_range(-_shake, _shake) * 0.34
		_shake = lerpf(_shake, 0.0, 1.0 - exp(-6.5 * delta))
	else:
		_shake = 0.0
		camera.h_offset = 0.0
		camera.v_offset = 0.0
