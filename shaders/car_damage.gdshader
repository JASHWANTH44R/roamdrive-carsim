shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Lightweight vertex-dent damage shader for mobile GPUs.
// Uses mesh_center so FBX meshes with baked coordinates dent around the car center.

uniform vec4 paint_color : source_color = vec4(0.86, 0.22, 0.16, 1.0);
uniform float metallic_val : hint_range(0.0, 1.0) = 0.35;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.22;
uniform float damage_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 impact_dir = vec3(0.0, 0.0, 1.0);
uniform vec3 mesh_center = vec3(0.0, 0.0, 0.0);

void vertex() {
	if (damage_amount > 0.001) {
		float len_sq = max(dot(impact_dir, impact_dir), 0.0001);
		vec3 dir_n = impact_dir * inversesqrt(len_sq);
		vec3 rel = VERTEX - mesh_center;
		float rel_len = max(length(rel), 0.0001);
		float corner = clamp(dot(rel / rel_len, dir_n), 0.0, 1.0);
		float ripple = sin(rel.x * 0.015 + rel.z * 0.012) * 0.5 + 0.5;
		float push = damage_amount * (0.09 + 0.08 * ripple) * corner * corner;
		// Scale displacement proportionally if the mesh uses mm coordinates.
		float scale_hint = max(rel_len * 0.45, 1.0);
		VERTEX -= dir_n * push * (scale_hint > 10.0 ? 1000.0 : 1.0);
		VERTEX.y += damage_amount * 0.025 * ripple * corner * (scale_hint > 10.0 ? 1000.0 : 1.0);
	}
}

void fragment() {
	float scuffed = clamp(damage_amount * 0.55, 0.0, 0.55);
	ALBEDO = mix(paint_color.rgb, vec3(0.22, 0.22, 0.24), scuffed * 0.35);
	METALLIC = mix(metallic_val, 0.05, scuffed);
	ROUGHNESS = clamp(mix(roughness_val, 0.85, scuffed), 0.05, 1.0);
}
