extends Node3D
class_name WorldBuilder
## Procedural Stage 3 & 4 Open World + Crash Test Arena + AI Traffic Loops.
## Optimized for Android 60 FPS:
##   * Shared materials and meshes across repeated props (low draw calls).
##   * visibility_range_end distance culling on buildings, trees, and lamps.
##   * Lightweight StaticBody3D boxes and simple RigidBody3D arena barrels/cones.

var traffic_cars: Array[TrafficCar] = []
var _lamp_mats: Array[StandardMaterial3D] = []


func build_world() -> void:
	_build_roads()
	_build_perimeter_hills()
	_build_buildings()
	_build_trees()
	_build_streetlights()
	_build_drift_zone()
	_build_crash_arena()
	_build_traffic_loop()


func set_night_mode(is_night: bool) -> void:
	for mat in _lamp_mats:
		mat.emission_enabled = is_night
		mat.emission_energy_multiplier = 2.6 if is_night else 0.0


func get_traffic_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for car in traffic_cars:
		if is_instance_valid(car):
			pts.append(car.global_position)
	return pts


# ----------------------------------------------------------------------------
# Roads (outer loop at ±155m + central cross streets)
# ----------------------------------------------------------------------------

func _build_roads() -> void:
	var root := Node3D.new()
	root.name = "Roads"
	add_child(root)

	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.14, 0.15, 0.17)
	asphalt.roughness = 0.92

	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.95, 0.85, 0.35)
	stripe.roughness = 0.85

	# Outer square highway loop (width 16m, sides centered at ±155m)
	_add_road_strip(root, Vector3(0.0, 0.02, -155.0), Vector3(326.0, 0.04, 16.0), asphalt, stripe, false)
	_add_road_strip(root, Vector3(0.0, 0.02, 155.0), Vector3(326.0, 0.04, 16.0), asphalt, stripe, false)
	_add_road_strip(root, Vector3(-155.0, 0.02, 0.0), Vector3(16.0, 0.04, 294.0), asphalt, stripe, true)
	_add_road_strip(root, Vector3(155.0, 0.02, 0.0), Vector3(16.0, 0.04, 294.0), asphalt, stripe, true)

	# East-west cross avenue & south runway continuation
	_add_road_strip(root, Vector3(0.0, 0.02, 0.0), Vector3(294.0, 0.04, 14.0), asphalt, stripe, false)
	_add_road_strip(root, Vector3(0.0, 0.02, 82.0), Vector3(14.0, 0.04, 132.0), asphalt, stripe, true)


func _add_road_strip(
	parent: Node3D,
	pos: Vector3,
	size: Vector3,
	mat: StandardMaterial3D,
	stripe_mat: StandardMaterial3D,
	along_z: bool
) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

	var line := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.28, 0.02, size.z - 4.0) if along_z else Vector3(size.x - 4.0, 0.02, 0.28)
	lm.material = stripe_mat
	line.mesh = lm
	line.position = pos + Vector3(0.0, 0.025, 0.0)
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(line)


# ----------------------------------------------------------------------------
# Outer perimeter hills / boundary walls
# ----------------------------------------------------------------------------

func _build_perimeter_hills() -> void:
	var root := Node3D.new()
	root.name = "PerimeterHills"
	add_child(root)

	var hill_mat := StandardMaterial3D.new()
	hill_mat.albedo_color = Color(0.24, 0.36, 0.22)
	hill_mat.roughness = 0.96

	var walls := [
		[Vector3(0, 7, -230), Vector3(480, 14, 24)],
		[Vector3(0, 7, 230), Vector3(480, 14, 24)],
		[Vector3(-230, 7, 0), Vector3(24, 14, 460)],
		[Vector3(230, 7, 0), Vector3(24, 14, 460)],
	]
	for w in walls:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = w[0]
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = w[1]
		col.shape = box
		body.add_child(col)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = w[1]
		bm.material = hill_mat
		mi.mesh = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		root.add_child(body)


# ----------------------------------------------------------------------------
# City blocks (low-poly buildings with LOD visibility range)
# ----------------------------------------------------------------------------

