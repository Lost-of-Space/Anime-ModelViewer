shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;

void vertex() {
	POSITION = vec4(VERTEX.xy, -1.0, 1.0);
}

void fragment() {
	vec2 p = SCREEN_UV;
	vec2 v = p-vec2(.47,.43);
	float light = .90+.1*exp(-dot(v,v)*6.);
	vec3 c = vec3(light,light+.003,light+.009);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
