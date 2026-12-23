extends Node3D
class_name DesertWorld
## EXTREME DESERT ADVENTURE — Continuous 1600m x 1600m Open World Map.
##
## 7 interconnected zones in one continuous HeightMapShape3D + chunked ArrayMesh:
##   1. Endless Sand Dunes (NW)
##   2. Rocky Mountain Region + Giant Stone Arch (N)
##   3. Giant Canyon Walls + Arched Canyon Bridge (W/SW)
##   4. Moon Crater Valley (NE)
##   5. Extreme Off-Road Racing Zone + Rally Circuit (S)
##   6. Underground Cave Network + Glowing Crystals (SE)
##   7. Abandoned Research Station + Radar Dish (E)
##
## Also manages dynamic sandstorms, tire-track MultiMesh pool, rally checkpoints,
## and per-surface terrain friction/drag queries for SimCar.

signal zone_changed(zone_name: String)
signal storm_state_changed(active: bool, intensity: float)
signal race_started
signal race_checkpoint_hit(current: int, total: int)
signal race_finished(lap_time_sec: float, is_best: bool)

const TERRAIN_SHADER := preload("res://shaders/desert_terrain.gdshader")

const GRID_N := 193             # 193x193 samples -> 192 quads/axis
const STEP_M := 8.0             # 192 * 8 = 1536 m x 1536 m (-768 .. +768)
const HALF_EXTENT := 768.0
const CHUNK_DIVS := 4           # 4x4 = 16 frustum-culled visual chunks (48x48 quads each)
const MAX_TRACKS := 420

# Road loop waypoints connecting all 7 zones continuously.
const MAIN_ROAD := [
	Vector2(0.0, 140.0),      # Central Hub / Racing Start
	Vector2(-210.0, 230.0),   # South Canyon Approach
	Vector2(-400.0, 140.0),   # Canyon Gorge & Bridge
	Vector2(-455.0, -110.0),  # West Dune Rim
	Vector2(-350.0, -330.0),  # Endless Sand Dunes Trail
	Vector2(-150.0, -445.0),  # Mountain West Pass
	Vector2(0.0, -415.0),     # Under Giant Rock Arch
	Vector2(185.0, -430.0),   # Mountain East Pass
	Vector2(380.0, -315.0),   # Moon Crater Valley
	Vector2(445.0, -75.0),    # Lunar-Desert Border
	Vector2(260.0, 40.0),     # Abandoned Research Base
	Vector2(440.0, 185.0),    # Cave North Portal
	Vector2(385.0, 335.0),    # Underground Crystal Cavern
	Vector2(245.0, 380.0),    # Cave West Exit
	Vector2(70.0, 330.0),     # Off-Road South Straight
	Vector2(0.0, 140.0),      # Back to Hub
]

const CROSS_ROAD_A := [Vector2(0.0, 140.0), Vector2(0.0, -130.0), Vector2(0.0, -415.0)]
const CROSS_ROAD_B := [Vector2(0.0, -40.0), Vector2(260.0, 40.0)]
const RALLY_LOOP := [
	Vector2(0.0, 140.0),
	Vector2(-165.0, 225.0),
	Vector2(-145.0, 370.0),
	Vector2(40.0, 360.0),
	Vector2(0.0, 140.0),
]

const CRATERS := [
	{"pos": Vector2(360.0, -290.0), "r": 62.0, "d": 11.0},
	{"pos": Vector2(465.0, -370.0), "r": 48.0, "d": 9.0},
	{"pos": Vector2(285.0, -405.0), "r": 44.0, "d": 8.0},
	{"pos": Vector2(475.0, -225.0), "r": 54.0, "d": 9.5},
	{"pos": Vector2(370.0, -445.0), "r": 38.0, "d": 7.0},
	{"pos": Vector2(545.0, -310.0), "r": 46.0, "d": 8.5},
	{"pos": Vector2(290.0, -220.0), "r": 34.0, "d": 6.5},
]

const RALLY_CHECKPOINTS := [
	Vector3(0.0, 0.0, 140.0),
	Vector3(-165.0, 0.0, 225.0),
	Vector3(-145.0, 0.0, 370.0),
	Vector3(40.0, 0.0, 360.0),
]

var storm_intensity := 0.0
var wind_vector := Vector3.ZERO
var current_zone := "Off-Road Hub"

var _storm_active := false
var _storm_timer := 38.0 # First sandstorm arrives after 38s

var _heights := PackedFloat32Array()
var _terrain_mat: ShaderMaterial
var _cave_lights: Array[OmniLight3D] = []
var _base_lights: Array[OmniLight3D] = []
var _sand_particles: GPUParticles3D
var _moon_mesh: MeshInstance3D

# Tire track ring buffer
var _track_mm: MultiMesh
var _track_mmi: MultiMeshInstance3D
var _track_idx := 0
var _last_track_pos := [Vector3.ZERO, Vector3.ZERO]

# Off-road rally race state
var _race_active := false
var _race_next_cp := 0
var _race_time := 0.0
var _best_lap_sec := 0.0
var _cp_markers: Array[MeshInstance3D] = []


