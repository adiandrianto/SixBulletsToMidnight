shader_type canvas_item;
render_mode unshaded;

// Full-screen noir grade for Six Bullets to Midnight, drawn by a ColorRect on the
// top CanvasLayer (see noir_post.tscn, autoloaded as PostFX).
//
// 1. Grade: every pixel is mapped by brightness onto a five-step moonlit sepia ramp
//    (cool ink shadows, warm parchment highlights) that keeps overall brightness. Blood red survives in full, the
//    other saturated colours (gold UI, status icons) keep part of their colour, so
//    the screen reads as black-and-white film with one ink colour, Sin City style.
// 2. Vitals: Burn licks up from the bottom edge, Poison drips from the top and
//    sickens the edges, critical HP beats a red vignette and drains the colour,
//    and a hit flashes the edges. All overlays are dithered on the 480x270 art grid
//    so they look painted in the same pixels as the art, like combat_fog.
// 3. Film: a stepped vignette, a slight projector flicker and grain on the art grid.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec2 virtual_size = vec2(480.0, 270.0);

group_uniforms Grade;
uniform float grade_strength : hint_range(0.0, 1.0) = 1.0;
uniform vec4 ramp_ink : source_color = vec4(0.035, 0.033, 0.040, 1.0);
uniform vec4 ramp_shadow : source_color = vec4(0.190, 0.190, 0.215, 1.0);
uniform vec4 ramp_mid : source_color = vec4(0.470, 0.445, 0.410, 1.0);
uniform vec4 ramp_light : source_color = vec4(0.750, 0.700, 0.610, 1.0);
uniform vec4 ramp_paper : source_color = vec4(0.940, 0.885, 0.780, 1.0);
uniform float contrast : hint_range(0.5, 2.0) = 1.08;
// The one colour that survives the grade untouched.
uniform vec4 accent_color : source_color = vec4(0.722, 0.227, 0.180, 1.0);
uniform float accent_keep : hint_range(0.0, 1.0) = 1.0;
// Gold: the golden chamber and gold UI keep this much of their colour.
uniform vec4 gold_color : source_color = vec4(1.0, 0.8, 0.38, 1.0);
uniform float gold_keep : hint_range(0.0, 1.0) = 1.0;
// How much other saturated colour (status icons and the rest) survives.
uniform float color_keep : hint_range(0.0, 1.0) = 0.6;

group_uniforms Film;
uniform float vignette : hint_range(0.0, 1.0) = 0.42;
uniform float grain : hint_range(0.0, 0.2) = 0.045;
uniform float flicker : hint_range(0.0, 0.1) = 0.018;
uniform float film_fps = 12.0;

group_uniforms Vitals;
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform float poison : hint_range(0.0, 1.0) = 0.0;
uniform float critical : hint_range(0.0, 1.0) = 0.0;
uniform float heart_rate = 1.2;          // beats per second
uniform float hurt : hint_range(0.0, 1.0) = 0.0;
uniform vec4 burn_color : source_color = vec4(1.0, 0.608, 0.259, 1.0);
uniform vec4 poison_color : source_color = vec4(0.420, 0.576, 0.220, 1.0);
uniform vec4 blood_color : source_color = vec4(0.722, 0.227, 0.180, 1.0);
uniform vec4 hurt_color : source_color = vec4(0.722, 0.227, 0.180, 1.0);

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 4x4 ordered dither threshold in [0, 1).
float bayer4(vec2 px) {
	ivec2 p = ivec2(mod(px, 4.0));
	int i = p.x + p.y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i] / 16.0;
}

// A soft mask cut into `levels` hard steps with ordered dither between them.
float dithered(float mask, vec2 px, float levels) {
	return clamp(floor(mask * levels + bayer4(px)) / levels, 0.0, 1.0);
}

vec3 ramp(float t) {
	t = clamp(t, 0.0, 1.0) * 4.0;
	if (t < 1.0) return mix(ramp_ink.rgb, ramp_shadow.rgb, t);
	if (t < 2.0) return mix(ramp_shadow.rgb, ramp_mid.rgb, t - 1.0);
	if (t < 3.0) return mix(ramp_mid.rgb, ramp_light.rgb, t - 2.0);
	return mix(ramp_light.rgb, ramp_paper.rgb, t - 3.0);
}

