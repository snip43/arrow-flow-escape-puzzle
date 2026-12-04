shader_type canvas_item;
render_mode unshaded;

// Soften the rectangular crop of the supplied art against either theme.
const float FEATHER = 0.08;
void fragment() {
	vec2 ends = min(UV, 1.0 - UV);
	COLOR.a *= smoothstep(0.0, FEATHER, min(ends.x, ends.y));
}
