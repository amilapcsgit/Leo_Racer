shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled;
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 dome_direction;

void vertex() {
	dome_direction = VERTEX;
}

void fragment() {
	vec3 direction = normalize(dome_direction);
	vec2 uv = vec2(fract(atan(direction.x,direction.z)/TAU+.5),acos(clamp(direction.y,-1.0,1.0))/PI);
	vec3 color = textureLod(panorama,uv,0.0).rgb;
	float seam=1.0-smoothstep(0.0,.025,min(uv.x,1.0-uv.x));
	vec3 edge=(textureLod(panorama,vec2(.001,uv.y),0.0).rgb+textureLod(panorama,vec2(.999,uv.y),0.0).rgb)*.5;
	ALBEDO=mix(color,edge,seam);
}
