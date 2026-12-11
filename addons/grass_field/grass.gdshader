shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "grass_placement.gdshaderinc"

void fragment() {
	ALBEDO = mix(root_color.rgb, tip_color.rgb, clamp(UV.y, 0.0, 1.0)) * mix(0.83, 1.16, blade_tone);
	ROUGHNESS = 0.87;
	SPECULAR = 0.19;
}
