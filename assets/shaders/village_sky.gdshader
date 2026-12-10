// Village sky (Stage 11): colour gradient, sun disc, moon with phases, stars and clouds.
// Every uniform is driven by src/world/day_night_cycle.gd; directions point *to* the body.
shader_type sky;

uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_direction = vec3(0.0, -1.0, 0.0);
// 0 at night, 1 at noon; twilight is the smoothed version used for colours.
uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform float twilight : hint_range(0.0, 1.0) = 1.0;
// 0 = new moon, 0.5 = full moon.
uniform float moon_phase : hint_range(0.0, 1.0) = 0.5;
uniform float star_rotation = 0.0;

uniform vec3 day_top : source_color = vec3(0.30, 0.52, 0.90);
uniform vec3 day_horizon : source_color = vec3(0.72, 0.82, 0.92);
uniform vec3 night_top : source_color = vec3(0.008, 0.015, 0.05);
uniform vec3 night_horizon : source_color = vec3(0.04, 0.06, 0.11);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.45, 0.18);
uniform vec3 ground_color : source_color = vec3(0.22, 0.24, 0.20);

uniform float sun_size = 0.9995;
uniform float moon_radius = 0.035;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.45;
uniform float cloud_speed = 0.004;
uniform float cloud_scale = 1.6;
uniform float star_density : hint_range(0.0, 1.0) = 0.08;
// Stage 19: 0 clear, 1 raining. Greys the clouds and covers the sky with an overcast layer.
uniform float rain : hint_range(0.0, 1.0) = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 hash33(vec3 p3) {
	p3 = fract(p3 * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yxx) * p3.zyx);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p, int octaves) {
	float total = 0.0;
	float weight = 0.5;
	for (int i = 0; i < octaves; i++) {
		total += value_noise(p) * weight;
		p = p * 2.03 + vec2(17.1, 9.7);
		weight *= 0.5;
	}
	return total;
}

// Rotates v around a unit axis by angle (Rodrigues).
vec3 rotate_axis(vec3 v, vec3 axis, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
}

float stars(vec3 dir, float scale, float threshold) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	vec3 local = fract(p);
	float h = hash13(cell);
	if (h > threshold) {
		return 0.0;
	}
	vec3 centre = 0.25 + 0.5 * hash33(cell);
	float dist = length(local - centre);
	float twinkle = 0.65 + 0.35 * sin(TIME * (1.5 + 3.0 * h / threshold) + h * 80.0);
	return smoothstep(0.16, 0.0, dist) * twinkle * (0.6 + 1.4 * h / threshold);
}

