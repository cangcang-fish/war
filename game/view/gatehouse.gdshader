shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 ember : source_color;
uniform float clock;
varying vec3 p;
varying float surface;
// Batch uses the spare vertex channel to distinguish masonry, oak, fittings,
// woven standards, hot coals and the tongues of fire.
void vertex(){
	p=VERTEX;
	surface=COLOR.a;
	if(surface>.95){
		float k=clamp((p.y-.67)*3.7,0.,1.);
		float phase=clock*8.0+p.x*4.;
		VERTEX.x+=k*(.045*sin(phase)+.026*sin(2.43*phase));
		VERTEX.y+=k*(.036*cos(phase*1.9)+.05*sin(phase));
	}else if(surface>.55 && surface<.7){
		VERTEX.z+=.018*sin(p.y*8.+clock*2.9+p.x*7.)*smoothstep(.0,1.,2.-p.y);
	}
}
void fragment(){
	vec2 uv=vec2(p.x+.64*p.z,p.y-.57*p.z);
	float dirt=texture(noise_map,uv*.193).r;
	float grain=texture(noise_map,uv*vec2(.86,.71)).r;
	vec3 tint=COLOR.rgb;
	float metal=0.;
	float rough=.92;
	if (surface<.12){
		// Mortar, narrow chipped edges and rain streaks on the courses.
		vec2 row=vec2(p.x+.75*p.z,p.y)/vec2(.43,.213);
		row.x+=.5*mod(floor(row.y),2.);
		vec2 seam=abs(fract(row+.038*grain)-.5);
		float d=max(seam.x,seam.y);
		float block=texture(noise_map,floor(row)*.047).r;
		float worn=texture(noise_map,uv*vec2(.53,.072)).r;
		tint*=.56+.27*grain+.27*block+.21*worn;
		tint*=1.+.25*smoothstep(.39,.455,d)-.59*smoothstep(.455,.505,d);
	}else if(surface<.3){
		float fibre=texture(noise_map,uv*vec2(1.17,.093)).r;
		tint*=.53+.88*fibre;
	}else if(surface<.5){
		rough=.36+.18*dirt;
		metal=.33;
		tint*=.83+.35*grain;
	}else if(surface>.7){
		float hot=surface>.95?.91:.37;
		vec3 light=mix(ember.rgb,vec3(1.,.91,.62),.42*grain);
		EMISSION=light*hot*(1.65+.41*sin(clock*8.+p.x*5.+p.y*17.));
	}
	float contact=mix(.49,1.,smoothstep(-.04,.47,p.y+.10*grain));
	float distance_fade=mix(.58,1.,smoothstep(-3.,-.55,p.z));
	ALBEDO=tint*(.66+.41*dirt)*contact*distance_fade;
	METALLIC=metal;
	ROUGHNESS=rough;
}
