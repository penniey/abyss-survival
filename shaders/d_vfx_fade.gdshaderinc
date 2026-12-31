// Only for Khafre: he turns into a fine dot pattern right in front of the lens, and where he stands between the camera and the hero.
// `lens_fade` = metres before the camera where it begins; 0 = off. Shadows never fade.
uniform float lens_fade = 0.0;
global uniform vec3 depths_hero;                          // chest of the hero (crypt_light.gd)

bool faded(vec3 view_pos, vec3 world_pos, vec3 cam, vec2 frag) {
	if (lens_fade <= 0.0) { return false; }
	float gone = 1.0 - smoothstep(0.45 * lens_fade, lens_fade, length(view_pos));
	vec3 eye = depths_hero - cam;
	float len = length(eye);
	if (len < 8.0) {
		vec3 rel = world_pos - cam;
		float along = dot(rel, eye) / (len * len);
		float off = length(rel - eye * along);
		gone = max(gone, (1.0 - smoothstep(0.55, 1.15, off)) * (1.0 - smoothstep(0.66, 0.86, along)) * step(0.0, along));
	}
	return gone * 0.90 > fract(52.9829189 * fract(dot(floor(frag), vec2(0.06711056, 0.00583715))));
}
