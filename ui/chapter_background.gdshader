shader_type canvas_item;

uniform vec4 source_palette[6] : source_color;
uniform vec4 target_palette[6] : source_color;

void fragment() {
    vec4 tex = texture(TEXTURE, UV);

    int closest = 0;
    float min_dist = 999.0;

    for (int i = 0; i < 6; i++) {
        float dist = distance(
            tex.rgb, source_palette[i].rgb
        );

        if (dist < min_dist) {
            min_dist = dist;
            closest = i;
        }
    }

    COLOR = vec4(
        target_palette[closest].rgb,
        tex.a
    );
}


//void light() {
//	// Called for every pixel for every light affecting the CanvasItem.
//	// Uncomment to replace the default light processing function with this one.
//}
