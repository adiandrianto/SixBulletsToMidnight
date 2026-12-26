shader_type canvas_item;

// Smooth sprite outline for any Sprite2D or TextureRect. The texture needs a little
// transparent padding for the outline to fit. A full ring of directions (not just
// 8) keeps the outline round and anti-aliased instead of blocky.
group_uniforms Outline;
uniform vec4 outline_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float outline_width : hint_range(0.0, 8.0) = 2.0;
uniform float softness : hint_range(0.0, 1.0) = 0.55;

// Hit feedback: blends the sprite (not its outline) toward white.
group_uniforms Flash;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

group_uniforms Scenery;
uniform vec4 sky_light : source_color = vec4(0.0);
uniform float lit_side = -1.0;

// Past the texture border counts as empty, so on a sprite without padding the
// ring never wraps the opposite edge back into the outline.
float samp_a(sampler2D tex, vec2 uv) {
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return 0.0; }
	return texture(tex, uv).a;
}

varying vec4 vertex_tint;   // modulate and self_modulate, applied at the end

void vertex() {
	vertex_tint = COLOR;
}

void fragment() {
	vec4 col = texture(TEXTURE, UV);
	if (sky_light.a > 0.0 && col.a > 0.0) {
		float daylight = smoothstep(0.26, 0.68, sky_light.g);
		vec3 light = mix(vec3(0.89, 0.88, 0.86), vec3(1.0, 0.98, 0.94), daylight);
		col.rgb *= mix(vec3(1.0), light, smoothstep(0.1, 0.75, col.g));
		float edge_light = 1.0 - samp_a(TEXTURE, UV + vec2(lit_side, -1.0) * TEXTURE_PIXEL_SIZE);
		col.rgb = max(col.rgb, sky_light.rgb * edge_light * mix(1.45, 0.86, daylight));
	}
	col.rgb = mix(col.rgb, vec3(1.0), flash_amount);
	if (outline_width <= 0.0) {
		// No outline: draw the sprite untouched, without an edge fringe.
		COLOR = col * vertex_tint;
	} else {
		vec2 ps = TEXTURE_PIXEL_SIZE * outline_width;
		// coverage over 16 directions at two radii: a round dilation that keeps the
		// sprite's own anti-aliasing. The direction turns by a fixed step (TAU / 16)
		// instead of a sine and cosine per sample.
		const int N = 16;
		const vec2 STEP = vec2(0.92387953, 0.38268343);   // cos and sin of TAU / 16
		vec2 dir = vec2(1.0, 0.0);
		float acc = 0.0;
		for (int i = 0; i < N; i++) {
			acc += samp_a(TEXTURE, UV + dir * ps);
			acc += samp_a(TEXTURE, UV + dir * ps * 0.6);
			dir = vec2(dir.x * STEP.x - dir.y * STEP.y, dir.x * STEP.y + dir.y * STEP.x);
		}
		acc /= float(N * 2);
		float edge = smoothstep(0.0, clamp(softness, 0.02, 1.0), acc);
		float outline = edge * (1.0 - col.a);
		vec3 rgb = mix(outline_color.rgb, col.rgb, col.a);
		COLOR = vec4(rgb, max(col.a, outline * outline_color.a));
		COLOR *= vertex_tint;
	}
}
