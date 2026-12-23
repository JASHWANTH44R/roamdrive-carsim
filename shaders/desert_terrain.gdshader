shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// High-detail procedural desert terrain shader for Android Mobile renderer.
// Adds per-pixel normal perturbation (sand ripples, stratified cliff ledges,
// lunar crater grit) and subtle cavity darkening with zero extra textures.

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
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float surface_bump(vec2 xz, float y, float rock_w, float moon_w, float road_w) {
	float n_med = vnoise(xz * 0.22);
	float n_fine = vnoise(xz * 2.2);
	// Wind-blown sand ripples
	float ripple = sin(xz.x * 2.4 + xz.y * 0.75 + n_med * 4.5) * 0.5 + 0.5;
	float sand_h = ripple * 0.35 + n_fine * 0.25;
	// Rock strata shelves
	float strata = sin(y * 1.15 + n_med * 3.0) * 0.5 + 0.5;
	float rock_h = strata * 0.55 + n_fine * 0.45;
	// Crater grit
	float moon_h = n_med * 0.4 + n_fine * 0.5;
	// Road ruts
	float road_h = n_fine * 0.22;

	float h = mix(sand_h, moon_h, moon_w);
	h = mix(h, rock_h, rock_w * (1.0 - road_w * 0.85));
	h = mix(h, road_h, road_w);
	return h;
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

	float n_macro = vnoise(xz * 0.022);
	float n_med = vnoise(xz * 0.16);
	float n_fine = vnoise(xz * 1.9);

	// 1. Rich golden-ochre desert sand
	float ripple = sin(xz.x * 2.4 + xz.y * 0.75 + n_med * 4.5) * 0.5 + 0.5;
	vec3 sand_light = vec3(0.90, 0.65, 0.35);
	vec3 sand_deep = vec3(0.68, 0.40, 0.18);
	vec3 sand_col = mix(sand_deep, sand_light, 0.32 + 0.44 * n_macro + 0.24 * ripple);
	sand_col *= 0.90 + 0.16 * n_fine;

	// 2. Stratified red sandstone & dark basalt mountains
	float strata = sin(y * 1.15 + n_med * 3.0) * 0.5 + 0.5;
	vec3 red_rock = mix(vec3(0.46, 0.20, 0.12), vec3(0.74, 0.34, 0.18), strata);
	vec3 grey_rock = mix(vec3(0.18, 0.17, 0.19), vec3(0.38, 0.36, 0.37), n_med);
	float grey_mix = smoothstep(0.20, 0.80, v_weights.r) * smoothstep(6.0, 34.0, y + n_macro * 10.0);
	vec3 rock_col = mix(red_rock, grey_rock, grey_mix);
	rock_col *= 0.84 + 0.28 * n_fine;

	// 3. Ash-grey Moon Crater regolith
	vec3 moon_dark = vec3(0.24, 0.26, 0.29);
	vec3 moon_pale = vec3(0.56, 0.58, 0.62);
	vec3 moon_col = mix(moon_dark, moon_pale, 0.30 + 0.45 * n_macro + 0.25 * n_med);
	moon_col *= 0.88 + 0.20 * n_fine;

	// 4. Compacted natural desert dirt road
	vec3 road_col = mix(vec3(0.54, 0.36, 0.20), vec3(0.42, 0.28, 0.16), n_med * 0.55 + n_fine * 0.45);

	float rock_w = clamp(max(v_weights.r * 0.88, smoothstep(0.16, 0.40, slope)), 0.0, 1.0);
	float moon_w = clamp(v_weights.g, 0.0, 1.0);
	float road_w = clamp(v_weights.b, 0.0, 1.0);

	vec3 col = mix(sand_col, moon_col, moon_w);
	col = mix(col, rock_col, rock_w * (1.0 - road_w * 0.85));
	col = mix(col, road_col, road_w);

	// Subtle cavity darkening in low canyons/craters
	float cavity = smoothstep(-14.0, 6.0, y) * 0.18 + 0.82;
	col *= cavity;

	// Per-pixel normal perturbation for crisp surface lighting
	float eps = 0.25;
	float h0 = surface_bump(xz, y, rock_w, moon_w, road_w);
	float hx = surface_bump(xz + vec2(eps, 0.0), y, rock_w, moon_w, road_w);
	float hz = surface_bump(xz + vec2(0.0, eps), y, rock_w, moon_w, road_w);
	float bump_str = mix(0.28, 0.65, rock_w);
	vec3 pert_world = normalize(wn + vec3((h0 - hx) * bump_str / eps, 0.0, (h0 - hz) * bump_str / eps));
	NORMAL = normalize((VIEW_MATRIX * vec4(pert_world, 0.0)).xyz);

	ALBEDO = col;
	ROUGHNESS = mix(0.84, 0.96, max(rock_w, moon_w));
	METALLIC = 0.03;
}
