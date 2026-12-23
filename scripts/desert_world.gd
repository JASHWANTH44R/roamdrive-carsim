extends Node3D
class_name DesertWorld
## Compact, dense & fast 720m x 720m Extreme Desert Adventure Open World!
##
## Every one of the 7 zones is within a 10-20s drive of the Central Hub:
##   1. Endless Sand Dunes (NW: -170, -145)
##   2. Rocky Mountain Region + Giant Stone Arch (N: 0, -210)
##   3. Giant Canyon Walls + Overpass Bridge (W/SW: -185, 65)
##   4. Moon Crater Valley + Giant Sky Moon (NE: 185, -145)
##   5. Extreme Off-Road Racing Zone + Circuit (S: 0, 65)
##   6. Underground Cave Network + Glowing Crystals (SE: 165, 160)
##   7. Abandoned Research Station + Radar Dish (E: 125, 15)
##
## Performance: 145x145 HeightMapShape3D (64% fewer vertices than old 241x241!)
## with 4x4 frustum-culled ArrayMesh chunks and distance-culled props.

signal zone_changed(zone_name: String)
signal storm_state_changed(active: bool, intensity: float)
signal race_started
signal race_checkpoint_hit(current: int, total: int)
signal race_finished(lap_time_sec: float, is_best: bool)

const TERRAIN_SHADER := preload("res://shaders/desert_terrain.gdshader")

const GRID_N := 145             # 145x145 samples -> 144 quads/axis
const STEP_M := 5.0             # 144 * 5 = 720 m x 720 m (-360 .. +360)
const HALF_EXTENT := 360.0
const CHUNK_DIVS := 4           # 4x4 = 16 frustum-culled visual chunks (36x36 quads each)
const MAX_TRACKS := 280

const MAIN_ROAD := [
	Vector2(0.0, 68.0),       # Central Hub / Rally Start
	Vector2(-98.0, 112.0),    # South Canyon Approach
	Vector2(-185.0, 66.0),    # Canyon Gorge & Bridge
	Vector2(-210.0, -52.0),   # West Dune Rim
	Vector2(-168.0, -148.0),  # Sand Dunes Trail
	Vector2(-78.0, -198.0),   # Mountain West Pass
	Vector2(0.0, -182.0),     # Under Giant Rock Arch
	Vector2(90.0, -196.0),    # Mountain East Pass
	Vector2(180.0, -142.0),   # Moon Crater Valley
	Vector2(208.0, -35.0),    # Lunar-Desert Border
	Vector2(124.0, 18.0),     # Abandoned Research Base
	Vector2(202.0, 88.0),     # Cave North Portal
	Vector2(170.0, 162.0),    # Underground Crystal Cavern
	Vector2(108.0, 182.0),    # Cave West Exit
	Vector2(34.0, 158.0),     # Off-Road South Straight
	Vector2(0.0, 68.0),       # Back to Hub
]

const CROSS_ROAD_A := [Vector2(0.0, 68.0), Vector2(0.0, -60.0), Vector2(0.0, -182.0)]
const CROSS_ROAD_B := [Vector2(0.0, -18.0), Vector2(124.0, 18.0)]
const RALLY_LOOP := [
	Vector2(0.0, 68.0),
	Vector2(-82.0, 108.0),
	Vector2(-70.0, 178.0),
	Vector2(28.0, 170.0),
	Vector2(0.0, 68.0),
]

const CRATERS := [
	{"pos": Vector2(168.0, -128.0), "r": 34.0, "d": 7.5},
	{"pos": Vector2(226.0, -172.0), "r": 28.0, "d": 6.5},
	{"pos": Vector2(128.0, -192.0), "r": 24.0, "d": 5.5},
	{"pos": Vector2(236.0, -96.0),  "r": 30.0, "d": 6.8},
	{"pos": Vector2(178.0, -216.0), "r": 22.0, "d": 5.0},
	{"pos": Vector2(268.0, -140.0), "r": 26.0, "d": 5.8},
]

const RALLY_CHECKPOINTS := [
	Vector3(0.0, 0.0, 68.0),
	Vector3(-82.0, 0.0, 108.0),
	Vector3(-70.0, 0.0, 178.0),
	Vector3(28.0, 0.0, 170.0),
]

var storm_intensity := 0.0
var wind_vector := Vector3.ZERO
var current_zone := "DESERT HUB"

