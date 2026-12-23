extends Node
## Procedural GTA-style automotive HUD widgets (zero external textures).
## Contains:
##   * SteeringWheelControl : textured 3-spoke wheel with rotary finger-drag & auto-center
##   * AnalogSpeedometer    : circular 0..240 km/h dial with needle, redline, gear & digital readout
##   * MetallicPedal        : brushed aluminum gas/brake pedal with animated press depth
##   * CircleIconButton     : black metallic-rim circular button with custom white automotive icons


# ============================================================================
# 1. Realistic Textured Steering Wheel
# ============================================================================
class SteeringWheelControl extends Control:
	signal steer_changed(value: float) # +1 = left, -1 = right

	var sensitivity := 1.0
	var max_visual_deg := 135.0
	var auto_center_speed := 7.2

	var _angle_rad := 0.0
	var _steer_value := 0.0
	var _active_pointer := -1
	var _grab_angle := 0.0
	var _is_dragging := false

	func get_steer() -> float:
		return _steer_value

	func is_dragging() -> bool:
		return _is_dragging

	func reset_wheel() -> void:
		_active_pointer = -1
		_is_dragging = false
		_angle_rad = 0.0
		_steer_value = 0.0
		queue_redraw()

	func handle_pointer_down(id: int, pos: Vector2) -> bool:
		var rect := get_global_rect()
		var center := rect.get_center()
		# Use scaled global rect size so hitboxes ALWAYS match the enlarged wheel!
		var radius := minf(rect.size.x, rect.size.y) * 0.54
		var dist := pos.distance_to(center)
		if dist <= radius:
			_active_pointer = id
			_is_dragging = true
			_grab_angle = (pos - center).angle()
			return true
		return false

	func handle_pointer_move(id: int, pos: Vector2) -> void:
		if id != _active_pointer or not _is_dragging:
			return
		var rect := get_global_rect()
		var center := rect.get_center()
		var vec := pos - center
		var radius := minf(rect.size.x, rect.size.y) * 0.54
		# Inside-hub deadzone prevents wild atan2 ±180° flips when dragging across center!
		if vec.length() < radius * 0.24:
			return
		var cur_ang := vec.angle()
		var delta_ang := clampf(wrapf(cur_ang - _grab_angle, -PI, PI), -0.38, 0.38)
		_grab_angle = cur_ang
		var max_rad := deg_to_rad(max_visual_deg)
		_angle_rad = clampf(_angle_rad + delta_ang * sensitivity, -max_rad, max_rad)
		_steer_value = clampf(-_angle_rad / max_rad, -1.0, 1.0)
		steer_changed.emit(_steer_value)
		queue_redraw()

	func handle_pointer_up(id: int) -> void:
		if id == _active_pointer:
			_active_pointer = -1
			_is_dragging = false

	func _process(delta: float) -> void:
		if not _is_dragging and absf(_angle_rad) > 0.002:
			_angle_rad = lerpf(_angle_rad, 0.0, 1.0 - exp(-auto_center_speed * delta))
			if absf(_angle_rad) < 0.003:
				_angle_rad = 0.0
			_steer_value = clampf(-_angle_rad / deg_to_rad(max_visual_deg), -1.0, 1.0)
			steer_changed.emit(_steer_value)
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		var rim_w := r * 0.165

		# Subtle dark drop shadow
		draw_arc(c + Vector2(3, 5), r, 0.0, TAU, 48, Color(0, 0, 0, 0.45), rim_w + 4.0, true)

		# Rotate drawing transform for realistic steering spin
		draw_set_transform(c, _angle_rad, Vector2.ONE)

		# 3 metallic spokes (left, right, bottom)
		var spoke_col := Color(0.22, 0.24, 0.28, 0.96)
		var spoke_hi := Color(0.58, 0.62, 0.68, 0.85)
		var hub_r := r * 0.28

		# Left & right horizontal-ish spokes
		for side: float in [-1.0, 1.0]:
			var p1 := Vector2(side * hub_r * 0.7, -r * 0.07)
			var p2 := Vector2(side * (r - rim_w * 0.4), -r * 0.10)
			var p3 := Vector2(side * (r - rim_w * 0.4), r * 0.11)
			var p4 := Vector2(side * hub_r * 0.7, r * 0.14)
			draw_colored_polygon(PackedVector2Array([p1, p2, p3, p4]), spoke_col)
			draw_line(p1, p2, spoke_hi, 2.0, true)

		# Bottom vertical split spoke
		var bp1 := Vector2(-r * 0.12, hub_r * 0.65)
		var bp2 := Vector2(r * 0.12, hub_r * 0.65)
		var bp3 := Vector2(r * 0.09, r - rim_w * 0.35)
		var bp4 := Vector2(-r * 0.09, r - rim_w * 0.35)
		draw_colored_polygon(PackedVector2Array([bp1, bp2, bp3, bp4]), spoke_col)
		draw_line(Vector2(0, hub_r * 0.85), Vector2(0, r - rim_w * 0.5), Color(0.08, 0.09, 0.11, 0.9), r * 0.05, true)

		# Outer leather steering rim + subtle grip texture ribs
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 56, Color(0.11, 0.12, 0.14, 0.98), rim_w, true)
		draw_arc(Vector2.ZERO, r - rim_w * 0.24, 0.0, TAU, 56, Color(0.24, 0.25, 0.28, 0.55), 2.2, true)
		draw_arc(Vector2.ZERO, r + rim_w * 0.30, 0.0, TAU, 56, Color(0.45, 0.48, 0.52, 0.35), 1.8, true)

		# Grip texture notches around rim
		for i in range(36):
			var a := float(i) * (TAU / 36.0)
			var p_in := Vector2(cos(a), sin(a)) * (r - rim_w * 0.42)
			var p_out := Vector2(cos(a), sin(a)) * (r + rim_w * 0.42)
			draw_line(p_in, p_out, Color(0.05, 0.05, 0.06, 0.48), 1.8, true)

		# Gold tactical top-center alignment stripe
		draw_arc(Vector2.ZERO, r, -PI * 0.5 - 0.11, -PI * 0.5 + 0.11, 10, Color(1.0, 0.82, 0.14, 0.98), rim_w * 0.96, true)

		# Sculpted 3D inner leather highlight arc & thumb bolsters at 10 & 2 o'clock
		draw_arc(Vector2.ZERO, r - rim_w * 0.12, deg_to_rad(-155.0), deg_to_rad(-25.0), 28, Color(0.56, 0.58, 0.62, 0.35), 2.6, true)
		for ba: float in [deg_to_rad(-148.0), deg_to_rad(-32.0)]:
			var bp := Vector2(cos(ba), sin(ba)) * (r - rim_w * 0.38)
			draw_circle(bp, rim_w * 0.36, Color(0.16, 0.17, 0.20, 0.96))

		# Center metallic airbag/horn hub + gold military star emblem
		draw_circle(Vector2.ZERO, hub_r + 2.0, Color(0.06, 0.06, 0.07, 0.92))
		draw_circle(Vector2.ZERO, hub_r, Color(0.13, 0.14, 0.17, 0.99))
		draw_arc(Vector2.ZERO, hub_r, 0.0, TAU, 36, Color(0.72, 0.76, 0.82, 0.92), 3.4, true)
		draw_circle(Vector2.ZERO, hub_r * 0.44, Color(0.08, 0.08, 0.09, 0.98))
		draw_arc(Vector2.ZERO, hub_r * 0.44, 0.0, TAU, 24, Color(1.0, 0.80, 0.16, 0.95), 2.0, true)
		var star_pts := PackedVector2Array()
		for si in range(10):
			var sang := -PI * 0.5 + float(si) * (TAU / 10.0)
			var sr := hub_r * (0.31 if si % 2 == 0 else 0.13)
			star_pts.append(Vector2(cos(sang), sin(sang)) * sr)
		draw_colored_polygon(star_pts, Color(1.0, 0.82, 0.18, 0.98))

		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ============================================================================
