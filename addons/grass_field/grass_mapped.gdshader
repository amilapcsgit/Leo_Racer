shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "grass_placement.gdshaderinc"

uniform sampler2D blade_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D blade_normal : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D blade_roughness : filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 blade = texture(blade_albedo, UV);
	if (blade.a < .38) {
		discard;
	}
	ALBEDO = blade.rgb * mix(.85, 1.12, blade_tone);
	NORMAL_MAP = texture(blade_normal, UV).rgb;
	NORMAL_MAP_DEPTH = .65;
	ROUGHNESS = texture(blade_roughness, UV).r;
	SPECULAR = .19;
}
