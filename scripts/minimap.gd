extends Control
class_name Minimap
## Pure-2D _draw() minimap for the 1536m x 1536m Extreme Desert Adventure Map.
## Displays all 7 interconnected zones, main winding route, off-road rally loop,
## and rotating player arrow.

@export var world_half_size := 768.0

var player_pos := Vector3.ZERO
var player_yaw := 0.0

const ZONE_PINS := [
	{"pos": Vector2(-380.0, -340.0), "col": Color(0.98, 0.72, 0.24)}, # 1. Sand Dunes
	{"pos": Vector2(0.0, -470.0),    "col": Color(0.75, 0.50, 0.38)}, # 2. Rocky Mountains
	{"pos": Vector2(-400.0, 145.0),  "col": Color(0.92, 0.36, 0.22)}, # 3. Canyon Walls
	{"pos": Vector2(400.0, -330.0),  "col": Color(0.78, 0.82, 0.90)}, # 4. Moon Craters
	{"pos": Vector2(0.0, 140.0),     "col": Color(0.24, 0.92, 0.52)}, # 5. Off-Road Racing
	{"pos": Vector2(385.0, 335.0),   "col": Color(0.20, 0.88, 1.00)}, # 6. Cave Network
	{"pos": Vector2(260.0, 40.0),    "col": Color(0.98, 0.88, 0.34)}, # 7. Abandoned Base
]


func update_map(pos: Vector3, forward_dir: Vector3, _traffic: Array[Vector3] = []) -> void:
	player_pos = pos
	player_yaw = atan2(forward_dir.x, forward_dir.z)
	queue_redraw()


func _world_to_map(wx: float, wz: float) -> Vector2:
	var half := size * 0.5
	var s := (minf(size.x, size.y) * 0.46) / world_half_size
	return Vector2(half.x + wx * s, half.y + wz * s)


func _draw_polyline(pts: Array, col: Color, width: float) -> void:
	var mapped := PackedVector2Array()
	for pt in pts:
		var v: Vector2 = pt
		mapped.append(_world_to_map(v.x, v.y))
	draw_polyline(mapped, col, width, true)


func _draw() -> void:
	var s := (minf(size.x, size.y) * 0.46) / world_half_size

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.08, 0.06, 0.78), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.84, 0.58, 0.35), false, 2.0)

	# Biome tint blobs
	draw_circle(_world_to_map(-380.0, -340.0), 280.0 * s, Color(0.90, 0.60, 0.25, 0.20))
	draw_circle(_world_to_map(400.0, -330.0), 250.0 * s, Color(0.55, 0.58, 0.65, 0.26))
	draw_circle(_world_to_map(0.0, -490.0), 210.0 * s, Color(0.45, 0.32, 0.26, 0.26))

	# Natural road network
	_draw_polyline(DesertWorld.MAIN_ROAD, Color(0.86, 0.72, 0.48, 0.85), 3.0)
	_draw_polyline(DesertWorld.CROSS_ROAD_A, Color(0.75, 0.60, 0.38, 0.75), 2.4)
	_draw_polyline(DesertWorld.CROSS_ROAD_B, Color(0.75, 0.60, 0.38, 0.75), 2.4)
	_draw_polyline(DesertWorld.RALLY_LOOP, Color(0.28, 0.90, 0.52, 0.68), 2.2)

	# 7 Zone markers
	for z in ZONE_PINS:
		var zp: Vector2 = z["pos"]
		draw_circle(_world_to_map(zp.x, zp.y), 4.2, z["col"])

	# Player rotating arrow
	var p := _world_to_map(player_pos.x, player_pos.z)
	var fwd := Vector2(sin(player_yaw), cos(player_yaw))
	var right := Vector2(fwd.y, -fwd.x)
	var tip := p + fwd * 8.5
	var left_pt := p - fwd * 5.5 - right * 5.5
	var right_pt := p - fwd * 5.5 + right * 5.5
	draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), Color(1.0, 0.94, 0.22, 1.0))
