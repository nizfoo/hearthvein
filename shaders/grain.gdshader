shader_type canvas_item;
// Fine animated film grain over the whole screen. Grit on matter, light stays clean.

uniform float amount : hint_range(0.0, 0.3) = 0.075;

float rnd(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float n = rnd(floor(FRAGCOORD.xy) + fract(TIME * 7.0) * 113.0);
	COLOR = vec4(1.0, 0.95, 0.85, n * amount);
}
