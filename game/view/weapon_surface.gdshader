shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_map : source_color, filter_nearest;
uniform sampler2D mr_map : filter_nearest;
uniform sampler2D mask_map : filter_nearest;
uniform vec3 element : source_color;
uniform int part;
uniform float charge;

void fragment() {
	vec3 base = texture(albedo_map, UV).rgb * COLOR.rgb;
	vec3 mr = texture(mr_map, UV).rgb;
	float metal = smoothstep(.10,.69,mr.b);
	float lightness = dot(base,vec3(.24,.69,.07));
	float edge = pow(1. - clamp(dot(NORMAL,VIEW),0.,1.),3.);
	ALBEDO = max(vec3(.005),mix(vec3(lightness),base,1.12)) * (.92+.28*metal);
	METALLIC = .64*metal;
	ROUGHNESS = clamp(mr.g-.31*metal,.26,.92);
	SPECULAR = .34+.22*metal;
	float focus = 0.;
	if (part==1) { focus = metal*(.18+.82*edge); }
	if (part==2) { focus = texture(mask_map,UV).r; }
	if (part==3) { focus = 1.; }
	if (part==4) {
		ALBEDO *= vec3(1.12,1.04,.88);
		ROUGHNESS = mix(.70,.34,metal);
		focus = .19*metal*edge;
	}
	if (part==5) {
		float core = smoothstep(.18,.81,texture(mask_map,UV).r);
		ALBEDO *= mix(vec3(.48,.76,1.24),vec3(1.08,1.26,1.35),core);
		METALLIC = .13;
		ROUGHNESS = .18+.12*(1.-core);
		SPECULAR = .68;
		focus = core*.93+edge*.21;
	}
	if (part==6) {
		// Keep the bore dark. Heat catches the brass rim.
		METALLIC = .28+.54*metal;
		ROUGHNESS = .49-.19*metal;
		focus = smoothstep(.06,.34,base.r-base.b)*(.38+.62*edge);
	}
	vec3 rim = mix(vec3(.31,.45,.62),element,.33);
	EMISSION = rim*(.055+.17*metal)*edge*min(1.,.17+lightness*1.8)
		+element*focus*((part==3 ? .32 : (part==5 ? .20 : .035))+charge*1.08);
}