var _storm_active := false
var _storm_timer := 42.0

var _heights := PackedFloat32Array()
var _terrain_mat: ShaderMaterial
var _cave_lights: Array[OmniLight3D] = []
var _base_lights: Array[OmniLight3D] = []
var _sand_particles: GPUParticles3D
var _moon_mesh: MeshInstance3D

var _track_mm: MultiMesh
var _track_mmi: MultiMeshInstance3D
var _track_idx := 0
var _last_track_pos := [Vector3.ZERO, Vector3.ZERO]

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
	_build_desert_props_and_flora()
	_build_zone_beacons()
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
			(mat as StandardMaterial3D).emission_energy_multiplier = 1.6 if is_night else 0.65


func update_environment(delta: float, player: Node3D) -> void:
	if player == null:
		return
	var ppos := player.global_position

	_storm_timer -= delta
	if _storm_timer <= 0.0:
		_storm_active = not _storm_active
		_storm_timer = 20.0 if _storm_active else 50.0
		storm_state_changed.emit(_storm_active, 1.0 if _storm_active else 0.0)

	var target_storm := 1.0 if _storm_active else 0.0
	storm_intensity = lerpf(storm_intensity, target_storm, 1.0 - exp(-0.45 * delta))
	wind_vector = Vector3(1.0, 0.0, 0.38).normalized() * (storm_intensity * 16.0)

	if _sand_particles != null:
		_sand_particles.global_position = ppos + Vector3(-14.0, 3.2, -5.0)
		_sand_particles.emitting = storm_intensity > 0.15

	var new_zone := _detect_zone(Vector2(ppos.x, ppos.z))
	if new_zone != current_zone:
		current_zone = new_zone
		zone_changed.emit(current_zone)

	if _race_active:
		_race_time += delta
	_check_rally_checkpoints(ppos)


func stamp_tire_track(wheel_idx: int, contact_pos: Vector3, normal: Vector3, forward_dir: Vector3, surface: String) -> void:
	if _track_mm == null or surface == "rock":
		return
	var prev: Vector3 = _last_track_pos[wheel_idx]
	if prev != Vector3.ZERO and prev.distance_squared_to(contact_pos) < 0.85:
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
	var tint := Color(0.14, 0.15, 0.17, 0.45) if surface == "moon" else Color(0.32, 0.20, 0.10, 0.50)
	_track_mm.set_instance_color(_track_idx, tint)
	_track_idx = (_track_idx + 1) % MAX_TRACKS


func get_surface_info(world_pos: Vector3) -> Dictionary:
	var p := Vector2(world_pos.x, world_pos.z)
	if p.distance_to(Vector2(170.0, 152.0)) < 54.0:
		return {"surface": "cave", "grip": 0.90, "drag": 0.05, "low_grav": false}
	if _road_weight(p.x, p.y) > 0.45:
		return {"surface": "road", "grip": 1.0, "drag": 0.0, "low_grav": false}
	if _moon_weight(p.x, p.y) > 0.45:
		return {"surface": "moon", "grip": 0.72, "drag": 0.55, "low_grav": true}
	if _approx_slope(p.x, p.y) > 0.34:
		return {"surface": "rock", "grip": 0.92, "drag": 0.10, "low_grav": false}
	return {"surface": "sand", "grip": 0.80, "drag": 1.15, "low_grav": false}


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


func get_nearest_road_transform(pos: Vector3) -> Transform3D:
	var best_pt: Vector2 = MAIN_ROAD[0]
	var best_d := 1e9
	var p2 := Vector2(pos.x, pos.z)
	for pt in MAIN_ROAD:
		var v: Vector2 = pt
		var d := p2.distance_to(v)
		if d < best_d:
			best_d = d
			best_pt = v
	var hy := get_terrain_height(best_pt.x, best_pt.y)
	return Transform3D(Basis(Vector3.UP, PI), Vector3(best_pt.x, hy + 0.55, best_pt.y))


func get_spawn_transform() -> Transform3D:
	# Spawn facing North (-Z) right down the hub road looking straight at the Arch, Dunes & Radar Base!
	var h := get_terrain_height(0.0, 56.0)
	return Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, h + 0.5, 56.0))


# ----------------------------------------------------------------------------
# Heightfield Math & Biome Blending (Compact 720m x 720m)
# ----------------------------------------------------------------------------

