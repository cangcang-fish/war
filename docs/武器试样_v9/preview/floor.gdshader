shader_type spatial;
render_mode cull_disabled;
uniform sampler2D stone:repeat_enable,filter_linear_mipmap;
varying vec3 loc;
void vertex(){ loc=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float noise(vec2 p){return texture(stone,p).r;}
float mark(float x,float w){return 1.-smoothstep(w,w+.009,abs(x));}
void fragment(){
	vec2 p=loc.xz;
	float n=noise(p*.161)*.5+noise(p*.42)*.32+noise(p*1.18)*.18;
	float fine=noise(p*1.99);
	vec2 q=p+vec2(n-.5,noise(p*.376)-.5)*.075;
	q.y+=.37;
	float row=floor(q.y/.76);
	vec2 box=vec2((q.x+.56*mod(row,2.))/1.14,q.y/.76);
	vec2 grid=abs(fract(box)-.5)*vec2(1.14,.76);
	vec2 margin=vec2(.57,.38)-grid;
	float seam=min(margin.x,margin.y);
	float tile=noise(floor(box)*.1457);
	float h=smoothstep(.008,.047,seam);
	float stonecolor=(.43+n*.74+tile*.35)*(.83+.4*fine)*(.32+.68*h);
	float radius=length(p);
	float angle=atan(p.y,p.x+.00001);
	float ring=mark(radius-3.15,.012)+mark(radius-3.36,.007)+mark(radius-3.43,.016);
	float tick=step(.89,cos(angle*80.))*mark(radius-3.251,.064);
	float rune=mark(abs(fract(angle*7.639)*2.-1.)*.11-abs(radius-3.26),.01)*mark(radius-3.26,.085);
	float detail=clamp((tick+rune+ring)*smoothstep(.19,.56,n)*h,0.,1.);
	vec3 base=mix(vec3(.036,.049,.080),vec3(.102,.118,.146),tile*.59);
	ALBEDO=mix(base*stonecolor*.76,vec3(.35,.196,.091),detail*.69)*(.13+.87*(1.-smoothstep(2.55,7.25,radius)));
	float haze=smoothstep(3.1,12.,radius);
	vec3 tint=mix(vec3(.016,.024,.061),vec3(.038,.049,.086),noise(p*.038));
	EMISSION=tint*(.22+.73*haze)*(.7+.31*tile)+vec3(.10,.04,.011)*detail;
	SPECULAR=.14;
	ROUGHNESS=clamp(.85+.19*(n-.45)-.42*detail,.31,.95);
	METALLIC=.36*detail;
	float bump=.13*n+.024*fine+.105*h-.016*detail;
	NORMAL=normalize(NORMAL-vec3(dFdx(bump),-dFdy(bump),0.)*2.);
}