func build_world() -> void:
	_build_heightmap_and_terrain()
	_build_boundary_cliffs()
	_build_rocky_arch_and_spires()
	_build_canyon_walls_and_bridge()
	_build_moon_boulders_and_sky_moon()
	_build_abandoned_base()
	_build_underground_cave()
	_build_offroad_racing_zone()
	_build_tire_tracks()
	_build_sandstorm_particles()


func set_night_mode(is_night: bool) -> void:
	for l in _base_lights:
		if is_instance_valid(l):
			l.light_energy = 2.6 if is_night else 0.7
	if _moon_mesh != null:
		var mat := _moon_mesh.get_active_material(0)
		if mat is StandardMaterial3D:
			(mat as StandardMaterial3D).emission_energy_multiplier = 1.6 if is_night else 0.55


func update_environment(delta: float, player: Node3D) -> void:
	if player == null:
		return
	var ppos := player.global_position

	# 1. Dynamic sandstorm cycle
	_storm_timer -= delta
	if _storm_timer <= 0.0:
		_storm_active = not _storm_active
		_storm_timer = 24.0 if _storm_active else 46.0
		storm_state_changed.emit(_storm_active, 1.0 if _storm_active else 0.0)

	var target_storm := 1.0 if _storm_active else 0.0
	storm_intensity = lerpf(storm_intensity, target_storm, 1.0 - exp(-0.45 * delta))
	wind_vector = Vector3(1.0, 0.0, 0.38).normalized() * (storm_intensity * 18.0)

	if _sand_particles != null:
		_sand_particles.global_position = ppos + Vector3(-16.0, 3.5, -6.0)
		_sand_particles.emitting = storm_intensity > 0.15

	# 2. Zone detection
	var new_zone := _detect_zone(Vector2(ppos.x, ppos.z))
	if new_zone != current_zone:
		current_zone = new_zone
		zone_changed.emit(current_zone)

	# 3. Rally checkpoint progression
	if _race_active:
		_race_time += delta
	_check_rally_checkpoints(ppos)


func stamp_tire_track(wheel_idx: int, contact_pos: Vector3, normal: Vector3, forward_dir: Vector3, surface: String) -> void:
	if _track_mm == null or surface == "rock":
		return
	var prev: Vector3 = _last_track_pos[wheel_idx]
	if prev != Vector3.ZERO and prev.distance_squared_to(contact_pos) < 0.72:
		return
	_last_track_pos[wheel_idx] = contact_pos

	var up := normal.normalized()
	var fwd := (forward_dir - up * forward_dir.dot(up)).normalized()
	if fwd.length_squared() < 0.01:
		return
	var right := fwd.cross(up).normalized()
	var basis := Basis(right, up, -fwd)
	var xform := Transform3D(basis, contact_pos + up * 0.025)
	_track_mm.set_instance_transform(_track_idx, xform)
	var tint := Color(0.14, 0.15, 0.17, 0.48) if surface == "moon" else Color(0.32, 0.20, 0.10, 0.52)
	_track_mm.set_instance_color(_track_idx, tint)
	_track_idx = (_track_idx + 1) % MAX_TRACKS


func get_surface_info(world_pos: Vector3) -> Dictionary:
	var p := Vector2(world_pos.x, world_pos.z)
	if p.distance_to(Vector2(385.0, 325.0)) < 95.0:
		return {"surface": "cave", "grip": 0.90, "drag": 0.05, "low_grav": false}
	var road_w := _road_weight(p.x, p.y)
	if road_w > 0.45:
		return {"surface": "road", "grip": 1.0, "drag": 0.0, "low_grav": false}
	var moon_w := _moon_weight(p.x, p.y)
	if moon_w > 0.45:
		return {"surface": "moon", "grip": 0.72, "drag": 0.55, "low_grav": true}
	var slope := _approx_slope(p.x, p.y)
	if slope > 0.34:
		return {"surface": "rock", "grip": 0.92, "drag": 0.10, "low_grav": false}
	return {"surface": "sand", "grip": 0.78, "drag": 1.35, "low_grav": false}


