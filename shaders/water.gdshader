shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

global uniform float wind_strength;

uniform vec3 shallow_color : source_color = vec3(0.14, 0.42, 0.39);
uniform vec3 deep_color : source_color = vec3(0.05, 0.16, 0.19);
uniform vec3 foam_color : source_color = vec3(0.84, 0.90, 0.92);
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float wave_noise(vec2 p) {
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
	float t = TIME * (0.9 + wind_strength * 0.8);
	float ripple = sin(v_world_pos.x * 0.45 + t) * cos(v_world_pos.z * 0.42 - t * 0.8);
	VERTEX.y += ripple * (0.025 + wind_strength * 0.035);
}

void fragment() {
	float t = TIME * (0.35 + wind_strength * 0.4);
	vec2 uv1 = v_world_pos.xz * 0.35 + vec2(t * 0.22, t * 0.16);
	vec2 uv2 = v_world_pos.xz * 0.62 - vec2(t * 0.18, -t * 0.25);

	float w1 = wave_noise(uv1);
	float w2 = wave_noise(uv2);
	float h = (w1 + w2) * 0.5;

	float dx = wave_noise(uv1 + vec2(0.08, 0.0)) - w1 + (wave_noise(uv2 + vec2(0.08, 0.0)) - w2);
	float dz = wave_noise(uv1 + vec2(0.0, 0.08)) - w1 + (wave_noise(uv2 + vec2(0.0, 0.08)) - w2);
	vec3 world_n = normalize(vec3(-dx * 0.65, 1.0, -dz * 0.65));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Depth calculation from depth buffer
	float depth_raw = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float water_depth = max(0.0, -view_pos.z + VERTEX.z);

	float depth_blend = clamp(1.0 - exp(-water_depth * 0.45), 0.0, 1.0);
	vec3 base_col = mix(shallow_color, deep_color, depth_blend);

	// Fresnel reflection boost
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	vec3 sky_refl = vec3(0.55, 0.68, 0.78);
	vec3 final_col = mix(base_col, sky_refl, fresnel * 0.55);

	// Shoreline & ripple foam
	float shore_foam = smoothstep(0.45, 0.03, water_depth) * (0.45 + 0.55 * sin(water_depth * 18.0 - TIME * 2.5 + h * 4.0));
	final_col = mix(final_col, foam_color, clamp(shore_foam * 0.65, 0.0, 0.75));

	vec3 under = texture(screen_tex, SCREEN_UV + world_n.xz * 0.015).rgb;
	ALBEDO = mix(under * shallow_color * 1.35, final_col, clamp(0.48 + depth_blend * 0.45 + fresnel * 0.2, 0.0, 0.96));
	ROUGHNESS = 0.06;
	METALLIC = 0.08;
	SPECULAR = 0.85;
}
