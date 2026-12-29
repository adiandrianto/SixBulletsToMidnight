shader_type canvas_item;
render_mode unshaded;

#include "res://ui/scene_tint.gdshaderinc"

uniform sampler2D mist : repeat_enable, filter_linear;
uniform vec4 fog_color : source_color = vec4(0.78, 0.72, 0.65, 0.30);

uniform float drift_seconds = 0.0;

void fragment() {
	// Match the combat art's 270-pixel canvas and let wisps drift in small steps.
	vec2 pixel = floor(UV * vec2(480.0, 270.0));
	float tick = floor(drift_seconds * 8.0) / 8.0;
	vec2 field = pixel / vec2(256.0, 80.0);
	float broad = texture(mist, field + vec2(-tick / 60.0, 0.0)).r;
	float fine = texture(mist, field * 1.8 + vec2(-tick / 40.0, 0.37)).r;
	float density = smoothstep(0.36, 0.67, mix(broad, fine, 0.26));
	density *= mix(0.35, 1.0, smoothstep(0.25, 0.9, UV.y));
	float dither = mod(pixel.x + pixel.y, 2.0) * 0.5;
	COLOR = vec4(apply_scene_tint(fog_color.rgb), fog_color.a * floor(density * 5.0 + dither) / 5.0);
}