func get_terrain_height(x: float, z: float) -> float:
	if _heights.is_empty():
		return _compute_height(x, z)
	var fx := clampf((x + HALF_EXTENT) / STEP_M, 0.0, float(GRID_N - 1))
	var fz := clampf((z + HALF_EXTENT) / STEP_M, 0.0, float(GRID_N - 1))
	var ix := mini(int(fx), GRID_N - 2)
	var iz := mini(int(fz), GRID_N - 2)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var h00 := _heights[iz * GRID_N + ix]
	var h10 := _heights[iz * GRID_N + ix + 1]
	var h01 := _heights[(iz + 1) * GRID_N + ix]
	var h11 := _heights[(iz + 1) * GRID_N + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func get_spawn_transform() -> Transform3D:
	var h := get_terrain_height(0.0, 96.0)
	return Transform3D(Basis.IDENTITY, Vector3(0.0, h + 0.35, 96.0))


# ----------------------------------------------------------------------------
# Heightfield Math & Biome Blending
# ----------------------------------------------------------------------------

func _compute_height(x: float, z: float) -> float:
	var p := Vector2(x, z)

	# Base desert rolling undulation
	var h := sin(x * 0.011) * cos(z * 0.013) * 3.2 + sin(x * 0.029 + z * 0.021) * 1.4

	# Zone 1: Endless Sand Dunes (NW: center -380, -340)
	var dune_w := _zone_falloff(p, Vector2(-380.0, -340.0), 160.0, 410.0)
	if dune_w > 0.001:
		var phase := x * 0.052 + z * 0.028 + sin(z * 0.018) * 1.8
		var ridge := pow(absf(sin(phase)), 1.35) * 17.5
		var cross_dune := sin(z * 0.044 - x * 0.015) * 4.5
		h += dune_w * (ridge + cross_dune - 4.0)

	# Zone 2: Rocky Mountain Region (N: center 0, -490)
	var mtn_w := _zone_falloff(p, Vector2(0.0, -510.0), 90.0, 290.0)
	if mtn_w > 0.001:
		var peak := (
			absf(sin(x * 0.026) * cos(z * 0.024)) * 52.0
			+ absf(sin(x * 0.065 + z * 0.04)) * 18.0
		)
		h += mtn_w * peak

	# Zone 3: Giant Canyon Gorge (W/SW: carved corridor around x=-400, z=40..280)
	var canyon_dist := absf(x + 400.0 + sin(z * 0.018) * 28.0)
	var canyon_z_w := smoothstep(320.0, 210.0, absf(z - 150.0))
	if canyon_z_w > 0.001:
		var floor_cut := smoothstep(42.0, 14.0, canyon_dist) * -14.0
		var rim_wall := smoothstep(115.0, 58.0, canyon_dist) * smoothstep(24.0, 52.0, canyon_dist) * 34.0
		h += canyon_z_w * (floor_cut + rim_wall)

	# Zone 4: Moon Crater Valley (NE: center 400, -330)
	var moon_w := _moon_weight(x, z)
	if moon_w > 0.001:
		var moon_base := sin(x * 0.022) * sin(z * 0.022) * 2.5 - 2.0
		for c in CRATERS:
			var cp: Vector2 = c["pos"]
			var r: float = c["r"]
			var depth: float = c["d"]
			var d := p.distance_to(cp) / r
			if d < 1.35:
				if d < 0.85:
					moon_base -= depth * (1.0 - (d / 0.85) * (d / 0.85))
				var rim := exp(-pow((d - 0.96) / 0.14, 2.0)) * (depth * 0.45)
				moon_base += rim
		h = lerpf(h, moon_base, moon_w)

	# Zone 6: Underground Cave Valley Cut (SE: corridor from (245, 380) -> (385, 335) -> (440, 185))
	var cave_d := minf(
		_seg_dist(p, Vector2(245.0, 380.0), Vector2(385.0, 335.0)),
		_seg_dist(p, Vector2(385.0, 335.0), Vector2(440.0, 185.0))
	)
	if cave_d < 70.0:
		var floor_w := smoothstep(46.0, 16.0, cave_d)
		h = lerpf(h, -9.0, floor_w)

	# Zone 7: Abandoned Research Station Plateau (E: 260, 40)
	var base_d := p.distance_to(Vector2(260.0, 40.0))
	if base_d < 95.0:
		var plat_w := smoothstep(95.0, 48.0, base_d)
		h = lerpf(h, 6.0, plat_w)

	# Zone 5: Off-Road Racing Hub & Jumps (S: 0, 140 .. 40, 360)
	var hub_d := p.distance_to(Vector2(0.0, 140.0))
	if hub_d < 75.0:
		h = lerpf(h, 1.5, smoothstep(75.0, 32.0, hub_d))

	# Carve smooth drivable grades along all natural roads!
	var road_w := _road_weight(x, z)
	if road_w > 0.001:
		var target_road_h := _road_elevation(x, z)
		h = lerpf(h, target_road_h, road_w * 0.92)

	# Raised world border ridge
	var edge := maxf(absf(x), absf(z))
	if edge > 690.0:
		h += smoothstep(690.0, 765.0, edge) * 32.0

	return h


func _road_elevation(x: float, z: float) -> float:
	var p := Vector2(x, z)
	# Smooth gradual height profile across regions so roads never have sudden steps.
	var base_h := 1.5
	# Gentle climb toward mountain pass
	base_h += _zone_falloff(p, Vector2(0.0, -415.0), 40.0, 220.0) * 11.0
	# Gentle dip through canyon bridge approach (bridge deck crosses at y=10)
	base_h += _zone_falloff(p, Vector2(-400.0, 140.0), 30.0, 160.0) * 4.5
	# Gentle climb to Abandoned Research Station
	base_h += _zone_falloff(p, Vector2(260.0, 40.0), 45.0, 140.0) * 4.5
	# Dip into Underground Cave floor (-9.0)
	var cave_d := minf(
		_seg_dist(p, Vector2(245.0, 380.0), Vector2(385.0, 335.0)),
		_seg_dist(p, Vector2(385.0, 335.0), Vector2(440.0, 185.0))
	)
	base_h = lerpf(base_h, -9.0, smoothstep(75.0, 25.0, cave_d))
	return base_h


func _zone_falloff(p: Vector2, center: Vector2, inner_r: float, outer_r: float) -> float:
	return smoothstep(outer_r, inner_r, p.distance_to(center))


func _moon_weight(x: float, z: float) -> float:
	return _zone_falloff(Vector2(x, z), Vector2(400.0, -330.0), 170.0, 330.0)


func _road_weight(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d := _polyline_dist(p, MAIN_ROAD)
	d = minf(d, _polyline_dist(p, CROSS_ROAD_A))
	d = minf(d, _polyline_dist(p, CROSS_ROAD_B))
	d = minf(d, _polyline_dist(p, RALLY_LOOP))
	return smoothstep(19.0, 8.5, d)


func _approx_slope(x: float, z: float) -> float:
	var d := 6.0
	var dx := absf(get_terrain_height(x + d, z) - get_terrain_height(x - d, z)) / (2.0 * d)
	var dz := absf(get_terrain_height(x, z + d) - get_terrain_height(x, z - d)) / (2.0 * d)
	return clampf(sqrt(dx * dx + dz * dz), 0.0, 1.0)


func _polyline_dist(p: Vector2, pts: Array) -> float:
	var best := 1e9
	for i in range(pts.size() - 1):
		best = minf(best, _seg_dist(p, pts[i], pts[i + 1]))
	return best


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


# ----------------------------------------------------------------------------
# HeightMapShape3D + 4x4 Chunked ArrayMesh Builder
# ----------------------------------------------------------------------------

func _build_heightmap_and_terrain() -> void:
	_heights.resize(GRID_N * GRID_N)
	var rock_w := PackedFloat32Array()
	var moon_w := PackedFloat32Array()
	var road_w := PackedFloat32Array()
	rock_w.resize(GRID_N * GRID_N)
	moon_w.resize(GRID_N * GRID_N)
	road_w.resize(GRID_N * GRID_N)

	for iz in range(GRID_N):
		var wz := (float(iz) - float(GRID_N - 1) * 0.5) * STEP_M
		for ix in range(GRID_N):
			var wx := (float(ix) - float(GRID_N - 1) * 0.5) * STEP_M
			var idx := iz * GRID_N + ix
			_heights[idx] = _compute_height(wx, wz)
			moon_w[idx] = _moon_weight(wx, wz)
			road_w[idx] = _road_weight(wx, wz)
			rock_w[idx] = _zone_falloff(Vector2(wx, wz), Vector2(0.0, -510.0), 120.0, 320.0)

	# Physics HeightMapShape3D (uniform scale STEP_M so Jolt & GodotPhysics match 1:1)
	var body := StaticBody3D.new()
	body.name = "DesertTerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var hm := HeightMapShape3D.new()
	hm.map_width = GRID_N
	hm.map_depth = GRID_N
	var scaled_data := PackedFloat32Array()
	scaled_data.resize(GRID_N * GRID_N)
	for i in range(GRID_N * GRID_N):
		scaled_data[i] = _heights[i] / STEP_M
	hm.map_data = scaled_data

	var col := CollisionShape3D.new()
	col.shape = hm
	col.scale = Vector3(STEP_M, STEP_M, STEP_M)
	body.add_child(col)

	# Analytical vertex normals (seamless across chunks)
	var normals := PackedVector3Array()
	normals.resize(GRID_N * GRID_N)
	for iz in range(GRID_N):
		var z0 := maxi(iz - 1, 0)
		var z1 := mini(iz + 1, GRID_N - 1)
		for ix in range(GRID_N):
			var x0 := maxi(ix - 1, 0)
			var x1 := mini(ix + 1, GRID_N - 1)
			var hx := _heights[iz * GRID_N + x0] - _heights[iz * GRID_N + x1]
			var hz := _heights[z0 * GRID_N + ix] - _heights[z1 * GRID_N + ix]
			normals[iz * GRID_N + ix] = Vector3(hx, float(x1 - x0) * STEP_M, hz).normalized()

	# Visual shader material
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = TERRAIN_SHADER

	var terrain_visuals := Node3D.new()
	terrain_visuals.name = "TerrainChunks"
	add_child(terrain_visuals)

	var chunk_quads := (GRID_N - 1) / CHUNK_DIVS
	var chunk_verts := chunk_quads + 1

	for cz in range(CHUNK_DIVS):
		for cx in range(CHUNK_DIVS):
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var cols := PackedColorArray()
			var uvs := PackedVector2Array()
			var indices := PackedInt32Array()

			var z_start := cz * chunk_quads
			var x_start := cx * chunk_quads

			for lz in range(chunk_verts):
				var iz := z_start + lz
				var wz := (float(iz) - float(GRID_N - 1) * 0.5) * STEP_M
				for lx in range(chunk_verts):
					var ix := x_start + lx
					var wx := (float(ix) - float(GRID_N - 1) * 0.5) * STEP_M
					var idx := iz * GRID_N + ix
					verts.append(Vector3(wx, _heights[idx], wz))
					norms.append(normals[idx])
					cols.append(Color(rock_w[idx], moon_w[idx], road_w[idx], 1.0))
					uvs.append(Vector2(float(ix) / float(GRID_N - 1), float(iz) / float(GRID_N - 1)))

			for lz in range(chunk_quads):
				for lx in range(chunk_quads):
					var a := lz * chunk_verts + lx
					var b := a + 1
					var c := (lz + 1) * chunk_verts + lx
					var d := c + 1
					# Clockwise winding (+Y front face)
					indices.append(a); indices.append(b); indices.append(c)
					indices.append(b); indices.append(d); indices.append(c)

			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_COLOR] = cols
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_INDEX] = indices

			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = _terrain_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			terrain_visuals.add_child(mi)


