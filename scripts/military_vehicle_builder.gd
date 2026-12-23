extends RefCounted
class_name MilitaryVehicleBuilder
## Procedural 3D model builder for all 14 Military Heavy-Desert Vehicles.
## Builds distinct silhouettes (Army Trucks, Tankers, Desert Patrol/Buggies/Rally,
## Armored Carriers & Recovery Crane Trucks) with 4x4, 6x6, or 8x8 wheel rigs.
## Zero external assets, low draw calls, fast Android 60 FPS!

static func build_vehicle(data: VehicleData, paint_mat: Material, rim_mat: Material) -> Dictionary:
	var body_root := Node3D.new()
	body_root.name = "MilBodyRoot"

	var dark_mat := _mat(Color(0.11, 0.12, 0.13), 0.78, 0.25)
	var steel_mat := _mat(Color(0.28, 0.30, 0.32), 0.52, 0.58)
	var glass_mat := _mat(Color(0.08, 0.13, 0.18), 0.12, 0.65)
	var canvas_mat := _mat(Color(0.38, 0.36, 0.26), 0.92, 0.02)
	var tire_mat := _mat(Color(0.06, 0.06, 0.07), 0.92, 0.05)
	var hl_mat := _emissive(Color(1.0, 0.95, 0.78), 2.0)
	var tl_mat := _emissive(Color(0.95, 0.12, 0.08), 1.6)
	var warn_mat := _emissive(Color(1.0, 0.68, 0.12), 1.8)
	var tank_white := _mat(Color(0.84, 0.82, 0.76), 0.55, 0.25)
	var water_blue := _mat(Color(0.18, 0.58, 0.92), 0.42, 0.20)
	var haz_red := _mat(Color(0.85, 0.16, 0.12), 0.50, 0.15)
	var crane_yel := _mat(Color(0.88, 0.64, 0.12), 0.52, 0.35)

	var w := data.chassis_width
	var l := data.chassis_length
	var base_y := data.wheel_radius + 0.32

	# Heavy steel ladder chassis frame rails (all vehicles)
	_box(body_root, Vector3(0, base_y, 0), Vector3(w * 0.72, 0.32, l * 0.96), dark_mat, true)
	# Heavy front & rear steel bumpers + bullbar
	_box(body_root, Vector3(0, base_y + 0.12, l * 0.50), Vector3(w * 0.96, 0.36, 0.30), steel_mat, false)
	_box(body_root, Vector3(0, base_y + 0.10, -l * 0.50), Vector3(w * 0.92, 0.30, 0.26), steel_mat, false)

	# Headlights (+Z front) and Taillights (-Z rear)
	for sx: float in [-w * 0.34, w * 0.34]:
		_box(body_root, Vector3(sx, base_y + 0.36, l * 0.51), Vector3(0.32, 0.18, 0.08), hl_mat, false)
		_box(body_root, Vector3(sx, base_y + 0.28, -l * 0.51), Vector3(0.30, 0.14, 0.08), tl_mat, false)

	match data.archetype:
		"buggy":
			_build_buggy(body_root, w, l, base_y, paint_mat, dark_mat, steel_mat, hl_mat)
		"patrol":
			_build_patrol(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, hl_mat)
		"rally":
			_build_rally(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, hl_mat, tire_mat)
		"sand_transport":
			_build_sand_transport(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, canvas_mat)
		"army_truck":
			_build_army_truck(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, canvas_mat, false)
		"cargo_truck":
			_build_army_truck(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, steel_mat, true)
		"heavy_flatbed":
			_build_heavy_flatbed(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, canvas_mat)
		"fuel_tanker":
			_build_tanker(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, paint_mat, haz_red)
		"water_tanker":
			_build_tanker(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, tank_white, water_blue)
		"supply_tanker":
			_build_tanker(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, canvas_mat, warn_mat)
		"armored_truck":
			_build_armored_truck(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, hl_mat)
		"recovery":
			_build_recovery(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, crane_yel, warn_mat)
		"apc":
			_build_apc(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat)
		_:
			_build_army_truck(body_root, w, l, base_y, paint_mat, dark_mat, glass_mat, steel_mat, canvas_mat, false)

	# Build 2, 3, or 4 axles of off-road wheel assemblies (left/right)
	var wheels := _build_axle_wheels(data, tire_mat, rim_mat, steel_mat)

	return {
		"body_root": body_root,
		"wheels": wheels,
		"headlight_mat": hl_mat,
		"taillight_mat": tl_mat,
	}


# ----------------------------------------------------------------------------
# Desert Vehicles
# ----------------------------------------------------------------------------

