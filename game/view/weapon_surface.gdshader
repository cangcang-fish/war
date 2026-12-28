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
	vec3 rim = mix(vec3(.31,.45,.62),element,.33);
	EMISSION = rim*(.055+.17*metal)*edge*min(1.,.17+lightness*1.8)
		+element*focus*((part==3 ? .32 : .035)+charge*1.08);
}