func _compute_height(x: float, z: float) -> float:
	var p := Vector2(x, z)

	var h := sin(x * 0.022) * cos(z * 0.025) * 2.4 + sin(x * 0.055 + z * 0.042) * 1.1

	# Zone 1: Endless Sand Dunes (NW: -170, -145)
	var dune_w := _zone_falloff(p, Vector2(-170.0, -145.0), 75.0, 195.0)
	if dune_w > 0.001:
		var wave := sin(x * 0.092 + z * 0.052 + sin(z * 0.036) * 1.4)
		var ridge := (1.0 - absf(wave)) * 12.0
		var cross_d := sin(z * 0.075 - x * 0.025) * 2.8
		h += dune_w * (ridge + cross_d - 3.0)

	# Zone 2: Rocky Mountain Region (N: 0, -230)
	var mtn_w := _zone_falloff(p, Vector2(0.0, -235.0), 48.0, 145.0)
	if mtn_w > 0.001:
		var peak := absf(sin(x * 0.048) * cos(z * 0.045)) * 32.0 + absf(sin(x * 0.11 + z * 0.075)) * 10.0
		h += mtn_w * peak

	# Zone 3: Giant Canyon Gorge (W/SW: x = -185)
	var canyon_dist := absf(x + 185.0 + sin(z * 0.036) * 14.0)
	var canyon_z_w := smoothstep(160.0, 100.0, absf(z - 65.0))
	if canyon_z_w > 0.001:
		var floor_cut := smoothstep(26.0, 8.0, canyon_dist) * -10.5
		var rim_wall := smoothstep(64.0, 32.0, canyon_dist) * smoothstep(13.0, 28.0, canyon_dist) * 24.0
		h += canyon_z_w * (floor_cut + rim_wall)

	# Zone 4: Moon Crater Valley (NE: 185, -145)
	var moon_w := _moon_weight(x, z)
	if moon_w > 0.001:
		var moon_base := sin(x * 0.042) * sin(z * 0.042) * 1.8 - 1.5
		for c in CRATERS:
			var cp: Vector2 = c["pos"]
			var r: float = c["r"]
			var depth: float = c["d"]
			var d := p.distance_to(cp) / r
			if d < 1.35:
				if d < 0.85:
					moon_base -= depth * (1.0 - (d / 0.85) * (d / 0.85))
				var rim := exp(-pow((d - 0.96) / 0.15, 2.0)) * (depth * 0.46)
				moon_base += rim
		h = lerpf(h, moon_base, moon_w)

	# Zone 6: Underground Cave Valley Cut (SE)
	var cave_d := minf(
		_seg_dist(p, Vector2(108.0, 182.0), Vector2(170.0, 162.0)),
		_seg_dist(p, Vector2(170.0, 162.0), Vector2(202.0, 88.0))
	)
	if cave_d < 44.0:
		h = lerpf(h, -7.5, smoothstep(30.0, 12.0, cave_d))

	# Zone 7: Abandoned Research Station Plateau (E: 124, 18)
	var base_d := p.distance_to(Vector2(124.0, 18.0))
	if base_d < 56.0:
		h = lerpf(h, 4.5, smoothstep(56.0, 28.0, base_d))

	# Zone 5: Hub & Start Area
	var hub_d := p.distance_to(Vector2(0.0, 68.0))
	if hub_d < 48.0:
		h = lerpf(h, 1.2, smoothstep(48.0, 22.0, hub_d))

	var road_w := _road_weight(x, z)
	if road_w > 0.001:
		h = lerpf(h, _road_elevation(x, z), road_w * 0.94)

	var edge := maxf(absf(x), absf(z))
	if edge > 300.0:
		h += smoothstep(300.0, 355.0, edge) * 28.0

	return h


