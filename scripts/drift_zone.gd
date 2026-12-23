extends Area3D
class_name DriftZone
## Stage 3 drift zone: doubles drift points earned inside its boundary.

@export var zone_multiplier := 2.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is SimCar:
		(body as SimCar).set_in_drift_zone(true, zone_multiplier)


func _on_body_exited(body: Node3D) -> void:
	if body is SimCar:
		(body as SimCar).set_in_drift_zone(false, 1.0)
