extends Resource
class_name VehicleData
## Defines a Military Heavy-Desert Vehicle's category, 3D archetype,
## axle layout (4x4, 6x6, 8x8), armor, and physics tuning.

@export var id := "sand_buggy"
@export var display_name := "Sand Buggy Mk-II"
@export var category := "Desert Vehicles" # "Army Trucks", "Tankers", "Desert Vehicles", "Armored"
@export var archetype := "buggy" # Used by MilitaryVehicleBuilder
@export var description := "Agile desert patrol buggy with long-travel suspension."
@export var price := 0

@export_group("Visual & Layout")
@export var default_color := Color(0.76, 0.64, 0.42, 1.0) # Desert Tan
@export var axle_count := 2          # 2 = 4x4, 3 = 6x6, 4 = 8x8
@export var wheel_radius := 0.46
@export var wheel_width := 0.36
@export var wheelbase_len := 3.1
@export var track_half_w := 1.05
@export var chassis_length := 4.4
@export var chassis_width := 2.15
@export var chassis_height := 0.72
@export var collider_y := 1.05

@export_group("Physics")
@export var mass := 1650.0
@export var center_of_mass_y := 0.42
@export var max_engine_force := 5200.0
@export var reverse_force := 2600.0
@export var top_speed_kmh := 148.0
@export var brake_force := 110.0
@export var handbrake_force := 220.0
@export var front_friction := 3.3
@export var rear_friction := 3.5
@export var drift_rear_friction := 1.35
@export var suspension_stiffness := 48.0
@export var suspension_travel := 0.28
@export var wheel_rest_length := 0.34
@export var roll_influence := 0.08
@export var low_speed_steer_deg := 26.0
@export var steer_speed_deg := 118.0
@export var drift_score_bonus := 1.2
@export var armor_mult := 1.0        # Damage taken multiplier (lower = stronger armor!)
@export var engine_pitch_mult := 1.0 # Lower = deeper heavy diesel sound
@export var awd_default := true
