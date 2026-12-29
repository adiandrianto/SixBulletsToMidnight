shader_type canvas_item;
// Plain picture with the chapter's colour mood, for scenery without sky layers.

#include "res://ui/scene_tint.gdshaderinc"

void fragment() {
	COLOR.rgb = apply_scene_tint(COLOR.rgb);
}
