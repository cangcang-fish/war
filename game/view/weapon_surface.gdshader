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
	EMISSION = vec3(0.);
	float focus = 0.;
	if (part==1) { focus = metal*(.18+.82*edge); }
	if (part==2) { focus = texture(mask_map,UV).r; }
	if (part==3) { focus = 1.; }
	if (part==4) {
		// Retain the wood, lacquer and silver of each bow. Tint fittings only.
		ALBEDO *= mix(vec3(1.09,1.035,.94),vec3(1.0),metal);
		ROUGHNESS = mix(.70,.32,metal);
		focus = metal*(.065+.26*edge);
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
	if (part==7) {
		// Cold steel, with a narrow warm glint during the last part of the cut.
		ALBEDO *= mix(vec3(1.),vec3(.86,.98,1.12),metal);
		ROUGHNESS = mix(.61,.26,metal);
		METALLIC = .77*metal;
		focus = metal*(.12+.44*edge)*smoothstep(.48,.96,charge);
	}
	if (part==8) {
		// A dark painted face with a brass rim visible from either side.
		float brass = smoothstep(.025,.23,base.r-base.b);
		ALBEDO *= mix(vec3(.89,.98,1.06),vec3(1.13,1.04,.91),brass);
		METALLIC = .24*metal+.53*brass;
		ROUGHNESS = mix(.61,.32,brass);
		EMISSION = vec3(.22,.115,.032)*brass*(.24+.76*edge);
	}
	vec3 rim = mix(vec3(.31,.45,.62),element,.33);
	EMISSION += rim*(.055+.17*metal)*edge*min(1.,.17+lightness*1.8)
		+element*focus*((part==3 ? .32 : (part==5 ? .20 : .035))+charge*1.08);
}
