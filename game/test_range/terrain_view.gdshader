// The test range ground: height colours, a metre grid on the ground, and
// contour lines every 50 m of height, so speed, height and slope read at a
// glance. The sea is anything at sea level.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 1.0 on a line, 0.0 between lines, anti-aliased to the pixel footprint.
float lines(vec2 p, float spacing, float width_px) {
	vec2 distance_to_line = abs(fract(p / spacing - 0.5) - 0.5) * spacing;
	vec2 footprint = max(fwidth(p), vec2(0.0001)) * width_px;
	vec2 on_line = 1.0 - smoothstep(vec2(0.0), footprint, distance_to_line);
	return max(on_line.x, on_line.y);
}

float contour(float h, float spacing, float width_px) {
	float distance_to_line = abs(fract(h / spacing - 0.5) - 0.5) * spacing;
	float footprint = max(fwidth(h), 0.0001) * width_px;
	return 1.0 - smoothstep(0.0, footprint, distance_to_line);
}

void fragment() {
	float h = world_position.y;
	vec3 low = vec3(0.09, 0.17, 0.09);
	vec3 mid = vec3(0.22, 0.18, 0.12);
	vec3 high = vec3(0.42, 0.42, 0.40);
	vec3 base = h < 600.0 ? mix(low, mid, h / 600.0) : mix(mid, high, clamp((h - 600.0) / 900.0, 0.0, 1.0));
	vec3 line_color = vec3(0.30, 0.90, 0.50);
	if (h < 0.5) {
		base = vec3(0.04, 0.10, 0.22);
		line_color = vec3(0.30, 0.60, 0.95);
	}
	float footprint = max(fwidth(world_position.x), fwidth(world_position.z));
	float minor_fade = 1.0 - smoothstep(4.0, 12.0, footprint);
	float minor = lines(world_position.xz, 100.0, 1.0) * minor_fade;
	float major = lines(world_position.xz, 1000.0, 1.6);
	float height_lines = h < 0.5 ? 0.0 : contour(h, 50.0, 1.0) * (1.0 - smoothstep(6.0, 20.0, footprint));
	vec3 c = mix(base, line_color * 0.55, minor * 0.6);
	c = mix(c, vec3(0.85, 0.75, 0.45) * 0.6, height_lines * 0.5);
	c = mix(c, line_color, major * 0.9);
	ALBEDO = c;
}
