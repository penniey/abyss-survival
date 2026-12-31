shader_type spatial;
render_mode specular_disabled, cull_disabled;
// The slime finish. All rules, uniforms and lighting are in the shared file; change them there.
#define HERO_DYE
#include "res://shaders/slime_finish.gdshaderinc"
