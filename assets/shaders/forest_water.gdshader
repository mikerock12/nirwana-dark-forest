shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Stylized dark-forest river water shader for GL Compatibility (GLES3).
// Techniques: 09 Fresnel sky reflection approximation, 10 animated UV distortion & shoreline foam,
// dual scrolling flow ripples, and dynamic raindrop impact rings.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 shallow_color : source_color = vec4(0.11, 0.26, 0.27, 0.86);
uniform vec4 deep_color : source_color = vec4(0.03, 0.10, 0.13, 0.94);
uniform vec3 sky_reflect_color : source_color = vec3(0.45, 0.58, 0.64);
uniform float flow_speed = 0.055;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float daylight : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_world_pos;

float rain_ripples(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	float phase = fract(t * 1.45 + h);
	float d = length(f);
	float ring = smoothstep(0.04, 0.0, abs(d - phase * 0.44)) * (1.0 - phase);
	return ring;
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float wave = sin(wp.z * 0.45 + TIME * 1.6) * 0.025 + cos(wp.x * 0.7 - TIME * 1.2) * 0.015;
	VERTEX.y += wave;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV.x = 0..1 across river width (0 and 1 are banks, 0.5 is center deep channel)
	float edge_dist = min(UV.x, 1.0 - UV.x) * 2.0;
	vec2 world_uv = v_world_pos.xz * 0.065;

	// Dual scrolling noise layers for current & UV distortion (Technique 10 approximation)
	vec2 uv1 = world_uv + vec2(0.0, -TIME * flow_speed);
	vec2 uv2 = world_uv * 1.65 + vec2(TIME * 0.015, -TIME * flow_speed * 1.35);
	vec3 n1 = texture(noise_tex, uv1).rgb;
	vec3 n2 = texture(noise_tex, uv2).rgb;
	float h_center = (n1.r + n2.g) * 0.5;
	float h_dx = (texture(noise_tex, uv1 + vec2(0.012, 0.0)).r + texture(noise_tex, uv2 + vec2(0.012, 0.0)).g) * 0.5;
	float h_dz = (texture(noise_tex, uv1 + vec2(0.0, 0.012)).r + texture(noise_tex, uv2 + vec2(0.0, 0.012)).g) * 0.5;

	// Raindrop ripples when raining
	float rain_r = 0.0;
	if (rain_intensity > 0.05) {
		rain_r = rain_ripples(v_world_pos.xz * 1.35, TIME) * 0.6 + rain_ripples(v_world_pos.xz * 2.2 + 7.3, TIME * 1.15) * 0.4;
		rain_r *= rain_intensity;
	}

	// Perturbed water normal
	vec3 nrm = normalize(vec3((h_center - h_dx) * 3.8 + rain_r * 0.25, 1.0, (h_center - h_dz) * 3.8 + rain_r * 0.25));
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);

	// Fresnel reflection approximation (Technique 09)
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);
	vec3 water_base = mix(shallow_color.rgb, deep_color.rgb, smoothstep(0.05, 0.58, edge_dist));
	// Subtle distorted riverbed caustics/streaks near shallow edges
	water_base += vec3(0.04, 0.08, 0.07) * (h_center - 0.4) * (1.0 - edge_dist) * (0.35 + 0.65 * daylight);

	vec3 refl = sky_reflect_color * mix(0.24, 0.92, daylight);
	vec3 col = mix(water_base, refl, clamp(fresnel * 0.78 + 0.06, 0.0, 0.85));

	// Shoreline foam + rain splash shimmer
	float foam = smoothstep(0.22, 0.02, edge_dist + (h_center - 0.5) * 0.14);
	col = mix(col, vec3(0.76, 0.84, 0.85) * mix(0.28, 0.95, daylight), foam * 0.55);
	col += vec3(0.55, 0.68, 0.75) * rain_r * 0.35 * (0.35 + 0.65 * daylight);

	ALBEDO = col;
	ROUGHNESS = mix(0.08, 0.24, foam * 0.6 + rain_r * 0.3);
	METALLIC = 0.08;
	SPECULAR = 0.82;
	ALPHA = clamp(mix(shallow_color.a, deep_color.a, smoothstep(0.0, 0.45, edge_dist)) + fresnel * 0.14 + foam * 0.12, 0.55, 0.97);
}