# ----------------------------------------------------------------------------
# Landmark Geometry for All 7 Zones
# ----------------------------------------------------------------------------

func _build_boundary_cliffs() -> void:
	# Invisible solid boundary walls at ±755m so players can't drive off the world edge.
	var walls := [
		[Vector3(0, 35, -758), Vector3(1530, 80, 12)],
		[Vector3(0, 35, 758), Vector3(1530, 80, 12)],
		[Vector3(-758, 35, 0), Vector3(12, 80, 1530)],
		[Vector3(758, 35, 0), Vector3(12, 80, 1530)],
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
		add_child(sb)


func _build_rocky_arch_and_spires() -> void:
	var root := Node3D.new()
	root.name = "RockyMountainLandmarks"
	add_child(root)

	var rock_red := _make_mat(Color(0.56, 0.27, 0.16), 0.92)
	var rock_grey := _make_mat(Color(0.28, 0.27, 0.29), 0.92)

	# Giant Natural Stone Arch over the road at (0, -415)
	var arch_pos := Vector3(0.0, get_terrain_height(0.0, -415.0), -415.0)
	var arch := Node3D.new()
	arch.position = arch_pos
	root.add_child(arch)

	for side: float in [-1.0, 1.0]:
		_add_static_box(arch, Vector3(side * 15.0, 9.0, 0.0), Vector3(7.0, 20.0, 9.0), rock_red, 260.0)
	_add_static_box(arch, Vector3(0.0, 19.5, 0.0), Vector3(34.0, 5.5, 8.5), rock_red, 280.0)
	_add_static_box(arch, Vector3(-9.0, 16.0, 0.0), Vector3(9.0, 5.0, 7.5), rock_red, 260.0, Vector3(0, 0, -0.38))
	_add_static_box(arch, Vector3(9.0, 16.0, 0.0), Vector3(9.0, 5.0, 7.5), rock_red, 260.0, Vector3(0, 0, 0.38))

	# Jagged rock spires around Rocky Mountain Zone
	var spires := [
		Vector2(-78, -485), Vector2(85, -490), Vector2(-135, -535),
		Vector2(145, -525), Vector2(18, -565), Vector2(-42, -550),
		Vector2(-215, -430), Vector2(215, -435), Vector2(-60, -290), Vector2(75, -280),
	]
	for i in range(spires.size()):
		var sp: Vector2 = spires[i]
		var h := get_terrain_height(sp.x, sp.y)
		var tall := 26.0 + float(i % 4) * 11.0
		var col_mat := rock_grey if i % 2 == 0 else rock_red
		_add_static_cone(root, Vector3(sp.x, h + tall * 0.42, sp.y), 6.5 + float(i % 3) * 2.5, tall, col_mat, 380.0)


func _build_canyon_walls_and_bridge() -> void:
	var root := Node3D.new()
	root.name = "CanyonLandmarks"
	add_child(root)

	var canyon_mat := _make_mat(Color(0.64, 0.29, 0.16), 0.90)
	var bridge_mat := _make_mat(Color(0.45, 0.42, 0.38), 0.85)

	# Towering vertical canyon rock slabs framing the narrow passage at x=-400, z=40..250
	for i in range(10):
		var z := 40.0 + float(i) * 24.0
		var center_x := -400.0 - sin(z * 0.018) * 28.0
		for side: float in [-1.0, 1.0]:
			var wx := center_x + side * 26.0
			var h := get_terrain_height(wx, z)
			var wall_h := 36.0 + float((i + int(side > 0)) % 3) * 9.0
			_add_static_box(
				root,
				Vector3(wx, h + wall_h * 0.45, z),
				Vector3(14.0, wall_h, 22.0),
				canyon_mat,
				340.0,
				Vector3(0.0, side * 0.08, 0.0)
			)

	# Canyon Overpass Bridge spanning across the gorge at (-395, 145)
	var deck_y := get_terrain_height(-360.0, 145.0) + 4.5
	_add_static_box(root, Vector3(-400.0, deck_y, 145.0), Vector3(76.0, 1.4, 13.0), bridge_mat, 360.0)
	# Approach ramps on both ends of bridge
	_add_static_box(root, Vector3(-452.0, deck_y - 2.2, 145.0), Vector3(32.0, 1.4, 13.0), bridge_mat, 320.0, Vector3(0, 0, 0.15))
	_add_static_box(root, Vector3(-348.0, deck_y - 2.2, 145.0), Vector3(32.0, 1.4, 13.0), bridge_mat, 320.0, Vector3(0, 0, -0.15))
	# Guardrails
	_add_static_box(root, Vector3(-400.0, deck_y + 1.2, 138.8), Vector3(76.0, 1.2, 0.6), bridge_mat, 260.0)
	_add_static_box(root, Vector3(-400.0, deck_y + 1.2, 151.2), Vector3(76.0, 1.2, 0.6), bridge_mat, 260.0)


func _build_moon_boulders_and_sky_moon() -> void:
	var root := Node3D.new()
	root.name = "MoonCraterLandmarks"
	add_child(root)

	var rock_mat := _make_mat(Color(0.40, 0.42, 0.46), 0.94)
	var boulder_mesh := SphereMesh.new()
	boulder_mesh.radius = 2.6
	boulder_mesh.height = 4.0
	boulder_mesh.radial_segments = 8
	boulder_mesh.rings = 5
	boulder_mesh.material = rock_mat

	var rng := RandomNumberGenerator.new()
	rng.seed = 4401
	for i in range(28):
		var bx := rng.randf_range(235.0, 565.0)
		var bz := rng.randf_range(-495.0, -175.0)
		if _road_weight(bx, bz) > 0.25:
			continue
		var by := get_terrain_height(bx, bz)
		var sc := rng.randf_range(0.65, 2.2)
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = Vector3(bx, by + sc * 1.1, bz)
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 2.2 * sc
		col.shape = sph
		sb.add_child(col)
		var mi := MeshInstance3D.new()
		mi.mesh = boulder_mesh
		mi.scale = Vector3(sc, sc * 0.78, sc * 1.1)
		mi.visibility_range_end = 260.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sb.add_child(mi)
		root.add_child(sb)

	# Giant scenic Moon hanging over the NE horizon (just like the concept art!)
	var moon_mat := StandardMaterial3D.new()
	moon_mat.albedo_color = Color(0.78, 0.80, 0.85)
	moon_mat.roughness = 0.95
	moon_mat.emission_enabled = true
	moon_mat.emission = Color(0.72, 0.76, 0.86)
	moon_mat.emission_energy_multiplier = 0.55
	var moon_s := SphereMesh.new()
	moon_s.radius = 95.0
	moon_s.height = 190.0
	moon_s.radial_segments = 20
	moon_s.rings = 12
	moon_s.material = moon_mat

	_moon_mesh = MeshInstance3D.new()
	_moon_mesh.name = "SkyMoon"
	_moon_mesh.mesh = moon_s
	_moon_mesh.position = Vector3(680.0, 260.0, -680.0)
	_moon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_moon_mesh)


