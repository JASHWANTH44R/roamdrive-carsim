shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Continuous desert terrain shader for Android Mobile renderer.
// Vertex COLOR channels:
//   R = rocky mountain / cliff weight
//   G = moon crater regolith weight
//   B = compacted dirt road weight
// World-space procedural ripples, rock strata, and micro-grain (zero extra textures).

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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_weights = COLOR;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float y = v_world_pos.y;
	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);

	float n_macro = vnoise(xz * 0.025);
	float n_med = vnoise(xz * 0.14);
	float n_fine = vnoise(xz * 1.4);

	// 1. Heavy golden/orange desert sand with wind ripples
	float ripple = sin(xz.x * 1.65 + xz.y * 0.55 + n_med * 3.8) * 0.5 + 0.5;
	vec3 sand_light = vec3(0.86, 0.61, 0.32);
	vec3 sand_deep = vec3(0.70, 0.43, 0.20);
	vec3 sand_col = mix(sand_deep, sand_light, 0.35 + 0.45 * n_macro + 0.20 * ripple);
	sand_col *= 0.92 + 0.14 * n_fine;

	// 2. Stratified red canyon & dark grey mountain rock
	float strata = sin(y * 0.72 + n_med * 2.4) * 0.5 + 0.5;
	vec3 red_rock = mix(vec3(0.54, 0.24, 0.14), vec3(0.72, 0.35, 0.19), strata);
	vec3 grey_rock = mix(vec3(0.22, 0.21, 0.22), vec3(0.40, 0.38, 0.39), n_med);
	float grey_mix = smoothstep(0.25, 0.85, v_weights.r) * smoothstep(8.0, 42.0, y + n_macro * 12.0);
	vec3 rock_col = mix(red_rock, grey_rock, grey_mix);
	rock_col *= 0.86 + 0.24 * n_fine;

	// 3. Ash-grey Moon Crater regolith
	vec3 moon_dark = vec3(0.28, 0.30, 0.33);
	vec3 moon_pale = vec3(0.56, 0.58, 0.62);
	vec3 moon_col = mix(moon_dark, moon_pale, 0.35 + 0.45 * n_macro + 0.20 * n_med);
	moon_col *= 0.90 + 0.18 * n_fine;

	// 4. Compacted natural desert road surface
	vec3 road_col = mix(vec3(0.58, 0.40, 0.23), vec3(0.46, 0.32, 0.19), n_med * 0.6 + n_fine * 0.4);

	// Blend weights
	float rock_w = clamp(max(v_weights.r * 0.85, smoothstep(0.22, 0.46, slope)), 0.0, 1.0);
	float moon_w = clamp(v_weights.g, 0.0, 1.0);
	float road_w = clamp(v_weights.b, 0.0, 1.0);

	vec3 col = mix(sand_col, moon_col, moon_w);
	col = mix(col, rock_col, rock_w * (1.0 - road_w * 0.85));
	col = mix(col, road_col, road_w);

	ALBEDO = col;
	ROUGHNESS = mix(0.88, 0.96, max(rock_w, moon_w));
	METALLIC = 0.02;
}
