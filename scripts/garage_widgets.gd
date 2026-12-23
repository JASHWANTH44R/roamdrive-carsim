extends Node
## Procedural military vector icons & animated UI widgets for RoamDrive Garage.
## Zero external image dependencies — crisp resolution-independent CanvasItem drawing.


# ============================================================================
# 1. Crisp Military / Automotive Vector Icon
# ============================================================================
class VectorIcon extends Control:
	var icon_id := "garage"
	var icon_color := Color(0.95, 0.96, 0.98, 1.0)

	func setup(id: String, col: Color, sz: Vector2 = Vector2(24, 24)) -> void:
		icon_id = id
		icon_color = col
		custom_minimum_size = sz
		size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		queue_redraw()

	func set_tint(col: Color) -> void:
		if icon_color != col:
			icon_color = col
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var s := minf(size.x, size.y) * 0.42
		var fg := icon_color

		match icon_id:
			"garage":
				draw_polyline(PackedVector2Array([
					c + Vector2(-s, -s * 0.1),
					c + Vector2(0, -s * 0.85),
					c + Vector2(s, -s * 0.1),
				]), fg, 2.2, true)
				draw_rect(Rect2(c + Vector2(-s * 0.72, -s * 0.1), Vector2(s * 1.44, s * 0.9)), fg, false, 2.0)
				draw_rect(Rect2(c + Vector2(-s * 0.42, s * 0.25), Vector2(s * 0.84, s * 0.52)), fg, true)
			"missions":
				draw_line(c + Vector2(-s * 0.45, -s * 0.85), c + Vector2(-s * 0.45, s * 0.88), fg, 2.4, true)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-s * 0.35, -s * 0.82),
					c + Vector2(s * 0.82, -s * 0.42),
					c + Vector2(-s * 0.35, s * 0.05),
				]), fg)
			"upgrade":
				draw_line(c + Vector2(-s * 0.65, s * 0.65), c + Vector2(s * 0.45, -s * 0.45), fg, 3.2, true)
				draw_arc(c + Vector2(s * 0.48, -s * 0.48), s * 0.34, 0.7, TAU - 0.8, 12, fg, 2.2, true)
				draw_circle(c + Vector2(-s * 0.55, s * 0.55), s * 0.18, fg)
			"customize":
				draw_line(c + Vector2(-s * 0.72, s * 0.72), c + Vector2(s * 0.35, -s * 0.35), fg, 2.8, true)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(s * 0.22, -s * 0.22),
					c + Vector2(s * 0.82, -s * 0.78),
					c + Vector2(s * 0.52, -s * 0.05),
				]), fg)
			"settings":
				draw_arc(c, s * 0.46, 0.0, TAU, 16, fg, 2.3, true)
				for i in range(8):
					var a := float(i) * (TAU / 8.0)
					var d := Vector2(cos(a), sin(a))
					draw_line(c + d * (s * 0.52), c + d * (s * 0.90), fg, 2.8, true)
			"profile":
				draw_circle(c + Vector2(0, -s * 0.35), s * 0.38, fg)
				draw_arc(c + Vector2(0, s * 0.92), s * 0.74, PI * 1.15, PI * 1.85, 16, fg, 3.0, true)
			"fullscreen":
				for sx: float in [-1.0, 1.0]:
					for sy: float in [-1.0, 1.0]:
						var cr := c + Vector2(sx * s * 0.78, sy * s * 0.78)
						draw_line(cr, cr - Vector2(sx * s * 0.42, 0), fg, 2.2, true)
						draw_line(cr, cr - Vector2(0, sy * s * 0.42), fg, 2.2, true)
			"coin":
				draw_circle(c, s * 0.86, Color(0.98, 0.76, 0.14))
				draw_arc(c, s * 0.86, 0.0, TAU, 24, Color(1.0, 0.92, 0.52), 2.0, true)
				draw_arc(c, s * 0.58, 0.0, TAU, 20, Color(0.72, 0.48, 0.04), 1.6, true)
			"star_emblem":
				draw_circle(c, s * 0.96, Color(0.10, 0.09, 0.06, 0.92))
				draw_arc(c, s * 0.96, 0.0, TAU, 28, fg, 3.2, true)
				var pts := PackedVector2Array()
				for i in range(10):
					var ang := -PI * 0.5 + float(i) * (TAU / 10.0)
					var rr := s * 0.68 if (i % 2 == 0) else s * 0.30
					pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
				draw_colored_polygon(pts, fg)
			"all_grid":
				for gx: float in [-0.72, 0.12]:
					for gy: float in [-0.72, 0.12]:
						draw_rect(Rect2(c + Vector2(s * gx, s * gy), Vector2(s * 0.60, s * 0.60)), fg, true)
			"suv", "truck", "tanker", "armored":
				draw_rect(Rect2(c + Vector2(-s * 0.88, -s * 0.28), Vector2(s * 1.76, s * 0.66)), fg, true)
				draw_rect(Rect2(c + Vector2(-s * 0.48, -s * 0.66), Vector2(s * 0.98, s * 0.44)), fg, true)
				draw_circle(c + Vector2(-s * 0.52, s * 0.48), s * 0.24, fg)
				draw_circle(c + Vector2(s * 0.52, s * 0.48), s * 0.24, fg)
			"speed":
				draw_arc(c + Vector2(0, s * 0.2), s * 0.78, PI * 0.85, PI * 2.15, 20, fg, 2.2, true)
				draw_line(c + Vector2(0, s * 0.2), c + Vector2(s * 0.50, -s * 0.35), fg, 2.4, true)
				draw_circle(c + Vector2(0, s * 0.2), s * 0.14, fg)
			"accel":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(s * 0.12, -s * 0.88),
					c + Vector2(-s * 0.56, s * 0.08),
					c + Vector2(s * 0.05, s * 0.08),
					c + Vector2(-s * 0.16, s * 0.88),
					c + Vector2(s * 0.58, -s * 0.12),
					c + Vector2(-s * 0.02, -s * 0.12),
				]), fg)
			"grip", "wheel":
				draw_arc(c, s * 0.78, 0.0, TAU, 20, fg, 2.4, true)
				draw_circle(c, s * 0.22, fg)
				draw_line(c + Vector2(-s * 0.72, 0), c + Vector2(s * 0.72, 0), fg, 1.8)
				draw_line(c + Vector2(0, 0), c + Vector2(0, s * 0.72), fg, 1.8)
			"shield":
				draw_polyline(PackedVector2Array([
					c + Vector2(0, -s * 0.86),
					c + Vector2(s * 0.72, -s * 0.48),
					c + Vector2(s * 0.58, s * 0.26),
					c + Vector2(0, s * 0.88),
					c + Vector2(-s * 0.58, s * 0.26),
					c + Vector2(-s * 0.72, -s * 0.48),
					c + Vector2(0, -s * 0.86),
				]), fg, 2.2, true)
			"orbit":
				draw_arc(c, s * 0.74, -0.3, PI * 1.65, 20, fg, 2.2, true)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(s * 0.72, -s * 0.28),
					c + Vector2(s * 0.28, -s * 0.52),
					c + Vector2(s * 0.88, -s * 0.72),
				]), fg)
			"interior":
				draw_rect(Rect2(c + Vector2(-s * 0.56, s * 0.12), Vector2(s * 1.12, s * 0.34)), fg, true)
				draw_line(c + Vector2(-s * 0.48, -s * 0.78), c + Vector2(-s * 0.24, s * 0.14), fg, 3.2, true)
				draw_line(c + Vector2(-s * 0.44, s * 0.46), c + Vector2(-s * 0.44, s * 0.82), fg, 2.2)
				draw_line(c + Vector2(s * 0.44, s * 0.46), c + Vector2(s * 0.44, s * 0.82), fg, 2.2)
			"sound":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-s * 0.72, -s * 0.28),
					c + Vector2(-s * 0.22, -s * 0.28),
					c + Vector2(s * 0.26, -s * 0.70),
					c + Vector2(s * 0.26, s * 0.70),
					c + Vector2(-s * 0.22, s * 0.28),
					c + Vector2(-s * 0.72, s * 0.28),
				]), fg)
				draw_arc(c + Vector2(s * 0.26, 0), s * 0.36, -0.8, 0.8, 10, fg, 2.0, true)
				draw_arc(c + Vector2(s * 0.26, 0), s * 0.62, -0.8, 0.8, 10, fg, 1.8, true)
			"sound_off":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-s * 0.72, -s * 0.28),
					c + Vector2(-s * 0.22, -s * 0.28),
					c + Vector2(s * 0.26, -s * 0.70),
					c + Vector2(s * 0.26, s * 0.70),
					c + Vector2(-s * 0.22, s * 0.28),
					c + Vector2(-s * 0.72, s * 0.28),
				]), fg)
				draw_line(c + Vector2(s * 0.40, -s * 0.34), c + Vector2(s * 0.86, s * 0.34), Color(1, 0.3, 0.24), 2.4)
				draw_line(c + Vector2(s * 0.86, -s * 0.34), c + Vector2(s * 0.40, s * 0.34), Color(1, 0.3, 0.24), 2.4)
			"axle":
				draw_line(c + Vector2(-s * 0.62, -s * 0.48), c + Vector2(s * 0.62, -s * 0.48), fg, 2.0)
				draw_line(c + Vector2(-s * 0.62, s * 0.48), c + Vector2(s * 0.62, s * 0.48), fg, 2.0)
				draw_line(c + Vector2(0, -s * 0.48), c + Vector2(0, s * 0.48), fg, 2.2)
				for wx: float in [-0.72, 0.50]:
					for wy: float in [-0.70, 0.26]:
						draw_rect(Rect2(c + Vector2(s * wx, s * wy), Vector2(s * 0.24, s * 0.44)), fg, true)
			"weight":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-s * 0.52, -s * 0.22),
					c + Vector2(s * 0.52, -s * 0.22),
					c + Vector2(s * 0.74, s * 0.78),
					c + Vector2(-s * 0.74, s * 0.78),
				]), fg)
				draw_arc(c + Vector2(0, -s * 0.36), s * 0.28, 0.0, TAU, 14, fg, 2.2, true)
			"traction", "stability", "transmission", "shake":
				draw_arc(c, s * 0.72, 0.0, TAU, 18, fg, 2.0, true)
				draw_circle(c, s * 0.24, fg)
				if icon_id == "shake":
					draw_line(c + Vector2(-s * 0.96, -s * 0.3), c + Vector2(-s * 0.96, s * 0.3), fg, 2.0)
					draw_line(c + Vector2(s * 0.96, -s * 0.3), c + Vector2(s * 0.96, s * 0.3), fg, 2.0)
			"check":
				draw_circle(c, s * 0.90, Color(0.22, 0.86, 0.34))
				draw_polyline(PackedVector2Array([
					c + Vector2(-s * 0.42, 0),
					c + Vector2(-s * 0.12, s * 0.34),
					c + Vector2(s * 0.44, -s * 0.32),
				]), Color(1, 1, 1), 2.8, true)


