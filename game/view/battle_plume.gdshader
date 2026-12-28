shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D cloud : repeat_enable, filter_linear;
uniform float seconds;
varying float age;
varying float seed;
varying float kind;
void vertex(){
	// Four presentation parameters per particle, no timers or nodes per hit.
	float dt=seconds-INSTANCE_CUSTOM.x;
	kind=INSTANCE_CUSTOM.w;
	seed=float(INSTANCE_ID)*.618;
	float f=dt/max(.01,INSTANCE_CUSTOM.y);
	if(kind>3.5) f=fract(f+seed);
	age=clamp(f,0.,1.);
	if(f<0. || f>=1.){
		VERTEX=vec3(0.);
	}else{
		float h=INSTANCE_CUSTOM.z;
		float a=age;
		float growth=.34+.75*sqrt(a);
		vec3 drift=vec3(h*a,.095*a,.018*a);
		if(kind>3.5){
			drift=vec3(.66*a+.09*sin(8.*a+seed),1.16*a,0.);
			growth=.3+1.08*a;
		}else if(kind>2.5){
			drift=vec3(h*a,.19*a+1.05*a*(1.-a),.07*sin(seed*10.)*a);
			growth=1.-.53*a;
		}else if(kind>1.5){
			drift=vec3(h*(1.-(1.-a)*(1.-a))+.24*a,.29*a+.065*sin(3.14*a),0.);
			growth=.27+1.15*sqrt(a);
		}else if(kind>.5){
			drift=vec3(h*sqrt(a),.135*a+.16*sin(3.14159*a),0.);
		}
		// Quad faces the overview camera. Convert the world drift to its local axes.
		VERTEX*=growth;
		VERTEX+=vec3(dot(drift,normalize(MODEL_MATRIX[0].xyz))/length(MODEL_MATRIX[0].xyz),
			dot(drift,normalize(MODEL_MATRIX[1].xyz))/length(MODEL_MATRIX[1].xyz),
			dot(drift,normalize(MODEL_MATRIX[2].xyz)));
	}
}
void fragment(){
	vec2 p=UV-.5;
	float a=age;
	if(kind>2.5 && kind<3.5){
		ALBEDO=COLOR.rgb;
		ALPHA=COLOR.a*(1.-a*a)*(1.-smoothstep(.23,.5,length(p)));
	}else{
		vec2 sample_pos=UV*.37+vec2(seed+.05*a,seed*.72+a*.19);
		float n=texture(cloud,sample_pos).r*.69+texture(cloud,sample_pos*2.83-vec2(0.,a*.22)).r*.31;
		float d=length(p)*2.+.56*(.5-n);
		float cover=(1.-smoothstep(.07,1.,d))*(.28+1.1*n);
		float life=smoothstep(0.,kind>3.5?.22:.08,a)*(1.-smoothstep(.15,1.,a));
		ALBEDO=COLOR.rgb*(.78+.42*n-.21*p.y);
		ALPHA=COLOR.a*cover*life;
	}
}
