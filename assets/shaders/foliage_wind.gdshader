shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Stylized tree foliage shader for GL Compatibility (GLES3).
// Techniques: vertex wind sway (anchored at trunk base), simulated backlit foliage translucency (11 approx),
// seasonal tinting, and subtle upward-facing snow accumulation.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 season_tint : source_color = vec4(0.90, 0.72, 0.52, 1.0);
uniform float wind_strength : hint_range(0.0, 1.5) = 0.35;
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
uniform float translucency : hint_range(0.0, 1.0) = 0.28;
uniform vec3 backlight_color : source_color = vec3(0.58, 0.66, 0.36);

varying vec3 v_world_normal;
varying float v_height;

void vertex() {
	v_height = max(VERTEX.y, 0.0);
	if (wind_strength > 0.001 && v_height > 0.25) {
		vec3 origin = MODEL_MATRIX[3].xyz;
		float phase = TIME * 1.45 + origin.x * 0.19 + origin.z * 0.17;
		float bend = pow(clamp((v_height - 0.25) / 2.6, 0.0, 1.5), 1.6);
		float sway_x = sin(phase) * 0.095 + sin(phase * 2.3 + 1.1) * 0.03;
		float sway_z = cos(phase * 0.85 + 0.7) * 0.07;
		VERTEX.x += sway_x * bend * wind_strength;
		VERTEX.z += sway_z * bend * wind_strength;
	}
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	vec3 col = tex * season_tint.rgb;

	// Frost/snow settles gently on upward-facing pine boughs (ignore brown lower trunk)
	float up_mask = smoothstep(0.45, 0.85, v_world_normal.y) * smoothstep(0.65, 1.4, v_height);
	col = mix(col, vec3(0.86, 0.90, 0.94), up_mask * snow_cover * 0.85);

	// Subtle ground-to-crown ambient occlusion gradient
	float ao = mix(0.74, 1.0, smoothstep(0.0, 1.5, v_height));

	ALBEDO = col;
	ROUGHNESS = mix(0.86, 0.72, up_mask * snow_cover);
	SPECULAR = 0.25;
	AO = ao;
	if (translucency > 0.01) {
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
		// Simulated backlit foliage translucency (only on upper green boughs)
		float foliage_mask = smoothstep(0.55, 1.1, v_height);
		EMISSION = backlight_color * col * rim * translucency * foliage_mask * 0.45;
	}
}
