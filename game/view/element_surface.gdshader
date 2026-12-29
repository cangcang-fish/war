shader_type canvas_item;
render_mode unshaded;
uniform float t;
uniform int family;
uniform float gain;
uniform float travel_time;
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
		float fall=1.-pow(clamp(t/.24,0.,1.),2.);
		vec2 dir=normalize(vec2(.78,-1.));
		vec2 d=p-dir*fall*2.55;
		vec2 q=vec2(dot(d,vec2(-dir.y,dir.x)),dot(d,dir));
		float streak=max(0.,q.y);
		float edge=length(q);
		float turbulence1=fb(vec2(q.x*35.,q.y*12.-t*63.));
		float noise=fb(vec2(q.x*21.+turbulence1*6.,q.y*7.-t*57.));
		float spine=q.x+.11*streak*sin(q.y*9.-t*29.);
		float flame=1.-length(vec2(spine*2.68,min(0.,q.y)*2.8+streak*.52))+.86*(noise-.39);
		float flight=1.-smoothstep(.226,.302,t);
		float rock=length(q)+.086*turbulence1;
		float lava=fb(d*23.+t*17.);
		vec3 fire=ember(flame+.14*turbulence1);
		float seams=bell(lava-.5,38.);
		vec3 shell=mix(vec3(.075,.027,.044)+.13*lava,vec3(.46,.095,.028),smoothstep(.15,.31,rock));
		shell=mix(shell,vec3(1.,.35,.016),seams);
		fire=mix(fire,shell,disk(rock,.243,.016));
		fire+=vec3(.9,.45,.07)*bell(rock-.27,65.);
		float fire_a=flight*smoothstep(.035,.46,flame);
		// A short incandescent contact followed by displaced earth, then
		// drifting soot. The far edge erodes before the centre cools.
		float age=max(0.,t-.24);
		float travel=1.-exp(-age*6.);
		float shock=smoothstep(.23,.28,t);
		float heat=exp(-age*6.4);
		vec2 wind=normalize(g+vec2(.0001));
		vec2 drift=g+vec2(.28,.08)*travel;
		float clod=fb(drift*14.-wind*travel*9.);
		float crest=length(drift)+.42*(clod-.5);
		float fans=fb(wind*7.+drift*5.-age*6.);
		float dust=disk(crest,travel*(.43+.71*fans),.18)*smoothstep(.22,.68,clod);
		float shock_lip=bell(crest-travel*(.67+.58*fans),19.)*smoothstep(.36,.65,clod);
		vec2 col=p+vec2(.22*travel,.18+travel*.92);
		float ash=fb(col*vec2(13.,10.)+vec2(0.,t*8.));
		col.x+=.34*(ash-.5)+col.y*.23;
		float cap=length(col*vec2(1.19,.89))+.51*(.52-ash);
		float column=disk(cap,.19+.45*travel,.23)*smoothstep(.18,.56,ash);
		float burning=heat*(1.12+.94*ash)*disk(cap,.09,.74);
		vec3 smoke=mix(vec3(.091,.051,.055),vec3(.55,.38,.28),ash*ash);
		vec3 body=mix(smoke,ember(burning+.17),smoothstep(.04,.62,burning));
		body+=heat*vec3(1.,.49,.12)*(shock_lip+disk(r,.0,.79));
		body+=vec3(1.,.67,.26)*bell(cap-.43,8.)*heat;
		float glow=.49*disk(length(q),.04,.72)*flight;
		rgb=mix(body,fire,fire_a)+vec3(.98,.36,.026)*glow;
		op=max(fire_a+glow,shock*max((dust*.64+shock_lip*.44)*(1.-f),column*(.86+.14*heat)));
	}else if(family==3){
		float hit=bell(t-.13,15.)+.39*bell(t-.294,28.)+.68*bell(t-.606,24.);
		vec2 q=p+vec2(0.,1.98*lift);
		float vapor=fb(q*vec2(12.,21.)+vec2(t*8.,t*3.7));
		float len=length(q*vec2(1.,2.21))+.45*(.44-vapor);
		float cloud=disk(len,.09,.55)*smoothstep(.27,.6,vapor);
		rgb=mix(vec3(.019,.032,.083),vec3(.26,.45,.94),vapor)*(.52+hit);
		rgb+=vec3(.56,.76,1.)*disk(r,.0,.46)*hit;
		op=cloud*.72+disk(r,0.,.69)*hit*.49;
	}else if(family==2){
		float b=smoothstep(.096,.58,t);
		vec2 pull=g+vec2(.17*b,0.);
		float mist=fb(pull*12.+normalize(g+vec2(.001))*(2.-7.*t));
		float frost=fb(pull*vec2(24.,22.)+mist*4.);
		float field=disk(length(pull)+.63*(.52-mist),.38*b,.52*b+.01);
		float veins=bell(frost-.51,79.)*smoothstep(.43,.69,mist)*field;
		rgb=mix(vec3(.029,.16,.3),vec3(.36,.82,.96),mist);
		rgb+=vec3(.52,.91,1.)*veins;
		op=field*(.29*mist+.41*veins);
	}else if(family==4){
		float field=fb(g*14.-t*17.);
		float web=bell(field-.49,36.)*disk(r,.21,.51);
		rgb=vec3(.19,.43,.87)+vec3(.34,.54,.55)*web;
		op=.23*web+.21*disk(r,.01,.61);
	}else if(family==5){
		float growth=smoothstep(.0,.42,t);
		vec2 flow=g*vec2(16.,14.)+vec2(t*3.,-t*4.);
		float sap=fb(flow*.67);
		float root=fb(flow+vec2(sap*3.,sap*4.));
		float soil=disk(r+.73*(.55-sap),growth*.34,.41*growth+.018);
		float veins=bell(root-.53,53.)*smoothstep(.31,.68,sap);
		rgb=mix(vec3(.015,.063,.025),vec3(.66,.93,.23),veins);
		op=soil*(.54+.44*veins)*(1.-smoothstep(.31,.81,t));
	}else if(family==6){
		float age=max(.0,t-.21);
		float spread=1.-exp(-age*8.);
		vec2 q=g*17.-normalize(g+vec2(.001))*spread*3.;
		float slag=fb(q*.74);
		float lava=fb(q+slag*5.);
		float impact=disk(r+.41*(slag-.52),.48*spread,.28);
		float temp=exp(-age*4.4);
		float seam=bell(lava-.49,49.)*smoothstep(.2,.56,slag);
		rgb=ember(.17+seam*.92+temp*.72);
		op=impact*smoothstep(.0,.065,age)*(.38+.36*temp+seam*.36);
	}else if(family==7||family==10){
		bool soul=family==10;
		vec2 z=p+vec2(0.,(soul?.68+.27*smoothstep(.03,.6,t):.46)*lift);
		z.x+=z.y*.21;
		float v=length(z*vec2(.83,1.28));
		float vapor=fb(z*13.+vec2(t*4.,t*19.));
		float silk=fb(z*vec2(17.,11.)+vec2(4.*vapor,t*15.));
		float fog=disk(v+.46*(.54-vapor),.18,.44);
		float crest=bell(silk-.48,31.)*smoothstep(.36,.59,vapor);
		vec3 hue=soul?vec3(.08,.97,.83):vec3(.66,.28,1.);
		rgb=mix(vec3(.029,.023,.089),hue,(.45*silk+crest*.74));
		op=fog*(.62+.24*vapor+.24*crest);
	}else if(family==8){
		float age=t-UV.x*travel_time;
		float heat=fb(vec2(UV.x*44.,UV.y*12.+t*22.));
		float ridges=fb(vec2(UV.x*68.,UV.y*21.-t*14.)+heat*4.);
		float width=abs(UV.y-.53+.17*(heat-.5));
		float wake=smoothstep(-.01,.01,age)*(1.-smoothstep(.16,.49,age));
		float seam=bell(width,24.)*(.52+.65*heat);
		float ash=disk(width+.12*(ridges-.5),.036,.18);
		rgb=ember(.26+seam+.51*heat);
		op=wake*(seam*.43+ash*.42);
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
		float corona=bell(d-size+.191*(fil-.52),15.)*smoothstep(.41,.69,fil);
		float vap=fb(g*12.+vec2(4.*sin(3.*theta-r*9.+7.*t),-9.*t));
		float pool=disk(r,.37,.85)*smoothstep(.1,.64,vap);
		rgb=mix(vec3(.02,.008,.05),vec3(.43,.005,.12),vap*pool);
		rgb+=vec3(.66,.005,.10)*(aura+corona*.64);
		rgb=mix(rgb,vec3(.027,.003,.043)+vec3(.3,.018,.067)*smoothstep(.0,.52,d)*fil,eclipse);
		rgb+=vec3(1.,.14,.19)*rim*1.24+vec3(.81,.003,.084)*bell(d-size*.8,26.)*max(0.,q.y*2.);
		float eye=bell(length((q-vec2(.03,.01))*vec2(1.4,.68))-.16,21.);
		rgb+=vec3(.66,.017,.04)*eye*eclipse*fil;
		op=max(max(eclipse,aura+rim),pool*.7+corona*.24);
	}
	float mask=smoothstep(0.,.038,min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y)));
	COLOR=vec4(rgb,min(.99,op)*a*mask*gain);
}
