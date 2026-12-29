shader_type sky;
// Fast procedural survival horror sky for GL Compatibility (GLES3).
// Optimized for integrated GPUs & mobile: 2-octave drifting clouds, crisp 3D spherical starfield
// (zero grid moire), sun/moon atmospheric halo, dusk/dawn scattering, and horizon mist blend.

uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform float twilight : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_dir = vec3(0.0, 0.7, -0.7);
uniform vec3 moon_dir = vec3(0.0, -0.7, 0.7);
uniform vec3 day_top : source_color = vec3(0.16, 0.34, 0.52);
uniform vec3 day_horizon : source_color = vec3(0.66, 0.72, 0.68);
uniform vec3 dusk_horizon : source_color = vec3(0.74, 0.36, 0.22);
uniform vec3 night_top : source_color = vec3(0.008, 0.018, 0.042);
uniform vec3 night_horizon : source_color = vec3(0.048, 0.078, 0.115);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float star_layer(vec3 dir, float scale) {
	vec3 p = dir * scale;
	vec3 id = floor(p);
	vec3 f = fract(p) - 0.5;
	vec3 rnd = hash33(id);
	if (rnd.x < 0.962) return 0.0;
	float d = length(f - (rnd - 0.5) * 0.62);
	float core = smoothstep(mix(0.045, 0.115, rnd.y), 0.0, d);
	float twinkle = 0.70 + 0.30 * sin(TIME * (1.3 + rnd.z * 2.5) + rnd.y * 40.0);
	return core * twinkle * (0.55 + 0.45 * rnd.z);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = clamp(dir.y, 0.0, 1.0);
	vec3 top = mix(night_top, day_top, daylight);
	vec3 hor = mix(night_horizon, day_horizon, daylight);
	hor = mix(hor, dusk_horizon, twilight * (1.0 - storm * 0.65));
	vec3 col = mix(hor, top, pow(elev, 0.48));

	vec3 sdir = normalize(sun_dir);
	float sun_dot = max(dot(dir, sdir), 0.0);
	float sun_glow = pow(sun_dot, 8.0) * 0.30 + pow(sun_dot, 64.0) * 0.45;
	float sun_disc = smoothstep(0.9988, 0.9995, sun_dot) * 1.35;
	vec3 sun_col = mix(vec3(1.0, 0.52, 0.24), vec3(1.0, 0.95, 0.82), daylight);
	col += sun_col * (sun_glow + sun_disc) * daylight * (1.0 - storm * 0.8);

	vec3 mdir = normalize(moon_dir);
	float moon_dot = max(dot(dir, mdir), 0.0);
	float moon_halo = pow(moon_dot, 14.0) * 0.18 + pow(moon_dot, 96.0) * 0.22;
	col += vec3(0.42, 0.58, 0.78) * moon_halo * (1.0 - daylight) * (1.0 - storm * 0.6);

	float night_mask = (1.0 - daylight) * (1.0 - storm * 0.85) * smoothstep(0.04, 0.24, dir.y);
	if (night_mask > 0.01) {
		float stars = star_layer(dir, 64.0);
		col += vec3(0.84, 0.91, 1.0) * stars * night_mask;
	}

	if (dir.y > 0.01) {
		vec2 uv = dir.xz / (dir.y + 0.24);
		vec2 drift = vec2(TIME * 0.008, TIME * 0.004);
		float n1 = vnoise(uv * 1.4 + drift);
		float n2 = vnoise(uv * 3.1 - drift * 1.3 + vec2(4.2, 7.1));
		float cover = mix(0.56, 0.28, storm);
		float cloud_mask = smoothstep(cover, cover + 0.32, n1 * 0.65 + n2 * 0.35) * smoothstep(0.01, 0.16, dir.y);
		vec3 cloud_day = mix(vec3(0.46, 0.52, 0.56), vec3(0.88, 0.90, 0.88), n2);
		cloud_day = mix(cloud_day, vec3(0.86, 0.52, 0.34), twilight * 0.65);
		vec3 cloud_night = mix(vec3(0.03, 0.05, 0.08), vec3(0.11, 0.16, 0.22), n2 + moon_halo * 0.8);
		vec3 cloud_col = mix(cloud_night, cloud_day, daylight);
		cloud_col = mix(cloud_col, cloud_col * vec3(0.52, 0.58, 0.64), storm * 0.65);
		col = mix(col, cloud_col, cloud_mask * mix(0.50, 0.86, storm));
	}

	float mist_band = pow(1.0 - elev, 5.0);
	vec3 mist_col = mix(night_horizon, day_horizon, daylight) * mix(1.0, 0.68, storm);
	col = mix(col, mist_col, mist_band * 0.55);

	COLOR = col;
}
