shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
#include "res://view/landmark_pose.gdshaderinc"
uniform bool colored = false;
uniform vec3 dye : source_color;
uniform int kind = 0;
uniform float rise = 1.0;
uniform int style = -1;
uniform float glow = 0.0;
uniform float clock = 0.0;
varying vec3 tint;

void vertex() {
	vec3 rgb = COLOR.rgb;
	landmark_pose(VERTEX, rgb, kind, clock, MODEL_MATRIX[3].x);
	// Stagger outer towers, palisades, branches and spires separately.
	// Clamp submerged vertices at the footing so nothing pokes through
	// the far side of a slope while the building is being replaced.
	if (rise < 1.) {
		float delay = 0.;
		if (style == 0) delay = .33*(1.-smoothstep(.18,.56,length(VERTEX.xz)));
		if (style == 1) delay = .32*clamp(.5-.61*VERTEX.z,0.,1.);
		if (style == 2) {
			delay = .27*smoothstep(.26,1.2,VERTEX.y);
			VERTEX.xz *= mix(.35,1.,smoothstep(.0,.85,rise));
		}
		if (style == 3) delay = .22*clamp(.5+.66*VERTEX.x,0.,1.);
		float progress = smoothstep(delay,.76+delay*.7,rise);
		VERTEX.y = max(-.06, VERTEX.y-(1.-progress)*max(1.65,VERTEX.y+.06));
	}
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float key = max(0.,dot(n,normalize(vec3(-.77,1.,.34))));
	vec3 paint = OUTPUT_IS_SRGB ? pow(rgb,vec3(1./2.2)) : rgb;
	tint = colored ? dye : paint*(.71+.52*key+.09*n.y+glow*.45);
}

void fragment() {
	EMISSION = tint * .76;
	ALBEDO = tint * .24;
}
void light() {
	DIFFUSE_LIGHT += vec3(ATTENUATION);
}
