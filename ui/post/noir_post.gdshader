shader_type canvas_item;
render_mode unshaded;

// Full-screen noir grade for Six Bullets to Midnight, drawn by a ColorRect on the
// top CanvasLayer (see noir_post.tscn, autoloaded as PostFX).
//
// 1. Grade: every pixel is mapped by brightness onto a five-step moonlit sepia ramp
//    (cool ink shadows, warm parchment highlights) that keeps overall brightness. Blood red survives in full, the
//    other saturated colours (gold UI, status icons) keep part of their colour, so
//    the screen reads as black-and-white film with one ink colour, Sin City style.
// 2. Vitals: low amber heat and upper green haze leave the centre clear.
//    Status hits pulse independently, even when the last stack expires.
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
uniform float burn_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float poison_pulse : hint_range(0.0, 1.0) = 0.0;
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

// All masks use the same 480 x 270 art grid as the combat HUD.
vec3 apply_vitals(vec3 col, vec2 px, float edge) {
	float x = px.x;
	float y = px.y;
	float side = min(x, virtual_size.x - 1.0 - x);
	float bottom = virtual_size.y - 1.0 - y;
	float t = floor(TIME * 10.0) / 10.0;

	// Leave room for turn, enemy name, intent, cylinder and the lower controls.
	float top_free = smoothstep(39.0, 65.0, x) * (1.0 - smoothstep(310.0, 344.0, x));
	float foot = smoothstep(135.0, 157.0, x) * (1.0 - smoothstep(287.0, 325.0, x));
	float gap = smoothstep(280.0, 304.0, x) * (1.0 - smoothstep(310.0, 324.0, x));
	float right_side = smoothstep(255.0, 340.0, x) * (1.0 - smoothstep(211.0, 242.0, y));
	float lower_free = max(mix(foot, gap, smoothstep(1.0, 12.0, bottom)),
		max(1.0 - smoothstep(105.0, 142.0, y), right_side));
	float intent = (1.0 - smoothstep(15.0, 40.0, abs(x - 240.0))) * smoothstep(7.0, 21.0, y);
	float hud_clear = min(mix(top_free, 1.0, smoothstep(36.0, 55.0, y)), lower_free) * (1.0 - intent);
	float rim = 1.0 - smoothstep(0.0, 46.0, side);

	if (critical > 0.0) {
		float beat = heartbeat(TIME * heart_rate);
		float red = (1.0 - smoothstep(0.0, 48.0 + beat * 38.0, side)) * (0.44 + 0.56 * beat);
		col = mix(col, vec3(0.68, 0.045, 0.025), red * critical * (0.17 + 0.83 * hud_clear) * 0.54);
	}

	// Light existing shadows and let the film pass supply the grain.
	float shadow = 1.0 - smoothstep(0.21, 0.75, luma(col));
	if (burn + burn_pulse > 0.0) {
		float level = max(burn, 0.57 * burn_pulse);
		float warmth = 0.76 + 0.13 * sin(t * 3.4 + x * 0.033) + 0.11 * sin(t * 2.2 - y * 0.055);
		float bank = smoothstep(77.0, 155.0, y);
		float border = max((1.0 - smoothstep(0.0, 20.0 + burn_pulse * 11.0, side)) * bank,
			1.0 - smoothstep(0.0, 14.0 + burn_pulse * 6.0, bottom));
		float pool = max(rim * bank, 1.0 - smoothstep(0.0, 31.0, bottom));
		float mask = max(lower_free, 0.18 * (1.0 - smoothstep(0.0, 4.0, min(side, bottom))));
		float light = (0.33 * border + 0.13 * pool) * warmth + burn_pulse * (0.22 * pool + 0.11 * border);
		vec3 flame = mix(vec3(0.78, 0.155, 0.032), vec3(1.0, 0.40, 0.045), border);
		col += flame * light * level * mask * shadow;

		// Broken ember line and occasional single-pixel sparks.
		float flick = value_noise(vec2(x * 0.051 + t * 0.26, y * 0.061 + t * 0.82));
		float ash = max((1.0 - smoothstep(0.0, 5.0, side)) * bank, 1.0 - smoothstep(0.0, 4.0, bottom));
		float wick = smoothstep(0.25, 0.86, flick) * ash;
		col = mix(col, vec3(1.0, 0.80, 0.27), level * mask * wick * (0.41 + 0.23 * burn_pulse));
		vec2 mote = px + floor(vec2(2.0 * sin(t * 1.6 + y * 0.03), 15.0 * t));
		vec2 cell = floor(mote / 18.0);
		vec2 offset = mod(mote, 18.0) - floor(vec2(hash(cell), hash(cell + 78.0)) * 17.0);
		float ember = step(0.62 - 0.22 * burn_pulse, hash(cell + 12.0)) * step(length(offset), 0.35);
		float reach = max(1.0 - smoothstep(0.0, 62.0, bottom), rim * bank);
		col += vec3(1.0, 0.61, 0.16) * ember * reach * level * mask * (0.78 + 0.2 * burn_pulse);
	}

	if (poison + poison_pulse > 0.0) {
		float level = max(poison, 0.57 * poison_pulse);
		float breath = 0.82 + 0.18 * sin(t * 1.8 + x * 0.022);
		float high = 1.0 - smoothstep(60.0, 125.0, y);
		float distance_px = min(y, side * 1.25 + max(0.0, y - 62.0) * 0.4);
		float halo = 1.0 - smoothstep(0.0, 33.0 + poison_pulse * 17.0, distance_px);
		float border = 1.0 - smoothstep(0.0, 11.0 + poison_pulse * 6.0, distance_px);
		float falloff = (0.34 * halo + 0.15 * border) * breath + 0.31 * poison_pulse * halo;
		vec3 vapor = mix(vec3(0.055, 0.20, 0.105), vec3(0.55, 0.82, 0.15), 0.35 + 0.53 * border);
		col += vapor * falloff * level * shadow * hud_clear * high;

		// Sparse traces gather and fade along the top.
		float seed = hash(vec2(floor(x / 64.0), 19.0));
		float dx = abs(mod(x, 64.0) - floor(12.0 + 40.0 * seed));
		float cycle = 0.5 + 0.5 * sin(t * (1.0 + seed) + seed * 22.0);
		float tip = floor(1.0 + cycle * cycle * (3.0 + seed * 3.0 + poison_pulse * 3.0));
		float bead = (1.0 - smoothstep(0.25, 1.8, dx)) * (1.0 - smoothstep(tip - 1.0, tip + 1.0, y));
		float stain = (1.0 - smoothstep(0.0, 3.0, y)) * (0.46 + 0.35 * sin(x * 0.089 + t * 0.45));
		vec3 liquid = mix(vec3(0.22, 0.42, 0.062), vec3(0.61, 0.86, 0.13), cycle);
		float ink = max(stain, bead * cycle) * top_free * level;
		col = mix(col, liquid, ink * (0.51 + 0.23 * poison_pulse));
	}
	return mix(col, hurt_color.rgb, 0.65 * hurt * smoothstep(0.72, 1.09, edge) * hud_clear);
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
	if (burn + poison + critical + hurt + burn_pulse + poison_pulse > 0.0) {
		col = apply_vitals(col, px, edge);
	}

	// --- Film ------------------------------------------------------------------
	float v = smoothstep(0.55, 1.25, edge) * vignette;
	col *= 1.0 - dithered(v, px, 6.0);
	col *= 1.0 + (hash(vec2(tick, 7.0)) - 0.5) * 2.0 * flicker;
	float g = hash(px + vec2(tick * 37.0, tick * 91.0)) - 0.5;
	col += g * grain * mix(1.4, 0.6, luma(col));

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