static func _build_buggy(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, steel: Material, hl: Material) -> void:
	# Low aggressive wedge hood + wide fender flares
	_box(root, Vector3(0, y + 0.34, 0.25), Vector3(w * 0.80, 0.36, l * 0.62), paint, true)
	_box(root, Vector3(0, y + 0.42, l * 0.30), Vector3(w * 0.56, 0.26, l * 0.34), paint, false, Vector3(0.18, 0, 0))
	# Open tubular roll-cage pillars
	for sx: float in [-w * 0.36, w * 0.36]:
		_cyl(root, Vector3(sx, y + 0.90, 0.55), 0.06, 0.06, 1.15, dark, Vector3(-0.36, 0, 0))
		_cyl(root, Vector3(sx, y + 0.95, -0.78), 0.06, 0.06, 1.25, dark, Vector3(0.32, 0, 0))
		_cyl(root, Vector3(sx, y + 1.38, -0.15), 0.06, 0.06, 1.55, dark, Vector3(PI * 0.5, 0, 0))
	# Roof crossbar + desert LED lightbar
	_box(root, Vector3(0, y + 1.42, 0.38), Vector3(w * 0.72, 0.14, 0.18), steel, false)
	_box(root, Vector3(0, y + 1.48, 0.48), Vector3(w * 0.56, 0.10, 0.08), hl, false)
	# Seats + rear spare tire/fuel pack
	_box(root, Vector3(0, y + 0.55, -0.25), Vector3(w * 0.60, 0.42, 0.65), dark, false)
	_box(root, Vector3(0, y + 0.68, -l * 0.34), Vector3(w * 0.66, 0.42, 0.95), paint, false)


static func _build_patrol(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material, hl: Material) -> void:
	# Hood + muscular armored SUV body
	_box(root, Vector3(0, y + 0.52, l * 0.25), Vector3(w * 0.92, 0.62, l * 0.40), paint, true)
	_box(root, Vector3(0, y + 0.86, -l * 0.12), Vector3(w * 0.94, 1.28, l * 0.66), paint, true)
	_box(root, Vector3(0, y + 1.18, -l * 0.10), Vector3(w * 0.96, 0.44, l * 0.58), glass, false)
	# Roof rack + lightbar
	_box(root, Vector3(0, y + 1.56, -l * 0.12), Vector3(w * 0.82, 0.12, l * 0.52), dark, false)
	_box(root, Vector3(0, y + 1.58, l * 0.18), Vector3(w * 0.62, 0.12, 0.10), hl, false)
	# Bullbar
	_box(root, Vector3(0, y + 0.55, l * 0.51), Vector3(w * 0.72, 0.48, 0.12), steel, false)


static func _build_rally(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material, hl: Material, tire: Material) -> void:
	# Wide Dakar-style trophy rally truck
	_box(root, Vector3(0, y + 0.55, l * 0.18), Vector3(w * 0.96, 0.68, l * 0.58), paint, true)
	_box(root, Vector3(0, y + 1.12, l * 0.08), Vector3(w * 0.86, 0.68, l * 0.36), paint, true)
	_box(root, Vector3(0, y + 1.12, l * 0.22), Vector3(w * 0.82, 0.42, 0.28), glass, false)
	# Sloped rear utility/spare carrier box
	_box(root, Vector3(0, y + 0.92, -l * 0.26), Vector3(w * 0.88, 0.88, l * 0.42), paint, true)
	_cyl(root, Vector3(0, y + 1.05, -l * 0.32), 0.46, 0.46, 0.36, tire, Vector3(0.4, 0, 0))
	_box(root, Vector3(0, y + 1.52, l * 0.16), Vector3(w * 0.64, 0.12, 0.10), hl, false)
	_box(root, Vector3(0, y + 0.62, l * 0.52), Vector3(w * 0.76, 0.42, 0.16), steel, false)


static func _build_sand_transport(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material, canvas: Material) -> void:
	# Low wide 6x6 desert personnel carrier
	_box(root, Vector3(0, y + 0.82, l * 0.28), Vector3(w * 0.94, 1.24, l * 0.32), paint, true)
	_box(root, Vector3(0, y + 1.10, l * 0.43), Vector3(w * 0.82, 0.44, 0.14), glass, false)
	_box(root, Vector3(0, y + 0.78, -l * 0.16), Vector3(w * 0.96, 0.86, l * 0.60), paint, true)
	_box(root, Vector3(0, y + 1.42, -l * 0.16), Vector3(w * 0.92, 0.66, l * 0.56), canvas, false)
	_box(root, Vector3(0, y + 0.48, l * 0.51), Vector3(w * 0.84, 0.34, 0.14), steel, false)


# ----------------------------------------------------------------------------
# Army Trucks
# ----------------------------------------------------------------------------

