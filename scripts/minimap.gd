extends Control
class_name Minimap
## Pure 2D _draw() minimap for Android 60 FPS (zero extra SubViewport camera pass).
## Shows the road loop, cross streets, stunt jumps, drift zone, crash arena,
## nearby AI traffic dots, and the rotating player car arrow.

@export var world_half_size := 210.0

var player_pos := Vector3.ZERO
var player_yaw := 0.0
var traffic_positions: Array[Vector3] = []

const DRIFT_ZONE_POS := Vector2(88.0, -78.0)
const DRIFT_ZONE_R := 28.0
const CRASH_ARENA_RECT := Rect2(-128.0, 48.0, 56.0, 56.0)
const JUMP_POINTS := [
	Vector2(0.0, -42.0),
	Vector2(0.0, -135.0),
	Vector2(32.0, -20.0),
	Vector2(-30.0, -78.5),
]


func update_map(pos: Vector3, forward_dir: Vector3, traffic: Array[Vector3]) -> void:
	player_pos = pos
	player_yaw = atan2(forward_dir.x, forward_dir.z)
	traffic_positions = traffic
	queue_redraw()


func _world_to_map(wx: float, wz: float) -> Vector2:
	var half := size * 0.5
	var s := (minf(size.x, size.y) * 0.46) / world_half_size
	return Vector2(half.x + wx * s, half.y + wz * s)


func _draw() -> void:
	var s := (minf(size.x, size.y) * 0.46) / world_half_size

	# Rounded background
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.13, 0.72), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.30), false, 2.0)

	# Outer highway loop (x, z in -155..155)
	var loop_tl := _world_to_map(-155.0, -155.0)
	var loop_sz := 310.0 * s
	draw_rect(Rect2(loop_tl, Vector2(loop_sz, loop_sz)), Color(0.32, 0.36, 0.42, 0.95), false, 6.0)

	# Main runway / central north-south avenue
	draw_line(_world_to_map(0.0, -155.0), _world_to_map(0.0, 155.0), Color(0.38, 0.42, 0.48, 0.95), 4.5)
	# East-west cross road
	draw_line(_world_to_map(-155.0, 0.0), _world_to_map(155.0, 0.0), Color(0.38, 0.42, 0.48, 0.95), 4.5)

	# Drift zone pad (cyan circle)
	var dz_c := _world_to_map(DRIFT_ZONE_POS.x, DRIFT_ZONE_POS.y)
	draw_circle(dz_c, DRIFT_ZONE_R * s, Color(0.1, 0.85, 0.85, 0.32))
	draw_arc(dz_c, DRIFT_ZONE_R * s, 0.0, TAU, 24, Color(0.2, 0.95, 0.95, 0.9), 2.0)

	# Crash test arena (red square)
	var ca_tl := _world_to_map(CRASH_ARENA_RECT.position.x, CRASH_ARENA_RECT.position.y)
	var ca_sz := CRASH_ARENA_RECT.size * s
	draw_rect(Rect2(ca_tl, ca_sz), Color(0.95, 0.28, 0.22, 0.32), true)
	draw_rect(Rect2(ca_tl, ca_sz), Color(1.0, 0.42, 0.32, 0.9), false, 2.0)

	# Stunt jump markers (orange dots)
	for jp in JUMP_POINTS:
		draw_circle(_world_to_map(jp.x, jp.y), 3.6, Color(1.0, 0.62, 0.14, 0.95))

	# AI traffic dots
	for tp in traffic_positions:
		draw_circle(_world_to_map(tp.x, tp.z), 2.8, Color(0.92, 0.95, 1.0, 0.88))

	# Player rotating arrow
	var p := _world_to_map(player_pos.x, player_pos.z)
	var fwd := Vector2(sin(player_yaw), cos(player_yaw))
	var right := Vector2(fwd.y, -fwd.x)
	var tip := p + fwd * 8.5
	var left_pt := p - fwd * 5.5 - right * 5.5
	var right_pt := p - fwd * 5.5 + right * 5.5
	draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), Color(1.0, 0.92, 0.18, 1.0))
