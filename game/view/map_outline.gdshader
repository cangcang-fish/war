shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

#include "res://view/landmark_pose.gdshaderinc"

uniform int kind;
uniform float clock;
uniform sampler2D silhouette : filter_linear, repeat_disable;
uniform vec3 center;
uniform float span = 1.0;
uniform float pixel;
uniform float strength;
uniform vec3 gold : source_color = vec3(1.0, .913, .645);
uniform vec3 ink : source_color = vec3(.23, .134, .085);

varying vec2 mask_uv;

void vertex() {
	vec3 rgb = COLOR.rgb;
	landmark_pose(VERTEX, rgb, kind, clock, MODEL_MATRIX[3].x);
	// A camera-relative coordinate is independent of viewport stretch, pan
	// and clip-space Y orientation. Keep normal scene depth testing enabled.
	vec4 pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	mask_uv = (pos.xy - (VIEW_MATRIX * vec4(center, 1.0)).xy) * vec2(1.0,-1.0) / span + .5;
	pos.z += .012;
	POSITION = PROJECTION_MATRIX * pos;
}

float outside(vec2 p, float r) {
	vec2 x = vec2(r,0.0);
	vec2 y = x.yx;
	vec2 a = (x+y)*.7071;
	vec2 b = (x-y)*.7071;
	float h = min(texture(silhouette,p+x).a, texture(silhouette,p-x).a);
	float v = min(texture(silhouette,p+y).a, texture(silhouette,p-y).a);
	float d = min(texture(silhouette,p+a).a, texture(silhouette,p-a).a);
	float e = min(texture(silhouette,p+b).a, texture(silhouette,p-b).a);
	return 1.0 - min(min(h,v),min(d,e));
}

void fragment() {
	// Erode the union, not each mesh. Shared walls and tower joints stay
	// undecorated. The stroke sits inside the depth-tested visible surface.
	float line = outside(mask_uv, pixel * 3.0);
	float edge = outside(mask_uv, pixel);
	ALBEDO = mix(gold, ink, edge * .86);
	ALPHA = max(line, edge) * strength;
}
