shader_type spatial;
// v1.0.2 (G5): natural water rework.
// Why the old shader read as a white/icy sheet (pond) / flat cyan slab (river):
//   SPECULAR 0.8 + ROUGHNESS 0.08 turned the sun into a broad mirror glare,
//   fresnel mixed up to 50% toward a pale sky colour at grazing angles, and
//   depth-based foam whitened everything shallower than 0.45 m.
// Fixes:
//   - Deep blue-green albedo, SPECULAR 0.35, ROUGHNESS 0.35.
//   - Fresnel-to-sky capped at 22% (was 50%).
//   - Foam ONLY as a thin animated ring at the pond/lake shoreline plus a
//     faint wave-crest sparkle (<=6%) elsewhere — no broad whitening.
//   - Depth texture REMOVED: hint_depth_texture + INV_PROJECTION_MATRIX
//     depth reconstruction is a Mobile-renderer compatibility risk
//     (design-watch 4) and the water plane is a single flat sheet, so depth
//     is now approximated analytically: radial falloff for the two round
//     water bodies (centres/radii mirror WorldTerrainData), mid-depth
//     elsewhere (river/creek). No SCREEN_UV / depth reads at all.
//   - Analytic waves kept (vertex + normal) — a handful of sin/cos, no
//     textures, no loops: cheap on mobile GPUs.
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

global uniform float wind_strength;

uniform vec3 shallow_color : source_color = vec3(0.10, 0.38, 0.34);
uniform vec3 deep_color : source_color = vec3(0.02, 0.14, 0.19);
uniform vec3 sky_tint : source_color = vec3(0.32, 0.52, 0.66);
uniform vec3 foam_color : source_color = vec3(0.82, 0.89, 0.90);

// Round water bodies, mirroring WorldTerrainData (POND_CENTER/POND_RADIUS,
// LAKE_CENTER/LAKE_RADIUS). The terrain crosses WATER_LEVEL at ~0.85 * R,
// which is also what WorldTerrainData.get_splat() uses as its water edge.
const vec2 POND_CENTER = vec2(155.0, 225.0);
const float POND_RADIUS = 54.0;
const vec2 LAKE_CENTER = vec2(-215.0, 42.0);
const float LAKE_RADIUS = 62.0;
const float SHORE_FRAC = 0.85;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * (0.9 + wind_strength * 0.8);
	VERTEX.y += sin(v_world_pos.x * 0.45 + t) * cos(v_world_pos.z * 0.42 - t * 0.8) * (0.025 + wind_strength * 0.03);
}

// Returns vec2(depth_factor 0=shallow..1=deep, shore_ring 0..1) for a round
// water body, or vec2(-1, 0) when the point is outside it.
vec2 round_body(vec2 p, vec2 center, float radius) {
	float d = distance(p, center);
	if (d > radius * 1.05) {
		return vec2(-1.0, 0.0);
	}
	float frac = d / radius;
	// Deep in the middle, shallow toward the waterline (~0.85R).
	float depth_f = clamp((SHORE_FRAC - frac) / SHORE_FRAC, 0.0, 1.0);
	depth_f = depth_f * depth_f * (3.0 - 2.0 * depth_f);
	// Thin foam ring hugging the waterline: ~2 m wide, gently pulsing and
	// broken up by an angular sin so it never reads as a solid white band.
	float band = 1.0 - clamp(abs(d - SHORE_FRAC * radius) / 2.0, 0.0, 1.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 1.4 - d * 0.9);
	float breakup = 0.65 + 0.35 * sin(atan(p.y - center.y, p.x - center.x) * 9.0 + TIME * 0.7);
	return vec2(depth_f, band * band * pulse * breakup);
}

void fragment() {
	float t = TIME * (0.5 + wind_strength * 0.4);
	float dx = cos(v_world_pos.x * 0.55 + t * 1.7) * 0.12 + cos(v_world_pos.z * 0.38 - t * 1.2) * 0.07;
	float dz = cos(v_world_pos.z * 0.50 - t * 1.5) * 0.12 + cos(v_world_pos.x * 0.33 + t) * 0.07;
	vec3 world_n = normalize(vec3(dx, 1.0, dz));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Analytic depth: river/creek default to a mid depth; pond/lake use
	// their radial falloff (whichever body claims the point more deeply).
	float depth_f = 0.55;
	float shore = 0.0;
	vec2 pond = round_body(v_world_pos.xz, POND_CENTER, POND_RADIUS);
	if (pond.x >= 0.0) {
		depth_f = pond.x;
		shore = pond.y;
	}
	vec2 lake = round_body(v_world_pos.xz, LAKE_CENTER, LAKE_RADIUS);
	if (lake.x >= 0.0 && lake.x < depth_f) {
		depth_f = lake.x;
		shore = lake.y;
	}

	// Slow large-scale tonal drift so open water (esp. the river) is not one
	// flat colour, without any texture fetch.
	float drift = sin(v_world_pos.x * 0.021 + t * 0.35) * sin(v_world_pos.z * 0.017 - t * 0.27);
	depth_f = clamp(depth_f + drift * 0.10, 0.0, 1.0);

	vec3 base_col = mix(shallow_color, deep_color, depth_f);

	// Fresnel to sky, capped at 22% (was 50% toward a paler colour).
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 final_col = mix(base_col, sky_tint, fresnel * 0.22);

	// Foam: thin shoreline ring only (max 35% mix right at the waterline),
	// plus a faint animated crest sparkle everywhere else (max 6%).
	float crest = smoothstep(0.965, 1.0, sin(v_world_pos.x * 1.35 + t * 2.1) * sin(v_world_pos.z * 1.15 - t * 1.7));
	final_col = mix(final_col, foam_color, clamp(shore * 0.35 + crest * 0.06, 0.0, 0.38));

	ALBEDO = final_col;
	ROUGHNESS = 0.35;
	METALLIC = 0.0;
	SPECULAR = 0.35;
}
