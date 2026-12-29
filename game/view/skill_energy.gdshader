shader_type canvas_item;
render_mode unshaded, blend_add;

// An oriented patch of moving energy behind the drawn weapon and fragments.
// X follows travel on strips. Upright impacts instead grow towards negative Y.
uniform sampler2D turbulence : repeat_enable, filter_linear;
uniform int family;
uniform float phase;
uniform float salt;
uniform vec4 ink : source_color;
uniform float power;

float noise_at(vec2 p) {
	return texture(turbulence,p*vec2(.125,.108)+vec2(salt,.13*salt)).r;
}
float spine(float x,float w) {
	return exp(-abs(x)/w);
}
float hash(float x) {
	return fract(sin(x*41.27+salt)*4729.44);
}
float plume(vec2 p,float t) {
	vec2 q=p*vec2(1.48,.74)+vec2(salt,t);
	float a=noise_at(q);
	return .56*a+.29*noise_at(q*2.43+.12*a)+.15*noise_at(q*5.82-.051*a);
}
void fragment() {
	float t=phase;
	vec2 p=UV-vec2(.5);
	float x=UV.x;
	float y=p.y;
	float edge=smoothstep(.0,.085,min(x,1.-x))*smoothstep(.0,.09,.5-abs(y));
	float fade=(1.-smoothstep(.42,1.,t))*power;
	float hot=0.;
	float haze=0.;
	float detail=0.;
	vec3 hue=ink.rgb;
	float f=noise_at(vec2(x*.65-t*.84,y*1.7));
	float grain=noise_at(vec2(x*1.68-t*1.13,y*2.08+f*.057));
	if (family==0) {
		// A travelling crescent. Keep a sharp cutting edge, a thin chased
		// bevel and a long fraying tail on the inside of the curve.
		vec2 q=p+vec2(.215,.0);
		float r=length(q);
		float a=atan(q.y,q.x+.0001);
		float u=(a+1.52)/3.04;
		float head=.44+.69*smoothstep(0.,.32,t);
		float taper=smoothstep(0.,.28,u)*(1.-smoothstep(.77,1.,u));
		float blade=.421+.046*t+.015*sin(a*3.5+salt);
		float s=blade-r;
		float sweep=smoothstep(head-.98,head-.14,u)*(1.-smoothstep(head-.08,head,u));
		float texture_flow=noise_at(vec2(s*6.5+.1*f,u*1.4-t*1.88));
		float width=.014+taper*(.07+.11*texture_flow);
		float flame=smoothstep(-.007,.01,s)*(1.-smoothstep(0.,width,s));
		hot=taper*(spine(s,.009)+.52*spine(s-.029,.004));
		detail=flame*(.24+1.45*texture_flow)*taper;
		haze=taper*spine(s,.085)*.51;
		detail+=taper*spine(s+.02+.033*grain,.006)*.75;
		fade*=sweep;
	} else if (family==1 || family==2) {
		// Thrust and earth-split share the locking axis but differ in the
		// speed of the front and the fracture pattern behind it.
		bool crack=family==2;
		float head=smoothstep(0.,crack?.31:.18,t)*.87+.11;
		float arc=sin(3.14159*x);
		float wake=smoothstep(-.11,.03,head-x)*(1.-smoothstep(.56,1.12,head-x));
		float fault=noise_at(vec2(x*1.46,salt))-.5;
		float dy=y+(crack ? fault*.24+(noise_at(vec2(x*4.5,salt))-.5)*.116 : .019*sin(x*11.+t*4.));
		float barb=abs(dy)-arc*(.052+grain*.16);
		hot=spine(dy,crack?.024:.012)*1.22+spine(barb,.009)*.35;
		haze=spine(dy,.13)*(.48+f*.43);
		detail=smoothstep(.36,.78,grain)*spine(dy,.18)*.89;
		if (!crack) {
			float wing=abs(y)-(.024+.34*(head-x))*(.68+.36*f);
			detail+=spine(wing,.015)*.9;
			hot+=spine(length(vec2((x-head)*2.,y)),.046);
		} else {
			float lava=plume(vec2(x*1.8,y),t*.76);
			detail+=smoothstep(.48,.68,lava)*spine(dy,.21)*1.6;
			hot+=.85*spine(dy,.045)*smoothstep(.42,.6,lava);
		}
		fade*=wake*arc;
	} else if (family==3) {
		// Rolling mantle with gaps between lobes and hotter inner tongues.
		vec2 q=p-vec2(.0,.16);
		float h=.26+.73*smoothstep(0.,.36,t);
		float flame=plume(vec2(q.x*1.38,q.y*.84),t*1.32);
		float body=length(vec2(q.x*1.13,(q.y+.11*h)/h))+.34*(.53-flame);
		float shell=1.-smoothstep(.084,.323,body);
		hot=shell*smoothstep(.42,.65,flame)*1.18;
		detail=shell*(.62+grain)+spine(body-.27,.024)*smoothstep(.45,.63,flame);
		haze=spine(body,.24)*.55;
		hue=mix(ink.rgb,vec3(1.,.13,.012),.59);
		fade*=1.-smoothstep(.32,.9,t);
	} else if (family==4) {
		// Shards catch light on one face. Stagger their rise and retreat.
		vec2 q=p-vec2(.0,.17);
		for (int i=0;i<7;i++) {
			float key=float(i);
			float a=(key-3.)*.355+.18*(hash(key)-.5);
			vec2 dir=vec2(sin(a),-cos(a));
			float u=dot(q,dir);
			float v=dot(q,vec2(-dir.y,dir.x));
			float born=hash(key+8.)*.095;
			float h=(.21+.26*hash(key+19.))*smoothstep(born,born+.23,t);
			float w=(.018+.035*hash(key+4.))*max(0.,1.-abs(u/max(.001,h)-.28)*1.37);
			float inside=smoothstep(.0,.011,u)*(1.-smoothstep(h-.03,h,u));
			float lip=(w-abs(v));
			detail+=inside*smoothstep(.0,.011,lip)*(v<0. ? .67:.16);
			hot+=inside*spine(lip,.004)*.82;
		}
		haze=spine(length(q),.158)*.88;
	} else if (family==5) {
		// Two curling ribbons with broken far edges. Negative space at the
		// centre leaves the victim's silhouette intact.
		float level=.5-y;
		float wind=level*8.8-t*9.+salt;
		float width=.15+.12*level+.04*(f-.5);
		for (int i=0;i<2;i++) {
			float a=wind+float(i)*3.14159;
			float s=p.x-cos(a)*width;
			float thread=s+.055*(grain-.48);
			float front=.52+.46*sin(a);
			hot+=spine(thread,.009)*front*.75;
			detail+=spine(thread,.051)*front*(.7+.8*grain);
			haze+=spine(s,.097)*.42;
		}
		fade*=sin(3.14159*level);
	} else if (family==6) {
		float wave=floor(t*13.);
		float path=.19*(noise_at(vec2(x*1.38,wave*.38))-.5)+.12*(noise_at(vec2(x*5.3,wave))-.5);
		float bolt=y+path*sin(x*3.14159);
		float echo=bolt+sin(x*9.+wave)*.18*grain;
		hot=spine(bolt,.012)+spine(echo,.006)*.7;
		detail=spine(bolt,.047)*.89;
		haze=spine(y,.23)*.48;
		fade*=.71+.28*sin(t*32.);
	} else {
		// A falling luminous arrow, with the feather stream only above it.
		float head=.77+.12*smoothstep(.0,.16,t);
		float trail=head-UV.y;
		float shaft=p.x+trail*.035*sin(salt);
		hot=spine(shaft,.024)*1.12;
		detail=spine(shaft,.063)*.94+spine(abs(shaft)-trail*.28,.016)*grain;
		haze=spine(shaft,.19)*.65;
		fade*=smoothstep(.0,.065,trail)*(1.-smoothstep(.0,.68,trail+t*.41));
	}
	vec3 core=mix(hue,vec3(1.,.96,.79),.60);
	vec3 energy=hue*(haze+detail)+core*hot;
	COLOR=vec4(min(energy,vec3(1.)),edge*fade);
}
