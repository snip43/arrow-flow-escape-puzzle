shader_type canvas_item;

// Soften the rectangular crop of the supplied art against either theme.
uniform float feather : hint_range(0.01, 0.16) = 0.08;
void fragment() {
	vec2 ends = min(UV, 1.0 - UV);
	COLOR.a *= smoothstep(0.0, feather, min(ends.x, ends.y));
}
