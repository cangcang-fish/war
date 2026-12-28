shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform float tm=0.;
void vertex(){
	// MultiMesh instance data gives each sprite a motion, speed and phase.
	float mode=INSTANCE_CUSTOM.r;
	float phase=INSTANCE_CUSTOM.b;
	float k=tm+phase;
	float s=.94+.09*sin(k*2.1);
	vec3 shift=vec3(0.);
	if (mode>.5 && mode<2.5){
		float t=fract(tm*INSTANCE_CUSTOM.g+phase);
		shift=vec3(t*t*(mode<1.5 ? 10. : 2.7)+sin(k*2.+t*4.),t*(mode<1.5 ? 25. : 13.),cos(4.*phase)*1.55);
		s=.04+sin(t*3.14159)*(.7+t*.65);
	} else if (mode>2.5 && mode<3.5){
		shift=vec3(sin(k*.53)*14.,sin(k)*1.8,cos(k*.41)*6.);
	} else if (mode>3.5 && mode<4.5){
		shift=vec3(2.8*cos(k*1.23),sin(phase+k)*2.44,3.1*sin(1.74*k));
		s=.70+.30*sin(k*3.3);
	} else if (mode>5.5){
		float t=fract(tm*1.75+phase);
		shift=vec3(-t*2.7,-t*INSTANCE_CUSTOM.g,.4);
		s=sin(t*3.14159);
	} else if (mode>4.5){
		s=.91+.15*sin(k*9.2)+.08*sin(k*22.);
	}
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]+vec4(shift,0.));
	VERTEX.xy*=s*vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
}
void fragment(){
	vec2 d=2.*(UV-.5);
	ALBEDO=OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
	ALPHA=COLOR.a*pow(max(0.,1.-dot(d,d)),2.7);
}
