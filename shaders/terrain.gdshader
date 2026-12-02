shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float rain_wetness;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_splat;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * value_noise(p);
		p *= 2.07;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_splat = COLOR;
}

void fragment() {
	vec2 uv_macro = v_world_pos.xz * 0.045;
	vec2 uv_micro = v_world_pos.xz * 0.65;
	float n_macro = fbm(uv_macro);
	float n_micro = value_noise(uv_micro);

	// Grass base (varies across sunlit valley greens)
	vec3 grass_a = vec3(0.16, 0.30, 0.11);
	vec3 grass_b = vec3(0.24, 0.38, 0.14);
	vec3 grass_col = mix(grass_a, grass_b, n_macro) * (0.85 + 0.30 * n_micro);

	// Rock cliff on steep slopes
	vec3 rock_col = mix(vec3(0.26, 0.25, 0.24), vec3(0.38, 0.36, 0.33), n_micro);
	float slope = clamp(1.0 - v_world_normal.y, 0.0, 1.0);
	float rock_mask = smoothstep(0.18, 0.42, slope + (n_macro - 0.5) * 0.14);
	vec3 col = mix(grass_col, rock_col, rock_mask);

	// Farmland / Paddy lush fertile soil
	vec3 farm_col = mix(vec3(0.22, 0.26, 0.11), vec3(0.32, 0.38, 0.14), n_micro);
	col = mix(col, farm_col, clamp(v_splat.g, 0.0, 1.0));

	// Sandy riverbanks & muddy pond edges
	vec3 sand_col = mix(vec3(0.46, 0.40, 0.29), vec3(0.35, 0.29, 0.21), n_macro);
	col = mix(col, sand_col, clamp(v_splat.b, 0.0, 1.0));

	// Road blends: 0.5 = warm packed village dirt road, 1.0 = valley town asphalt
	float road_val = clamp(v_splat.r, 0.0, 1.0);
	vec3 dirt_road = mix(vec3(0.42, 0.31, 0.20), vec3(0.50, 0.38, 0.25), n_micro);
	vec3 asphalt_road = mix(vec3(0.14, 0.15, 0.16), vec3(0.19, 0.20, 0.21), n_micro);
	float dirt_w = smoothstep(0.08, 0.45, road_val) * (1.0 - smoothstep(0.55, 0.85, road_val));
	float asp_w = smoothstep(0.55, 0.88, road_val);
	col = mix(col, dirt_road, dirt_w);
	col = mix(col, asphalt_road, asp_w);

	// Wetness darkening & puddle gloss during monsoon rain
	float wet = clamp(rain_wetness, 0.0, 1.0);
	float puddle = smoothstep(0.52, 0.78, n_macro) * wet * (1.0 - rock_mask);
	col *= mix(1.0, 0.68, wet * 0.75);

	float base_rough = mix(0.92, 0.78, asp_w);
	base_rough = mix(base_rough, 0.86, clamp(v_splat.b, 0.0, 1.0));
	float final_rough = mix(base_rough, 0.16, clamp(wet * 0.45 + puddle * 0.65, 0.0, 1.0));

	// Micro bump normal perturbation
	float dx = value_noise(uv_micro + vec2(0.08, 0.0)) - n_micro;
	float dz = value_noise(uv_micro + vec2(0.0, 0.08)) - n_micro;
	vec3 bump = normalize(vec3(-dx * 0.45, 1.0, -dz * 0.45));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(bump, 0.0)).xyz, 0.35));

	ALBEDO = col;
	ROUGHNESS = final_rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.32, 0.75, wet);
}