static func _build_cab_forward(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material) -> void:
	# Tall flat-face military truck cab
	var cab_z := l * 0.34
	var cab_l := l * 0.28
	_box(root, Vector3(0, y + 1.05, cab_z), Vector3(w * 0.94, 1.65, cab_l), paint, true)
	_box(root, Vector3(0, y + 1.38, cab_z + cab_l * 0.48), Vector3(w * 0.84, 0.52, 0.14), glass, false)
	_box(root, Vector3(0, y + 0.72, cab_z + cab_l * 0.49), Vector3(w * 0.58, 0.42, 0.10), dark, false)
	_box(root, Vector3(0, y + 1.94, cab_z), Vector3(w * 0.78, 0.18, cab_l * 0.72), steel, false)


static func _build_army_truck(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material, cover: Material, tall_box: bool) -> void:
	_build_cab_forward(root, w, l, y, paint, dark, glass, steel)
	var bed_z := -l * 0.16
	var bed_l := l * 0.64
	_box(root, Vector3(0, y + 0.52, bed_z), Vector3(w * 0.98, 0.68, bed_l), paint, true)
	var top_h := 1.55 if tall_box else 1.25
	_box(root, Vector3(0, y + 0.86 + top_h * 0.5, bed_z), Vector3(w * 0.96, top_h, bed_l * 0.98), cover, true)
	# Ribbed straps
	for i in range(4):
		var rz := bed_z - bed_l * 0.36 + float(i) * (bed_l * 0.24)
		_box(root, Vector3(0, y + 0.86 + top_h * 0.52, rz), Vector3(w * 0.99, top_h * 1.02, 0.14), dark, false)


static func _build_heavy_flatbed(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material, cargo: Material) -> void:
	_build_cab_forward(root, w, l, y, paint, dark, glass, steel)
	var bed_z := -l * 0.16
	var bed_l := l * 0.64
	_box(root, Vector3(0, y + 0.32, bed_z), Vector3(w * 1.02, 0.32, bed_l), steel, true)
	# Strapped military supply crates on flatbed
	_box(root, Vector3(0, y + 0.92, bed_z + bed_l * 0.22), Vector3(w * 0.82, 0.95, bed_l * 0.36), cargo, true)
	_box(root, Vector3(0, y + 0.80, bed_z - bed_l * 0.24), Vector3(w * 0.78, 0.72, bed_l * 0.32), dark, true)


# ----------------------------------------------------------------------------
# Military Tankers
# ----------------------------------------------------------------------------

static func _build_tanker(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material, tank_mat: Material, band_mat: Material) -> void:
	_build_cab_forward(root, w, l, y, paint, dark, glass, steel)
	var tz := -l * 0.16
	var tl := l * 0.60
	var tr := w * 0.44
	# Main cylindrical tank body
	_cyl(root, Vector3(0, y + 0.38 + tr, tz), tr, tr, tl, tank_mat, Vector3(PI * 0.5, 0, 0), true)
	# Center color stripe band (fuel=red, water=blue, supply=amber)
	_cyl(root, Vector3(0, y + 0.38 + tr, tz), tr * 1.015, tr * 1.015, tl * 0.22, band_mat, Vector3(PI * 0.5, 0, 0), false)
	# Steel cradles & top catwalk
	for cz: float in [tz - tl * 0.32, tz, tz + tl * 0.32]:
		_box(root, Vector3(0, y + 0.38, cz), Vector3(w * 0.90, 0.42, 0.34), dark, false)
	_box(root, Vector3(0, y + 0.42 + tr * 2.0, tz), Vector3(w * 0.34, 0.12, tl * 0.82), steel, false)


# ----------------------------------------------------------------------------
# Armored Vehicles
# ----------------------------------------------------------------------------

static func _build_armored_truck(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material, hl: Material) -> void:
	# Sloped MRAP ballistic armored cab + troop box
	_box(root, Vector3(0, y + 0.72, l * 0.30), Vector3(w * 0.90, 0.88, l * 0.32), paint, true)
	_box(root, Vector3(0, y + 1.08, -l * 0.08), Vector3(w * 0.98, 1.56, l * 0.72), paint, true)
	_box(root, Vector3(0, y + 1.38, l * 0.26), Vector3(w * 0.80, 0.34, 0.16), glass, false)
	# Armored sloped nose plate / ram plow
	_box(root, Vector3(0, y + 0.42, l * 0.50), Vector3(w * 0.98, 0.56, 0.38), steel, false, Vector3(0.42, 0, 0))
	# Roof hatch + spotlights
	_box(root, Vector3(0, y + 1.98, 0.25), Vector3(0.95, 0.28, 0.95), dark, false)
	_box(root, Vector3(0, y + 1.92, l * 0.22), Vector3(w * 0.56, 0.12, 0.10), hl, false)


