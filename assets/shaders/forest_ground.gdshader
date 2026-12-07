shader_type spatial;
render_mode cull_back;

uniform vec3 ground_a : source_color = vec3(0.16, 0.24, 0.12);
uniform vec3 ground_b : source_color = vec3(0.30, 0.27, 0.17);
uniform vec3 path_color : source_color = vec3(0.30, 0.25, 0.18);
uniform float wetness = 0.0;
uniform float snow_amount = 0.0;
varying vec3 world_position;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x), mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), f.x), f.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = noise(world_position.xz * 0.16) * 0.65 + noise(world_position.xz * 1.8) * 0.35;
	vec3 base = mix(ground_a, ground_b, n);
	float trail = 1.0 - smoothstep(1.2, 3.0, abs(world_position.x + 24.0 + sin(world_position.z * 0.025) * 3.0));
	base = mix(base, path_color, trail * 0.7);
	base = mix(base, vec3(0.76, 0.82, 0.88), snow_amount * smoothstep(0.18, 0.65, n));
	ALBEDO = base * 0.55;
	ROUGHNESS = mix(0.94, 0.28, wetness);
	SPECULAR = mix(0.22, 0.62, wetness);
}