void sky() {
	vec3 dir = EYEDIR;
	float up = dir.y;
	float sun_up = sun_direction.y;
	float night = 1.0 - twilight;

	// --- gradient --------------------------------------------------------------------
	float altitude = clamp(up, 0.0, 1.0);
	vec3 top = mix(night_top, day_top, twilight);
	vec3 horizon = mix(night_horizon, day_horizon, twilight);
	vec3 col = mix(horizon, top, pow(altitude, 0.55));
	// Warm glow around the sun while it is low (sunrise / sunset).
	float low_sun = clamp(1.0 - abs(sun_up) * 4.0, 0.0, 1.0);
	float toward_sun = max(dot(normalize(vec3(dir.x, 0.0, dir.z) + 1e-4),
			normalize(vec3(sun_direction.x, 0.0, sun_direction.z) + 1e-4)), 0.0);
	float glow = low_sun * pow(toward_sun, 3.0) * exp(-max(up, 0.0) * 5.0);
	col = mix(col, sunset_color, clamp(glow, 0.0, 1.0) * 0.85);
	col += sunset_color * low_sun * 0.12 * exp(-max(up, 0.0) * 8.0);

	// Below the horizon: fade to a muted ground tone (rarely visible past the fog).
	vec3 ground = mix(col, mix(horizon, ground_color, 0.35) * mix(0.5, 1.0, twilight), smoothstep(0.0, -0.3, up));

	// --- stars -----------------------------------------------------------------------
	float star_light = 0.0;
	if (night > 0.01 && !AT_CUBEMAP_PASS) {
		// The celestial pole sits low in the south (+Z) for a southern-hemisphere village.
		vec3 pole = normalize(vec3(0.0, 0.45, 1.0));
		vec3 sky_dir = rotate_axis(dir, pole, star_rotation);
		star_light = stars(sky_dir, 140.0, star_density) + stars(sky_dir, 70.0, star_density * 0.35) * 1.6;
		star_light *= night * night * smoothstep(0.0, 0.2, up);
	}

	// --- sun -------------------------------------------------------------------------
	float sun_dot = dot(dir, sun_direction);
	float sun_visible = smoothstep(-0.05, 0.02, sun_up);
	vec3 sun_tint = mix(sunset_color, vec3(1.0, 0.96, 0.88), smoothstep(0.0, 0.35, sun_up));
	float sun_disc = smoothstep(sun_size - 0.0003, sun_size, sun_dot);
	float sun_halo = pow(max(sun_dot, 0.0), 120.0) * 0.6 + pow(max(sun_dot, 0.0), 12.0) * 0.12;
	vec3 sun_light = sun_tint * (sun_disc * 18.0 + sun_halo) * sun_visible;

	// --- moon ------------------------------------------------------------------------
	vec3 moon_light = vec3(0.0);
	float moon_cover = 0.0;
	float illumination = 0.5 - 0.5 * cos(moon_phase * TAU);
	if (moon_direction.y > -0.1) {
		vec3 md = normalize(moon_direction);
		vec3 right = cross(md, vec3(0.0, 1.0, 0.0));
		right = length(right) < 1e-3 ? vec3(1.0, 0.0, 0.0) : normalize(right);
		vec3 tangent_up = cross(right, md);
		float facing = dot(dir, md);
		vec2 disc = vec2(dot(dir, right), dot(dir, tangent_up)) / moon_radius;
		float r2 = dot(disc, disc);
		if (facing > 0.0 && r2 < 1.0) {
			vec3 n = vec3(disc, sqrt(1.0 - r2));
			float a = moon_phase * TAU;
			vec3 l = vec3(sin(a), 0.0, -cos(a));
			float lit = smoothstep(-0.05, 0.12, dot(n, l));
			float maria = fbm(disc * 2.2 + 3.0, 4);
			float albedo = 0.75 + 0.35 * smoothstep(0.35, 0.65, maria);
			float edge = smoothstep(1.0, 0.92, r2);
			vec3 surface = vec3(0.95, 0.96, 1.0) * albedo * (lit * 1.6 + 0.04);
			moon_cover = edge;
			moon_light = surface * edge;
		}
		float moon_dot = max(facing, 0.0);
		vec3 halo = vec3(0.55, 0.62, 0.8) * (pow(moon_dot, 400.0) * 0.35 + pow(moon_dot, 30.0) * 0.05);
		moon_light += halo * illumination * night;
		moon_light *= smoothstep(-0.1, 0.05, moon_direction.y) * mix(1.0, 0.35, twilight);
		star_light *= 1.0 - clamp(pow(moon_dot, 200.0) * 2.0 * illumination, 0.0, 1.0);
	}
	star_light *= 1.0 - moon_cover;

	// --- clouds ----------------------------------------------------------------------
	vec2 plane = dir.xz / (up + 0.12) * cloud_scale;
	vec2 wind = vec2(1.0, 0.35) * TIME * cloud_speed;
	int octaves = AT_CUBEMAP_PASS ? 3 : 6;
	float shape = fbm(plane + wind, octaves);
	float wisps = fbm(plane * 2.7 - wind * 1.6, AT_CUBEMAP_PASS ? 2 : 4);
	float n = shape * 0.75 + wisps * 0.25;
	float threshold = mix(0.72, 0.32, cloud_coverage);
	float density = smoothstep(threshold, threshold + 0.18, n);
	density *= smoothstep(0.02, 0.25, up);
	// Lighting: bright tops facing the sun, darker thick bellies.
	vec3 day_cloud = mix(vec3(1.0, 0.99, 0.96), sunset_color * 1.2, low_sun * 0.8);
	vec3 night_cloud = vec3(0.018, 0.022, 0.04) + vec3(0.05, 0.06, 0.09) * illumination;
	vec3 cloud_lit = mix(night_cloud, day_cloud, twilight);
	float thickness = smoothstep(0.0, 1.0, (n - threshold) * 4.0);
	vec3 cloud_col = cloud_lit * mix(1.0, 0.62, thickness);
	cloud_col += sun_tint * pow(max(sun_dot, 0.0), 8.0) * 0.35 * sun_visible;

	col += star_light * vec3(0.9, 0.93, 1.0);
	col += moon_light;
	col += sun_light * (1.0 - density * 0.9);
	col = mix(col, cloud_col, density * 0.92);
	// Overcast: a flat grey ceiling, slightly lighter towards the horizon, mottled by the clouds.
	vec3 overcast = mix(vec3(0.02, 0.022, 0.03), vec3(0.42, 0.44, 0.47), twilight);
	overcast *= mix(1.15, 0.8, smoothstep(0.0, 0.6, up)) * mix(1.0, 0.82, density);
	col = mix(col, overcast, rain * 0.92);
	COLOR = up < 0.0 ? mix(ground, ground * 0.6, rain) : col;
}
