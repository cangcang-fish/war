shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;

// UV.x runs from the cooling tail to the cutting edge. UV2 stores the
// local erosion phase and profile. One shaded face, no stacked additive quads.
void fragment() {
	float u=UV.x;
	float v=UV.y*2.-1.;
	float phase=UV2.x;
	bool arc=UV2.y>.5;
	float grain=sin(37.*u+phase+v*2.)*.55+sin(83.*u-phase*1.6-v*4.)*.32;
	float ridge=arc ? 0. : .33+.12*sin(6.*u+phase*.21);
	float x=abs(v-ridge);
	float aa=min(fwidth(v)*.45,.28);
	float edge=1.-smoothstep(.035,.14+aa,x);
	float ribbon=1.-smoothstep(.13,.48+aa,x);
	float under=1.-smoothstep(.53,.98,abs(v)+.084*grain);
	float vein=arc ? 0. : (1.-smoothstep(.016,.055+aa,abs(v+.42-.17*u+.06*grain)))*smoothstep(.1,.84,grain+.46);
	float erosion=arc ? 1. : smoothstep(.0,.34,u+.15*grain);
	vec3 bed=vec3(.09,.032,.09)+COLOR.rgb*.075;
	vec3 body=mix(bed,COLOR.rgb,ribbon*(.74+.21*u+.11*grain));
	vec3 rim=mix(COLOR.rgb,vec3(1.,.93,.73),arc ? .56 : .58);
	if (COLOR.b>COLOR.r) rim=mix(COLOR.rgb,vec3(.65,.94,1.),.74);
	ALBEDO=mix(body,rim,max(edge*(.5+.5*u),.61*vein));
	ALPHA=COLOR.a*erosion*max(.61*under,max(ribbon,vein));
	if (arc) {
		float ion=1.-smoothstep(.035,.24+aa,x);
		ALBEDO=mix(COLOR.rgb,vec3(.78,.95,1.),ion);
		ALPHA=COLOR.a*(.42*exp(-5.*x*x)+.58*ion);
	}
}