func _build_abandoned_base() -> void:
	var base := Node3D.new()
	base.name = "AbandonedResearchStation"
	var y := get_terrain_height(260.0, 40.0)
	base.position = Vector3(260.0, y, 40.0)
	add_child(base)

	var concrete := _make_mat(Color(0.46, 0.44, 0.40), 0.9)
	var rust := _make_mat(Color(0.48, 0.27, 0.16), 0.75, 0.35)
	var dish_mat := _make_mat(Color(0.76, 0.74, 0.70), 0.55, 0.3)

	# Concrete compound slab
	_add_static_box(base, Vector3(0.0, 0.1, 0.0), Vector3(58.0, 0.4, 58.0), concrete, 280.0)
	# Main research bunker building
	_add_static_box(base, Vector3(-12.0, 4.2, -10.0), Vector3(16.0, 8.0, 12.0), concrete, 280.0)
	# Industrial shed + cargo containers
	_add_static_box(base, Vector3(15.0, 2.6, 12.0), Vector3(10.0, 5.0, 14.0), rust, 260.0)
	_add_static_box(base, Vector3(-16.0, 1.8, 14.0), Vector3(6.5, 3.2, 3.0), rust, 240.0)
	# Fuel silos
	_add_static_cone(base, Vector3(16.0, 4.5, -14.0), 3.0, 9.0, rust, 250.0)
	_add_static_cone(base, Vector3(22.0, 4.0, -14.0), 2.8, 8.0, concrete, 250.0)

	# Giant Radar Dish Tower
	_add_static_box(base, Vector3(2.0, 7.0, -14.0), Vector3(5.0, 14.0, 5.0), concrete, 320.0)
	var dish := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 10.5
	dm.bottom_radius = 1.4
	dm.height = 4.2
	dm.radial_segments = 20
	dm.material = dish_mat
	dish.mesh = dm
	dish.position = Vector3(2.0, 16.5, -14.0)
	dish.rotation = Vector3(-0.68, 0.45, 0.0)
	dish.visibility_range_end = 380.0
	base.add_child(dish)

	var light := OmniLight3D.new()
	light.position = Vector3(2.0, 19.0, -10.0)
	light.light_color = Color(1.0, 0.72, 0.35)
	light.light_energy = 1.2
	light.omni_range = 42.0
	base.add_child(light)
	_base_lights.append(light)


