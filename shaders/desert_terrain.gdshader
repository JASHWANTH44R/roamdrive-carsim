shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Fast mobile-optimized desert terrain shader.
// Uses analytical ripple/strata normal perturbation (low ALU cost for Android GPUs)
// with rich golden sand, stratified red canyon rock, basalt peaks, lunar regolith,
// and clear compacted dirt roads.

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_weights;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_weights = COLOR;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float y = v_world_pos.y;
	vec3 wn = normalize(v_world_normal);
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);

	// Only 2 noise lookups total per pixel for smooth 60 FPS on Adreno/Mali
	float n_macro = vnoise(xz * 0.032);
	float n_fine = vnoise(xz * 0.34);

	float rock_w = clamp(max(v_weights.r * 0.85, smoothstep(0.16, 0.38, slope)), 0.0, 1.0);
	float moon_w = clamp(v_weights.g, 0.0, 1.0);
	float road_w = clamp(v_weights.b, 0.0, 1.0);

	// 1. Rich warm golden desert sand with wind ripples
	float ripple_phase = xz.x * 1.9 + xz.y * 0.65 + n_fine * 2.8;
	float ripple = sin(ripple_phase) * 0.5 + 0.5;
	vec3 sand_col = mix(vec3(0.72, 0.43, 0.19), vec3(0.93, 0.68, 0.36), 0.35 + 0.42 * n_macro + 0.23 * ripple);

	// 2. Stratified canyon sandstone & dark mountain basalt
	float strata = sin(y * 1.1 + n_fine * 2.2) * 0.5 + 0.5;
	vec3 red_rock = mix(vec3(0.45, 0.19, 0.11), vec3(0.76, 0.34, 0.17), strata);
	vec3 grey_rock = mix(vec3(0.20, 0.19, 0.22), vec3(0.42, 0.40, 0.42), n_fine);
	vec3 rock_col = mix(red_rock, grey_rock, smoothstep(0.20, 0.78, v_weights.r) * smoothstep(4.0, 22.0, y));

	// 3. Ash-grey Moon Crater regolith
	vec3 moon_col = mix(vec3(0.26, 0.28, 0.32), vec3(0.58, 0.60, 0.65), 0.35 + 0.40 * n_macro + 0.25 * n_fine);

	// 4. Clear compacted dirt road with subtle tire-track contrast
	vec3 road_col = mix(vec3(0.42, 0.29, 0.17), vec3(0.55, 0.39, 0.23), n_fine);

	vec3 col = mix(sand_col, moon_col, moon_w);
	col = mix(col, rock_col, rock_w * (1.0 - road_w * 0.88));
	col = mix(col, road_col, road_w);

	// Subtle height cavity darkening
	col *= smoothstep(-12.0, 5.0, y) * 0.16 + 0.84;

	// Analytical normal bump (0 extra texture or multi-tap noise calls!)
	float d_rip = cos(ripple_phase) * (1.0 - road_w) * (1.0 - moon_w * 0.6);
	float d_str = cos(y * 1.1 + n_fine * 2.2) * rock_w;
	vec3 bump = vec3(d_rip * 0.16 + d_str * 0.12, 0.0, d_rip * 0.06 - d_str * 0.10);
	vec3 pert_world = normalize(wn + bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(pert_world, 0.0)).xyz);

	ALBEDO = col;
	ROUGHNESS = mix(0.84, 0.96, max(rock_w, moon_w));
	METALLIC = 0.02;
}
