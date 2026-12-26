shader_type canvas_item;
render_mode unshaded;

// Each segment ends with the right cap from the original HP texture. Stretch
// only the solid middle so a wider bar keeps the frame's pixel-sized bevels.
uniform float bar_width;
uniform vec4 ends; // safe HP, after Burn, current HP, recent damage
uniform vec4 trail_color : source_color;
uniform vec4 poison_color : source_color = vec4(0.42, 0.576, 0.22, 1.0);
uniform vec4 burn_color : source_color = vec4(1.0, 0.608, 0.259, 1.0);

void fragment() {
	float x = floor(UV.x * bar_width) + 0.5;
	float texel = TEXTURE_PIXEL_SIZE.x;
	vec4 fill = texture(TEXTURE, vec2(min(x * texel, 0.5), UV.y));
	// Reserve the width of the two overlapping bevels. One HP should still
	// leave a visible sliver, while zero must leave the frame empty.
	vec4 tips = mix(vec4(6.0), vec4(bar_width), ends / bar_width) * sign(ends);
	vec4 distance_to_end = round(tips) - x;
	// The texture's outermost column is transparent, including past an end.
	vec4 cap = clamp(1.0 - distance_to_end * texel, 0.5, 1.0);
	vec4 segment = trail_color;
	segment.a *= texture(TEXTURE, vec2(cap.w, UV.y)).a;
	segment = mix(segment, burn_color, texture(TEXTURE, vec2(cap.z, UV.y)).a);
	segment = mix(segment, poison_color, texture(TEXTURE, vec2(cap.y, UV.y)).a);
	segment = mix(segment, vec4(fill.rgb, 1.0), texture(TEXTURE, vec2(cap.x, UV.y)).a);
	COLOR = vec4(segment.rgb, fill.a * segment.a);
}
