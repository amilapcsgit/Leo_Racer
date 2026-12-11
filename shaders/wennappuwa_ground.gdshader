shader_type spatial;
render_mode cull_disabled;

global uniform bool leo_hd_grass;
uniform bool relief_enabled = true;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_ao : filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_height : filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 world;

float hash(vec2 cell) {
	vec3 p = fract(cell.xyx * .1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1., 0.)), t.x),
		mix(hash(cell + vec2(0., 1.)), hash(cell + vec2(1.)), t.x), t.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	if (leo_hd_grass && relief_enabled) {
		float range_fade = 1. - smoothstep(14., 42., distance(world, CAMERA_POSITION_WORLD));
		float grass = smoothstep(2.7, 3.5, world.y);
		float relief = (textureLod(grass_height, world.xz / 4., 1.0).r - .5) * .045;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(0., relief * range_fade * grass, 0.);
	}
}

void fragment() {
	vec2 position_xz = world.xz;
	vec2 uv = position_xz / 2.6;
	float patch = noise(position_xz / 32.) * .7 + noise(position_xz / 9.) * .3;
	float inland = smoothstep(2.3, 3.5, world.y);
	float coverage = inland * mix(.81, 1., smoothstep(.18, .75, patch));
	vec3 soil = texture(soil_albedo, position_xz / 5.5).rgb;
	vec3 sand = texture(sand_albedo, position_xz / 6.).rgb * vec3(1.18, 1.02, .74);
	vec3 grass = texture(grass_albedo, uv).rgb;
	vec3 tint = mix(vec3(1.04, 1.15, .66), vec3(.74, 1.22, .45), patch);
	ALBEDO = mix(mix(sand, soil, inland), grass * tint, coverage);
	ROUGHNESS = mix(.93, texture(grass_roughness, uv).r, coverage);
	AO = mix(1., texture(grass_ao, uv).r, coverage * .7);
	SPECULAR = .18;
	float footprint = max(length(dFdx(position_xz)), length(dFdy(position_xz)));
	vec2 slope = texture(grass_normal, uv).rg * 2. - 1.;
	vec3 axis_x = mat3(VIEW_MATRIX) * vec3(1., 0., 0.);
	vec3 axis_z = mat3(VIEW_MATRIX) * vec3(0., 0., 1.);
	vec3 perturbation = axis_x * slope.x - axis_z * slope.y;
	perturbation -= NORMAL * dot(perturbation, NORMAL);
	float strength = coverage * mix(.38, .80, 1. - smoothstep(.03, .20, footprint));
	NORMAL = normalize(NORMAL + perturbation * strength);
}