func _build_buildings() -> void:
	var root := Node3D.new()
	root.name = "Buildings"
	add_child(root)

	var palette := [
		Color(0.76, 0.72, 0.66),
		Color(0.58, 0.65, 0.74),
		Color(0.72, 0.56, 0.48),
		Color(0.46, 0.54, 0.62),
		Color(0.82, 0.78, 0.70),
	]
	var mats: Array[StandardMaterial3D] = []
	for col in palette:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.85
		mats.append(m)

	var placements := [
		# NW block (keeps clear of Tabletop ramp at x=-30, z=-78.5)
		[Vector3(-92, 0, -96), Vector3(22, 18, 22), 0],
		[Vector3(-124, 0, -92), Vector3(18, 28, 20), 1],
		[Vector3(-92, 0, -56), Vector3(20, 14, 18), 2],
		[Vector3(-124, 0, -52), Vector3(18, 22, 18), 3],
		# NE outer behind Drift Zone
		[Vector3(122, 0, -124), Vector3(20, 26, 18), 1],
		[Vector3(58, 0, -124), Vector3(18, 16, 18), 4],
		# SE city district
		[Vector3(62, 0, 56), Vector3(24, 24, 20), 3],
		[Vector3(102, 0, 56), Vector3(22, 16, 22), 0],
		[Vector3(62, 0, 102), Vector3(20, 32, 22), 1],
		[Vector3(108, 0, 104), Vector3(24, 20, 20), 2],
		# SW outer behind Crash Arena
		[Vector3(-52, 0, 122), Vector3(20, 18, 16), 4],
		# Horizon towers outside highway
		[Vector3(-188, 0, -110), Vector3(24, 42, 24), 1],
		[Vector3(-188, 0, 32), Vector3(24, 34, 26), 3],
		[Vector3(188, 0, -64), Vector3(24, 38, 24), 0],
		[Vector3(188, 0, 96), Vector3(26, 30, 24), 2],
		[Vector3(48, 0, -190), Vector3(26, 36, 22), 1],
		[Vector3(-64, 0, -190), Vector3(22, 28, 22), 4],
	]

	for b in placements:
		var pos: Vector3 = b[0]
		var sz: Vector3 = b[1]
		var mat_idx: int = b[2]

		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(pos.x, sz.y * 0.5, pos.z)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		col.shape = box
		body.add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		bm.material = mats[mat_idx]
		mi.mesh = bm
		mi.visibility_range_end = 270.0
		mi.visibility_range_end_margin = 20.0
		body.add_child(mi)

		root.add_child(body)


# ----------------------------------------------------------------------------
# Stylized trees (shared meshes & materials, LOD culled)
# ----------------------------------------------------------------------------

func _build_trees() -> void:
	var root := Node3D.new()
	root.name = "Trees"
	add_child(root)

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.36, 0.24, 0.14)
	trunk_mat.roughness = 0.95
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.16, 0.44, 0.18)
	leaf_mat.roughness = 0.88

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.26
	trunk_mesh.bottom_radius = 0.34
	trunk_mesh.height = 3.2
	trunk_mesh.radial_segments = 8
	trunk_mesh.material = trunk_mat

	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 2.1
	crown_mesh.height = 3.8
	crown_mesh.radial_segments = 10
	crown_mesh.rings = 6
	crown_mesh.material = leaf_mat

	var positions := [
		Vector3(-22, 0, -24), Vector3(-22, 0, -52), Vector3(-22, 0, -110),
		Vector3(24, 0, -68), Vector3(24, 0, -108), Vector3(42, 0, -32),
		Vector3(42, 0, 26), Vector3(-24, 0, 26), Vector3(-42, 0, 26),
		Vector3(-140, 0, -128), Vector3(-140, 0, -22), Vector3(-140, 0, 24),
		Vector3(140, 0, -28), Vector3(140, 0, 28), Vector3(140, 0, 128),
		Vector3(-32, 0, 138), Vector3(32, 0, 138), Vector3(84, 0, 138),
		Vector3(-174, 0, -168), Vector3(174, 0, -168), Vector3(-174, 0, 168), Vector3(174, 0, 168),
		Vector3(-176, 0, -60), Vector3(176, 0, -120), Vector3(176, 0, 24),
		Vector3(0, 0, -176), Vector3(-110, 0, -176), Vector3(110, 0, -176),
	]

	for p in positions:
		var t := Node3D.new()
		t.position = p

		var trunk := MeshInstance3D.new()
		trunk.mesh = trunk_mesh
		trunk.position = Vector3(0, 1.6, 0)
		trunk.visibility_range_end = 210.0
		trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.add_child(trunk)

		var crown := MeshInstance3D.new()
		crown.mesh = crown_mesh
		crown.position = Vector3(0, 4.3, 0)
		crown.visibility_range_end = 210.0
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.add_child(crown)

		root.add_child(t)


