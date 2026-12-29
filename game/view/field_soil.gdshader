shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
uniform vec4 soil : source_color;
uniform vec4 verge : source_color;
uniform float paving = 0.0;
uniform float damp = 0.0;
uniform float threshold = 0.0;
varying vec2 point;
void vertex(){
	point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
}
void fragment(){
	vec3 rock=texture(stone,UV).rgb;
	float broad=texture(cloud,point*.148).r;
	float gravel=texture(cloud,point*.78).r;
	float moss=texture(cloud,point*.39+vec2(.38,.16)).r;
	float vein=.57*broad+.19*gravel+.24*moss;
	float border=abs(point.y-3.0);
	float fringe=smoothstep(.27,.75,vein+.092*border);
	float lum=dot(rock,vec3(.29,.56,.15));
	float swath=texture(cloud,point*.042).r;
	float flecks=.8+.25*gravel+.12*moss;
	vec3 clay=mix(soil.rgb,verge.rgb,fringe)*(.35+.85*lum)*flecks*(.65+.56*swath);
	float path=1.0-smoothstep(.58,1.6,border+.76*vein);
	vec3 grit=rock*vec3(.34,.37,.45);
	vec3 base=mix(clay,grit,(.08+.28*path)+paving*(.33+.21*path));
	float water=damp*(1.0-smoothstep(.32,.52,vein))*(.07+.51*smoothstep(2.3,3.9,border));
	float shade=smoothstep(2.73,5.06,border+.7*vein);
	ALBEDO=mix(base,vec3(.067,.164,.18)+grit*.23,water)*mix(vec3(1.0),vec3(.43,.49,.58),shade);
	// Warm paving and tight contact shadow where the walls meet the turf.
	float front=abs(point.x-threshold);
	float approach=abs(point.y-3.);
	float wear=(1.-smoothstep(.71,1.29,approach+.28*(broad-.4)))*(1.-smoothstep(.24,2.61,front));
	ALBEDO=mix(ALBEDO,vec3(.246,.201,.144)*(.54+.54*gravel)*(.75+.33*moss),paving*wear*.52);
	float light=mix(.42,.92,wear);
	ALBEDO*=1.-.56*paving*(1.-smoothstep(-.5,.58,front+.14*(broad-.5)))*(.92-.42*light);

	ROUGHNESS=mix(.978,.34,water);
	SPECULAR=.09+.35*water;
}