# 2. Circular Analog + Digital Speedometer
# ============================================================================
class AnalogSpeedometer extends Control:
	var speed_kmh := 0.0
	var gear_text := "N"
	var rpm_norm := 0.0
	var max_dial_kmh := 240.0

	func set_values(kmh: float, gear: String, rpm: float) -> void:
		speed_kmh = absf(kmh)
		gear_text = gear
		rpm_norm = clampf(rpm, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		var start_ang := deg_to_rad(135.0)
		var sweep_ang := deg_to_rad(270.0)

		# Outer metallic bezel & dark dial face
		draw_circle(c, r + 4.0, Color(0.55, 0.58, 0.64, 0.85))
		draw_circle(c, r, Color(0.05, 0.06, 0.09, 0.90))
		draw_arc(c, r - 2.0, 0.0, TAU, 48, Color(1, 1, 1, 0.18), 1.5, true)

		# Live glowing RPM progress arc inside bezel
		if rpm_norm > 0.02:
			var rpm_col := Color(0.24, 0.88, 0.46, 0.85) if rpm_norm < 0.65 else (Color(0.98, 0.72, 0.16, 0.9) if rpm_norm < 0.85 else Color(0.98, 0.22, 0.18, 0.95))
			draw_arc(c, r * 0.92, start_ang, start_ang + sweep_ang * rpm_norm, 28, rpm_col, 4.0, true)

		# Redline arc (top 25% of dial)
		draw_arc(c, r * 0.84, start_ang + sweep_ang * 0.78, start_ang + sweep_ang, 18, Color(0.95, 0.18, 0.14, 0.9), 4.0, true)

		# Major/minor ticks 0..240
		var font := ThemeDB.fallback_font
		for i in range(25):
			var frac := float(i) / 24.0
			var ang := start_ang + frac * sweep_ang
			var dir := Vector2(cos(ang), sin(ang))
			var is_major := (i % 2 == 0)
			var inner_r := r * (0.74 if is_major else 0.81)
			var tick_col := Color(0.98, 0.3, 0.25, 0.95) if frac >= 0.78 else Color(0.95, 0.96, 0.98, 0.9)
			draw_line(c + dir * inner_r, c + dir * (r * 0.90), tick_col, 2.5 if is_major else 1.4, true)

			if is_major and (i % 4 == 0) and font != null:
				var lbl := str(i * 10)
				var lpos := c + dir * (r * 0.58) + Vector2(-12, 5)
				draw_string(font, lpos, lbl, HORIZONTAL_ALIGNMENT_CENTER, 28, 12, Color(0.88, 0.91, 0.96, 0.92))

		# Digital speed + gear inside bottom center of dial
		if font != null:
			var spd_str := "%d" % int(round(speed_kmh))
			draw_string(font, c + Vector2(-42, r * 0.34), spd_str, HORIZONTAL_ALIGNMENT_CENTER, 84, 28, Color(1, 1, 1, 0.98))
			draw_string(font, c + Vector2(-30, r * 0.56), "KM/H", HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color(0.68, 0.76, 0.88, 0.85))
			var gear_col := Color(1.0, 0.45, 0.35, 1.0) if gear_text == "R" else Color(1.0, 0.84, 0.26, 1.0)
			draw_string(font, c + Vector2(-20, -r * 0.16), gear_text, HORIZONTAL_ALIGNMENT_CENTER, 40, 18, gear_col)

		# Sweeping needle
		var needle_frac := clampf(speed_kmh / max_dial_kmh, 0.0, 1.0)
		var needle_ang := start_ang + needle_frac * sweep_ang
		var ndir := Vector2(cos(needle_ang), sin(needle_ang))
		draw_line(c - ndir * (r * 0.14), c + ndir * (r * 0.82), Color(0.98, 0.20, 0.14, 1.0), 3.4, true)
		draw_circle(c, r * 0.11, Color(0.22, 0.24, 0.28, 1.0))
		draw_circle(c, r * 0.06, Color(0.82, 0.84, 0.88, 1.0))


# ============================================================================
# 3. Realistic Metallic Accelerator / Brake Pedal
# ============================================================================
class MetallicPedal extends Control:
	@export var pedal_kind := "gas" # "gas" or "brake"
	var pressed := false

	func set_pressed(v: bool) -> void:
		if pressed != v:
			pressed = v
			queue_redraw()

	func _draw() -> void:
		var press_off := Vector2(0.0, 10.0) if pressed else Vector2.ZERO
		var inset := 6.0 if pressed else 0.0
		var pad := Rect2(Vector2(6.0 + inset, 10.0 + inset) + press_off, size - Vector2(12.0 + inset * 2.0, 20.0 + inset * 2.0))
		var base_col := Color(0.70, 0.73, 0.78, 0.94) if not pressed else Color(0.46, 0.50, 0.56, 0.98)
		var hi_col := (Color(0.28, 0.96, 0.48, 1.0) if pedal_kind == "gas" else Color(1.0, 0.30, 0.24, 1.0)) if pressed else Color(0.94, 0.96, 0.98, 0.95)
		var dark_col := Color(0.14, 0.16, 0.19, 0.96)

		# Grounded drop shadow
		draw_rect(Rect2(pad.position + Vector2(4, 7), pad.size), Color(0, 0, 0, 0.52), true)
		# Brushed metallic pedal body + subtle bevel edge
		draw_rect(pad, base_col, true)
		draw_rect(Rect2(pad.position + Vector2(2, 2), Vector2(pad.size.x * 0.42, pad.size.y - 4)), Color(0.86, 0.88, 0.92, 0.26), true)
		draw_rect(pad, hi_col, false, 4.0 if pressed else 3.0)

		if pedal_kind == "gas":
			# Tall brushed aluminum pedal with 7 wide horizontal rubber grip bars
			for i in range(7):
				var ry := pad.position.y + pad.size.y * (0.10 + float(i) * 0.115)
				draw_rect(Rect2(pad.position.x + 14, ry, pad.size.x - 28, pad.size.y * 0.055), dark_col, true)
			draw_rect(Rect2(pad.position.x + 4, pad.end.y - 8, pad.size.x - 8, 6), Color(0.24, 0.94, 0.48, 0.95), true)
		else:
			# Wide brake pedal with 5 bold rubber grip bars
			for i in range(5):
				var ry := pad.position.y + pad.size.y * (0.14 + float(i) * 0.155)
				draw_rect(Rect2(pad.position.x + 14, ry, pad.size.x - 28, pad.size.y * 0.085), dark_col, true)
			draw_rect(Rect2(pad.position.x + 4, pad.end.y - 8, pad.size.x - 8, 6), Color(0.98, 0.26, 0.20, 0.95), true)


# ============================================================================
# 4. Black Circular Automotive Button with Vector White Icon
# ============================================================================
class CircleIconButton extends Control:
	@export var icon_name := "settings"
	var active := false
	var pressed_down := false
	var badge_text := ""

	func set_state(is_active: bool, is_down: bool = false, badge: String = "") -> void:
		if active != is_active or pressed_down != is_down or badge_text != badge:
			active = is_active
			pressed_down = is_down
			badge_text = badge
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.45

		# Drop shadow
		draw_circle(c + Vector2(1.5, 2.5), r + 1.0, Color(0, 0, 0, 0.45))

		# Black circular body
		var bg := Color(0.14, 0.16, 0.20, 0.92) if pressed_down else Color(0.05, 0.06, 0.08, 0.86)
		draw_circle(c, r, bg)

		# Metallic outer rim (glows amber/cyan/green when active)
		var rim_col := Color(0.98, 0.78, 0.22, 0.98) if active else Color(0.70, 0.74, 0.80, 0.65)
		if icon_name == "hazard" and active:
			rim_col = Color(1.0, 0.28, 0.18, 0.98)
		elif icon_name == "highbeam" and active:
			rim_col = Color(0.32, 0.78, 1.0, 0.98)
		elif icon_name in ["awd", "difflock", "engine"] and active:
			rim_col = Color(0.28, 0.92, 0.52, 0.98)
		draw_arc(c, r, 0.0, TAU, 32, rim_col, 2.6 if active else 2.0, true)

		var fg := rim_col if active else Color(0.96, 0.97, 1.0, 0.95)
		_draw_icon(c, r * 0.54, fg)

		if badge_text != "":
			var font := ThemeDB.fallback_font
			if font != null:
				draw_string(font, c + Vector2(-r * 0.7, r * 0.78), badge_text, HORIZONTAL_ALIGNMENT_CENTER, r * 1.4, 11, fg)

	func _draw_icon(c: Vector2, s: float, fg: Color) -> void:
		match icon_name:
			"settings":
				draw_arc(c, s * 0.48, 0.0, TAU, 16, fg, 2.4, true)
				for i in range(8):
					var a := float(i) * (TAU / 8.0)
					var d := Vector2(cos(a), sin(a))
					draw_line(c + d * (s * 0.52), c + d * (s * 0.88), fg, 3.0, true)
			"camera":
				var box := Rect2(c - Vector2(s * 0.75, s * 0.45), Vector2(s * 1.5, s * 0.95))
				draw_rect(box, fg, false, 2.2)
				draw_arc(c + Vector2(0, s * 0.04), s * 0.28, 0.0, TAU, 16, fg, 2.0, true)
				draw_rect(Rect2(c + Vector2(-s * 0.3, -s * 0.68), Vector2(s * 0.6, s * 0.24)), fg, true)
			"headlight", "highbeam":
				draw_arc(c + Vector2(s * 0.1, 0), s * 0.48, -PI * 0.5, PI * 0.5, 14, fg, 2.4, true)
				draw_line(c + Vector2(s * 0.1, -s * 0.48), c + Vector2(s * 0.1, s * 0.48), fg, 2.4, true)
				for ry: float in [-0.36, 0.0, 0.36]:
					var slant := 0.0 if icon_name == "highbeam" else 0.18
					draw_line(c + Vector2(-s * 0.15, s * ry), c + Vector2(-s * 0.82, s * (ry + slant)), fg, 2.2, true)
			"horn":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-s * 0.65, -s * 0.15),
					c + Vector2(s * 0.15, -s * 0.15),
					c + Vector2(s * 0.65, -s * 0.55),
					c + Vector2(s * 0.65, s * 0.55),
					c + Vector2(s * 0.15, s * 0.15),
					c + Vector2(-s * 0.65, s * 0.15),
				]), fg)
			"awd":
				# 4 wheels connected by H-drivetrain
				draw_line(c + Vector2(-s * 0.55, -s * 0.45), c + Vector2(s * 0.55, -s * 0.45), fg, 2.2, true)
				draw_line(c + Vector2(-s * 0.55, s * 0.45), c + Vector2(s * 0.55, s * 0.45), fg, 2.2, true)
				draw_line(c + Vector2(0, -s * 0.45), c + Vector2(0, s * 0.45), fg, 2.4, true)
				for wx: float in [-0.58, 0.58]:
					for wy: float in [-0.48, 0.48]:
						draw_rect(Rect2(c + Vector2(s * wx - 3.5, s * wy - 5.5), Vector2(7, 11)), fg, true)
			"difflock":
				draw_line(c + Vector2(-s * 0.65, 0), c + Vector2(s * 0.65, 0), fg, 2.4, true)
				draw_circle(c, s * 0.30, fg)
				draw_rect(Rect2(c - Vector2(s * 0.78, s * 0.38), Vector2(6, s * 0.76)), fg, true)
				draw_rect(Rect2(c + Vector2(s * 0.78 - 6, -s * 0.38), Vector2(6, s * 0.76)), fg, true)
			"repair":
				draw_line(c + Vector2(-s * 0.55, s * 0.55), c + Vector2(s * 0.45, -s * 0.45), fg, 3.6, true)
				draw_arc(c + Vector2(s * 0.48, -s * 0.48), s * 0.30, 0.6, TAU - 0.8, 14, fg, 2.4, true)
			"recover":
				draw_arc(c, s * 0.55, 0.5, TAU - 0.7, 20, fg, 2.6, true)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(s * 0.55, -s * 0.15),
					c + Vector2(s * 0.25, -s * 0.55),
					c + Vector2(s * 0.78, -s * 0.52),
				]), fg)
			"handbrake":
				draw_arc(c, s * 0.56, 0.0, TAU, 20, fg, 2.2, true)
				draw_line(c + Vector2(0, -s * 0.34), c + Vector2(0, s * 0.08), fg, 3.0, true)
				draw_circle(c + Vector2(0, s * 0.30), 2.4, fg)
			"engine":
				draw_rect(Rect2(c - Vector2(s * 0.52, s * 0.35), Vector2(s * 1.04, s * 0.70)), fg, false, 2.4)
				draw_line(c + Vector2(-s * 0.28, -s * 0.55), c + Vector2(s * 0.28, -s * 0.55), fg, 2.6, true)
				draw_line(c + Vector2(0, -s * 0.55), c + Vector2(0, -s * 0.35), fg, 2.6, true)
			"left":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-s * 0.68, 0),
					c + Vector2(-s * 0.05, -s * 0.48),
					c + Vector2(-s * 0.05, -s * 0.20),
					c + Vector2(s * 0.64, -s * 0.20),
					c + Vector2(s * 0.64, s * 0.20),
					c + Vector2(-s * 0.05, s * 0.20),
					c + Vector2(-s * 0.05, s * 0.48),
				]), fg)
			"right":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(s * 0.68, 0),
					c + Vector2(s * 0.05, -s * 0.48),
					c + Vector2(s * 0.05, -s * 0.20),
					c + Vector2(-s * 0.64, -s * 0.20),
					c + Vector2(-s * 0.64, s * 0.20),
					c + Vector2(s * 0.05, s * 0.20),
					c + Vector2(s * 0.05, s * 0.48),
				]), fg)
			"hazard":
				draw_polyline(PackedVector2Array([
					c + Vector2(0, -s * 0.62),
					c + Vector2(s * 0.62, s * 0.48),
					c + Vector2(-s * 0.62, s * 0.48),
					c + Vector2(0, -s * 0.62),
				]), fg, 2.6, true)
				draw_polyline(PackedVector2Array([
					c + Vector2(0, -s * 0.25),
					c + Vector2(s * 0.30, s * 0.30),
					c + Vector2(-s * 0.30, s * 0.30),
					c + Vector2(0, -s * 0.25),
				]), fg, 1.8, true)
			"drift":
				draw_arc(c, s * 0.56, -0.4, PI + 0.4, 18, fg, 2.6, true)
				draw_line(c + Vector2(-s * 0.5, -s * 0.35), c + Vector2(s * 0.5, -s * 0.35), fg, 2.2, true)


