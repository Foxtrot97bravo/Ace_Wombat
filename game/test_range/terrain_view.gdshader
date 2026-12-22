// The test range ground, covered the way real ground is at every size, so
// there's always something going past to measure speed against: fields a
// couple of hundred metres across with hedges between them and crop rows in
// them on the low ground, scrub on the hillsides, rock up high and on steep
// slopes, sand on the beach and waves on the sea, all mottled from a few
// metres up to hundreds. Faint contour lines every 50 m of height still show
// the slope. Detail too fine for a pixel fades out instead of shimmering.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// A seamless noise tile, one unit across, made by the test range.
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;

const float FIELD_M = 260.0;  // a field cell; each splits once, so fields are 80 to 260 m
const float HEDGE_M = 2.5;  // half a hedge's width
const float ROW_M = 7.0;  // crop rows

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise_at(vec2 p, float size) {
	return texture(detail, p / size).r;
}

// The same noise laid on the ground from above and, on slopes, from the
// side the slope faces as well, each by how much the ground faces that way,
// so cliffs get the pattern across them instead of streaks running down them.
float face_noise(vec3 w, vec3 faces, float size) {
	return faces.y * texture(detail, w.xz / size).r + faces.x * texture(detail, w.zy / size).r
		+ faces.z * texture(detail, w.xy / size).r;
}

// How much of a pattern this many metres across survives at this pixel's
// footprint: 1 when it's many pixels wide, 0 when it's under one.
float keep(float size_m, float footprint) {
	return clamp(size_m / max(footprint, 0.001) - 1.0, 0.0, 1.0);
}

float contour(float h, float spacing, float footprint) {
	float distance_to_line = abs(fract(h / spacing - 0.5) - 0.5) * spacing;
	return 1.0 - smoothstep(0.0, max(footprint, 0.0001), distance_to_line);
}

vec3 field_colour(float id) {
	if (id < 0.22) return vec3(0.21, 0.33, 0.12);  // grass
	if (id < 0.40) return vec3(0.30, 0.38, 0.15);  // young crop
	if (id < 0.58) return vec3(0.52, 0.46, 0.22);  // wheat
	if (id < 0.76) return vec3(0.33, 0.25, 0.15);  // ploughed
	if (id < 0.90) return vec3(0.38, 0.44, 0.21);  // pasture
	return vec3(0.16, 0.24, 0.10);  // rough grazing
}

void fragment() {
	vec2 p = world_position.xz;
	float h = world_position.y;
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float footprint = max(fwidth(p.x), fwidth(p.y));
	// Which way the ground faces, for laying the noise on slopes.
	vec3 faces = pow(abs(world_normal), vec3(4.0));
	faces /= faces.x + faces.y + faces.z;

	float n_big = noise_at(p, 1100.0);
	float n_mid = face_noise(world_position, faces, 170.0);
	float n_small = face_noise(world_position, faces, 24.0);
	float n_fine = face_noise(world_position, faces, 4.3);

	// Fields: a cell grid turned off north, each cell split once across or
	// along at its own place, each part its own crop.
	float c = cos(0.35);
	float s = sin(0.35);
	vec2 q = vec2(c * p.x - s * p.y, s * p.x + c * p.y);
	vec2 cell = floor(q / FIELD_M);
	vec2 f = fract(q / FIELD_M);
	float split_across = step(0.5, hash(cell));
	float cut = 0.3 + 0.4 * hash(cell + 17.3);
	vec2 part = mix(vec2(step(cut, f.x), 0.0), vec2(0.0, step(cut, f.y)), split_across);
	float id = hash(cell * 2.0 + part + 3.7);
	float edge_m = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	edge_m = min(edge_m, mix(abs(f.x - cut), abs(f.y - cut), split_across)) * FIELD_M;
	float hedge = (1.0 - smoothstep(HEDGE_M - footprint, HEDGE_M + footprint, edge_m)) * keep(2.0 * HEDGE_M, footprint);
	float along = id < 0.5 ? q.x : q.y;
	float rows = (0.5 + 0.5 * sin(6.2832 * along / ROW_M)) * keep(ROW_M, footprint);
	vec3 farm = field_colour(id) * (0.76 + 0.48 * n_small) * (0.88 + 0.24 * n_mid);
	farm *= 1.0 - 0.18 * rows * step(0.22, id) * step(id, 0.80);
	// Copses dotted about, then the hedges.
	farm = mix(farm, vec3(0.10, 0.17, 0.08) * (0.75 + 0.5 * n_small), smoothstep(0.64, 0.70, n_mid) * 0.85);
	farm = mix(farm, vec3(0.09, 0.15, 0.07) * (0.8 + 0.4 * n_small), hedge);

	// Scrub on the hillsides, rock on the tops and steep faces.
	vec3 scrub = mix(vec3(0.22, 0.27, 0.13), vec3(0.33, 0.31, 0.19), n_mid) * (0.8 + 0.4 * n_small);
	scrub = mix(scrub, vec3(0.13, 0.19, 0.09), smoothstep(0.55, 0.75, n_small) * 0.7);
	vec3 rock = mix(vec3(0.36, 0.34, 0.30), vec3(0.48, 0.46, 0.41), n_mid) * (0.78 + 0.44 * n_small);
	rock *= 0.9 + 0.2 * n_fine;

	float farmland = (1.0 - smoothstep(260.0, 420.0, h + 300.0 * (n_big - 0.5))) * (1.0 - smoothstep(0.05, 0.14, slope));
	float rocky = max(smoothstep(950.0, 1250.0, h + 250.0 * (n_big - 0.5)), smoothstep(0.30, 0.55, slope + 0.2 * (n_mid - 0.5)));
	vec3 ground = mix(scrub, farm, farmland);
	ground = mix(ground, rock, rocky);
	ground *= 0.92 + 0.16 * n_big;
	ground *= 0.9 + 0.2 * mix(0.5, n_fine, keep(4.3, footprint));

	// The beach, then the sea.
	ground = mix(vec3(0.62, 0.57, 0.42) * (0.9 + 0.2 * n_small), ground, smoothstep(3.0, 9.0, h + 4.0 * (n_mid - 0.5)));
	if (h < 0.5) {
		float waves = mix(0.5, n_fine, keep(4.3, footprint)) * 0.6 + n_small * 0.4;
		ground = mix(vec3(0.03, 0.10, 0.20), vec3(0.10, 0.22, 0.32), waves);
	}

	float height_lines = h < 0.5 ? 0.0 : contour(h, 50.0, footprint) * (1.0 - smoothstep(6.0, 20.0, footprint));
	ground = mix(ground, vec3(0.85, 0.80, 0.55), height_lines * 0.18);
	ALBEDO = ground;
}