static func _build_recovery(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material, crane: Material, warn: Material) -> void:
	_build_cab_forward(root, w, l, y, paint, dark, glass, steel)
	var bed_z := -l * 0.16
	var bed_l := l * 0.62
	_box(root, Vector3(0, y + 0.52, bed_z), Vector3(w * 0.98, 0.62, bed_l), paint, true)
	# Heavy recovery crane tower & angled lifting boom
	_box(root, Vector3(0, y + 1.25, bed_z + 0.6), Vector3(1.1, 1.2, 1.2), crane, false)
	_box(root, Vector3(0, y + 1.95, bed_z - 1.1), Vector3(0.62, 0.62, bed_l * 0.88), crane, true, Vector3(0.32, 0, 0))
	_box(root, Vector3(0, y + 1.55, bed_z - bed_l * 0.46), Vector3(0.18, 1.4, 0.18), dark, false)
	# Roof amber beacon bar
	_box(root, Vector3(0, y + 2.02, l * 0.34), Vector3(w * 0.56, 0.16, 0.24), warn, false)


static func _build_apc(root: Node3D, w: float, l: float, y: float, paint: Material, dark: Material, glass: Material, steel: Material) -> void:
	# Sleek 8x8 sloped armored personnel carrier
	_box(root, Vector3(0, y + 0.72, 0), Vector3(w * 1.00, 0.98, l * 0.88), paint, true)
	_box(root, Vector3(0, y + 1.26, -0.25), Vector3(w * 0.84, 0.58, l * 0.76), paint, true)
	# Sloped front armor glacis
	_box(root, Vector3(0, y + 0.84, l * 0.42), Vector3(w * 0.92, 0.68, 1.25), paint, true, Vector3(0.68, 0, 0))
	# Vision slits
	_box(root, Vector3(0, y + 1.28, l * 0.14), Vector3(w * 0.68, 0.20, 0.14), glass, false)
	# Roof command cupola & comms antennas
	_cyl(root, Vector3(0, y + 1.72, 0.2), 0.72, 0.88, 0.46, steel, Vector3.ZERO, false)
	_box(root, Vector3(0, y + 1.82, 0.95), Vector3(0.18, 0.18, 1.6), dark, false)


# ----------------------------------------------------------------------------
# Multi-Axle Off-Road Wheel Builder (4x4, 6x6, 8x8)
# ----------------------------------------------------------------------------

static func _build_axle_wheels(data: VehicleData, tire_mat: Material, rim_mat: Material, steel_mat: Material) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var axles := clampi(data.axle_count, 2, 4)
	var half_wb := data.wheelbase_len * 0.5
	var r := data.wheel_radius
	var ww := data.wheel_width

	var tire_mesh := CylinderMesh.new()
	tire_mesh.top_radius = r
	tire_mesh.bottom_radius = r
	tire_mesh.height = ww
	tire_mesh.radial_segments = 16
	tire_mesh.material = tire_mat

	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = r * 0.56
	rim_mesh.bottom_radius = r * 0.56
	rim_mesh.height = ww + 0.04
	rim_mesh.radial_segments = 10
	rim_mesh.material = rim_mat

	var hub_mesh := BoxMesh.new()
	hub_mesh.size = Vector3(ww + 0.06, r * 0.78, r * 0.22)
	hub_mesh.material = steel_mat

	for ai in range(axles):
		var frac := float(ai) / float(maxi(axles - 1, 1))
		# ai=0 is FRONT (+half_wb), ai=last is REAR (-half_wb)
		var z := lerpf(half_wb, -half_wb, frac)
		var steers := (ai == 0) or (axles == 4 and ai == 1)
		var is_front_ref := (ai < axles / 2)
		for side: float in [1.0, -1.0]:
			var pivot := Node3D.new()
			var wx := side * data.track_half_w
			pivot.position = Vector3(wx, r, z)

			var spin := Node3D.new()
			spin.name = "Spin"
			pivot.add_child(spin)

			var tm := MeshInstance3D.new()
			tm.mesh = tire_mesh
			tm.rotation.z = PI * 0.5
			tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			spin.add_child(tm)

			var rm := MeshInstance3D.new()
			rm.mesh = rim_mesh
			rm.rotation.z = PI * 0.5
			rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spin.add_child(rm)

			var hb := MeshInstance3D.new()
			hb.mesh = hub_mesh
			hb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spin.add_child(hb)

			out.append({
				"node": pivot,
				"spin": spin,
				"base_pos": Vector3(wx, r, z),
				"steers": steers,
				"is_left": side > 0.0,
				"is_front": is_front_ref,
				"z_frac": frac,
			})
	return out


static func _box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, shadow: bool, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _cyl(parent: Node3D, pos: Vector3, top_r: float, bot_r: float, h: float, mat: Material, rot: Vector3 = Vector3.ZERO, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = 12
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


static func _emissive(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m
