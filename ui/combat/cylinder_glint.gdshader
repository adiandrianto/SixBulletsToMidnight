shader_type canvas_item;
uniform float sweep = -1.0;
uniform float lock_light = 0.0;
uniform vec2 slot = vec2(0.0);

void fragment() {
	vec2 p = (UV - vec2(0.5)) / TEXTURE_PIXEL_SIZE;
	float gleam = 1.0 - smoothstep(1.0, 7.0, abs(p.x + p.y * 0.45 - sweep));
	float rim = 1.0 - smoothstep(0.8, 2.6, abs(length(p - slot) - 13.0));
	COLOR.rgb += COLOR.rgb * gleam * 0.8 * step(-70.0, sweep);
	COLOR.rgb += vec3(1.0, 0.77, 0.36) * rim * lock_light;
}
