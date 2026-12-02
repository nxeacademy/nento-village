shader_type spatial;
// Optimized v1.0.1, hardened v1.0.2 (G5): cheap wind sway for foliage on the
// Mobile renderer.
// - Sway is HARD-CLAMPED: the final XZ displacement vector is rescaled so its
//   length can never exceed 0.35 m, for ANY sway_scale / wind_strength / mesh
//   height. (The v1.0.1 formula alone could reach ~0.40 m at storm wind 1.0
//   with the default sway_scale, despite the old "~0.35 m" comment.)
// - One sin() in vertex, no noise/loops in fragment, BACKLIGHT removed.
// - Serves both existing users (bamboo stalks ~7 m, tree crowns, palm fronds)
//   and the v1.0.2 grass/tree designs: short grass sets sway_height_start=0
//   and color_height≈its blade height (~0.45) so the base→tip gradient spans
//   the blade instead of saturating at 3 m; tall meshes keep the defaults.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform float wind_strength;

uniform vec3 base_color : source_color = vec3(0.18, 0.42, 0.14);
uniform vec3 tip_color : source_color = vec3(0.32, 0.58, 0.20);
uniform float sway_scale = 0.18;
uniform float sway_height_start = 0.25;
// Height (local Y, metres) at which the base→tip colour gradient completes.
// 3.0 = legacy tree/bamboo behaviour; grass tufts should pass ~0.45.
uniform float color_height = 3.0;
uniform float roughness_val = 0.72;

varying float v_height;

void vertex() {
	v_height = clamp(VERTEX.y, 0.0, 3.0);
	float bend = clamp(VERTEX.y - sway_height_start, 0.0, 1.5);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * (1.6 + wind_strength * 2.0) + wp.x * 0.45 + wp.z * 0.37)
		* sway_scale * (0.3 + wind_strength) * bend;
	vec2 disp = vec2(sway, sway * 0.55);
	float disp_len = length(disp);
	if (disp_len > 0.35) {
		disp *= 0.35 / disp_len;
	}
	VERTEX.x += disp.x;
	VERTEX.z += disp.y;
}

void fragment() {
	float t = clamp(v_height / max(color_height, 0.05), 0.0, 1.0);
	ALBEDO = mix(base_color, tip_color, t) * COLOR.rgb;
	ROUGHNESS = roughness_val;
}
