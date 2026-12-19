// The pilot's vision under G: colour drains first, then the dark edge of a
// tunnel creeps in toward a clear centre. Drawn over the world, under the
// heads-up display, so the instruments stay readable at the deepest.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float depth : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 world = texture(screen_texture, SCREEN_UV).rgb;
	float grey = dot(world, vec3(0.299, 0.587, 0.114));
	vec3 colour = mix(world, vec3(grey), 0.85 * smoothstep(0.0, 0.6, depth));
	// Distance from the centre in screen heights, so the tunnel stays round.
	vec2 p = (SCREEN_UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float r = length(p);
	float inner = mix(0.95, 0.10, depth);
	float outer = inner + mix(0.55, 0.22, depth);
	float dark = smoothstep(inner, outer, r) * smoothstep(0.0, 0.25, depth);
	COLOR = vec4(colour * (1.0 - dark), 1.0);
}
