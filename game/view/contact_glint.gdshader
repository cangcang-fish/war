shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, shadows_disabled, skip_vertex_transform;

// One transient per recorded contact. XYZ = direction across the armour,
// scale and duration are carried independently of the attack pose.
uniform float seconds;
uniform float pixel_scale;
varying vec4 ink;
varying float cooling;
void vertex() {
	vec3 point=(VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz,1.0)).xyz;
	float t=(seconds-INSTANCE_CUSTOM.x)/MODEL_MATRIX[1].y;
	cooling=clamp(t,0.0,1.0);
	ink=COLOR;
	if (t<0.0 || t>=1.0) {
		VERTEX=vec3(0.0,0.0,1.0);
	} else {
		vec2 dir=(VIEW_MATRIX*vec4(INSTANCE_CUSTOM.yzw,0.0)).xy;
		dir=length(dir)>0.001 ? normalize(dir) : vec2(1.0,0.0);
		float scale=MODEL_MATRIX[0].x*pixel_scale;
		vec2 coords=UV*2.0-1.0;
		// A shallow depth bias lets the glint sit on the front of a chest.
		VERTEX=point+vec3((dir*coords.x+vec2(-dir.y,dir.x)*coords.y)*scale,0.047);
	}
}
void fragment() {
	vec2 p=(UV*2.0-1.0)/(1.0-0.39*cooling);
	float hot=1.0-smoothstep(0.0,0.78,cooling);
	float edge=exp(-dot(p,p)*4.5);
	float flash=exp(-dot(p,p)*17.5);
	float cut=exp(-abs(p.y+p.x*0.27)*18.0-abs(p.x)*2.9);
	float glow=0.49*edge+0.69*flash+hot*cut;
	ALBEDO=mix(ink.rgb,min(vec3(1.0),ink.rgb*1.12+vec3(0.37,0.31,0.17)),flash*hot);
	ALPHA=ink.a*min(glow,1.0)*(1.0-smoothstep(0.13,1.0,cooling));
}