// Two thumps per beat: lub (strong) then dub (softer), then rest.
float heartbeat(float t) {
	float p = fract(t);
	float lub = exp(-p * 18.0);
	float dub = step(0.18, p) * exp(-(p - 0.18) * 16.0) * 0.65;
	return clamp(lub + dub, 0.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = floor(uv * virtual_size);          // art-grid pixel
	float tick = floor(TIME * film_fps);          // stepped film time
	vec3 src = texture(screen_tex, uv).rgb;

	// Rounded-rectangle edge distance: 0 at the centre, 1 at the edge midpoints.
	vec2 e2 = abs(uv - 0.5) * 2.0;
	float edge = pow(pow(e2.x, 5.0) + pow(e2.y, 5.0), 0.2);

	// --- Grade -----------------------------------------------------------------
	float l = luma(src);
	l = clamp((l - 0.5) * contrast + 0.5, 0.0, 1.0);
	vec3 graded = ramp(l);

	float chroma = max(src.r, max(src.g, src.b)) - min(src.r, min(src.g, src.b));
	vec3 accent_dir = normalize(accent_color.rgb - vec3(luma(accent_color.rgb)) + 1e-4);
	vec3 src_dir = normalize(src - vec3(luma(src)) + 1e-4);
	float accentness = smoothstep(0.80, 0.95, dot(src_dir, accent_dir)) * smoothstep(0.12, 0.30, chroma);
	vec3 gold_dir = normalize(gold_color.rgb - vec3(luma(gold_color.rgb)) + 1e-4);
	float goldness = smoothstep(0.90, 0.98, dot(src_dir, gold_dir)) * smoothstep(0.12, 0.30, chroma);
	float colorful = smoothstep(0.08, 0.30, chroma);
	// Critical HP drains everything but the blood.
	float keep_other = color_keep * (1.0 - 0.75 * critical);
	float keep = max(max(accentness * accent_keep, goldness * gold_keep * (1.0 - 0.75 * critical)), colorful * keep_other);
	// Kept colour still sits on the ramp's brightness so it belongs in the frame.
	vec3 tinted = src * (ramp(l) / max(luma(src), 0.04)) * 0.5 + src * 0.5;
	vec3 col = mix(graded, mix(src, tinted, 0.35), keep);
	col = mix(src, col, grade_strength);

	// --- Vitals ----------------------------------------------------------------
	// Burn: flames lick up from the bottom, flickering at 10 fps, with rising embers.
	if (burn > 0.0) {
		float ftick = floor(TIME * 10.0);
		float rise = 1.0 - uv.y;
		float tongues = value_noise(vec2(px.x / 9.0, px.y / 6.0 + ftick * 0.9));
		tongues = mix(tongues, value_noise(vec2(px.x / 4.0, px.y / 3.0 + ftick * 1.7)), 0.35);
		float height = 0.015 + 0.045 * burn;
		float flame = smoothstep(height + 0.06, 0.0, rise - tongues * 0.07 * (0.5 + burn));
		// A warm glow hugs the edges, strongest in the bottom corners.
		float side = smoothstep(0.80, 1.10, edge) * mix(0.0, 0.8, uv.y * uv.y) * burn;
		float m = clamp(max(flame * (0.6 + 0.4 * burn), side), 0.0, 1.0);
		float d = dithered(m, px, 4.0);
		// Glow, not paint: light the dark pixels, leave bright UI text standing.
		vec3 hot = mix(burn_color.rgb * 0.6, mix(burn_color.rgb, vec3(1.0, 0.92, 0.70), 0.4), d);
		float dark = 1.0 - smoothstep(0.35, 0.75, luma(col));
		col = mix(col, max(col, hot), d * mix(0.15, 0.65, dark));
		// Embers: one bright pixel in some cells of a grid that drifts upward.
		vec2 cell_px = px + vec2(0.0, floor(TIME * 18.0));
		vec2 cell = floor(cell_px / 7.0);
		float h = hash(cell + 17.0);
		vec2 spot = floor(vec2(hash(cell + 3.0), hash(cell + 9.0)) * 6.0);
		float ember = step(0.90, h) * float(all(equal(mod(cell_px, 7.0), spot)));
		ember *= smoothstep(0.40, 0.0, rise) * burn;
		col = mix(col, vec3(1.0, 0.86, 0.55), ember);
	}

	// Poison: green sickness at the edges that breathes slowly, and drips from the top.
	if (poison > 0.0) {
		float breath = 0.5 + 0.5 * sin(TIME * 2.1);
		breath = floor(breath * 4.0) / 4.0;
		float m = smoothstep(0.70 - 0.10 * poison, 1.10, edge) * (0.65 + 0.35 * breath);
		float d = dithered(m * (0.55 + 0.45 * poison), px, 4.0);
		vec3 sick = mix(col * poison_color.rgb * 1.5, poison_color.rgb * 0.45, 0.5);
		col = mix(col, sick, d * 0.85);
		// Drips: three-pixel columns whose length grows and shrinks with the breath.
		float column = floor(px.x / 3.0);
		float h = hash(vec2(column, 4.0));
		float len = (0.025 + 0.11 * h * h) * (0.75 + 0.25 * breath) * (0.5 + 0.5 * poison);
		float drip = step(0.62, h) * step(uv.y, len);
		float tip = step(uv.y, len) * step(len - 2.0 / virtual_size.y, uv.y);
		col = mix(col, poison_color.rgb * 0.55, drip * 0.9);
		col = mix(col, poison_color.rgb * 1.25, tip * step(0.62, h));
	}

	// Critical HP: a red vignette that beats like a heart.
	if (critical > 0.0) {
		float beat = heartbeat(TIME * heart_rate);
		float reach = 0.68 - 0.10 * beat;
		float m = smoothstep(reach, 1.12, edge) * (0.55 + 0.45 * beat);
		float d = dithered(m * critical, px, 5.0);
		col = mix(col, blood_color.rgb * mix(0.35, 0.9, d), d * 0.9);
		col *= 1.0 - 0.08 * beat * critical;   // the whole frame dims on the thump
	}

	// Hit: a short flash at the edges in the colour of what hurt.
	if (hurt > 0.0) {
		float m = smoothstep(0.60, 1.08, edge) * hurt;
		float d = dithered(m, px, 4.0);
		col = mix(col, hurt_color.rgb, d * 0.75);
	}

	// --- Film ------------------------------------------------------------------
	float v = smoothstep(0.55, 1.25, edge) * vignette;
	col *= 1.0 - dithered(v, px, 6.0);
	col *= 1.0 + (hash(vec2(tick, 7.0)) - 0.5) * 2.0 * flicker;
	float g = hash(px + vec2(tick * 37.0, tick * 91.0)) - 0.5;
	col += g * grain * mix(1.4, 0.6, luma(col));

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