func _build_underground_cave() -> void:
	var cave := Node3D.new()
	cave.name = "UndergroundCaveNetwork"
	add_child(cave)

	var cave_rock := _make_mat(Color(0.18, 0.17, 0.20), 0.92)
	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color(0.18, 0.82, 1.0)
	crystal_mat.emission_enabled = true
	crystal_mat.emission = Color(0.12, 0.78, 1.0)
	crystal_mat.emission_energy_multiplier = 2.6
	crystal_mat.roughness = 0.2

	var crystal_mesh := CylinderMesh.new()
	crystal_mesh.top_radius = 0.05
	crystal_mesh.bottom_radius = 1.1
	crystal_mesh.height = 5.5
	crystal_mesh.radial_segments = 5
	crystal_mesh.material = crystal_mat

	# Build continuous curved rock tunnel ribs & mountain shell over the carved corridor:
	# Segment 1: (255, 375) -> (385, 335), Segment 2: (385, 335) -> (435, 195)
	var tunnel_segs := [
		[Vector2(275.0, 370.0), Vector2(385.0, 335.0), 7],
		[Vector2(385.0, 335.0), Vector2(432.0, 215.0), 7],
	]
	for seg in tunnel_segs:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var count: int = seg[2]
		var dir := (b - a).normalized()
		var yaw := atan2(-dir.x, -dir.y)
		for i in range(count):
			var t := float(i) / float(maxi(count - 1, 1))
			var pt := a.lerp(b, t)
			var floor_y := -9.0
			var rib := Node3D.new()
			rib.position = Vector3(pt.x, floor_y, pt.y)
			rib.rotation.y = yaw
			cave.add_child(rib)

			# Left & right rock walls + vaulted roof + exterior mountain cap
			_add_static_box(rib, Vector3(-13.5, 6.5, 0.0), Vector3(6.5, 14.0, 26.0), cave_rock, 280.0)
			_add_static_box(rib, Vector3(13.5, 6.5, 0.0), Vector3(6.5, 14.0, 26.0), cave_rock, 280.0)
			_add_static_box(rib, Vector3(0.0, 14.0, 0.0), Vector3(34.0, 6.0, 26.0), cave_rock, 320.0)

			if i % 2 == 0:
				for side: float in [-1.0, 1.0]:
					var crys := MeshInstance3D.new()
					crys.mesh = crystal_mesh
					crys.position = Vector3(side * 9.5, 2.8, 0.0)
					crys.rotation = Vector3(0.15, 0.0, -side * 0.35)
					crys.visibility_range_end = 180.0
					crys.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					rib.add_child(crys)

	# Glowing cyan crystal lights inside the cavern
	for lp: Vector3 in [Vector3(325.0, -2.0, 355.0), Vector3(385.0, -1.5, 335.0), Vector3(412.0, -2.0, 270.0)]:
		var ol := OmniLight3D.new()
		ol.position = lp
		ol.light_color = Color(0.18, 0.85, 1.0)
		ol.light_energy = 3.2
		ol.omni_range = 48.0
		cave.add_child(ol)
		_cave_lights.append(ol)


