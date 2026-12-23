@tool
extends StaticBody3D
class_name JumpRamp
## Procedural stunt ramp built from one tilted slab (a box).
##
## The drivable top surface starts at ground level on the +Z side and rises
## towards -Z. A car facing -Z drives straight up it.
## Rotate the node 180 degrees around Y and it becomes a landing (down-slope)
## ramp; rotate it 90 degrees to approach it from the side.
##
## Everything is generated in code, so the mesh and the collider always match.
## Because the script is a @tool script, the ramp is also visible in the editor.

@export var ramp_length := 9.0:
	set(value):
		ramp_length = value
		_rebuild()
@export var ramp_height := 2.0:
	set(value):
		ramp_height = value
		_rebuild()
@export var ramp_width := 5.0:
	set(value):
		ramp_width = value
		_rebuild()
@export var slab_thickness := 0.32:
	set(value):
		slab_thickness = value
		_rebuild()
@export var ramp_color := Color(0.94, 0.5, 0.12):
	set(value):
		ramp_color = value
		_rebuild()

var _slab_mesh: MeshInstance3D
var _slab_shape: CollisionShape3D
var _material: StandardMaterial3D


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return

	# Create the two child nodes once.
	if not is_instance_valid(_slab_mesh):
		_slab_mesh = get_node_or_null("Slab") as MeshInstance3D
		if _slab_mesh == null:
			_slab_mesh = MeshInstance3D.new()
			_slab_mesh.name = "Slab"
			add_child(_slab_mesh)
	if not is_instance_valid(_slab_shape):
		_slab_shape = get_node_or_null("SlabShape") as CollisionShape3D
		if _slab_shape == null:
			_slab_shape = CollisionShape3D.new()
			_slab_shape.name = "SlabShape"
			add_child(_slab_shape)

	var length := maxf(ramp_length, 0.5)
	var height := maxf(ramp_height, 0.05)
	var width := maxf(ramp_width, 0.5)
	var thick := maxf(slab_thickness, 0.05)

	# Slope geometry. The top surface of the slab passes through:
	#   low  end: (x, 0,      +length / 2)
	#   high end: (x, height, -length / 2)
	var angle := atan2(height, length)
	var slope_len := sqrt(length * length + height * height)
	var size_vec := Vector3(width, thick, slope_len)

	# Local +Z runs down the slope, local +Y is the surface normal.
	var basis := Basis(Vector3.RIGHT, angle)
	var normal := basis.y
	var top_center := Vector3(0.0, height * 0.5, 0.0)
	var xform := Transform3D(basis, top_center - normal * (thick * 0.5))

	if _material == null:
		_material = StandardMaterial3D.new()
	_material.albedo_color = ramp_color
	_material.roughness = 0.62
	_material.metallic = 0.08

	var box_mesh := BoxMesh.new()
	box_mesh.size = size_vec
	box_mesh.material = _material
	_slab_mesh.mesh = box_mesh
	_slab_mesh.transform = xform

	var box_shape := BoxShape3D.new()
	box_shape.size = size_vec
	_slab_shape.shape = box_shape
	_slab_shape.transform = xform
