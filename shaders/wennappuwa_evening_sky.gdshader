shader_type sky;

uniform sampler2D visual_panorama : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lighting_panorama : source_color, filter_linear_mipmap, repeat_enable;
uniform float rotation_turns;

void sky() {
	vec2 uv = vec2(fract(atan(EYEDIR.x, EYEDIR.z) / TAU + .5 + rotation_turns),
		acos(clamp(EYEDIR.y, -1., 1.)) / PI);
	if (AT_CUBEMAP_PASS) {
		COLOR = textureLod(lighting_panorama, uv, 0.).rgb * .31;
	} else {
		// Suppress the pure sky's mirrored lower hemisphere where the real coast ends.
		vec3 sky_color = textureLod(visual_panorama, uv, 0.).rgb;
		vec3 horizon = textureLod(visual_panorama, vec2(uv.x, .498), 2.).rgb;
		COLOR = mix(sky_color, horizon * .77, smoothstep(.50, .57, uv.y)) * .26;
	}
}
