shader_type sky;

uniform float daylight = 1.0;
uniform float storm = 0.0;
uniform vec3 day_top : source_color = vec3(0.18, 0.38, 0.56);
uniform vec3 day_horizon : source_color = vec3(0.72, 0.75, 0.67);
uniform vec3 night_top : source_color = vec3(0.005, 0.012, 0.035);
uniform vec3 night_horizon : source_color = vec3(0.055, 0.085, 0.12);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void sky() {
	float elevation = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 top = mix(night_top, day_top, daylight);
	vec3 horizon = mix(night_horizon, day_horizon, daylight);
	vec3 color = mix(horizon, top, pow(elevation, 0.45));
	vec2 cell = floor((EYEDIR.xz / max(0.08, EYEDIR.y + 0.2)) * 280.0);
	float star = step(0.994, hash(cell)) * (1.0 - daylight) * smoothstep(0.05, 0.35, EYEDIR.y);
	float twinkle = 0.65 + 0.35 * sin(TIME * 1.7 + hash(cell) * 12.0);
	color += vec3(star * twinkle) * (1.0 - storm);
	color = mix(color, color * vec3(0.48, 0.55, 0.62), storm * 0.72);
	COLOR = color;
}
