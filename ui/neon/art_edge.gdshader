shader_type canvas_item;
render_mode unshaded;
uniform bool wordmark = false;
uniform bool daylight = false;
void fragment() {
	vec2 p = UV;
	vec2 edge = min(p, 1.0-p);
	float mask = smoothstep(0.0, wordmark ? 0.014 : 0.12, min(edge.x,edge.y));
	if (wordmark) {
		float left = smoothstep(.263,.31,p.x + p.y*.39);
		float right = smoothstep(.125,.175,1.0-p.x+p.y*.52);
		float shoulders = smoothstep(.36,.43,p.x+p.y*.56) * (1.0-smoothstep(.78,.88,p.x-p.y*.18));
		float luminance = max(COLOR.r,max(COLOR.g,COLOR.b));
		mask *= mix(left*right*shoulders*smoothstep(.22,.54,luminance),1.0,smoothstep(.33,.48,p.y));
		if (daylight) {
			float ink = smoothstep(.39,.81,luminance);
			vec3 pigment=mix(vec3(.025,.27,.39),vec3(.34,.065,.47),smoothstep(.52,.75,p.x));
			COLOR.rgb=mix(pigment*.67,pigment,ink);
			mask*=smoothstep(.28,.73,luminance);
		}
	} else {
		mask *= 1.0-smoothstep(.48,.63,length((p-.5)*vec2(1.0,.96)));
	}
	COLOR.a *= mask;
}