func _road_elevation(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var base_h := 1.2
	base_h += _zone_falloff(p, Vector2(0.0, -182.0), 22.0, 110.0) * 6.5
	base_h += _zone_falloff(p, Vector2(-185.0, 66.0), 18.0, 82.0) * 3.0
	base_h += _zone_falloff(p, Vector2(124.0, 18.0), 24.0, 74.0) * 3.3
	var cave_d := minf(
		_seg_dist(p, Vector2(108.0, 182.0), Vector2(170.0, 162.0)),
		_seg_dist(p, Vector2(170.0, 162.0), Vector2(202.0, 88.0))
	)
	base_h = lerpf(base_h, -7.5, smoothstep(48.0, 18.0, cave_d))
	return base_h


func _zone_falloff(p: Vector2, center: Vector2, inner_r: float, outer_r: float) -> float:
	return smoothstep(outer_r, inner_r, p.distance_to(center))


func _moon_weight(x: float, z: float) -> float:
	return _zone_falloff(Vector2(x, z), Vector2(185.0, -145.0), 82.0, 155.0)


func _road_weight(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d := _polyline_dist(p, MAIN_ROAD)
	d = minf(d, _polyline_dist(p, CROSS_ROAD_A))
	d = minf(d, _polyline_dist(p, CROSS_ROAD_B))
	d = minf(d, _polyline_dist(p, RALLY_LOOP))
	return smoothstep(12.5, 6.2, d)


func _approx_slope(x: float, z: float) -> float:
	var d := 4.0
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
			rock_w[idx] = _zone_falloff(Vector2(wx, wz), Vector2(0.0, -235.0), 56.0, 155.0)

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
# Sculpted Craggy Rock Mesh Generator
# ----------------------------------------------------------------------------

func _make_sculpted_rock_mesh(seed_val: int, radii: Vector3, jaggedness: float, mat: Material) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 9
	sm.rings = 5
	var arrays := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]

	for i in range(verts.size()):
		var v := verts[i]
		var d := (
			sin(v.x * 3.7 + float(seed_val)) * 0.45
			+ cos(v.y * 4.3 + float(seed_val) * 1.3) * 0.35
			+ sin(v.z * 5.1 - float(seed_val) * 0.7) * 0.25
		)
		var disp := 1.0 + d * jaggedness
		var y_fac := 0.55 if v.y < -0.2 else 1.0
		verts[i] = Vector3(v.x * radii.x * disp, v.y * radii.y * disp * y_fac, v.z * radii.z * disp)

	arrays[Mesh.ARRAY_VERTEX] = verts
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


func _build_boundary_cliffs() -> void:
	var walls := [
		[Vector3(0, 30, -356), Vector3(720, 70, 12)],
		[Vector3(0, 30, 356), Vector3(720, 70, 12)],
		[Vector3(-356, 30, 0), Vector3(12, 70, 720)],
		[Vector3(356, 30, 0), Vector3(12, 70, 720)],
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

	var rock_red := _make_mat(Color(0.60, 0.27, 0.15), 0.92)
	var rock_grey := _make_mat(Color(0.30, 0.29, 0.32), 0.94)

	# Giant Sculpted Natural Stone Arch right across the north highway at (0, -182)
	var arch_pos := Vector3(0.0, get_terrain_height(0.0, -182.0), -182.0)
	var arch := Node3D.new()
	arch.position = arch_pos
	root.add_child(arch)

	var segs := 9
	for i in range(segs):
		var frac := float(i) / float(segs - 1)
		var ang := lerpf(PI, 0.0, frac)
		var r_mesh := _make_sculpted_rock_mesh(200 + i, Vector3(4.2, 4.4, 4.8), 0.26, rock_red)
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = Vector3(cos(ang) * 16.5, sin(ang) * 15.5, 0.0)
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 3.8
		col.shape = sph
		sb.add_child(col)
		var mi := MeshInstance3D.new()
		mi.mesh = r_mesh
		mi.visibility_range_end = 340.0
		sb.add_child(mi)
		arch.add_child(sb)

	var spires := [
		Vector2(-48, -225), Vector2(52, -228), Vector2(-86, -262),
		Vector2(92, -258), Vector2(12, -280), Vector2(-115, -205), Vector2(118, -208),
	]
	for i in range(spires.size()):
		var sp: Vector2 = spires[i]
		var h := get_terrain_height(sp.x, sp.y)
		var tall := 22.0 + float(i % 3) * 8.0
		var r_mesh := _make_sculpted_rock_mesh(300 + i, Vector3(8.5, tall * 0.65, 8.5), 0.34, rock_grey if i % 2 == 0 else rock_red)
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = Vector3(sp.x, h + tall * 0.35, sp.y)
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 7.5
		cyl.height = tall
		col.shape = cyl
		sb.add_child(col)
		var mi := MeshInstance3D.new()
		mi.mesh = r_mesh
		mi.visibility_range_end = 360.0
		sb.add_child(mi)
		root.add_child(sb)


func _build_canyon_walls_and_bridge() -> void:
	var root := Node3D.new()
	root.name = "CanyonLandmarks"
	add_child(root)

	var canyon_mat := _make_mat(Color(0.64, 0.28, 0.15), 0.91)
	var bridge_mat := _make_mat(Color(0.46, 0.43, 0.39), 0.85)

	for i in range(7):
		var z := 5.0 + float(i) * 20.0
		var center_x := -185.0 - sin(z * 0.036) * 14.0
		for side: float in [-1.0, 1.0]:
			var wx := center_x + side * 20.0
			var h := get_terrain_height(wx, z)
			var wall_h := 24.0 + float((i + int(side > 0)) % 3) * 6.0
			var cliff_mesh := _make_sculpted_rock_mesh(400 + i * 2 + int(side > 0), Vector3(8.5, wall_h * 0.58, 12.0), 0.30, canyon_mat)
			var sb := StaticBody3D.new()
			sb.collision_layer = 1
			sb.collision_mask = 0
			sb.position = Vector3(wx, h + wall_h * 0.38, z)
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(12.0, wall_h, 18.0)
			col.shape = box
			sb.add_child(col)
			var mi := MeshInstance3D.new()
			mi.mesh = cliff_mesh
			mi.visibility_range_end = 300.0
			sb.add_child(mi)
			root.add_child(sb)

	# Canyon Overpass Bridge spanning gorge at (-185, 66)
	var deck_y := get_terrain_height(-158.0, 66.0) + 3.8
	_add_static_box(root, Vector3(-185.0, deck_y, 66.0), Vector3(54.0, 1.2, 11.5), bridge_mat, 300.0)
	_add_static_box(root, Vector3(-224.0, deck_y - 1.9, 66.0), Vector3(26.0, 1.2, 11.5), bridge_mat, 260.0, Vector3(0, 0, 0.14))
	_add_static_box(root, Vector3(-146.0, deck_y - 1.9, 66.0), Vector3(26.0, 1.2, 11.5), bridge_mat, 260.0, Vector3(0, 0, -0.14))
	_add_static_box(root, Vector3(-185.0, deck_y + 1.1, 60.5), Vector3(54.0, 1.0, 0.55), bridge_mat, 220.0)
	_add_static_box(root, Vector3(-185.0, deck_y + 1.1, 71.5), Vector3(54.0, 1.0, 0.55), bridge_mat, 220.0)


func _build_moon_boulders_and_sky_moon() -> void:
	var root := Node3D.new()
	root.name = "MoonCraterLandmarks"
	add_child(root)

	var rock_mat := _make_mat(Color(0.38, 0.40, 0.45), 0.94)
	var boulder_mesh := _make_sculpted_rock_mesh(55, Vector3(2.2, 1.6, 2.0), 0.32, rock_mat)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4401
	for i in range(18):
		var bx := rng.randf_range(105.0, 275.0)
		var bz := rng.randf_range(-230.0, -75.0)
		if _road_weight(bx, bz) > 0.25:
			continue
		var by := get_terrain_height(bx, bz)
		var sc := rng.randf_range(0.65, 1.8)
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = Vector3(bx, by + sc * 0.75, bz)
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 1.8 * sc
		col.shape = sph
		sb.add_child(col)
		var mi := MeshInstance3D.new()
		mi.mesh = boulder_mesh
		mi.scale = Vector3(sc, sc, sc)
		mi.visibility_range_end = 220.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sb.add_child(mi)
		root.add_child(sb)

	var moon_mat := StandardMaterial3D.new()
	moon_mat.albedo_color = Color(0.82, 0.84, 0.88)
	moon_mat.roughness = 0.95
	moon_mat.emission_enabled = true
	moon_mat.emission = Color(0.76, 0.80, 0.90)
	moon_mat.emission_energy_multiplier = 0.65
	var moon_s := SphereMesh.new()
	moon_s.radius = 58.0
	moon_s.height = 116.0
	moon_s.radial_segments = 18
	moon_s.rings = 10
	moon_s.material = moon_mat

	_moon_mesh = MeshInstance3D.new()
	_moon_mesh.name = "SkyMoon"
	_moon_mesh.mesh = moon_s
	_moon_mesh.position = Vector3(360.0, 155.0, -340.0)
	_moon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_moon_mesh)


func _build_desert_props_and_flora() -> void:
	var root := Node3D.new()
	root.name = "DesertProps"
	add_child(root)

	var cactus_mat := _make_mat(Color(0.20, 0.44, 0.18), 0.85)
	var shrub_mat := _make_mat(Color(0.40, 0.36, 0.20), 0.95)
	var desert_rock_mat := _make_mat(Color(0.58, 0.33, 0.19), 0.92)
	var post_mat := _make_mat(Color(0.82, 0.68, 0.38), 0.85)

	var rock_mesh := _make_sculpted_rock_mesh(12, Vector3(1.8, 1.2, 1.7), 0.35, desert_rock_mat)
	var trunk_m := CylinderMesh.new()
	trunk_m.top_radius = 0.24; trunk_m.bottom_radius = 0.30; trunk_m.height = 3.6; trunk_m.radial_segments = 7
	trunk_m.material = cactus_mat
	var arm_m := CylinderMesh.new()
	arm_m.top_radius = 0.16; arm_m.bottom_radius = 0.18; arm_m.height = 1.3; arm_m.radial_segments = 6
	arm_m.material = cactus_mat
	var shrub_m := SphereMesh.new()
	shrub_m.radius = 0.85; shrub_m.height = 1.0; shrub_m.radial_segments = 6; shrub_m.rings = 4
	shrub_m.material = shrub_mat
	var post_m := BoxMesh.new()
	post_m.size = Vector3(0.20, 1.2, 0.20)
	post_m.material = post_mat

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in range(88):
		var px := rng.randf_range(-285.0, 285.0)
		var pz := rng.randf_range(-285.0, 285.0)
		if _road_weight(px, pz) > 0.14 or _moon_weight(px, pz) > 0.35:
			continue
		if Vector2(px, pz).distance_to(Vector2(170.0, 152.0)) < 60.0:
			continue
		var py := get_terrain_height(px, pz)
		var r := rng.randf()
		if r < 0.38:
			var c := Node3D.new()
			c.position = Vector3(px, py, pz)
			c.rotation.y = rng.randf() * TAU
			var tr := MeshInstance3D.new()
			tr.mesh = trunk_m; tr.position = Vector3(0, 1.8, 0); tr.visibility_range_end = 155.0
			c.add_child(tr)
			var a1 := MeshInstance3D.new()
			a1.mesh = arm_m; a1.position = Vector3(0.5, 2.2, 0); a1.rotation.z = -0.55; a1.visibility_range_end = 135.0
			a1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.add_child(a1)
			root.add_child(c)
		elif r < 0.72:
			var sh := MeshInstance3D.new()
			sh.mesh = shrub_m
			var sc := rng.randf_range(0.7, 1.35)
			sh.position = Vector3(px, py + sc * 0.35, pz)
			sh.scale = Vector3(sc, sc * 0.72, sc)
			sh.visibility_range_end = 125.0
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(sh)
		else:
			var sb := StaticBody3D.new()
			sb.collision_layer = 1; sb.collision_mask = 0
			var sc := rng.randf_range(0.55, 1.5)
			sb.position = Vector3(px, py + sc * 0.45, pz)
			var col := CollisionShape3D.new()
			var sph := SphereShape3D.new(); sph.radius = 1.15 * sc; col.shape = sph
			sb.add_child(col)
			var mi := MeshInstance3D.new()
			mi.mesh = rock_mesh; mi.scale = Vector3(sc, sc, sc); mi.visibility_range_end = 170.0
			sb.add_child(mi)
			root.add_child(sb)

	for z: float in [-140.0, -100.0, -60.0, -20.0, 20.0]:
		for side: float in [-8.2, 8.2]:
			var hy := get_terrain_height(side, z)
			var pm := MeshInstance3D.new()
			pm.mesh = post_m
			pm.position = Vector3(side, hy + 0.55, z)
			pm.visibility_range_end = 140.0
			pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(pm)


func _build_zone_beacons() -> void:
	# Glowing vertical landmark flares/beacons so players can visually spot every zone
	var beacons := [
		[Vector2(-168.0, -148.0), Color(1.0, 0.72, 0.20)], # Dunes
		[Vector2(0.0, -182.0),    Color(0.95, 0.46, 0.24)], # Arch
		[Vector2(-185.0, 66.0),   Color(0.96, 0.30, 0.18)], # Canyon
		[Vector2(180.0, -142.0),  Color(0.76, 0.84, 1.00)], # Moon
		[Vector2(124.0, 18.0),    Color(1.0, 0.90, 0.28)],  # Base
		[Vector2(202.0, 88.0),    Color(0.18, 0.90, 1.00)], # Cave portal
	]
	for b in beacons:
		var pos2: Vector2 = b[0]
		var col: Color = b[1]
		var hy := get_terrain_height(pos2.x, pos2.y)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(col.r, col.g, col.b, 0.26)
		var bm := CylinderMesh.new()
		bm.top_radius = 0.7
		bm.bottom_radius = 1.6
		bm.height = 46.0
		bm.radial_segments = 8
		bm.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.position = Vector3(pos2.x, hy + 23.0, pos2.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 420.0
		add_child(mi)


func _build_abandoned_base() -> void:
	var base := Node3D.new()
	base.name = "AbandonedResearchStation"
	var y := get_terrain_height(124.0, 18.0)
	base.position = Vector3(124.0, y, 18.0)
	add_child(base)

	var concrete := _make_mat(Color(0.46, 0.44, 0.40), 0.9)
	var rust := _make_mat(Color(0.50, 0.27, 0.16), 0.75, 0.35)
	var dish_mat := _make_mat(Color(0.80, 0.78, 0.74), 0.50, 0.3)

	_add_static_box(base, Vector3(0.0, 0.1, 0.0), Vector3(44.0, 0.4, 44.0), concrete, 240.0)
	_add_static_box(base, Vector3(-10.0, 3.6, -8.0), Vector3(12.0, 6.8, 10.0), concrete, 240.0)
	_add_static_box(base, Vector3(12.0, 2.2, 9.0), Vector3(8.5, 4.2, 11.0), rust, 220.0)
	_add_static_cone(base, Vector3(12.0, 3.8, -10.0), 2.4, 7.6, rust, 220.0)
	_add_static_box(base, Vector3(1.5, 5.5, -10.0), Vector3(4.0, 11.0, 4.0), concrete, 260.0)

	var dish := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 8.4; dm.bottom_radius = 1.2; dm.height = 3.2; dm.radial_segments = 16
	dm.material = dish_mat
	dish.mesh = dm
	dish.position = Vector3(1.5, 13.0, -10.0)
	dish.rotation = Vector3(-0.68, 0.45, 0.0)
	dish.visibility_range_end = 340.0
	base.add_child(dish)

	var light := OmniLight3D.new()
	light.position = Vector3(1.5, 15.0, -8.0)
	light.light_color = Color(1.0, 0.72, 0.35)
	light.light_energy = 1.2
	light.omni_range = 34.0
	base.add_child(light)
	_base_lights.append(light)


func _build_underground_cave() -> void:
	var cave := Node3D.new()
	cave.name = "UndergroundCaveNetwork"
	add_child(cave)

	var cave_rock := _make_mat(Color(0.18, 0.17, 0.21), 0.92)
	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color(0.18, 0.85, 1.0)
	crystal_mat.emission_enabled = true
	crystal_mat.emission = Color(0.12, 0.80, 1.0)
	crystal_mat.emission_energy_multiplier = 2.6
	var crystal_mesh := CylinderMesh.new()
	crystal_mesh.top_radius = 0.05; crystal_mesh.bottom_radius = 0.95; crystal_mesh.height = 4.6; crystal_mesh.radial_segments = 5
	crystal_mesh.material = crystal_mat

	var tunnel_segs := [
		[Vector2(118.0, 178.0), Vector2(170.0, 162.0), 5],
		[Vector2(170.0, 162.0), Vector2(194.0, 102.0), 5],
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
			var rib := Node3D.new()
			rib.position = Vector3(pt.x, -7.5, pt.y)
			rib.rotation.y = yaw
			cave.add_child(rib)
			_add_static_box(rib, Vector3(-11.5, 5.5, 0.0), Vector3(5.5, 12.0, 18.0), cave_rock, 220.0)
			_add_static_box(rib, Vector3(11.5, 5.5, 0.0), Vector3(5.5, 12.0, 18.0), cave_rock, 220.0)
			_add_static_box(rib, Vector3(0.0, 12.0, 0.0), Vector3(28.0, 5.0, 18.0), cave_rock, 260.0)
			if i % 2 == 0:
				for side: float in [-1.0, 1.0]:
					var crys := MeshInstance3D.new()
					crys.mesh = crystal_mesh
					crys.position = Vector3(side * 8.0, 2.4, 0.0)
					crys.rotation = Vector3(0.15, 0.0, -side * 0.35)
					crys.visibility_range_end = 150.0
					crys.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					rib.add_child(crys)

	for lp: Vector3 in [Vector3(145.0, -1.5, 170.0), Vector3(170.0, -1.5, 162.0), Vector3(184.0, -1.5, 130.0)]:
		var ol := OmniLight3D.new()
		ol.position = lp
		ol.light_color = Color(0.18, 0.85, 1.0)
		ol.light_energy = 3.0
		ol.omni_range = 36.0
		cave.add_child(ol)
		_cave_lights.append(ol)


func _build_offroad_racing_zone() -> void:
	var root := Node3D.new()
	root.name = "OffRoadRacingZone"
	add_child(root)

	var gantry_mat := _make_mat(Color(0.92, 0.24, 0.16), 0.45)
	var cp_mat := StandardMaterial3D.new()
	cp_mat.albedo_color = Color(0.15, 0.96, 0.62, 0.42)
	cp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cp_mat.emission_enabled = true
	cp_mat.emission = Color(0.12, 0.92, 0.62)
	cp_mat.emission_energy_multiplier = 1.6

	var sy := get_terrain_height(0.0, 68.0)
	_add_static_box(root, Vector3(-9.5, sy + 4.0, 68.0), Vector3(1.2, 8.0, 1.2), gantry_mat, 220.0)
	_add_static_box(root, Vector3(9.5, sy + 4.0, 68.0), Vector3(1.2, 8.0, 1.2), gantry_mat, 220.0)
	_add_static_box(root, Vector3(0.0, sy + 7.6, 68.0), Vector3(20.5, 1.4, 1.5), gantry_mat, 220.0)

	var jh := get_terrain_height(-32.0, 174.0)
	_add_static_box(root, Vector3(-32.0, jh + 0.9, 174.0), Vector3(10.0, 0.55, 8.5), _make_mat(Color(0.90, 0.48, 0.14), 0.72), 190.0, Vector3(-0.24, 0.0, 0.0))

	var ring := CylinderMesh.new()
	ring.top_radius = 8.0; ring.bottom_radius = 8.0; ring.height = 0.3; ring.radial_segments = 18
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
	if Vector2(ppos.x - target.x, ppos.z - target.z).length() <= 12.5:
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


func _build_tire_tracks() -> void:
	_track_mm = MultiMesh.new()
	_track_mm.transform_format = MultiMesh.TRANSFORM_3D
	_track_mm.use_colors = true
	_track_mm.instance_count = MAX_TRACKS

	var qm := QuadMesh.new()
	qm.size = Vector2(0.36, 0.94)
	qm.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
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
	_sand_particles.amount = 48
	_sand_particles.lifetime = 1.2
	_sand_particles.local_coords = false

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12.0, 4.5, 16.0)
	pm.direction = Vector3(1.0, -0.05, 0.35)
	pm.spread = 10.0
	pm.initial_velocity_min = 24.0
	pm.initial_velocity_max = 34.0
	pm.gravity = Vector3.ZERO
	_sand_particles.process_material = pm

	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.92, 0.72, 0.44, 0.32)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var qm := QuadMesh.new()
	qm.size = Vector2(0.85, 0.22)
	qm.material = sm
	_sand_particles.draw_pass_1 = qm
	add_child(_sand_particles)


func _detect_zone(p: Vector2) -> String:
	if p.distance_to(Vector2(170.0, 152.0)) < 62.0:
		return "ZONE 6: UNDERGROUND CAVE"
	if p.distance_to(Vector2(124.0, 18.0)) < 58.0:
		return "ZONE 7: ABANDONED STATION"
	if _moon_weight(p.x, p.y) > 0.35:
		return "ZONE 4: MOON CRATER VALLEY"
	if p.distance_to(Vector2(-185.0, 66.0)) < 75.0:
		return "ZONE 3: GIANT CANYON WALLS"
	if _zone_falloff(p, Vector2(0.0, -220.0), 32.0, 125.0) > 0.25:
		return "ZONE 2: ROCKY MOUNTAINS"
	if _zone_falloff(p, Vector2(-170.0, -145.0), 42.0, 140.0) > 0.25:
		return "ZONE 1: ENDLESS SAND DUNES"
	if p.distance_to(Vector2(-28.0, 130.0)) < 88.0:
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
