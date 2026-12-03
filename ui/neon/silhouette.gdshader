shader_type canvas_item;
uniform vec4 ink : source_color;
void fragment() {
	float detail = dot(COLOR.rgb, vec3(0.21, 0.72, 0.07));
	COLOR = vec4(ink.rgb * mix(0.25, 1.0, smoothstep(0.10, 0.80, detail)), COLOR.a * 0.85);
}
