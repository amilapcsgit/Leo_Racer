shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float frequency;
uniform bool rock = false;
varying vec3 pos;
varying vec3 n;
void vertex(){pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; n=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
void fragment(){
	vec2 uv=pos.xz;
	if(rock){if(abs(n.x)>abs(n.y)&&abs(n.x)>abs(n.z)){uv=pos.zy;}else if(abs(n.z)>abs(n.y)){uv=pos.xy;}}
	uv*=frequency;
	vec2 second=mat2(vec2(.72,.69),vec2(-.69,.72))*uv*.72+vec2(.37,.61);
	float blend=smoothstep(-.6,.6,sin(uv.x*.43+sin(uv.y*.27))*cos(uv.y*.38));
	ALBEDO=mix(texture(albedo_tex,uv).rgb,texture(albedo_tex,second).rgb,blend);
	ROUGHNESS=.91;
	if(rock){ROUGHNESS=mix(texture(rough_tex,uv).r,texture(rough_tex,second).r,blend);NORMAL_MAP=texture(normal_tex,uv).rgb;NORMAL_MAP_DEPTH=.35;}
}
