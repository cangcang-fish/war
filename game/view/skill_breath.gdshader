shader_type canvas_item;
render_mode unshaded;
uniform float phase;
uniform float offset;
uniform sampler2D turbulence : repeat_enable, filter_linear;

float field(vec2 p) {
	return texture(turbulence,p).r * .54
		+ texture(turbulence,p*2.07+vec2(.23,.46)).r * .29
		+ texture(turbulence,p*4.23).r * .17;
}
void fragment() {
	// Local x follows the jet. Advect the noisy edge faster than the
	// incandescent core, and let the remaining embers break up at the tip.
	float x=UV.x*1.32-.06;
	float y=(UV.y-.5)*1.04;
	float advect=phase*2.34;
	vec2 uv=vec2(x*.46-advect,y*.80+offset);
	float drift=field(uv*.7);
	float curl=(drift-.5)*(.048+.47*max(x,0.));
	float hot=field(uv+vec2(drift*.10,curl));
	float grain=field(vec2(x*.98-advect*1.5,y*1.88+offset)+hot*.11);
	float open=smoothstep(0.,.21,phase);
	float front=open*1.02+.19*(grain-.45);
	float tail=smoothstep(.43,1.,phase)*.91;
	float centre=y+curl+.023*x*sin(x*7.-phase*13.);
	float w=.022+max(0.,x)*(.164+.11*hot);
	float depth=1.-abs(centre)/w;
	float feathers=(hot-.50)*1.52+(grain-.45)*.94;
	float tongue=field(uv*vec2(.83,2.63)-vec2(phase*.54,curl));
	float flame=depth+feathers*(.31+1.62*x)-x*.27+(tongue-.51)*.43;
	float envelope=smoothstep(-.018,.017,x)*(1.-smoothstep(front-.15,front+.14,x))
		*smoothstep(tail-.12,tail+.04,x+(.18*hot-.055)*tail);
	float f=flame+.08*grain;
	float edge=1.-smoothstep(.08,.83,flame);
	float soot=smoothstep(.37,.62,tongue)*edge*max(.0,x);
	vec3 tint=mix(vec3(.5,.042,.012),vec3(1.,.185,.014),smoothstep(-.17,.3,f));
	tint=mix(tint,vec3(1.,.68,.045),smoothstep(.29,.73,f));
	tint=mix(tint,vec3(1.,.974,.70),smoothstep(.72,1.21,f));
	float haze=.32*exp(-abs(centre)/(w*1.45));
	float alpha=mix(haze,.94,smoothstep(-.16,.17,flame));
	tint=mix(tint,vec3(.27,.066,.037),clamp(soot,.0,.87));
	COLOR=vec4(tint,alpha*envelope*(1.-smoothstep(.60,.99,phase)));
}
