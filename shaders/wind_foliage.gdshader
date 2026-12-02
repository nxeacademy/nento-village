shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform float wind_strength;
global uniform float rain_wetness;

uniform vec3 base_color : source_color = vec3(0.18, 0.42, 0.14);
uniform vec3 tip_color : source_color = vec3(0.32, 0.58, 0.20);
uniform float sway_scale = 0.18;
uniform float sway_height_start = 0.25;
uniform float roughness_val = 0.72;

varying float v_height;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_height = clamp(VERTEX.y, 0.0, 8.0);
	float bend_factor = max(0.0, VERTEX.y - sway_height_start);
	float phase = world_pos.x * 0.45 + world_pos.z * 0.37;
	float gust = sin(TIME * (1.8 + wind_strength * 2.4) + phase);
	float flutter = cos(TIME * 4.2 + phase * 2.3) * 0.25;
	float sway = (gust + flutter) * sway_scale * (0.3 + wind_strength * 1.4) * bend_factor;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.55;
}

void fragment() {
	float t = clamp(v_height * 0.22, 0.0, 1.0);
	vec3 col = mix(base_color, tip_color, t);
	col *= mix(1.0, 0.78, rain_wetness * 0.6);
	ALBEDO = col;
	ROUGHNESS = mix(roughness_val, 0.28, rain_wetness * 0.55);
	BACKLIGHT = tip_color * 0.25;
}
