extends Control
class_name Minimap
## Pure-2D _draw() minimap synced to the compact 720m x 720m Extreme Desert Map.

@export var world_half_size := 340.0

var player_pos := Vector3.ZERO
var player_yaw := 0.0
var aircraft_positions: Array[Vector3] = []
var danger_points: Array[Vector3] = []

const ZONE_PINS := [
	{"pos": Vector2(-170.0, -145.0), "col": Color(0.98, 0.72, 0.24)}, # 1. Sand Dunes
	{"pos": Vector2(0.0, -182.0),    "col": Color(0.88, 0.50, 0.34)}, # 2. Rocky Arch
	{"pos": Vector2(-185.0, 66.0),   "col": Color(0.94, 0.34, 0.22)}, # 3. Canyon Bridge
	{"pos": Vector2(180.0, -142.0),  "col": Color(0.78, 0.84, 0.94)}, # 4. Moon Craters
	{"pos": Vector2(0.0, 68.0),      "col": Color(0.24, 0.92, 0.52)}, # 5. Rally Start
	{"pos": Vector2(170.0, 162.0),   "col": Color(0.20, 0.88, 1.00)}, # 6. Cave Tunnel
	{"pos": Vector2(124.0, 18.0),    "col": Color(0.98, 0.88, 0.34)}, # 7. Radar Base
]


func update_map(
	pos: Vector3,
	forward_dir: Vector3,
	air_pts: Array[Vector3] = [],
	danger_pts: Array[Vector3] = []
) -> void:
	player_pos = pos
	player_yaw = atan2(forward_dir.x, forward_dir.z)
	aircraft_positions = air_pts
	danger_points = danger_pts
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

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.06, 0.05, 0.86), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.96, 0.80, 0.52, 0.42), false, 1.8)

	# Biome regions
	draw_circle(_world_to_map(-170.0, -145.0), 120.0 * s, Color(0.92, 0.62, 0.25, 0.22))
	draw_circle(_world_to_map(185.0, -145.0), 110.0 * s, Color(0.58, 0.62, 0.70, 0.26))
	draw_circle(_world_to_map(0.0, -235.0), 95.0 * s, Color(0.52, 0.34, 0.24, 0.26))

	# Natural roads
	_draw_polyline(DesertWorld.MAIN_ROAD, Color(0.90, 0.76, 0.50, 0.88), 3.0)
	_draw_polyline(DesertWorld.CROSS_ROAD_A, Color(0.78, 0.64, 0.42, 0.78), 2.4)
	_draw_polyline(DesertWorld.CROSS_ROAD_B, Color(0.78, 0.64, 0.42, 0.78), 2.4)
	_draw_polyline(DesertWorld.RALLY_LOOP, Color(0.28, 0.92, 0.54, 0.72), 2.2)

	for z in ZONE_PINS:
		var zp: Vector2 = z["pos"]
		draw_circle(_world_to_map(zp.x, zp.y), 4.0, z["col"])

	for dp in danger_points:
		var dmap := _world_to_map(dp.x, dp.z)
		draw_circle(dmap, 6.0, Color(1.0, 0.22, 0.14, 0.44))
		draw_arc(dmap, 6.0, 0.0, TAU, 14, Color(1.0, 0.32, 0.20, 0.95), 1.4)

	for ap in aircraft_positions:
		var amap := _world_to_map(ap.x, ap.z)
		draw_circle(amap, 4.6, Color(1.0, 0.18, 0.14, 0.98))
		draw_arc(amap, 7.2, 0.0, TAU, 14, Color(1.0, 0.45, 0.32, 0.75), 1.4)

	var p := _world_to_map(player_pos.x, player_pos.z)
	var fwd := Vector2(sin(player_yaw), cos(player_yaw))
	var right := Vector2(fwd.y, -fwd.x)
	draw_colored_polygon(
		PackedVector2Array([p + fwd * 8.5, p - fwd * 5.0 - right * 5.0, p - fwd * 5.0 + right * 5.0]),
		Color(1.0, 0.94, 0.22, 1.0)
	)
