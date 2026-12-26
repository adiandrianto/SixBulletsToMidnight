shader_type canvas_item;

// Sample the same hand and barrel in the aim, flash and tinted flash frames.
uniform int finish = 0;
uniform float ignition = 0.0;
uniform vec4 light_color : source_color = vec4(1.0, 0.81, 0.48, 1.0);
uniform bool golden = false;

void fragment() {
	vec4 c = COLOR;
	vec2 p = floor(UV / TEXTURE_PIXEL_SIZE);
	// Change the width of the frame and barrel, tapering back to the grip.
	float body = smoothstep(50.0, 65.0, p.y) * (1.0 - smoothstep(123.0, 150.0, p.y));
	if (finish != 0 && body > 0.0) {
		p.x = floor(181.0 + (p.x - 181.0) * (1.0 + body * (finish == 1 ? 0.18 : -0.14)) + 0.5);
		c = texture(TEXTURE, (p + 0.5) * TEXTURE_PIXEL_SIZE);
	}
	float x = abs(p.x - 181.0);
	float y = p.y;
	float value = dot(c.rgb, vec3(0.3, 0.6, 0.1));
	if (y >= 55.0 && y < 150.0 && x < 33.0 && c.a > 0.5) {
		bool rail = (x >= 10.0 && x <= 11.0 && y < 135.0);
		bool band = y >= 70.0 && y < 73.0 && x < 12.0;
		if (finish == 1) {
			c.rgb = vec3(0.94, 0.96, 1.0) * smoothstep(0.035, 0.56, value);
			if (rail || band) { c.rgb = vec3(0.57, 0.12, 0.17); }
		} else if (finish == 2) {
			c.rgb *= vec3(0.66, 0.66, 0.7);
			bool cross = (x <= 1.0 && y > 86.0 && y < 106.0) || (x < 7.0 && y >= 92.0 && y <= 94.0);
			if (rail || band || cross || (x > 19.0 && value > 0.43)) {
				c.rgb = vec3(1.0, 0.74, 0.31) * (0.68 + value);
			}
		} else if (band || (x > 23.0 && value > 0.54)) {
			c.rgb = vec3(0.77, 0.55, 0.29);
		}
	}
	if (ignition > 0.0) {
		float falloff = 1.0 - smoothstep(32.0, 210.0, y);
		if (y < 58.0 && golden) {
			c.rgb = mix(c.rgb, vec3(1.0, 0.65, 0.13) * (0.55 + value), 0.65);
		}
		c.rgb += light_color.rgb * ignition * falloff * (0.18 + value * 0.7);
	}
	COLOR = c;
}
