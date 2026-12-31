shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Bed of coals under a fire: chunky plum-dark lumps with a pale ash top, orange heat from below and between them.
// UV2.x = seed of the lump. The heat breathes slowly, every lump in its own time.
uniform vec4 crust : source_color = vec4(0.20, 0.13, 0.19, 1.0);
uniform vec4 ash : source_color = vec4(0.52, 0.44, 0.48, 1.0);
uniform vec4 heat : source_color = vec4(1.0, 0.34, 0.05, 1.0);
uniform vec4 heat_high : source_color = vec4(1.0, 0.74, 0.26, 1.0);
uniform float power : hint_range(0.0, 3.0) = 1.0;

varying float v_up;
varying float v_low;

void vertex() {
	v_up = NORMAL.y;
	v_low = UV.y;
}

void fragment() {
	float breath = 0.5 + 0.5 * sin(TIME * (0.9 + UV2.x * 0.8) + UV2.x * 40.0);
	float h = smoothstep(0.18, -0.75, v_up + (v_low - 0.45) * 0.9) * (0.65 + 0.35 * breath);
	h = max(h, smoothstep(0.78, 0.92, UV2.x) * 0.62 * (0.6 + 0.4 * breath));     // a few glow through and through
	ALBEDO = mix(mix(crust.rgb, ash.rgb, smoothstep(0.55, 0.95, v_up) * 0.5), heat.rgb * 0.5, h);
	ROUGHNESS = 1.0;
	EMISSION = mix(heat.rgb, heat_high.rgb, h * h) * h * 1.1 * power;
}
