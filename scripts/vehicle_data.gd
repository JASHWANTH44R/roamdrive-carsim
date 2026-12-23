extends Resource
class_name VehicleData
## Defines one playable vehicle's visuals, store price, and base physics tuning.
## Saved as .tres files under res://resources/vehicles/ and applied to SimCar at spawn.

@export var id := "sedan"
@export var display_name := "City Sedan"
@export var description := "Balanced daily driver. Easy to control and forgiving."
@export var price := 0

@export_group("Shape and visuals")
@export var default_color := Color(0.86, 0.22, 0.16, 1.0)
@export var body_size := Vector3(1.9, 0.56, 4.36)
@export var cabin_size := Vector3(1.62, 0.46, 2.0)
@export var cabin_offset := Vector3(0.0, 1.31, -0.25)
@export var body_y := 0.78
@export var has_spoiler := true
@export var wheel_radius := 0.38
@export var wheel_width := 0.28

@export_group("Physics")
@export var mass := 1200.0
@export var center_of_mass_y := 0.38
@export var max_engine_force := 3000.0
@export var reverse_force := 1700.0
@export var top_speed_kmh := 165.0
@export var brake_force := 80.0
@export var handbrake_force := 150.0
@export var front_friction := 3.0
@export var rear_friction := 3.3
@export var drift_rear_friction := 1.15
@export var suspension_stiffness := 42.0
@export var suspension_travel := 0.24
@export var wheel_rest_length := 0.30
@export var roll_influence := 0.08
@export var drift_score_bonus := 1.0
