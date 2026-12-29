shader_type canvas_item;

#include "res://ui/scene_tint.gdshaderinc"

// All planes share the foreground's UVs, including the combat screen's overscan.
uniform vec4 sky_color : source_color = vec4(0.27451, 0.26275, 0.24706, 1.0);
uniform sampler2D celestial : source_color, filter_nearest, repeat_disable;
uniform bool show_celestial = true;
uniform vec2 celestial_offset_px = vec2(0.0);
uniform sampler2D far_clouds : source_color, filter_nearest, repeat_enable;
uniform sampler2D near_clouds : source_color, filter_nearest, repeat_enable;
uniform bool show_clouds = true;
// Whole cycles per hour also loop at Godot's default TIME rollover.
uniform int far_cycles_per_hour : hint_range(-120, 120) = 15;
uniform int near_cycles_per_hour : hint_range(-120, 120) = 30;
uniform vec2 cloud_offsets_px = vec2(0.0);
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 front = texture(TEXTURE, UV);
	vec3 sky = sky_color.rgb;
	if (show_celestial) {
		vec2 uv = UV - round(celestial_offset_px) * TEXTURE_PIXEL_SIZE;
		if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) {
			vec4 disc = texture(celestial, uv);
			sky = mix(sky, disc.rgb, disc.a);
		}
	}
	if (show_clouds) {
		vec2 cycles = vec2(float(far_cycles_per_hour), float(near_cycles_per_hour));
		vec2 pixels = cloud_offsets_px + (TIME / 3600.0) * cycles / TEXTURE_PIXEL_SIZE.x;
		vec2 scroll = round(pixels) * TEXTURE_PIXEL_SIZE.x;
		vec4 distant = texture(far_clouds, UV + vec2(scroll.x, 0.0));
		vec4 close_cloud = texture(near_clouds, UV + vec2(scroll.y, 0.0));
		sky = mix(sky, distant.rgb, distant.a);
		sky = mix(sky, close_cloud.rgb, close_cloud.a);
	}
	COLOR = vec4(apply_scene_tint(mix(sky, front.rgb, front.a)), 1.0) * tint;
}
