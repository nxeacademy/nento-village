shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// v1.0.2 rewrite (Boss priority #1: kill purple terrain + neon grass).
// Old shader: fbm loop (3-octave value noise) + 2 extra noise evals + 5 texture
// calls + tint multipliers >1.0 (grass_b 1.08, dry 1.25) that clipped into neon,
// and samplers declared filter_linear_mipmap while the textures had NO mipmaps
// generated (mipmaps/generate=false) — undefined/incomplete-texture sampling on
// real Android GPUs, the concrete defect behind the flat purple (0.47,0.47,0.96)
// terrain on device. Textures now generate mipmaps (see assets/textures/*.png.import).
// New shader: exactly 3 texture calls, ONE single-octave value-noise eval for
// macro patchwork (no loop), all vec3 tint multipliers <= 1.0 per component,
// patch variation is mixed toward fixed natural target colours (design spec),
// and distance detail fade is done by mixing toward the grass texture's own
// measured average colour (mipmaps handle the rest of the far blend).

global uniform float rain_wetness;

uniform float detail_level = 1.0; // 0 = Low tier (skips patch mixes + far blend)
uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D dirt_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D asphalt_tex : source_color, repeat_enable, filter_linear_mipmap;

// Natural target colours (linear space; sRGB spec in comments).
// Terrain textures are the CC0 photo textures in assets/textures/external/
// (see assets/THIRD_PARTY_CREDITS.md), wired in by combined_world.gd.
const vec3 GRASS_AVG = vec3(0.062, 0.094, 0.034); // measured grass_ambientcg average, sRGB #475634
const vec3 MEADOW_COL = vec3(0.176, 0.350, 0.072); // between sRGB #6B9647 and #7CA653
const vec3 DRY_COL = vec3(0.340, 0.397, 0.095); // between sRGB #8FA653 and #A8A95C
const vec3 SAND_LO = vec3(0.442, 0.330, 0.170); // sRGB #B09A72
const vec3 SAND_HI = vec3(0.548, 0.421, 0.227); // sRGB #C2AC82
const vec3 ROCK_LO = vec3(0.055, 0.052, 0.048);
const vec3 ROCK_HI = vec3(0.115, 0.108, 0.098);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_splat;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Single octave only — no fbm, no loop.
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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_splat = COLOR;
}

void fragment() {
	// One macro patchwork value drives brightness + meadow/dry patches + sand/rock variation.
	float n_macro = value_noise(v_world_pos.xz * 0.045);
	float macro_bright = 0.84 + 0.30 * n_macro; // spec: 0.84 + 0.30n (scalar)

	// Texture call 1/3: grass, near tiling 1 tile / 4 m.
	vec3 gtex = texture(grass_tex, v_world_pos.xz * 0.25).rgb;
	// Texture call 2/3: dirt (shared by farm blend + dirt roads), 1 tile / 4 m.
	vec3 dtex = texture(dirt_tex, v_world_pos.xz * 0.25).rgb;
	// Texture call 3/3: asphalt (town roads), 1 tile / 4 m.
	vec3 atex = texture(asphalt_tex, v_world_pos.xz * 0.25).rgb;

	// Grass: texture detail preserved via luminance ratio; patch colours are
	// absolute natural targets mixed in, never >1.0 tint multipliers.
	float g_luma = dot(gtex, vec3(0.2126, 0.7152, 0.0722));
	float detail_ratio = clamp(g_luma / 0.083, 0.75, 1.25); // 0.083 = grass_ambientcg avg luma
	vec3 grass_col = gtex;
	if (detail_level > 0.5) {
		float dry_w = smoothstep(0.58, 0.78, n_macro);
		grass_col = mix(grass_col, MEADOW_COL * detail_ratio, (1.0 - dry_w) * 0.25);
		grass_col = mix(grass_col, DRY_COL * detail_ratio, dry_w * 0.35); // dry strength <= 0.35 (spec)
		// Far blend: fade detail toward the texture's own average colour with
		// distance (the 1/32 m far scale is carried by the mip chain).
		float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
		grass_col = mix(grass_col, GRASS_AVG, smoothstep(60.0, 220.0, cam_dist) * 0.7);
	}
	grass_col *= macro_bright;

	// Rock on steep slopes (constant colours, no extra fetch).
	float slope = clamp(1.0 - v_world_normal.y, 0.0, 1.0);
	float rock_mask = smoothstep(0.18, 0.42, slope + (n_macro - 0.5) * 0.14);
	vec3 col = mix(grass_col, mix(ROCK_LO, ROCK_HI, n_macro), rock_mask);

	// Farmland / paddy (splat G): grass blended toward the dirt texture.
	// Tint components all <= 1.0; tint also pulls the pale photo dirt
	// (avg sRGB #949068) back toward the spec dirt range #7A6248-#8F7355.
	vec3 farm_col = mix(grass_col, dtex * vec3(0.88, 0.80, 0.62), 0.55);
	col = mix(col, farm_col, clamp(v_splat.g, 0.0, 1.0));

	// Sandy riverbanks & pond edges (splat B): spec sand range, no fetch.
	vec3 sand_col = mix(SAND_LO, SAND_HI, n_macro);
	col = mix(col, sand_col, clamp(v_splat.b, 0.0, 1.0));

	// Roads (splat R): 0.5 = packed village dirt road, 1.0 = town asphalt.
	float road_val = clamp(v_splat.r, 0.0, 1.0);
	// Tints (all components <= 1.0) grade the photo textures into spec ranges:
	// dirt avg #949068 -> ~#8D7457 (spec #7A6248-#8F7355);
	// asphalt avg #656266 -> ~#494A4D (spec #3A3D40-#4A4D4F).
	vec3 dirt_road = dtex * vec3(0.95, 0.82, 0.72) * macro_bright;
	vec3 asphalt_road = atex * vec3(0.72, 0.74, 0.74) * macro_bright;
	float dirt_w = smoothstep(0.08, 0.45, road_val) * (1.0 - smoothstep(0.55, 0.85, road_val));
	float asp_w = smoothstep(0.55, 0.88, road_val);
	col = mix(col, dirt_road, dirt_w);
	col = mix(col, asphalt_road, asp_w);

	// Rain wetness: simple darkening + smoother surface (no noise mask).
	float wet = clamp(rain_wetness, 0.0, 1.0);
	col *= mix(1.0, 0.70, wet);

	float base_rough = mix(0.93, 0.80, asp_w);
	base_rough = mix(base_rough, 0.86, clamp(v_splat.b, 0.0, 1.0));
	float final_rough = mix(base_rough, 0.35, wet * 0.6);

	ALBEDO = col;
	ROUGHNESS = final_rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.30, 0.60, wet);
}
