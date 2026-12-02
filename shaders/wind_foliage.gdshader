shader_type spatial;
// Optimized v1.0.1: cheap wind sway for foliage on the Mobile renderer.
// - Sway is CLAMPED (max ~0.35 m) no matter how tall the mesh is, so vertex
//   displacement can never stretch foliage into spikes.
// - One sin() in vertex, no noise/loops in fragment, BACKLIGHT removed.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform float wind_strength;

uniform vec3 base_color : source_color = vec3(0.18, 0.42, 0.14);
uniform vec3 tip_color : source_color = vec3(0.32, 0.58, 0.20);
uniform float sway_scale = 0.18;
uniform float sway_height_start = 0.25;
uniform float roughness_val = 0.72;

varying float v_height;

void vertex() {
	v_height = clamp(VERTEX.y, 0.0, 3.0);
	float bend = clamp(VERTEX.y - sway_height_start, 0.0, 1.5);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * (1.6 + wind_strength * 2.0) + wp.x * 0.45 + wp.z * 0.37)
		* sway_scale * (0.3 + wind_strength) * bend;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.55;
}

void fragment() {
	float t = clamp(v_height * 0.3, 0.0, 1.0);
	ALBEDO = mix(base_color, tip_color, t) * COLOR.rgb;
	ROUGHNESS = roughness_val;
}
