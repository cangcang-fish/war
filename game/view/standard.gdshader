shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float seconds;
varying float team;
varying float crest;
void vertex(){
	float u=UV.x;
	float clock=seconds*5.1+INSTANCE_CUSTOM.x;
	float wave=sin(7.*u-clock)+.35*sin(14.*u-clock*1.52+UV.y*1.6);
	float sign_x=INSTANCE_CUSTOM.y;
	team=sign_x;
	crest=INSTANCE_CUSTOM.z;
	// The pole edge stays pinned. The fly bends out of the plane.
	VERTEX.x=sign_x*u*(.176-.012*wave);
	VERTEX.y=.368-.123*UV.y+u*(.013*wave-.016+.012*INSTANCE_CUSTOM.w);
	VERTEX.z=u*(.043*wave+.011*UV.y);
}
void fragment(){
	vec2 uv=UV;
	float edge=abs(uv.y-.5);
	float fly=.80+.39*edge;
	if(uv.x>fly) discard;
	vec3 base=team<0.?vec3(.035,.33,.51):vec3(.62,.115,.081);
	float fold=.9+.16*cos(uv.x*10.+.85*uv.y+seconds*3.);
	vec3 ink=base*(fold+.18*(1.-uv.y));
	vec2 p=(uv-vec2(.39,.5))*vec2(1.58,1.);
	float badge=abs(p.x)+abs(p.y);
	bool rune=abs(badge-.205)<.041 || badge<.075;
	if(crest<.25) rune=abs(p.x)<.043 && abs(p.y)<.25 || abs(p.y+.064)<.038 && abs(p.x)<.184 || abs(abs(p.x)-.155)<.035 && p.y<-.07 && p.y>-.18;
	else if(crest<.5) rune=abs(abs(p.x)+p.y*.65-.14)<.047 && abs(p.y)<.19 || badge<.082;
	else if(crest<.75) rune=badge<.235 && (abs(p.x)>.04 || abs(p.y)>.09);
	if(rune || edge>.449 || uv.x<.048 || uv.x>fly-.04) ink=vec3(.96,.75,.33)*fold;
	ALBEDO=ink;
}
