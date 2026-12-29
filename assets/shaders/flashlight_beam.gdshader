shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
// Simulated volumetric flashlight dust/fog cone for GL Compatibility (GLES3).
// Technique 13 (approximation): soft Fresnel edge fade + axial attenuation, zero volumetric pass cost.

uniform vec4 beam_color : source_color = vec4(1.0, 0.88, 0.65, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.16;

void fragment() {
	// UV.y goes from 0 (tip near lens) to 1 (far wide end of cone)
	float axial = smoothstep(0.0, 0.08, UV.y) * pow(1.0 - clamp(UV.y, 0.0, 1.0), 1.45);
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.35);
	float alpha = axial * edge * intensity;
	ALBEDO = beam_color.rgb * alpha;
	ALPHA = alpha;
}