func _build_offroad_racing_zone() -> void:
	var root := Node3D.new()
	root.name = "OffRoadRacingZone"
	add_child(root)

	var gantry_mat := _make_mat(Color(0.88, 0.24, 0.16), 0.5)
	var cp_mat := StandardMaterial3D.new()
	cp_mat.albedo_color = Color(0.15, 0.95, 0.65, 0.38)
	cp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cp_mat.emission_enabled = true
	cp_mat.emission = Color(0.12, 0.92, 0.62)
	cp_mat.emission_energy_multiplier = 1.6

	# Start/Finish Gantry at (0, 140)
	var sy := get_terrain_height(0.0, 140.0)
	_add_static_box(root, Vector3(-11.0, sy + 4.5, 140.0), Vector3(1.4, 9.0, 1.4), gantry_mat, 240.0)
	_add_static_box(root, Vector3(11.0, sy + 4.5, 140.0), Vector3(1.4, 9.0, 1.4), gantry_mat, 240.0)
	_add_static_box(root, Vector3(0.0, sy + 8.6, 140.0), Vector3(23.5, 1.6, 1.8), gantry_mat, 240.0)

	# Rally jump ramp near (-70, 365)
	var jh := get_terrain_height(-70.0, 365.0)
	var jump_mat := _make_mat(Color(0.88, 0.48, 0.14), 0.72)
	_add_static_box(root, Vector3(-70.0, jh + 1.0, 365.0), Vector3(11.0, 0.6, 10.0), jump_mat, 220.0, Vector3(-0.24, 0.0, 0.0))

	# Glowing checkpoint rings
	var ring := CylinderMesh.new()
	ring.top_radius = 9.0
	ring.bottom_radius = 9.0
	ring.height = 0.35
	ring.radial_segments = 20
	ring.material = cp_mat

	for i in range(RALLY_CHECKPOINTS.size()):
		var cp: Vector3 = RALLY_CHECKPOINTS[i]
		var cy := get_terrain_height(cp.x, cp.z)
		var mi := MeshInstance3D.new()
		mi.mesh = ring
		mi.position = Vector3(cp.x, cy + 0.3, cp.z)
		mi.visible = (i == 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		_cp_markers.append(mi)


func _check_rally_checkpoints(ppos: Vector3) -> void:
	if _cp_markers.is_empty():
		return
	var target: Vector3 = RALLY_CHECKPOINTS[_race_next_cp]
	var flat_dist := Vector2(ppos.x - target.x, ppos.z - target.z).length()
	if flat_dist <= 13.5:
		if not _race_active and _race_next_cp == 0:
			_race_active = true
			_race_time = 0.0
			_race_next_cp = 1
			race_started.emit()
		elif _race_active:
			if _race_next_cp == 0:
				var lap := _race_time
				var is_best := _best_lap_sec <= 0.0 or lap < _best_lap_sec
				if is_best:
					_best_lap_sec = lap
				_race_time = 0.0
				_race_next_cp = 1
				race_finished.emit(lap, is_best)
			else:
				race_checkpoint_hit.emit(_race_next_cp, RALLY_CHECKPOINTS.size() - 1)
				_race_next_cp = (_race_next_cp + 1) % RALLY_CHECKPOINTS.size()
		for i in range(_cp_markers.size()):
			_cp_markers[i].visible = (i == _race_next_cp)


# ----------------------------------------------------------------------------
# Tire Track MultiMesh & Sandstorm Particles
# ----------------------------------------------------------------------------

func _build_tire_tracks() -> void:
	_track_mm = MultiMesh.new()
	_track_mm.transform_format = MultiMesh.TRANSFORM_3D
	_track_mm.use_colors = true
	_track_mm.instance_count = MAX_TRACKS

	var qm := QuadMesh.new()
	qm.size = Vector2(0.36, 0.96)
	qm.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1, 1, 1, 1)
	qm.material = mat
	_track_mm.mesh = qm

	var hide_xform := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -500, 0))
	for i in range(MAX_TRACKS):
		_track_mm.set_instance_transform(i, hide_xform)
		_track_mm.set_instance_color(i, Color(0, 0, 0, 0))

	_track_mmi = MultiMeshInstance3D.new()
	_track_mmi.name = "TireTracks"
	_track_mmi.multimesh = _track_mm
	_track_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_track_mmi)


