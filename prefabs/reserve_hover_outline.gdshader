shader_type canvas_item;

uniform bool hovered = false;
// Chamber symbols can use a smaller footprint inside their source texture.
uniform float art_scale = 1.0;
uniform vec2 art_center = vec2(0.5);
uniform vec4 outline_color : source_color = vec4(0.85098, 0.68235, 0.37255, 1.0);

varying vec4 item_color;

void vertex() {
	item_color = COLOR;
}

void fragment() {
	vec2 art_uv = (UV - vec2(0.5)) / art_scale + art_center;
	vec4 base = COLOR;
	if (art_scale != 1.0) {
		base = texture(TEXTURE, art_uv) * item_color;
	}
	COLOR = base;
	if (hovered) {
		vec2 pixel = TEXTURE_PIXEL_SIZE;
		float nearby = 0.0;
		nearby = max(nearby, texture(TEXTURE, art_uv + vec2(pixel.x, 0.0)).a);
		nearby = max(nearby, texture(TEXTURE, art_uv - vec2(pixel.x, 0.0)).a);
		nearby = max(nearby, texture(TEXTURE, art_uv + vec2(0.0, pixel.y)).a);
		nearby = max(nearby, texture(TEXTURE, art_uv - vec2(0.0, pixel.y)).a);
		nearby = max(nearby, texture(TEXTURE, art_uv + pixel).a);
		nearby = max(nearby, texture(TEXTURE, art_uv - pixel).a);
		nearby = max(nearby, texture(TEXTURE, art_uv + vec2(pixel.x, -pixel.y)).a);
		nearby = max(nearby, texture(TEXTURE, art_uv + vec2(-pixel.x, pixel.y)).a);
		float edge = (1.0 - step(0.1, base.a)) * step(0.1, nearby);
		COLOR = mix(base, outline_color, edge);
	}
}
