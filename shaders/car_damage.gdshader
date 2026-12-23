shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Lightweight vertex-dent damage shader for mobile GPUs.
// Smoothly pushes outer vertices inward along impact_dir as damage_amount rises.

uniform vec4 paint_color : source_color = vec4(0.86, 0.22, 0.16, 1.0);
uniform float metallic_val : hint_range(0.0, 1.0) = 0.28;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.30;
uniform float damage_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 impact_dir = vec3(0.0, 0.0, 1.0);

void vertex() {
	if (damage_amount > 0.001) {
		float len_sq = max(dot(impact_dir, impact_dir), 0.0001);
		vec3 dir_n = impact_dir * inversesqrt(len_sq);
		float corner = clamp(dot(normalize(VERTEX + vec3(0.0, 0.0001, 0.0)), dir_n), 0.0, 1.0);
		float ripple = sin(VERTEX.x * 9.0 + VERTEX.z * 7.0) * 0.5 + 0.5;
		float push = damage_amount * (0.14 + 0.12 * ripple) * corner * corner;
		VERTEX -= dir_n * push;
		VERTEX.y += damage_amount * 0.04 * ripple * corner;
	}
}

void fragment() {
	float scuffed = clamp(damage_amount * 0.55, 0.0, 0.55);
	ALBEDO = mix(paint_color.rgb, vec3(0.22, 0.22, 0.24), scuffed * 0.35);
	METALLIC = mix(metallic_val, 0.05, scuffed);
	ROUGHNESS = clamp(mix(roughness_val, 0.85, scuffed), 0.05, 1.0);
}