# ============================================================================
# 5. Full-Screen Aircraft Threat Direction & Target Marker Overlay
# ============================================================================
class ThreatOverlay extends Control:
	var active := false
	var in_cover := false
	var markers: Array[Dictionary] = []

	func set_threats(is_active: bool, cover: bool, new_markers: Array[Dictionary]) -> void:
		active = is_active
		in_cover = cover
		markers = new_markers
		visible = is_active
		if active:
			queue_redraw()

	func _draw() -> void:
		if not active or markers.is_empty():
			return
		var center := size * 0.5
		var font := ThemeDB.fallback_font
		var col := Color(1.0, 0.76, 0.22, 0.92) if in_cover else Color(1.0, 0.22, 0.16, 0.94)

		for m in markers:
			var ang: float = float(m["angle"])
			var sp: Vector2 = m["screen_pos"]
			var on_scr: bool = bool(m["on_screen"])
			var dist_m: int = int(m["dist_m"])
			var lbl: String = String(m["label"])

			# Directional threat arc around screen center
			draw_arc(center, 130.0, ang - 0.28, ang + 0.28, 12, col, 4.0, true)

			if on_scr:
				# Red/amber target lock brackets around aircraft
				var s := 22.0
				var c := 9.0
				for sx: float in [-1.0, 1.0]:
					for sy: float in [-1.0, 1.0]:
						var corner := sp + Vector2(sx * s, sy * s)
						draw_line(corner, corner - Vector2(sx * c, 0), col, 2.5, true)
						draw_line(corner, corner - Vector2(0, sy * c), col, 2.5, true)
			else:
				# Edge directional triangle + circle badge
				var dir := Vector2(cos(ang), sin(ang))
				var perp := Vector2(-dir.y, dir.x)
				var tip := sp + dir * 16.0
				var p1 := sp - dir * 8.0 + perp * 11.0
				var p2 := sp - dir * 8.0 - perp * 11.0
				draw_colored_polygon(PackedVector2Array([tip, p1, p2]), col)

			if font != null:
				var txt := "%s  %dm" % [lbl, dist_m]
				draw_string(font, sp + Vector2(-58, 38), txt, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, col)


