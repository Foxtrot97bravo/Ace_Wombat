// A cloud puff as drawn: white where the sun's on top, grey underneath, and
// soft at its edges, where a sight line passes through less of it, so it
// reads as a heap of cloud and not a solid thing. Inside one, the view's own
// fog takes over (the test range closes the view in to the cloud's
// visibility).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;

uniform vec3 top_colour : source_color = vec3(0.97, 0.97, 0.99);
uniform vec3 base_colour : source_color = vec3(0.62, 0.65, 0.71);
uniform float opacity = 0.93;

varying float up;

void vertex() {
	up = NORMAL.y;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = mix(base_colour, top_colour, smoothstep(-0.55, 0.65, up));
	ALPHA = opacity * smoothstep(0.03, 0.55, facing);
}
