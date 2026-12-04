shader_type canvas_item;
render_mode unshaded;

// Pass the theme tint with vertex color, as for a standard TextureRect.
varying vec4 tint;
void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	float detail = dot(texel.rgb, vec3(0.21, 0.72, 0.07));
	COLOR = vec4(tint.rgb * mix(0.25, 1.0, smoothstep(0.10, 0.80, detail)), texel.a * tint.a * 0.85);
}