# ----------------------------------------------------------------------------
# Streetlights (emissive globes glow at night via DayNightCycle)
# ----------------------------------------------------------------------------

func _build_streetlights() -> void:
	var root := Node3D.new()
	root.name = "Streetlights"
	add_child(root)

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.22, 0.24, 0.27)
	pole_mat.metallic = 0.5
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.10
	pole_mesh.bottom_radius = 0.14
	pole_mesh.height = 6.4
	pole_mesh.radial_segments = 6
	pole_mesh.material = pole_mat

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.94, 0.72)
	bulb_mat.emission = Color(1.0, 0.88, 0.55)
	bulb_mat.emission_enabled = false
	bulb_mat.emission_energy_multiplier = 0.0
	_lamp_mats.append(bulb_mat)

	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.34
	bulb_mesh.height = 0.68
	bulb_mesh.radial_segments = 8
	bulb_mesh.rings = 4
	bulb_mesh.material = bulb_mat

	for z in [-120.0, -70.0, -20.0, 30.0, 80.0, 130.0]:
		for x in [-10.0, 10.0]:
			var lamp := Node3D.new()
			lamp.position = Vector3(x, 0, z)
			var pole := MeshInstance3D.new()
			pole.mesh = pole_mesh
			pole.position = Vector3(0, 3.2, 0)
			pole.visibility_range_end = 190.0
			pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.add_child(pole)
			var bulb := MeshInstance3D.new()
			bulb.mesh = bulb_mesh
			bulb.position = Vector3(0, 6.5, 0)
			bulb.visibility_range_end = 220.0
			bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.add_child(bulb)
			root.add_child(lamp)


# ----------------------------------------------------------------------------
# Drift Zone (2x score pad at NE quadrant: 88, 0, -78)
# ----------------------------------------------------------------------------

func _build_drift_zone() -> void:
	var zone := DriftZone.new()
	zone.name = "DriftZone"
	zone.position = Vector3(88.0, 0.0, -78.0)
	zone.collision_layer = 0
	zone.collision_mask = 2 # Player vehicle layer
	zone.zone_multiplier = 2.0
	add_child(zone)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 28.0
	cyl.height = 6.0
	col.shape = cyl
	col.position = Vector3(0, 2.5, 0)
	zone.add_child(col)

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.08, 0.34, 0.38)
	pad_mat.roughness = 0.85
	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 28.0
	pm.bottom_radius = 28.0
	pm.height = 0.06
	pm.radial_segments = 32
	pm.material = pad_mat
	pad.mesh = pm
	pad.position = Vector3(0, 0.03, 0)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.add_child(pad)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.15, 0.96, 0.90)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.1, 0.9, 0.88)
	ring_mat.emission_energy_multiplier = 1.4
	var bollard_mesh := CylinderMesh.new()
	bollard_mesh.top_radius = 0.35
	bollard_mesh.bottom_radius = 0.42
	bollard_mesh.height = 1.4
	bollard_mesh.radial_segments = 8
	bollard_mesh.material = ring_mat

	for i in range(12):
		var a := float(i) / 12.0 * TAU
		var b := MeshInstance3D.new()
		b.mesh = bollard_mesh
		b.position = Vector3(cos(a) * 28.0, 0.7, sin(a) * 28.0)
		b.visibility_range_end = 220.0
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		zone.add_child(b)


# ----------------------------------------------------------------------------
# Stage 4: Crash Test Arena (SW quadrant centered at -100, 0, 76)
# ----------------------------------------------------------------------------

