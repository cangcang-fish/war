shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D tint_map : source_color,filter_nearest;
uniform sampler2D metal_map : filter_nearest;
uniform vec3 accent : source_color;
uniform float charged;
uniform float power;
uniform float kind;
uniform sampler2D crystal_mask : filter_nearest;
uniform float trim;
varying vec3 obj;
void vertex(){obj=VERTEX;}
void fragment(){
	vec3 albedo=texture(tint_map,UV).rgb*COLOR.rgb;
	vec3 mr=texture(metal_map,UV).rgb;
	float metal=smoothstep(.10,.69,mr.b);
	float rim=pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
	float luma=dot(albedo,vec3(.24,.69,.07));
	vec3 paint=mix(vec3(luma),albedo,1.19);
	paint=max(vec3(.005),paint);
	float polished=smoothstep(.05,.72,mr.b)*.84;
	ALBEDO=paint*(.92+.32*metal);
	METALLIC=polished*.79;
	ROUGHNESS=clamp(mr.g-.36*metal,.23,.88);
	SPECULAR=.36+.32*metal;
	float cut=clamp(.18+1.9*luma,.0,1.);
	vec3 edge=mix(vec3(.33,.51,.79),accent,.46+charged*.45);
	float reflect_rim=(.09+.18*metal+.06*trim)*rim;
	vec3 c=edge*reflect_rim*cut;
	c+=accent*charged*trim*(.08+.31*rim)*cut;
	if(kind>.5 && kind<1.5) {
		float core=texture(crystal_mask,UV).r;
		c+=mix(accent,vec3(.55,.82,.94),.55)*core*(.16+charged*.82);
	}
	if(kind>1.5){c+=mix(accent,vec3(.76,1.,.92),.34)*(.62+charged*1.76);}
	c+=accent*power*(.12+.42*rim)*cut;
	EMISSION=c;
}
