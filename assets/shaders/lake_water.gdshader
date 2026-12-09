// Lake surface (Stage 12). Flat mesh built by tools/build_main_world.gd from the lake
// outline: ripples come from scrolling noise normals, colour from the depth behind it
// (the bed and the bank), and the sky reflection from low roughness + fresnel.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.17, 0.27, 0.22);
uniform vec3 deep_color : source_color = vec3(0.03, 0.08, 0.09);
/// Metres of water (seen through the surface) to reach the deep colour.
uniform float depth_scale = 0.35;
uniform float ripple_scale = 0.35;
uniform float ripple_speed = 0.04;
uniform float ripple_strength = 0.35;
uniform sampler2D ripple_noise : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_position.xz * ripple_scale;
	vec3 n1 = texture(ripple_noise, uv + vec2(TIME * ripple_speed, TIME * ripple_speed * 0.6)).xyz;
	vec3 n2 = texture(ripple_noise, uv * 0.7 - vec2(TIME * ripple_speed * 0.8, -TIME * ripple_speed * 0.3)).xyz;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), normalize(n1 + n2 - 1.0) * 0.5 + 0.5, ripple_strength);

	// How much water lies between the surface and whatever is behind it.
	float scene_depth = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
	behind.xyz /= behind.w;
	float thickness = clamp((VERTEX.z - behind.z) / depth_scale, 0.0, 1.0);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(shallow_color, deep_color, thickness);
	ALPHA = clamp(0.55 + 0.4 * thickness + fresnel, 0.0, 0.97);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
