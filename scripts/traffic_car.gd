extends PathFollow3D
class_name TrafficCar
## Lightweight Stage 3 AI traffic vehicle following a Path3D loop.
## Uses a single forward RayCast3D to brake smoothly for the player or other
## traffic cars without the mobile CPU cost of a 4-wheel VehicleBody3D.

@export var cruise_speed := 13.0 # m/s (~47 km/h)
@export var accel := 6.5
@export var decel := 16.0
@export var car_color := Color(0.25, 0.55, 0.85)

var _speed := 0.0
var _ray: RayCast3D
var _body: AnimatableBody3D
var _bump_cooldown := 0.0


func setup(color: Color, speed: float, start_ratio: float) -> void:
	car_color = color
	cruise_speed = speed
	progress_ratio = fposmod(start_ratio, 1.0)
	loop = true
	rotation_mode = PathFollow3D.ROTATION_ORIENTED
	cubic_interp = false
	_build_visual()


func _build_visual() -> void:
	_body = AnimatableBody3D.new()
	_body.collision_layer = 4 # Traffic/debris layer (player collides with it)
	_body.collision_mask = 0
	_body.sync_to_physics = false
	add_child(_body)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.85, 1.25, 4.2)
	col.shape = shape
	col.position = Vector3(0.0, 0.72, 0.0)
	_body.add_child(col)

	var paint := StandardMaterial3D.new()
	paint.albedo_color = car_color
	paint.roughness = 0.42
	paint.metallic = 0.2

	var body_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.85, 0.62, 4.25)
	bm.material = paint
	body_mesh.mesh = bm
	body_mesh.position = Vector3(0.0, 0.68, 0.0)
	body_mesh.visibility_range_end = 230.0
	body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(body_mesh)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.12, 0.18)
	glass.roughness = 0.15

	var cabin := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.55, 0.45, 2.0)
	cm.material = glass
	cabin.mesh = cm
	cabin.position = Vector3(0.0, 1.2, 0.15)
	cabin.visibility_range_end = 210.0
	cabin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(cabin)

	# Forward sensor along -Z (PathFollow3D ROTATION_ORIENTED faces -Z forward).
	_ray = RayCast3D.new()
	_ray.position = Vector3(0.0, 0.75, -2.2)
	_ray.target_position = Vector3(0.0, 0.0, -10.5)
	_ray.collision_mask = 2 | 4 # Detect player (2) and other traffic (4)
	_ray.enabled = true
	add_child(_ray)


func _physics_process(delta: float) -> void:
	if _bump_cooldown > 0.0:
		_bump_cooldown -= delta

	var blocked := _ray != null and _ray.is_colliding()
	if blocked:
		var dist := _ray.global_position.distance_to(_ray.get_collision_point())
		var target := 0.0 if dist < 5.5 else cruise_speed * 0.35
		_speed = move_toward(_speed, target, decel * delta)
	else:
		_speed = move_toward(_speed, cruise_speed, accel * delta)

	progress += _speed * delta