func _build_sandstorm_particles() -> void:
	_sand_particles = GPUParticles3D.new()
	_sand_particles.name = "SandstormWind"
	_sand_particles.emitting = false
	_sand_particles.amount = 70
	_sand_particles.lifetime = 1.4
	_sand_particles.local_coords = false

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(14.0, 5.0, 18.0)
	pm.direction = Vector3(1.0, -0.05, 0.35)
	pm.spread = 10.0
	pm.initial_velocity_min = 24.0
	pm.initial_velocity_max = 36.0
	pm.gravity = Vector3.ZERO
	_sand_particles.process_material = pm

	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.92, 0.72, 0.44, 0.35)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var qm := QuadMesh.new()
	qm.size = Vector2(0.85, 0.22)
	qm.material = sm
	_sand_particles.draw_pass_1 = qm
	add_child(_sand_particles)


# ----------------------------------------------------------------------------
# Zone Detection & Helpers
# ----------------------------------------------------------------------------

func _detect_zone(p: Vector2) -> String:
	if p.distance_to(Vector2(385.0, 325.0)) < 110.0:
		return "ZONE 6: UNDERGROUND CAVE"
	if p.distance_to(Vector2(260.0, 40.0)) < 95.0:
		return "ZONE 7: ABANDONED STATION"
	if _moon_weight(p.x, p.y) > 0.35:
		return "ZONE 4: MOON CRATER VALLEY"
	if p.distance_to(Vector2(-400.0, 145.0)) < 130.0:
		return "ZONE 3: GIANT CANYON WALLS"
	if _zone_falloff(p, Vector2(0.0, -470.0), 60.0, 230.0) > 0.25:
		return "ZONE 2: ROCKY MOUNTAINS"
	if _zone_falloff(p, Vector2(-380.0, -340.0), 80.0, 290.0) > 0.25:
		return "ZONE 1: ENDLESS SAND DUNES"
	if p.distance_to(Vector2(-60.0, 270.0)) < 175.0:
		return "ZONE 5: OFF-ROAD RACING"
	return "DESERT EXPANSE"


func _make_mat(col: Color, rough: float, metal: float = 0.05) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _add_static_box(
	parent: Node3D,
	pos: Vector3,
	sz: Vector3,
	mat: StandardMaterial3D,
	vis_range: float,
	rot: Vector3 = Vector3.ZERO
) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = pos
	sb.rotation = rot
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	col.shape = box
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.visibility_range_end = vis_range
	sb.add_child(mi)
	parent.add_child(sb)


func _add_static_cone(
	parent: Node3D,
	pos: Vector3,
	radius: float,
	height: float,
	mat: StandardMaterial3D,
	vis_range: float
) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = pos
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius * 0.72
	cyl.height = height
	col.shape = cyl
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.25
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 8
	cm.material = mat
	mi.mesh = cm
	mi.visibility_range_end = vis_range
	sb.add_child(mi)
	parent.add_child(sb)
