// Colours and light of the slime finish that every shader of that look shares.
// Used by slime_finish.gdshaderinc and by the two plant shaders that move their own vertices (f1_meshy_flora, f1_mushroom).

const vec3 SLIME_RIM = vec3(0.483, 0.932, 1.0);           // linear value of the slime's rim colour

vec3 pure_hue(vec3 c) {
	return c / max(max(c.r, max(c.g, c.b)), 0.02);
}

// Wide soft light. Shadows stay in the object's own colour. skin 1 = no hard shade edge.
// The engine multiplies DIFFUSE_LIGHT by ALBEDO. Do not multiply by it here as well: that is what made
// the hero and the goblins nearly black.
vec3 slime_light(vec3 normal, vec3 light, vec3 albedo, vec3 incoming, float skin) {
	float wrap = clamp((dot(normalize(normal), light) + 0.60) / 1.60, 0.0, 1.0);
	wrap = wrap * wrap * (3.0 - 2.0 * wrap);
	wrap = mix(wrap, 0.45 + 0.55 * wrap, skin);
	float warm = clamp((albedo.r - albedo.b) / max(albedo.r, 0.02) * 1.6, 0.0, 1.0);
	vec3 lc = incoming / (vec3(1.0) + incoming * 0.60);
	lc = mix(lc, vec3(dot(lc, vec3(0.30, 0.50, 0.20))), 0.50);   // coloured lamps tint only half, so colours stay clean
	vec3 shade_hue = mix(vec3(0.147, 0.342, 0.708), vec3(0.787, 0.274, 0.214), warm);
	vec3 shade = mix(mix(vec3(1.0), pure_hue(albedo), 0.55), shade_hue, 0.30);
	return mix(shade, vec3(1.0), smoothstep(0.10, 0.75, wrap)) * wrap * lc;
}
