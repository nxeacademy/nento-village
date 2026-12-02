shader_type spatial;
// Optimized v1.0.1: analytic waves instead of noise derivatives, no screen
// texture (removed — costly/compat-risky on Mobile), one depth sample for
// shoreline foam. Cheap and consistent on mobile GPUs.
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

global uniform float wind_strength;

uniform vec3 shallow_color : source_color = vec3(0.14, 0.42, 0.39);
uniform vec3 deep_color : source_color = vec3(0.05, 0.16, 0.19);
uniform vec3 foam_color : source_color = vec3(0.84, 0.90, 0.92);
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * (0.9 + wind_strength * 0.8);
	VERTEX.y += sin(v_world_pos.x * 0.45 + t) * cos(v_world_pos.z * 0.42 - t * 0.8) * (0.025 + wind_strength * 0.03);
}

void fragment() {
	float t = TIME * (0.5 + wind_strength * 0.4);
	float dx = cos(v_world_pos.x * 0.55 + t * 1.7) * 0.14 + cos(v_world_pos.z * 0.38 - t * 1.2) * 0.08;
	float dz = cos(v_world_pos.z * 0.50 - t * 1.5) * 0.14 + cos(v_world_pos.x * 0.33 + t) * 0.08;
	vec3 world_n = normalize(vec3(dx, 1.0, dz));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float depth_raw = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float water_depth = max(0.0, -view_pos.z + VERTEX.z);

	float depth_blend = clamp(1.0 - exp(-water_depth * 0.45), 0.0, 1.0);
	vec3 base_col = mix(shallow_color, deep_color, depth_blend);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 final_col = mix(base_col, vec3(0.55, 0.68, 0.78), fresnel * 0.5);

	float shore_foam = smoothstep(0.45, 0.03, water_depth) * (0.5 + 0.5 * sin(water_depth * 16.0 - TIME * 2.2));
	final_col = mix(final_col, foam_color, clamp(shore_foam * 0.6, 0.0, 0.7));

	ALBEDO = final_col;
	ROUGHNESS = 0.08;
	METALLIC = 0.05;
	SPECULAR = 0.8;
}
