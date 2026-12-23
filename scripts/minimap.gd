extends Control
class_name Minimap
## Tactical Circular Radar Minimap & Expandable Full-Screen World Map.
## Renders desert roads, biome regions, military checkpoints, GPS route line,
## pulsing aircraft/bomb danger blips, and supports zoom in/out & tap waypoints.

signal waypoint_selected(world_pos: Vector2, label_name: String)

@export var world_half_size := 340.0
@export var is_circular := true
@export var is_fullscreen := false

var player_pos := Vector3.ZERO
var player_yaw := 0.0
var zoom := 1.0
var mission_target := Vector2(124.0, 18.0)
var has_mission_target := true
var aircraft_positions: Array[Vector3] = []
var danger_points: Array[Vector3] = []

const ZONE_PINS := [
	{"name": "Sand Dunes",      "pos": Vector2(-170.0, -145.0), "col": Color(0.98, 0.72, 0.24)},
	{"name": "Rocky Arch",      "pos": Vector2(0.0, -182.0),    "col": Color(0.88, 0.50, 0.34)},
	{"name": "Canyon Bridge",   "pos": Vector2(-185.0, 66.0),   "col": Color(0.94, 0.34, 0.22)},
	{"name": "Moon Craters",    "pos": Vector2(180.0, -142.0),  "col": Color(0.78, 0.84, 0.94)},
	{"name": "Rally Start",     "pos": Vector2(0.0, 68.0),      "col": Color(0.24, 0.92, 0.52)},
	{"name": "Cave Tunnel",     "pos": Vector2(170.0, 162.0),   "col": Color(0.20, 0.88, 1.00)},
	{"name": "Radar Base",      "pos": Vector2(124.0, 18.0),    "col": Color(0.98, 0.88, 0.34)},
]


func set_zoom(new_zoom: float) -> void:
	zoom = clampf(new_zoom, 0.85, 2.8)
	queue_redraw()


func zoom_in() -> void:
	set_zoom(zoom + 0.35)


func zoom_out() -> void:
	set_zoom(zoom - 0.35)


func set_mission_target(pos2: Vector2, active: bool = true) -> void:
	mission_target = pos2
	has_mission_target = active
	queue_redraw()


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


func _gui_input(event: InputEvent) -> void:
	if not is_fullscreen:
		return
	var tap_pos := Vector2.ZERO
	var tapped := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			tap_pos = mb.position
			tapped = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			tap_pos = st.position
			tapped = true
	if not tapped:
		return

	var best_idx := -1
	var best_d := 48.0
	for i in range(ZONE_PINS.size()):
		var z: Dictionary = ZONE_PINS[i]
		var zp := _world_to_map(z["pos"].x, z["pos"].y)
		var d := tap_pos.distance_to(zp)
		if d < best_d:
			best_d = d
			best_idx = i
	if best_idx >= 0:
		var chosen: Dictionary = ZONE_PINS[best_idx]
		mission_target = chosen["pos"]
		has_mission_target = true
		waypoint_selected.emit(chosen["pos"], String(chosen["name"]))
		queue_redraw()
	else:
		var wpos := _map_to_world(tap_pos)
		wpos.x = clampf(wpos.x, -world_half_size, world_half_size)
		wpos.y = clampf(wpos.y, -world_half_size, world_half_size)
		mission_target = wpos
		has_mission_target = true
		waypoint_selected.emit(wpos, "Custom Waypoint")
		queue_redraw()


func _get_scale() -> float:
	var r := minf(size.x, size.y) * 0.46
	return (r / world_half_size) * (1.0 if is_fullscreen else zoom)


func _world_to_map(wx: float, wz: float) -> Vector2:
	var half := size * 0.5
	var s := _get_scale()
	if is_fullscreen:
		return Vector2(half.x + wx * s, half.y + wz * s)
	return Vector2(half.x + (wx - player_pos.x) * s, half.y + (wz - player_pos.z) * s)


