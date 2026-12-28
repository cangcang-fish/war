shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform bool colored = false;
uniform bool broad_base = false;
uniform vec3 dye : source_color;
uniform int kind = 0;
uniform float rise = 1.0;
uniform int style = -1;
uniform float glow = 0.0;
uniform float clock = 0.0;
varying vec3 tint;

void vertex() {
	vec3 rgb = COLOR.rgb;
	// Clear the forecourt and move the stair run out to the new gate.
	if (broad_base) {
		if (VERTEX.z > -.30 && VERTEX.y > .165) {
			VERTEX.y = .145;
		}
		if (abs(VERTEX.x)<.19 && VERTEX.z>.57 && VERTEX.y>=.08) {
			VERTEX.x *= 1.25;
			VERTEX.z = mix(.91,1.17,clamp((VERTEX.z-.57)/.60,0.,1.));
		}
	}
	float phase = clock + MODEL_MATRIX[3].x * .03;
	// Local coordinates are relative to the GLB's Keep and Habitat pivots.
	if (kind == 1) {
		vec2 v = VERTEX.xy - vec2(-.08,.51);
		if (abs(VERTEX.z-.21)<.022 && length(v)<.38 && (distance(rgb,vec3(.089,.042,.044))<.012 || distance(rgb,vec3(1.,.855,.604))<.02)) {
			float a = -.46*clock;
			VERTEX.xy += mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*v - v;
		}
	} else if (kind == 2) {
		VERTEX.x += sign(VERTEX.x)*.045*sin(phase*2.)*smoothstep(.34,.63,VERTEX.y)*(1.-smoothstep(.49,.61,abs(VERTEX.x)));
	} else if (kind == 3) {
		VERTEX.x += .055*sin(phase*1.7)*smoothstep(.31,.71,VERTEX.y)*(1.-smoothstep(.33,.51,abs(VERTEX.x)))*smoothstep(-.4,-.18,VERTEX.z);
	} else if (kind == 4) {
		VERTEX.y += .035*sin(phase*1.5)*smoothstep(.36,.68,VERTEX.y)*smoothstep(-.25,-.07,VERTEX.z);
	} else if (kind == 5 && rgb.r>.9) {
		rgb *= 1.1+.38*sin(phase*3.+VERTEX.y);
		VERTEX.y += .07*sin(phase*2.+VERTEX.x*9.)*smoothstep(.72,1.,VERTEX.y);
	} else if (kind == 6) {
		VERTEX.x += .042*sin(phase*2.6+VERTEX.x*6.)*smoothstep(.04,.2,VERTEX.y)*smoothstep(.64,.84,length(VERTEX.xz));
	} else if (kind == 7) {
		VERTEX.y += .09*sin(phase*1.6)*smoothstep(.31,1.,abs(VERTEX.x))*smoothstep(.33,.6,VERTEX.y);
	}
	// Stagger outer towers, palisades, branches and spires separately.
	// Clamp submerged vertices at the footing so nothing pokes through
	// the far side of a slope while the building is being replaced.
	if (rise < 1.) {
		float delay = 0.;
		if (style == 0) delay = .33*(1.-smoothstep(.18,.56,length(VERTEX.xz)));
		if (style == 1) delay = .32*clamp(.5-.61*VERTEX.z,0.,1.);
		if (style == 2) {
			delay = .27*smoothstep(.26,1.2,VERTEX.y);
			VERTEX.xz *= mix(.35,1.,smoothstep(.0,.85,rise));
		}
		if (style == 3) delay = .22*clamp(.5+.66*VERTEX.x,0.,1.);
		float progress = smoothstep(delay,.76+delay*.7,rise);
		VERTEX.y = max(-.06, VERTEX.y-(1.-progress)*1.65);
	}
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float key = max(0.,dot(n,normalize(vec3(-.77,1.,.34))));
	vec3 paint = OUTPUT_IS_SRGB ? pow(rgb,vec3(1./2.2)) : rgb;
	tint = colored ? dye : paint*(.71+.52*key+.09*n.y+glow*.45);
}

void fragment() {
	EMISSION = tint * .76;
	ALBEDO = tint * .24;
}
void light() {
	DIFFUSE_LIGHT += vec3(ATTENUATION);
}
