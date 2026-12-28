shader_type canvas_item;
render_mode unshaded;
uniform float t;
uniform int family;
uniform float gain;
uniform float lift;
uniform float squash;
uniform sampler2D turbulence : repeat_enable, filter_linear;
float n(vec2 p){return texture(turbulence,p/128.).r;}
float fb(vec2 p){return n(p)*.54+n(p*2.16+15.)*.27+n(p*4.6)*.135+n(p*9.7)*.055;}
float bell(float d,float k){return exp(-abs(d)*k);}
float disk(float d,float radius,float fall){return 1.-smoothstep(radius,radius+fall,d);}
vec3 ember(float x){
	vec3 c=mix(vec3(.14,.016,.035),vec3(.88,.09,.009),smoothstep(.14,.47,x));
	c=mix(c,vec3(1.,.5,.028),smoothstep(.42,.77,x));
	return mix(c,vec3(1.,.96,.61),smoothstep(.75,1.16,x));
}
void fragment(){
	vec2 p=UV*vec2(4.4,4.55)-vec2(2.2,2.77);
	vec2 g=vec2(p.x,p.y/max(.4,squash));
	float r=length(g);
	float theta=atan(g.y,g.x+.00001);
	float f=smoothstep(.24,.95,t);
	float a=smoothstep(0.,.07,t)*(1.-smoothstep(.62,.995,t));
	vec3 rgb=vec3(0.);
	float op=0.;
	if(family==1){
		float fall=1.-smoothstep(-.12,.28,t);
		vec2 dir=normalize(vec2(.78,-1.));
		vec2 d=p-dir*fall*2.55;
		vec2 q=vec2(dot(d,vec2(-dir.y,dir.x)),dot(d,dir));
		float streak=max(0.,q.y);
		float edge=length(q);
		float turbulence1=fb(vec2(q.x*35.,q.y*12.-t*63.));
		float noise=fb(vec2(q.x*21.+turbulence1*6.,q.y*7.-t*57.));
		float spine=q.x+.11*streak*sin(q.y*9.-t*29.);
		float flame=1.-length(vec2(spine*2.68,min(0.,q.y)*2.8+streak*.52))+.86*(noise-.39);
		float flight=1.-smoothstep(.27,.405,t);
		float rock=length(q)+.086*turbulence1;
		float lava=fb(d*23.+t*17.);
		vec3 fire=ember(flame+.14*turbulence1);
		float seams=bell(lava-.5,38.);
		vec3 shell=mix(vec3(.075,.027,.044)+.13*lava,vec3(.46,.095,.028),smoothstep(.15,.31,rock));
		shell=mix(shell,vec3(1.,.35,.016),seams);
		fire=mix(fire,shell,disk(rock,.243,.016));
		fire+=vec3(.9,.45,.07)*bell(rock-.27,65.);
		float fire_a=flight*smoothstep(.035,.46,flame);
		float shock=smoothstep(.23,.34,t);
		float wave=.16+1.27*sqrt(f);
		float cloud=fb(g*15.-normalize(g+vec2(.001))*t*19.);
		float rings=bell(r-wave+.11*(cloud-.5),38.)+.33*bell(r-wave,9.);
		float smoke=disk(r,wave*.97,.33)*(cloud*.87+.03);
		float v=fb(p*vec2(24.,14.)+vec2(0.,t*52.));
		vec2 plume=p+vec2(0.,.3+.22*f);
		float burst=1.-length(plume*vec2(1.48,1.23))+(v-.42)*1.42-smoothstep(.42,.83,t)*.84;
		float plume_a=smoothstep(.08,.46,burst);
		vec3 rockfire=mix(vec3(.17,.065,.079)*cloud,ember(burst+.09),plume_a);
		rockfire+=vec3(1.,.42,.06)*rings*(1.-f)+vec3(.66,.095,0.)*disk(r,.0,1.3)*(1.-f);
		float glow=.44*disk(length(q),.04,.72)*flight;
		rgb=mix(rockfire,fire,fire_a)+vec3(.98,.26,.015)*glow;
		op=max(fire_a+glow,shock*max(smoke+rings,plume_a));
	}else if(family==3){
		float hit=smoothstep(.135,.205,t)*(1.-smoothstep(.39,.59,t))+.87*bell(t-.62,23.);
		vec2 q=p+vec2(0.,1.98*lift);
		float swirl=atan(q.y,q.x+.0001)+t*4.;
		float len=length(q*vec2(1.,2.65));
		float vapor=fb(q*vec2(18.,38.)+vec2(t*8.,3.*sin(swirl*2.+len*7.)));
		float rim=bell(len-.47-.22*vapor,8.)*vapor;
		float cloud=disk(len,.26,.63)*smoothstep(.13,.61,vapor);
		float channel=bell(p.x-.045*sin(p.y*10.),9.)*smoothstep(-2.1*lift,-1.7*lift,p.y)*disk(p.y,0.,.12);
		float shock=bell(r-(.125+.55*f),14.)*smoothstep(.21,.39,t);
		vec3 blue=vec3(.12,.26,.68);
		rgb=mix(vec3(.03,.032,.14),blue,smoothstep(.25,.73,vapor))*cloud;
		rgb+=vec3(.53,.66,1.)*(rim+channel*.63)*(.31+hit);
		rgb+=vec3(.98,.61,.15)*(disk(r,0.,.69)*1.2+shock*.52)*hit;
		op=cloud*.91+rim+.42*channel*hit+(disk(r,0.,.81)+shock*.6)*hit;
	}else if(family==2){
		float b=smoothstep(.07,.55,t);
		float rad=.17+1.05*b;
		float mist=fb(g*15.+normalize(g+vec2(.001))*(3.-15.*t));
		float frost=fb(g*vec2(26.,27.)+mist*2.);
		float ray=pow(abs(cos(3.*theta+1.1)),11.);
		float band=bell(r-rad+.22*(mist-.5),17.);
		float disk_a=disk(r,rad*.56,rad*.65)*smoothstep(.14,.76,mist);
		float veins=bell(frost-.51,67.)*(.26+ray*.85)*disk(r,.53*rad,.5*rad);
		rgb=mix(vec3(.009,.12,.25),vec3(.29,.84,.97),mist*mist);
		rgb+=vec3(.38,.91,1.)*(veins+band*.69+disk_a*.62+ray*disk_a*.8);
		op=disk_a*.95+veins*.77+band*.46;
	}else if(family==4){
		float field=fb(g*14.-t*31.);
		float pulse=bell(r-.65*smoothstep(.04,.42,t)+.1*field,22.);
		float web=bell(field-.49,36.)*disk(r,.35,.48);
		rgb=vec3(.14,.49,1.)+vec3(.34,.54,.55)*web;
		op=.49*web+.47*pulse+.38*disk(r,.01,.85);
	}else if(family==5){
		float growth=smoothstep(.0,.47,t);
		float veins=fb(g*21.+vec2(0.,t*7.));
		float vine=bell(r-.86*growth+.075*sin(theta*8.+t*4.)+.1*veins,39.);
		float roots=bell(veins-.51,48.)*disk(r,.5*growth,.46);
		rgb=mix(vec3(.025,.09,.026),vec3(.61,1.,.14),roots+vine);
		op=.68*disk(r,.56*growth,.36)+.8*vine;
	}else if(family==6){
		float u=smoothstep(.12,.52,t);
		float heat=fb(18.*g-t*13.);
		float edge=bell(r-u*.83+.19*(heat-.43),17.);
		float cracks=bell(heat-.5,43.)*disk(r,.46,.46);
		rgb=ember(.12+.97*cracks+.75*edge+.62*(1.-u));
		op=u*(.37*disk(r,.36,.53)+edge*.63+cracks*.85);
	}else if(family==7||family==10){
		float soul=family==10?1.:0.;
		vec2 z=p+vec2(0.,mix(.46,.68+.27*smoothstep(.03,.6,t),soul)*lift);
		float v=length(z);
		float ang=atan(z.y,z.x+.001);
		float fog=fb(z*19.-t*16.);
		float band=bell(v-.69+.035*sin(ang*9.+t*5.),45.);
		float sigil=bell(v-.58,79.)*smoothstep(.32,.68,cos(ang*22.+t*6.));
		vec3 tint=mix(vec3(.66,.21,1.),vec3(.04,.97,.78),soul);
		rgb=mix(vec3(.042,.02,.14),tint,(.4*fog+band+sigil)*.9);
		op=(.56+.4*fog)*disk(v,.28,.63)+.8*(band+sigil);
	}else if(family==8){
		// The local x axis runs from the clipped start to the clipped end.
		float along=UV.x;
		float width=abs(UV.y-.53);
		float burn=fb(vec2(along*59.,UV.y*17.+t*47.));
		float lead=1.-smoothstep(smoothstep(0.,.54,t),smoothstep(0.,.54,t)+.04,along);
		float flame=(1.-smoothstep(.01,.22+.23*burn,width))*(.14+1.28*burn);
		rgb=ember(flame+.26*burn);
		op=lead*flame*.73;
	}else{
		vec2 q=p+vec2(0.,(.85+t*.37)*lift);
		float size=.41*smoothstep(-.06,.26,t)*(1.-smoothstep(.76,.995,t));
		float d=length(q);
		float h=atan(q.y,q.x+.0001);
		vec2 plasma=vec2(cos(h+2.*t+d*3.),sin(h+2.*t+d*3.))*12.;
		float fil=fb(plasma+d*21.-t*11.);
		float aura=bell(d-size,7.)*(.5+fil*1.5);
		float rim=bell(d-size+(fil-.5)*.041,68.);
		float eclipse=disk(d,size-.032,.044);
		float ring=bell(r-(.39+.64*t+.066*sin(theta*4.+t*9.)),10.);
		float vap=fb(g*12.+vec2(4.*sin(3.*theta-r*9.+7.*t),-9.*t));
		float pool=disk(r,.37,.85)*smoothstep(.1,.64,vap);
		rgb=mix(vec3(.02,.008,.05),vec3(.43,.005,.12),vap*pool);
		rgb+=vec3(.66,.005,.10)*(aura+ring*.33);
		rgb=mix(rgb,vec3(.027,.003,.043)+vec3(.3,.018,.067)*smoothstep(.0,.52,d)*fil,eclipse);
		rgb+=vec3(1.,.14,.19)*rim*1.24+vec3(.81,.003,.084)*bell(d-size*.8,26.)*max(0.,q.y*2.);
		float eye=bell(length((q-vec2(.03,.01))*vec2(1.4,.68))-.16,21.);
		rgb+=vec3(.66,.017,.04)*eye*eclipse*fil;
		op=max(max(eclipse,aura+rim),pool*.7+ring*.24);
	}
	float mask=smoothstep(0.,.038,min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y)));
	COLOR=vec4(rgb,min(.99,op)*a*mask*gain);
}
