shader_type canvas_item;

// Golden chamber ring and glow (prefabs/bullet_prefab.tscn).
// Ring: a band of light sweeps once around the ring every `period` seconds,
// then rests, so it draws the eye without flickering.
// Glow: a soft gold halo behind the round that breathes slowly.

uniform bool glow = false;
uniform vec2 center = vec2(15.0, 15.0);
uniform float period = 2.6;
uniform float sweep_seconds = 0.7;
uniform vec4 shine : source_color = vec4(1.0, 0.96, 0.78, 1.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec4 color = texture(TEXTURE, UV) * COLOR;
	if (glow) {
		float breath = 0.55 + 0.45 * (0.5 + 0.5 * sin(TIME * 1.8));
		COLOR = vec4(color.rgb, color.a * breath);
	} else {
		float t = mod(TIME, period);
		float band = 0.0;
		if (t < sweep_seconds) {
			float head = t / sweep_seconds * 6.2831853 - 1.5707963;
			vec2 p = local - center;
			float angle = atan(p.y, p.x);
			float d = abs(mod(angle - head + 3.1415927, 6.2831853) - 3.1415927);
			band = 1.0 - smoothstep(0.0, 0.9, d);
		}
		COLOR = vec4(mix(color.rgb, shine.rgb, band), color.a);
	}
}
