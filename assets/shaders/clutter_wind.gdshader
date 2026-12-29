shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Vertex-colored ground clutter (grass, ferns, leaves, pebbles, twigs, mushrooms) with gentle wind sway.

uniform vec4 snow_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float wind_strength : hint_range(0.0, 1.5) = 0.35;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	if (wind_strength > 0.001 && VERTEX.y > 0.08) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float phase = TIME * 2.4 + wp.x * 0.55 + wp.z * 0.48;
		float factor = clamp((VERTEX.y - 0.06) / 0.45, 0.0, 1.4);
		VERTEX.x += sin(phase) * 0.055 * factor * wind_strength;
		VERTEX.z += cos(phase * 0.8 + 0.5) * 0.04 * factor * wind_strength;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * snow_tint.rgb * mix(1.0, 0.78, wetness * 0.65);
	ROUGHNESS = mix(0.94, 0.48, wetness);
	SPECULAR = mix(0.22, 0.50, wetness);
}
