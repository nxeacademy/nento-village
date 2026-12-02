shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float rain_wetness;

uniform float detail_level = 1.0; // 0 = Low tier (fewer noise evals)
uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D dirt_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D asphalt_tex : source_color, repeat_enable, filter_linear_mipmap;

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
	vec2 uv_mid = v_world_pos.xz * 0.16;
	vec2 uv_micro = v_world_pos.xz * 0.65;
	float n_macro = fbm(uv_macro);
	float n_mid = value_noise(uv_mid * 3.0); // was a 2nd fbm (3 evals) — now 1
	float n_micro = value_noise(uv_micro);
	// Fade fine detail with distance to stop mobile shimmer.
	float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
	float micro_amt = clamp(1.0 - cam_dist / 90.0, 0.15, 1.0);

	// Grass: real grass image texture at two scales, tinted by patchwork
	// noise (lush / sunlit / dry meadow), fake AO in the noise valleys.
	vec3 gtex = texture(grass_tex, v_world_pos.xz * 0.055).rgb;
	vec3 gtex_far = texture(grass_tex, v_world_pos.xz * 0.011 + 0.37).rgb;
	vec3 grass_a = vec3(0.62, 0.78, 0.45);
	vec3 grass_b = vec3(0.95, 1.08, 0.62);
	vec3 grass_dry = vec3(1.25, 1.18, 0.62);
	vec3 tint = mix(grass_a, grass_b, n_mid);
	float dry_mask = smoothstep(0.58, 0.78, n_macro); // reuse — was a 3rd fbm
	tint = mix(tint, grass_dry, dry_mask * 0.5);
	vec3 grass_col = mix(gtex, gtex_far * 1.15, 0.45) * tint;
	grass_col *= 0.80 + 0.38 * n_macro;
	if (detail_level > 0.5) { grass_col *= 1.0 + (n_micro - 0.5) * 0.22 * micro_amt; }

	// Rock cliff on steep slopes
	vec3 rock_col = mix(vec3(0.26, 0.25, 0.24), vec3(0.38, 0.36, 0.33), n_micro);
	float slope = clamp(1.0 - v_world_normal.y, 0.0, 1.0);
	float rock_mask = smoothstep(0.18, 0.42, slope + (n_macro - 0.5) * 0.14);
	vec3 col = mix(grass_col, rock_col, rock_mask);

	// Farmland / Paddy: grass texture blended toward wet dirt texture
	vec3 farm_col = mix(grass_col * vec3(0.9, 1.05, 0.7), texture(dirt_tex, v_world_pos.xz * 0.06).rgb * vec3(0.75, 0.85, 0.55), 0.45 + 0.3 * n_micro);
	col = mix(col, farm_col, clamp(v_splat.g, 0.0, 1.0));

	// Sandy riverbanks & muddy pond edges
	vec3 sand_col = mix(vec3(0.46, 0.40, 0.29), vec3(0.35, 0.29, 0.21), n_macro);
	col = mix(col, sand_col, clamp(v_splat.b, 0.0, 1.0));

	// Road blends: 0.5 = warm packed village dirt road, 1.0 = valley town asphalt
	float road_val = clamp(v_splat.r, 0.0, 1.0);
	vec3 dirt_road = texture(dirt_tex, v_world_pos.xz * 0.07).rgb * (0.85 + 0.35 * n_mid);
	vec3 asphalt_road = texture(asphalt_tex, v_world_pos.xz * 0.07).rgb * (0.85 + 0.3 * n_micro);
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

	ALBEDO = col;
	ROUGHNESS = final_rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.32, 0.75, wet);
}
