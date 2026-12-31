shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
// Short grass of the open Rift arenas: real bent blades (arena_kit.gd grass()). The foot of every blade has exactly the colour of
// the painted ground below it, the tip is lighter, so grass and ground are one surface. Light and shade as in arena_terrain.
global uniform vec3 depths_fill;
uniform sampler2D ground_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float ground_size = 5.0;
uniform float mask_half = 64.0;
uniform vec4 ground_tint : source_color = vec4(1.0);
uniform vec4 tip_tint : source_color = vec4(0.80, 0.95, 0.62, 1.0);
uniform float tip_gain = 1.55;
uniform float saturation = 0.95;
uniform float far_end = 58.0;
uniform float wind = 0.10;
uniform float hemi_gain = 0.28;
uniform vec4 hemi_sky : source_color = vec4(0.40, 0.62, 0.72, 1.0);
uniform vec4 shade_tint : source_color = vec4(0.62, 0.80, 1.0, 1.0);
uniform float light_gain = 1.15;
varying vec3 foot;
varying float up;
varying float vary;

void vertex() {
	foot = MODEL_MATRIX[3].xyz;
	up = UV.y;
	vary = texture(noise_tex, foot.xz / 17.0).r;
	float d = length(CAMERA_POSITION_WORLD - foot);
	VERTEX *= 1.0 - smoothstep(far_end * 0.7, far_end, d);          // sinks into the ground far away, never pops
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = textureLod(noise_tex, w.xz / 14.0 + TIME * vec2(0.035, 0.02), 1.0).r - 0.5;
	w.xz += vec2(0.8, 0.5) * (gust * 2.2 + 0.25 * sin(TIME * 2.3 + w.x * 1.7 + w.z)) * wind * up * up;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec3 g = textureLod(ground_tex, foot.xz / ground_size, 3.0).rgb * ground_tint.rgb;
	vec3 tip = g * tip_gain * mix(tip_tint.rgb, vec3(1.0, 0.96, 0.66), smoothstep(0.52, 0.72, vary) * 0.6);
	vec3 c = mix(g * 0.86, tip, smoothstep(0.05, 1.0, up));
	c = mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, saturation);
	float a = texture(mask_tex, foot.xz / (mask_half * 2.0) + 0.5).a;
	c *= mix(0.42, 1.0, a);
	c *= mix(vec3(0.74, 0.86, 1.0), vec3(1.0), a);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);         // lit like the ground it stands on
	EMISSION = c * hemi_sky.rgb * depths_fill * hemi_gain * 0.56;
}

void light() {
	float wrap = clamp((dot(NORMAL, LIGHT) + 0.44) / 1.44, 0.0, 1.0);
	wrap = wrap * wrap * (3.0 - 2.0 * wrap);
	vec3 lc = LIGHT_COLOR / (vec3(1.0) + LIGHT_COLOR * 0.20);
	float through = pow(max(dot(-VIEW, LIGHT), 0.0), 3.0) * up * 0.8;           // light shines through the tips
	DIFFUSE_LIGHT += lc * ATTENUATION * ((0.10 + 0.90 * wrap) * mix(shade_tint.rgb, vec3(1.0), smoothstep(0.05, 0.65, wrap)) + through) * light_gain * 1.08 / PI;
}
