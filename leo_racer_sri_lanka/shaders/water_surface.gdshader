
shader_type spatial;
render_mode cull_back;

uniform sampler2D ripple_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D foam_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_palette : source_color, repeat_disable, filter_linear;
uniform vec4 shallow_color : source_color = vec4(0.10, 0.40, 0.35, 1.0);
uniform vec4 deep_color : source_color = vec4(0.015, 0.15, 0.22, 1.0);
uniform float ripple_scale : hint_range(0.01, 2.0) = 0.16;
uniform float ripple_strength : hint_range(0.0, 2.0) = 0.72;
uniform float water_roughness : hint_range(0.0, 1.0) = 0.23;
uniform float default_depth : hint_range(0.0, 1.0) = 0.70;
uniform float foam_amount : hint_range(0.0, 1.0) = 0.50;
uniform bool use_vertex_depth = false;
uniform bool use_source_palette = false;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float depth = use_vertex_depth ? COLOR.r : default_depth;
	vec2 uv = world_xz * ripple_scale;
	vec2 a = texture(ripple_map, uv + vec2(0.026, -0.011) * TIME).rg;
	vec2 b = texture(ripple_map, uv * 1.73 + vec2(-0.014, 0.017) * TIME).rg;
	vec2 normal_xy = (a - vec2(0.5)) * 1.10 + (b - vec2(0.5)) * 0.63;
	NORMAL_MAP = vec3(clamp(normal_xy + vec2(0.5), vec2(0.0), vec2(1.0)), 1.0);
	NORMAL_MAP_DEPTH = ripple_strength;
	vec3 tint = mix(shallow_color.rgb, deep_color.rgb, smoothstep(0.0, 1.0, depth));
	if (use_source_palette) {
		tint = texture(depth_palette, vec2(depth, 0.5)).rgb;
	}
	float foam_sample = texture(foam_map, world_xz * 0.28 + vec2(0.033, 0.014) * TIME).r;
	float foam = foam_amount * (1.0 - smoothstep(0.01, 0.22, depth)) * smoothstep(0.42, 0.82, foam_sample);
	ALBEDO = mix(tint, vec3(0.78, 0.83, 0.78), foam);
	ROUGHNESS = mix(water_roughness, 0.58, foam);
	SPECULAR = 0.55;
}