# ============================================================================
# 6. Top-Center Military Heading Compass Tape
# ============================================================================
class CompassTape extends Control:
	var heading_deg := 0.0 # 0 = N, 90 = E, 180 = S, 270 = W
	var target_bearing_deg := 0.0
	var has_target := false

	func set_heading(yaw_deg: float, bearing_deg: float, show_target: bool) -> void:
		heading_deg = fposmod(yaw_deg, 360.0)
		target_bearing_deg = fposmod(bearing_deg, 360.0)
		has_target = show_target
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var font := ThemeDB.fallback_font
		var span_deg := 130.0
		var px_per_deg := w / span_deg

		draw_rect(Rect2(0, 0, w, h), Color(0.03, 0.04, 0.06, 0.42), true)
		var cardinals: Dictionary = {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
		for d in range(0, 360, 15):
			var diff := wrapf(float(d) - heading_deg, -180.0, 180.0)
			if absf(diff) > span_deg * 0.52:
				continue
			var x := cx + diff * px_per_deg
			var is_card := cardinals.has(d)
			draw_line(Vector2(x, h - 10), Vector2(x, h - (20 if is_card else 14)), Color(1, 0.88, 0.25, 0.95) if d == 0 else Color(0.92, 0.94, 0.96, 0.65), 2.0 if is_card else 1.2)
			if font != null:
				var lbl := String(cardinals[d]) if is_card else str(d)
				var col := Color(1.0, 0.84, 0.20, 1.0) if is_card else Color(0.90, 0.92, 0.95, 0.85)
				draw_string(font, Vector2(x - 18, 17), lbl, HORIZONTAL_ALIGNMENT_CENTER, 36, 15 if is_card else 12, col)

		if has_target:
			var tdiff := wrapf(target_bearing_deg - heading_deg, -180.0, 180.0)
			var tx := clampf(cx + tdiff * px_per_deg, 10.0, w - 10.0)
			draw_colored_polygon(PackedVector2Array([Vector2(tx, h - 2), Vector2(tx - 6, h - 10), Vector2(tx + 6, h - 10)]), Color(1.0, 0.84, 0.16, 1.0))

		# Center yellow caret
		draw_colored_polygon(PackedVector2Array([Vector2(cx, h - 10), Vector2(cx - 6, h), Vector2(cx + 6, h)]), Color(1.0, 0.86, 0.22, 1.0))


# ============================================================================
# 7. Curved Bottom-Center Military Cockpit Dashboard
#    (Digital Speed + Curved RPM + Fuel Sub-Dial + Engine Temp + 4x4 Status)
# ============================================================================
class MilitaryDashboard extends Control:
	var speed_kmh := 0.0
	var gear_text := "D"
	var rpm_norm := 0.0
	var fuel_norm := 1.0
	var temp_norm := 0.35
	var health_norm := 1.0
	var awd_on := true

	func set_values(kmh: float, gear: String, rpm: float, fuel_pct: float, temp: float, hp_pct: float, awd: bool) -> void:
		speed_kmh = absf(kmh)
		gear_text = gear
		rpm_norm = clampf(rpm, 0.0, 1.0)
		fuel_norm = clampf(fuel_pct / 100.0, 0.0, 1.0)
		temp_norm = clampf(temp, 0.0, 1.0)
		health_norm = clampf(hp_pct / 100.0, 0.0, 1.0)
		awd_on = awd
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var font := ThemeDB.fallback_font

		# Dark curved cockpit backing plate (enlarged for crisp mobile readability!)
		var back := PackedVector2Array([
			Vector2(cx - 275, h),
			Vector2(cx - 252, h - 78),
			Vector2(cx - 140, h - 98),
			Vector2(cx - 98, 10),
			Vector2(cx + 98, 10),
			Vector2(cx + 140, h - 98),
			Vector2(cx + 252, h - 78),
			Vector2(cx + 275, h),
		])
		draw_colored_polygon(back, Color(0.05, 0.06, 0.08, 0.90))
		draw_polyline(back, Color(0.94, 0.76, 0.30, 0.65), 2.4, true)

		# Center curved RPM arc (0..6)
		var rc := Vector2(cx, h - 18)
		var rr := 108.0
		var a0 := deg_to_rad(192.0)
		var asweep := deg_to_rad(156.0)
		draw_arc(rc, rr, a0, a0 + asweep, 32, Color(0.20, 0.22, 0.26, 0.94), 13.0, true)
		var rpm_col := Color(0.98, 0.78, 0.16, 0.98) if rpm_norm < 0.78 else Color(0.98, 0.24, 0.18, 0.98)
		if rpm_norm > 0.02:
			draw_arc(rc, rr, a0, a0 + asweep * rpm_norm, 28, rpm_col, 13.0, true)
		draw_arc(rc, rr, a0 + asweep * 0.78, a0 + asweep, 12, Color(0.96, 0.20, 0.14, 0.92), 4.0, true)

		# Bold RPM ticks 0..6
		for i in range(7):
			var frac := float(i) / 6.0
			var ang := a0 + frac * asweep
			var d := Vector2(cos(ang), sin(ang))
			draw_line(rc + d * (rr - 11.0), rc + d * (rr + 5.0), Color(1, 1, 1, 0.95), 2.4)
			if font != null:
				draw_string(font, rc + d * (rr - 28.0) + Vector2(-9, 6), str(i), HORIZONTAL_ALIGNMENT_CENTER, 18, 15, Color(0.96, 0.97, 0.98, 0.98))

		# Large high-contrast digital speedometer + bold gear indicator
		if font != null:
			draw_string(font, Vector2(cx - 72, h - 56), "%d" % int(round(speed_kmh)), HORIZONTAL_ALIGNMENT_CENTER, 102, 50, Color(1, 1, 1, 1))
			draw_string(font, Vector2(cx + 28, h - 56), "km/h", HORIZONTAL_ALIGNMENT_LEFT, 58, 18, Color(0.88, 0.90, 0.94, 0.95))
			var gc := Color(1.0, 0.86, 0.18, 1.0)
			draw_string(font, Vector2(cx - 86, h - 14), gear_text, HORIZONTAL_ALIGNMENT_CENTER, 42, 22, gc)

		# Bottom-center 4x4 chassis health graphic
		var chassis_col := Color(0.28, 0.96, 0.44) if health_norm > 0.6 else (Color(0.98, 0.78, 0.16) if health_norm > 0.3 else Color(0.96, 0.24, 0.18))
		var ch := Rect2(cx - 28, h - 32, 56, 22)
		draw_rect(ch, Color(0.14, 0.16, 0.2, 0.96), true)
		draw_rect(ch, chassis_col, false, 2.2)
		for wx: float in [-36.0, 28.0]:
			for wy: float in [-32.0, -16.0]:
				draw_rect(Rect2(cx + wx, h + wy, 9, 8), chassis_col if awd_on or wy > -22.0 else Color(0.45, 0.48, 0.52), true)
		if font != null:
			draw_string(font, Vector2(cx + 42, h - 14), "4WD" if awd_on else "2WD", HORIZONTAL_ALIGNMENT_LEFT, 46, 16, Color(0.32, 0.98, 0.48) if awd_on else Color(0.82, 0.85, 0.88))

		# Larger Fuel (E-F) & Engine Temp (C-H) sub-dials
		_draw_sub_dial(Vector2(cx - 190, h - 16), 54.0, fuel_norm, Color(0.28, 0.94, 0.40) if fuel_norm > 0.25 else Color(0.98, 0.24, 0.18), "E", "F", font)
		_draw_sub_dial(Vector2(cx + 190, h - 16), 54.0, temp_norm, Color(0.98, 0.24, 0.18) if temp_norm > 0.78 else Color(0.28, 0.94, 0.40), "C", "H", font)

	func _draw_sub_dial(c: Vector2, r: float, val: float, col: Color, lbl_l: String, lbl_r: String, font: Font) -> void:
		var a0 := deg_to_rad(185.0)
		var asweep := deg_to_rad(170.0)
		draw_arc(c, r, a0, a0 + asweep, 20, Color(0.22, 0.24, 0.28, 0.92), 9.0, true)
		draw_arc(c, r, a0, a0 + asweep * clampf(val, 0.0, 1.0), 18, col, 9.0, true)
		var nang := a0 + asweep * clampf(val, 0.0, 1.0)
		draw_line(c, c + Vector2(cos(nang), sin(nang)) * (r - 8.0), Color(1, 1, 1, 0.98), 3.0, true)
		draw_circle(c, 6.0, Color(0.95, 0.96, 0.98))
		if font != null:
			draw_string(font, c + Vector2(-r - 18, -2), lbl_l, HORIZONTAL_ALIGNMENT_CENTER, 20, 15, Color(0.94, 0.95, 0.97))
			draw_string(font, c + Vector2(r - 2, -2), lbl_r, HORIZONTAL_ALIGNMENT_CENTER, 20, 15, Color(0.94, 0.95, 0.97))

