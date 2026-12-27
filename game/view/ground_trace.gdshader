shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D brush : source_color, filter_linear, repeat_disable;
uniform sampler2D road : source_color, filter_nearest, repeat_disable;
uniform bool tiled = false;
uniform bool use_road = false;
uniform float gain = 1.0;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}
void fragment() {
	vec4 mark = texture(brush, UV);
	float intensity = 1.;
	if (tiled && use_road) {
		// OldRoad's Causeway quad spans 14.12 x 10.432 around (3.5,3).
		vec2 st = (world - vec2(3.5,3.)) / vec2(14.12,10.432) + .5;
		vec3 stone = texture(road,st).rgb;
		float seam = smoothstep(.24,.44,stone.r);
		intensity = mix(.62,1.,seam);
	}
	ALBEDO = mark.rgb;
	ALPHA = mark.a * gain * intensity * COLOR.a;
}
