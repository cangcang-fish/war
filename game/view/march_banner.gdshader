shader_type spatial;
render_mode cull_disabled, unshaded;
uniform vec3 livery : source_color;
uniform float seconds;

void vertex() {
	float w=UV.x;
	float p=8.2*w-seconds*13.0+UV.y*.85;
	VERTEX.z+=w*(1.76*sin(p)+.58*sin(1.75*p-.74));
	VERTEX.y+=w*(.69*cos(p+1.25)-.8*w);
	VERTEX.x+=w*.38*sin(p);
}

void fragment() {
	vec2 d=abs(UV-vec2(.32,.5));
	float diamond=abs(d.x*1.95+d.y-.235);
	float trim=min(min(UV.y,1.-UV.y),min(UV.x,1.-UV.x)*1.9);
	float stitch=max(1.-smoothstep(.054,.087,trim),1.-smoothstep(.045,.073,diamond));
	vec3 color=mix(livery,vec3(1.,.75,.25),stitch);
	ALBEDO=color*(.91+.16*cos(8.2*UV.x-seconds*13.+UV.y*.85));
}
