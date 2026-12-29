shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Forest terrain shader for GL Compatibility (GLES3).
// Techniques: 01 world-space procedural noise anti-tiling, 02 normal maps, 04 wetness/puddles roughness,
// 08 subtle cavity AO, slope cliff rock blending, riverbank mud, organic snow blanket, distance normal fade.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise_tex : filter_linear_mipmap, repeat_enable;

uniform vec4 season_tint : source_color = vec4(0.92, 0.88, 0.78, 1.0);
uniform float uv_scale = 220.0;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.82;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
uniform float enable_procedural_noise : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_cam_dist;

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = wp.xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_cam_dist = length((INV_VIEW_MATRIX[3].xyz) - wp.xyz);
}

void fragment() {
	vec2 tiled_uv = UV * uv_scale;
	vec2 macro_uv = v_world_pos.xz * 0.014;
	vec2 micro_uv = v_world_pos.xz * 0.055;

	float m_noise = texture(macro_noise_tex, macro_uv).r;
	float s_noise = texture(macro_noise_tex, micro_uv).g;
	float puddle_noise = texture(macro_noise_tex, v_world_pos.xz * 0.045 + vec2(0.37, 0.61)).b;

	vec3 floor_col = texture(albedo_tex, tiled_uv).rgb;
	vec3 floor_nrm = texture(normal_tex, tiled_uv).rgb;
	if (enable_procedural_noise > 0.5) {
		vec3 floor_col2 = texture(albedo_tex, tiled_uv * 0.53 + vec2(0.31, 0.73)).rgb;
		floor_col = mix(floor_col, floor_col2, m_noise * 0.42);
		// Balanced world-space organic variation (centered around 1.0 so night never crushes to black)
		vec3 moss_tint = vec3(0.90, 1.08, 0.82);
		vec3 earth_tint = vec3(1.06, 0.94, 0.80);
		vec3 patch_col = mix(earth_tint, moss_tint, smoothstep(0.30, 0.70, m_noise));
		floor_col *= mix(vec3(1.0), patch_col * (0.90 + s_noise * 0.22), 0.72);
	}
	floor_col *= COLOR.rgb * season_tint.rgb;

	// Steep slope cliff rock blending (eliminates vertical UV stretching on perimeter cliffs & hills)
	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
	float rock_mask = smoothstep(0.18, 0.44, slope + (m_noise - 0.5) * 0.14);
	vec2 cliff_uv = vec2(v_world_pos.x + v_world_pos.z, v_world_pos.y) * 0.14;
	vec3 rock_col = texture(rock_tex, cliff_uv).rgb * vec3(0.76, 0.78, 0.74) * (0.86 + m_noise * 0.28);
	vec3 rock_nrm = texture(rock_normal_tex, cliff_uv).rgb;

	vec3 albedo = mix(floor_col, rock_col, rock_mask);
	vec3 nrm = mix(floor_nrm, rock_nrm, rock_mask);

	// Riverbank wet mud transition strictly along the two rivers (x ≈ ±175 m)
	float river_band = 1.0 - smoothstep(14.0, 28.0, abs(abs(v_world_pos.x) - 175.0));
	float bank_mud = (1.0 - smoothstep(-1.15, -0.25, v_world_pos.y)) * river_band;
	albedo = mix(albedo, albedo * vec3(0.62, 0.58, 0.50), bank_mud * 0.65);

	// Rain wetness & glossy puddles in flat micro-depressions
	float flat_area = smoothstep(0.22, 0.04, slope);
	float puddle = smoothstep(0.56, 0.76, puddle_noise) * wetness * flat_area * (1.0 - snow_cover);
	float damp = max(wetness * 0.85, bank_mud * 0.85);
	albedo *= mix(1.0, 0.74, clamp(damp * 0.6 + puddle * 0.4, 0.0, 0.75));

	// Organic snow accumulation on flatter & higher areas
	float snow_mask = smoothstep(0.15, 0.75, snow_cover * 1.25 - slope * 0.65 + (m_noise - 0.45) * 0.35) * snow_cover;
	albedo = mix(albedo, vec3(0.86, 0.90, 0.94) * (0.90 + s_noise * 0.12), snow_mask * 0.92);

	// Roughness & specular: dry soil is matte, puddles are glossy, snow has soft sheen
	float rough = mix(0.95, 0.46, damp);
	rough = mix(rough, 0.12, puddle);
	rough = mix(rough, 0.80, snow_mask);

	// Distance fade of high-frequency normal map to eliminate distant aliasing/shimmer
	float dist_fade = 1.0 - smoothstep(26.0, 82.0, v_cam_dist);
	float final_nrm_scale = normal_strength * mix(0.20, 1.0, dist_fade) * (1.0 - puddle * 0.85);

	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = mix(0.18, 0.68, max(damp * 0.45, puddle));
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = final_nrm_scale;
	AO = mix(0.84, 1.0, clamp(0.45 + s_noise * 0.55 - rock_mask * 0.10, 0.0, 1.0));
}
