shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_disabled;
// Distant pine tree geometry-cutout impostor shader for GL Compatibility (GLES3).
// Technique 23: 100% OPAQUE (zero discard, full Early-Z), vertex-colored stylized pine cutout!

uniform vec4 season_tint : source_color = vec4(0.90, 0.72, 0.52, 1.0);
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 col = COLOR.rgb * season_tint.rgb;
	// Subtle snow frosting on upper tiers (UV.y = 0 at top, 1 at base)
	float crown_mask = smoothstep(0.22, 0.72, 1.0 - UV.y);
	col = mix(col, vec3(0.84, 0.88, 0.92), crown_mask * snow_cover * 0.62);
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