func _map_to_world(mp: Vector2) -> Vector2:
	var half := size * 0.5
	var s := maxf(_get_scale(), 0.001)
	if is_fullscreen:
		return Vector2((mp.x - half.x) / s, (mp.y - half.y) / s)
	return Vector2(player_pos.x + (mp.x - half.x) / s, player_pos.z + (mp.y - half.y) / s)


func _in_circle(pt: Vector2, c: Vector2, r: float) -> bool:
	if not is_circular or is_fullscreen:
		return true
	return pt.distance_to(c) <= r


func _draw_clipped_polyline(pts: Array, col: Color, width: float, c: Vector2, r: float) -> void:
	var prev_valid := false
	var prev_pt := Vector2.ZERO
	for pt in pts:
		var v: Vector2 = pt
		var mp := _world_to_map(v.x, v.y)
		var ok := _in_circle(mp, c, r - 3.0)
		if ok and prev_valid:
			draw_line(prev_pt, mp, col, width, true)
		prev_pt = mp
		prev_valid = ok


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.48
	var s := _get_scale()

	if is_circular and not is_fullscreen:
		# Outer shadow & dark metallic desert radar background
		draw_circle(c + Vector2(2, 4), r + 3.0, Color(0, 0, 0, 0.55))
		draw_circle(c, r, Color(0.16, 0.12, 0.08, 0.92))
		# Subtle radar grid rings
		draw_arc(c, r * 0.66, 0.0, TAU, 32, Color(1, 0.85, 0.45, 0.14), 1.0, true)
		draw_arc(c, r * 0.33, 0.0, TAU, 24, Color(1, 0.85, 0.45, 0.12), 1.0, true)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.09, 0.06, 0.96), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.98, 0.78, 0.22, 0.85), false, 3.0)

	# Biome regions
	var biomes: Array[Dictionary] = [
		{"pos": Vector2(-170.0, -145.0), "rad": 120.0, "col": Color(0.88, 0.58, 0.24, 0.32)},
		{"pos": Vector2(185.0, -145.0),  "rad": 110.0, "col": Color(0.54, 0.58, 0.66, 0.34)},
		{"pos": Vector2(0.0, -235.0),    "rad": 95.0,  "col": Color(0.50, 0.30, 0.20, 0.34)},
	]
	for b: Dictionary in biomes:
		var bp := _world_to_map(b["pos"].x, b["pos"].y)
		if _in_circle(bp, c, r - 6.0):
			var br := minf(float(b["rad"]) * s, (r - bp.distance_to(c)) if (is_circular and not is_fullscreen) else 9999.0)
			if br > 3.0:
				draw_circle(bp, br, b["col"])

	# Natural desert roads & rally circuit
	_draw_clipped_polyline(DesertWorld.MAIN_ROAD, Color(0.86, 0.72, 0.44, 0.92), 3.6 if is_fullscreen else 3.2, c, r)
	_draw_clipped_polyline(DesertWorld.CROSS_ROAD_A, Color(0.76, 0.62, 0.38, 0.82), 2.8 if is_fullscreen else 2.4, c, r)
	_draw_clipped_polyline(DesertWorld.CROSS_ROAD_B, Color(0.76, 0.62, 0.38, 0.82), 2.8 if is_fullscreen else 2.4, c, r)
	_draw_clipped_polyline(DesertWorld.RALLY_LOOP, Color(0.28, 0.92, 0.54, 0.76), 2.6 if is_fullscreen else 2.2, c, r)

	# Yellow GPS navigation route line from player to mission target
	if has_mission_target:
		var pp := _world_to_map(player_pos.x, player_pos.z)
		var tp := _world_to_map(mission_target.x, mission_target.y)
		var dir := (tp - pp)
		var dist_px := dir.length()
		var end_pt := tp
		if is_circular and not is_fullscreen and dist_px > r - 10.0:
			end_pt = pp + dir.normalized() * (r - 10.0)
		draw_line(pp, end_pt, Color(1.0, 0.88, 0.16, 0.95), 4.0 if is_fullscreen else 3.4, true)
		if _in_circle(tp, c, r - 6.0):
			draw_circle(tp, 8.0 if is_fullscreen else 5.5, Color(1.0, 0.84, 0.16, 1.0))
			draw_arc(tp, 12.0 if is_fullscreen else 8.0, 0.0, TAU, 16, Color(1.0, 0.94, 0.52, 0.9), 2.0, true)
		elif is_circular and not is_fullscreen:
			# Edge beacon arrow pointing toward off-radar objective
			draw_circle(end_pt, 5.2, Color(1.0, 0.84, 0.16, 1.0))

	# Military bases & zone checkpoints
	var font := ThemeDB.fallback_font
	for z: Dictionary in ZONE_PINS:
		var zp := _world_to_map(z["pos"].x, z["pos"].y)
		if _in_circle(zp, c, r - 6.0):
			draw_circle(zp, 6.5 if is_fullscreen else 4.0, z["col"])
			if is_fullscreen and font != null:
				draw_string(font, zp + Vector2(-46, -12), String(z["name"]), HORIZONTAL_ALIGNMENT_CENTER, 96, 14, Color(1, 0.96, 0.86, 0.96))

	# Bomb danger zones
	for dp in danger_points:
		var dmap := _world_to_map(dp.x, dp.z)
		if _in_circle(dmap, c, r - 6.0):
			draw_circle(dmap, 10.0 if is_fullscreen else 6.0, Color(1.0, 0.22, 0.14, 0.42))
			draw_arc(dmap, 10.0 if is_fullscreen else 6.0, 0.0, TAU, 14, Color(1.0, 0.34, 0.20, 0.95), 1.8)

	# Enemy aircraft markers
	for ap in aircraft_positions:
		var amap := _world_to_map(ap.x, ap.z)
		if _in_circle(amap, c, r - 6.0):
			draw_circle(amap, 6.5 if is_fullscreen else 4.6, Color(1.0, 0.18, 0.14, 0.98))
			draw_arc(amap, 10.5 if is_fullscreen else 7.4, 0.0, TAU, 14, Color(1.0, 0.45, 0.32, 0.8), 1.6)

	# Player directional chevron
	var p := _world_to_map(player_pos.x, player_pos.z)
	var fwd := Vector2(sin(player_yaw), cos(player_yaw))
	var right := Vector2(fwd.y, -fwd.x)
	var sc := 12.0 if is_fullscreen else 9.0
	draw_colored_polygon(
		PackedVector2Array([p + fwd * sc, p - fwd * (sc * 0.6) - right * (sc * 0.6), p - fwd * (sc * 0.6) + right * (sc * 0.6)]),
		Color(1.0, 0.92, 0.18, 1.0)
	)
	draw_polyline(
		PackedVector2Array([p + fwd * sc, p - fwd * (sc * 0.6) - right * (sc * 0.6), p - fwd * (sc * 0.6) + right * (sc * 0.6), p + fwd * sc]),
		Color(0.08, 0.06, 0.02, 0.95), 1.8, true
	)

	# Crisp outer metallic/gold bezel & N compass label on circular radar
	if is_circular and not is_fullscreen:
		draw_arc(c, r, 0.0, TAU, 56, Color(0.84, 0.72, 0.44, 0.9), 3.6, true)
		draw_arc(c, r - 2.0, 0.0, TAU, 56, Color(0.06, 0.06, 0.06, 0.9), 1.5, true)
		if font != null:
			draw_string(font, Vector2(c.x - 10, c.y - r + 18), "N", HORIZONTAL_ALIGNMENT_CENTER, 20, 14, Color(1.0, 0.88, 0.24, 1.0))
