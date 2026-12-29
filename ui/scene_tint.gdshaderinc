// A chapter's colour mood for scenery and enemies (ChapterData.scene_tint).
// rgb = the hue the greys lean toward, a = how far. Brightness never changes, and
// anything already coloured (the red scarves, lamp light) is left alone.
uniform vec4 scene_tint : source_color = vec4(0.5, 0.5, 0.5, 0.0);

vec3 apply_scene_tint(vec3 color) {
	const vec3 LUMA = vec3(0.299, 0.587, 0.114);
	float chroma = max(color.r, max(color.g, color.b)) - min(color.r, min(color.g, color.b));
	float grey = 1.0 - smoothstep(0.16, 0.34, chroma);
	vec3 hue = scene_tint.rgb / max(dot(scene_tint.rgb, LUMA), 0.01);
	return mix(color, min(hue * dot(color, LUMA), vec3(1.0)), scene_tint.a * grey);
}