func _build_crash_arena() -> void:
	var arena := Node3D.new()
	arena.name = "CrashArena"
	arena.position = Vector3(-100.0, 0.0, 76.0)
	add_child(arena)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.24, 0.22, 0.22)
	floor_mat.roughness = 0.92
	var floor_mi := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(56.0, 0.06, 56.0)
	fm.material = floor_mat
	floor_mi.mesh = fm
	floor_mi.position = Vector3(0, 0.03, 0)
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(floor_mi)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.76, 0.24, 0.18)
	wall_mat.roughness = 0.78

	# Concrete perimeter walls with a wide entry opening on the +X side facing the main road.
	var walls := [
		[Vector3(0, 1.5, -28), Vector3(56, 3, 2)],
		[Vector3(0, 1.5, 28), Vector3(56, 3, 2)],
		[Vector3(-28, 1.5, 0), Vector3(2, 3, 56)],
		[Vector3(28, 1.5, -18), Vector3(2, 3, 20)],
		[Vector3(28, 1.5, 18), Vector3(2, 3, 20)],
	]
	for w in walls:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = w[0]
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = w[1]
		col.shape = box
		sb.add_child(col)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = w[1]
		bm.material = wall_mat
		mi.mesh = bm
		mi.visibility_range_end = 240.0
		sb.add_child(mi)
		arena.add_child(sb)

	# Yellow hazard crash pillars inside the arena
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.96, 0.76, 0.12)
	pillar_mat.roughness = 0.55
	for p in [Vector3(-12, 1.6, -12), Vector3(-12, 1.6, 12), Vector3(6, 1.6, 0)]:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = p
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 1.25
		cyl.height = 3.2
		col.shape = cyl
		sb.add_child(col)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.25
		cm.bottom_radius = 1.25
		cm.height = 3.2
		cm.radial_segments = 12
		cm.material = pillar_mat
		mi.mesh = cm
		mi.visibility_range_end = 220.0
		sb.add_child(mi)
		arena.add_child(sb)

	# Destructible RigidBody3D crash barrels/crates
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_color = Color(0.92, 0.48, 0.12)
	crate_mat.roughness = 0.65
	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3(1.1, 1.1, 1.1)
	crate_mesh.material = crate_mat
	var crate_shape := BoxShape3D.new()
	crate_shape.size = Vector3(1.1, 1.1, 1.1)

	for row in range(3):
		for stack in range(2):
			var rb := RigidBody3D.new()
			rb.collision_layer = 4
			rb.collision_mask = 1 | 2 | 4
			rb.mass = 24.0
			rb.position = Vector3(-2.0 + float(row) * 2.2, 0.6 + float(stack) * 1.15, -15.0)
			var col := CollisionShape3D.new()
			col.shape = crate_shape
			rb.add_child(col)
			var mi := MeshInstance3D.new()
			mi.mesh = crate_mesh
			mi.visibility_range_end = 180.0
			rb.add_child(mi)
			arena.add_child(rb)

	# Second stack of barrels
	for i in range(4):
		var rb := RigidBody3D.new()
		rb.collision_layer = 4
		rb.collision_mask = 1 | 2 | 4
		rb.mass = 20.0
		rb.position = Vector3(-16.0, 0.6, -4.0 + float(i) * 2.4)
		var col := CollisionShape3D.new()
		col.shape = crate_shape
		rb.add_child(col)
		var mi := MeshInstance3D.new()
		mi.mesh = crate_mesh
		mi.visibility_range_end = 180.0
		rb.add_child(mi)
		arena.add_child(rb)


# ----------------------------------------------------------------------------
# AI Traffic Loop (Path3D around the ±155m outer highway)
# ----------------------------------------------------------------------------

func _build_traffic_loop() -> void:
	var path := Path3D.new()
	path.name = "TrafficLoop"
	var curve := Curve3D.new()
	curve.bake_interval = 4.0
	var r := 159.0 # Outer lane center
	curve.add_point(Vector3(-r, 0.05, -r))
	curve.add_point(Vector3(r, 0.05, -r))
	curve.add_point(Vector3(r, 0.05, r))
	curve.add_point(Vector3(-r, 0.05, r))
	curve.add_point(Vector3(-r, 0.05, -r))
	path.curve = curve
	add_child(path)

	var colors := [
		Color(0.24, 0.56, 0.88),
		Color(0.88, 0.78, 0.22),
		Color(0.85, 0.86, 0.88),
		Color(0.22, 0.72, 0.44),
		Color(0.72, 0.30, 0.68),
		Color(0.92, 0.46, 0.18),
	]
	for i in range(colors.size()):
		var tc := TrafficCar.new()
		tc.name = "TrafficCar%d" % i
		path.add_child(tc)
		tc.setup(colors[i], 11.5 + float(i % 3) * 2.2, float(i) / float(colors.size()))
		traffic_cars.append(tc)
