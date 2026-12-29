shader_type spatial;
render_mode unshaded;
uniform float phase=0.;
uniform float strength=0.;
varying vec2 xz;
varying vec3 bank;

float fleck(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

void vertex(){
	xz=VERTEX.xz;
	// Red holds shelf depth, green distinguishes the channel, blue the ford.
	bank=COLOR.rgb;
}

void fragment() {
	vec2 uv=xz/vec2(4.,3.);
	float flecks=fleck(floor(uv));
	float shoal=bank.r + .083*(flecks-.5);
	float stepped=floor(shoal*9.)/9.;
	vec3 water=mix(vec3(.041,.164,.286),vec3(.045,.326,.57),bank.g);
	water=mix(water,vec3(.065,.438,.624),smoothstep(.13,.69,stepped));
	water=mix(water,vec3(.235,.752,.771),smoothstep(.56,.912,stepped));
	water=mix(water,vec3(.77,.97,.895),smoothstep(.92,1.,shoal));
	water=mix(water,vec3(.375,.815,.758),.82*bank.b);
	water+=vec3(.113,.192,.184)*(flecks-.45)*(.12+.4*shoal);
	vec2 grid=xz/vec2(8.,6.);
	vec2 tile=floor(grid);
	float seed=fleck(tile)*6.2831853;
	float drift=seed+phase*3.;
	float scale=.6+.4*cos(drift);
	vec2 v=fract(grid)-.5;
	v-=vec2(.12*sin(drift),.28*(fleck(tile+17.)-.5)+.088*cos(drift));
	float crest=1.-smoothstep(.46,1.,length(v/vec2(.23*scale,.105)));
	float flash=step(.84,fleck(tile+22.))*smoothstep(.88,1.,scale);
	float crosslight=(1.-smoothstep(.0,.17,abs(v.x)*1.7+abs(v.y)*.59))*flash;
	water+=vec3(.57,.85,.91)*strength*(crest*scale*.2+crosslight)*step(.36,fleck(tile+3.));
	ALBEDO=OUTPUT_IS_SRGB ? water : pow(water,vec3(2.2));
}
