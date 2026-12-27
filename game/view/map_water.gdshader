shader_type spatial;
render_mode unshaded;
uniform bool charted=false;
uniform sampler2D coast : filter_linear, repeat_disable;
uniform float phase=0.;
uniform float strength=0.;
varying vec2 surface;
varying vec3 base;
float jitter(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
void vertex(){
	surface=VERTEX.xz;
	base=OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
}
void fragment(){
	vec3 c=base;
	if(charted){
		// Atlas data is linear. Sample the authored signed distance even
		// between mesh vertices so the surf follows small coves at zoom.
		vec2 uv=(surface*vec2(1.,.65)+vec2(100.5,75.5))/vec2(1200.,800.);
		vec2 outside=(uv-clamp(uv,vec2(0.),vec2(1.)))*vec2(1200.,800.);
		float d=(texture(coast,uv).r-.5)*168.-length(outside);
		float shelf=smoothstep(-78.,-4.,d);
		float shallows=smoothstep(-25.,5.,d);
		float foam=smoothstep(-5.,1.,d);
		vec3 sea=mix(vec3(.032,.109,.206),vec3(.059,.313,.488),shelf);
		sea=mix(sea,vec3(.216,.690,.741),shallows);
		sea=mix(sea,vec3(.608,.847,.823),foam*.62);
		float wash=sin(surface.x*.034+surface.y*.011)*sin(surface.y*.049);
		sea*=1.+.038*wash;
		vec2 tile=surface/vec2(9.,6.);
		vec2 cell=floor(tile);
		vec2 stripe=(fract(tile)-.5)*vec2(1.,5.);
		stripe.y+=stripe.x*.38;
		float dash=(1.-smoothstep(.04,.34,length(stripe)))*step(.76,jitter(cell));
		sea+=vec3(.13,.26,.30)*dash*(.32+.68*shelf);
		c=OUTPUT_IS_SRGB ? sea : pow(sea,vec3(2.2));
	}
	if(strength>0.){
		// Anchor all glints to the water mesh so bridges and cliffs occlude them.
		vec2 uv=surface/vec2(10.,8.);
		vec2 tile=floor(uv);
		float p=jitter(tile)*6.283185;
		float a=p+phase*4.;
		float f=.5+.5*cos(a);
		vec2 v=fract(uv)-.5;
		v-=vec2(.082*sin(a)+.18*(jitter(tile+4.)-.5),.20*sin(a)+.056*cos(p+5.*phase)+.16*(jitter(tile+7.)-.5));
		v.y-=.064*v.x+.5*v.x*v.x;
		float size=.10+.205*jitter(tile+23.);
		float dash=1.-smoothstep(.58,1.,length(v/vec2(size*max(.1,f),.09)));
		float flash=1.-smoothstep(.0,.26,abs(v.x)*2.+abs(v.y)*.68);
		float sun=step(.82,jitter(tile+12.))*smoothstep(.83,1.,f);
		c+=vec3(.46,.77,.76)*strength*(dash*.78*f*f*f+flash*sun);
	}
	ALBEDO=c;
}
