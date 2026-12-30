shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, shadows_disabled, skip_vertex_transform;

// One transient per recorded contact. XYZ = direction across the armour,
// scale and duration are carried independently of the attack pose.
uniform float seconds;
uniform float pixel_scale;
varying vec4 ink;
varying float cooling;
varying float accent;
void vertex() {
	vec3 point=(VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz,1.0)).xyz;
	float t=(seconds-INSTANCE_CUSTOM.x)/MODEL_MATRIX[1].y;
	cooling=clamp(t,0.0,1.0);
	ink=COLOR;
	float age=seconds-INSTANCE_CUSTOM.x;
	accent=step(1.5,MODEL_MATRIX[2].z)*(1.-smoothstep(.009,.05,age));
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
	float glow=0.27*edge+0.74*flash+hot*cut;
	float rim=exp(-abs(p.y+p.x*.27+.14)*8.-abs(p.x)*2.4);
	vec3 core=mix(ink.rgb,vec3(1.,.988,.921),accent*flash);
	ALBEDO=mix(ink.rgb*.27,core,smoothstep(.06,.55,glow));
	ALPHA=ink.a*min(max(glow,.46*rim),1.)*(1.-smoothstep(.13,1.0,cooling));
}
