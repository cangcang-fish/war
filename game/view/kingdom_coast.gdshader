shader_type canvas_item;
render_mode unshaded;
uniform vec4 plots[5];
uniform int count = 5;
uniform int hot = -1;

// Integer lattice shared with cursor picking and the 3D scenery.
float sample_grid(ivec2 p) {
	uint t = uint(p.x)*374761393u+uint(p.y)*668265263u;
	t=(t^(t>>13u))*1274126177u;
	return float(t^(t>>16u))/4294967296.;
}
float field(vec2 p,float s){
	vec2 v=p/s;
	ivec2 a=ivec2(floor(v));
	vec2 f=smoothstep(vec2(0.),vec2(1.),fract(v));
	return mix(mix(sample_grid(a),sample_grid(a+ivec2(1,0)),f.x),
		mix(sample_grid(a+ivec2(0,1)),sample_grid(a+ivec2(1,1)),f.x),f.y);
}
void fragment(){
	vec2 p=floor(UV*vec2(800.,500.))*2.;
	float n=.55*field(p,91.)+.27*field(p,38.)+.12*field(p+vec2(0.,354.),14.)+.06*field(p,4.);
	float h=-9.;
	int id=0;
	for (int i=0;i<5;i++){
		if (i>=count) break;
		float a=.94-length((p-plots[i].xy)/plots[i].zw)+(i==4?.6:1.2)*(n-.5);
		if (a>h){h=a;id=i;}
	}
	float tone=.68+.43*field(p+vec2(54.,0.),65.)+.16*field(p,8.);
	vec3 c=vec3(153.,211.,195.);
	if (h<-.03){
		float d=min(1.,-h*2.3);
		c=mix(vec3(33.,126.,142.),vec3(14.,45.,76.),d);
		tone+=pow(max(0.,sin(103.*h)),11.)*(1.-d)*.33+(field(p*vec2(1.,5.),18.)-.5)*.22;
		if (h<-.13 && sample_grid(ivec2(p/vec2(8.,2.)))<.028) c+=vec3(22.,30.,29.);
	} else if (h>=0.){
		c=vec3(232.,193.,126.);
		if(h>=.057){
			c=vec3(111.,143.,73.);
			if(id==1) c=vec3(185.,97.,47.);
			if(id==2) c=vec3(98.,77.,125.);
			if(id==3) c=vec3(46.,131.,90.);
			if(id==4) c=vec3(96.,69.,57.);
			tone+=.3*(n-.5)+.25*(field(p,3.)-.5);
			if(sample_grid(ivec2(p))<.055) tone+=.36;
		}
		if(id==hot) c+=vec3(56.,41.,8.)*(1.4-smoothstep(.02,.16,h));
	}
	vec2 r=(p-plots[id].xy)/(id==4?vec2(138.,106.):vec2(215.,132.));
	tone*=.42+.58*smoothstep(.43,1.,length(r));
	vec3 col=mix(vec3(.02,.075,.13),c*tone/255.,smoothstep(370.,640.,p.x));
	COLOR=vec4(mix(col,vec3(.02,.07,.13),.68*smoothstep(.30,.51,abs(UV.y-.5))),1.);
}