# ============================================================================
# 2. Animated Pill Toggle Switch (Green ON / Dark Slate OFF)
# ============================================================================
class ToggleSwitch extends Control:
	signal toggled(is_on: bool)

	var is_on := true
	var _knob_t := 1.0

	func _init() -> void:
		custom_minimum_size = Vector2(56, 28)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_state(v: bool, instant: bool = false) -> void:
		is_on = v
		if instant:
			_knob_t = 1.0 if is_on else 0.0
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		var clicked := false
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				clicked = true
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if st.pressed:
				clicked = true
		if clicked:
			is_on = not is_on
			toggled.emit(is_on)
			queue_redraw()

	func _process(delta: float) -> void:
		var target := 1.0 if is_on else 0.0
		if absf(_knob_t - target) > 0.005:
			_knob_t = lerpf(_knob_t, target, 1.0 - exp(-16.0 * delta))
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var r := h * 0.5
		var track_col := Color(0.22, 0.24, 0.28, 1.0).lerp(Color(0.20, 0.80, 0.28, 1.0), _knob_t)
		var border_col := Color(0.45, 0.48, 0.52, 0.7).lerp(Color(0.46, 0.96, 0.52, 0.95), _knob_t)

		# Rounded capsule track
		draw_circle(Vector2(r, r), r, track_col)
		draw_circle(Vector2(w - r, r), r, track_col)
		draw_rect(Rect2(r, 0, w - h, h), track_col, true)
		draw_arc(Vector2(r, r), r - 0.8, PI * 0.5, PI * 1.5, 14, border_col, 1.5, true)
		draw_arc(Vector2(w - r, r), r - 0.8, -PI * 0.5, PI * 0.5, 14, border_col, 1.5, true)
		draw_line(Vector2(r, 0.8), Vector2(w - r, 0.8), border_col, 1.5)
		draw_line(Vector2(r, h - 0.8), Vector2(w - r, h - 0.8), border_col, 1.5)

		# Sliding white knob
		var kx := lerpf(r, w - r, _knob_t)
		draw_circle(Vector2(kx, r + 1.0), r - 2.6, Color(0, 0, 0, 0.35))
		draw_circle(Vector2(kx, r), r - 3.0, Color(0.98, 0.98, 0.99, 1.0))
