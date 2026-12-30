uniform bool sport = false;

// Positive inside the fitted set. Coordinates are in rest-pose metres.
float sport_edge(vec2 p){
	float neck = 1.408 + .145*smoothstep(.025,.119,p.x) - p.y;
	float armhole = .149 - p.x - .024*smoothstep(1.32,1.46,p.y);
	float leg = p.y - .797 - .023*smoothstep(.09,.17,p.x);
	return min(leg,min(neck,armhole));
}

vec3 sport_color(vec2 p,vec3 dye,float edge){
	float band = abs(p.y-1.093);
	vec3 col = dye*mix(.56,1.,smoothstep(.025,.028,band));
	if(p.y>1.12) col=mix(col,vec3(.91,.92,.98),.94);
	if(edge<.012 || abs(band-.02)<.002) col=dye*.68;
	if(abs(edge-.016)<.0018) col=vec3(.88,.85,.97);
	return col;
}
