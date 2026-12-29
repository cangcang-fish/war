shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
varying vec3 edge;
varying vec3 local;
varying vec2 pulse;
void vertex(){
	edge=COLOR.rgb;
	local=VERTEX;
	pulse=INSTANCE_CUSTOM.xy;
	if (pulse.x < 0.) {
		VERTEX.x+=VERTEX.y*2.0;
	}
}
void fragment(){
	vec3 n=normalize(NORMAL);
	float rim=pow(1.-abs(dot(n,VIEW)),3.);
	float height=clamp(local.y,0.,1.);
	float depth=clamp(.5+.5*dot(n,vec3(.65,.54,.43)),0.,1.);
	vec3 feather=smoothstep(vec3(.0),max(fwidth(edge)*.85,vec3(.001)),edge);
	float seam=1.-min(feather.x,min(feather.y,feather.z));
	float band=height-pulse.x*1.85+.12+.09*sin(pulse.y*7.);
	float glint=exp(-abs(band)*10.);
	float crack=abs(local.x*.41+local.z*.28+height+.082*sin(local.z*6.+pulse.y)-.39);
	float fault=(1.-smoothstep(.0,.048,crack))*smoothstep(.19,.53,pulse.x);
	// Internal stress planes viewed through the near facet. Thin broken
	// highlights scroll up the planes, then diverge as the cluster breaks.
	vec3 eye=reflect(-VIEW,n);
	float plane=local.z*.56+local.x*.43+height*2.45+eye.y*.31+pulse.y;
	float ripple=sin(plane*13.3)*.063+sin(plane*34.5)*.018;
	float hair=abs(fract(plane+local.x*.32+ripple)-.5);
	float vein=(1.-smoothstep(.0,.061,hair))*(.21+.79*height);
	float slice=fract(height*2.7+eye.x*.54+ripple+local.z*.24);
	float stria=smoothstep(.43,.67,slice)*(1.-smoothstep(.78,.95,slice));
	float body=.14+.46*depth*depth+.19*stria;
	vec3 blue=mix(vec3(.009,.044,.16),vec3(.062,.49,.73),body);
	ALBEDO=mix(blue,vec3(.29,.67,.81),height*height*.74);
	ROUGHNESS=.18+.21*height;
	SPECULAR=.61;
	EMISSION=vec3(.21,.79,1.)*(.056+.24*rim+.2*glint+.37*fault+.08*stria)+
		vec3(.63,.94,1.)*((.068+.57*glint+.35*height)*seam+vein*(.33+.43*glint));
	ALPHA=clamp(.63+.19*depth+.15*rim+.24*seam+.19*vein,.55,.98);

}