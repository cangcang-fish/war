shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 dye : source_color;
uniform bool colored;
uniform float pole;
uniform float wind;
varying vec3 paint;
void vertex(){
	// Match the fifteen strips of the existing GLB. Keep the rod and finial rigid.
	float x=VERTEX.x-pole;
	float light=1.;
	if(x>0. && VERTEX.y>.16 && VERTEX.y<.48){
		float q=clamp(x/.38,0.,1.);
		float wave=q*7.9-wind-.45*sin(.5*wind);
		float free_end=smoothstep(.02,.36,q);
		VERTEX.y+=free_end*((.016+.074*q)*sin(wave)+.04*q*sin(wind*.5)+.035*q);
		VERTEX.z+=free_end*.043*sin(wave+.8);
		VERTEX.x+=q*(.045*sin(wind*.5)-.021*cos(wave));
		light+=free_end*(.32*cos(wave)+.05);
	}
	vec3 gold=OUTPUT_IS_SRGB ? pow(COLOR.rgb,vec3(1./2.2)) : COLOR.rgb;
	paint=(colored?dye:gold)*light;
}
void fragment(){ ALBEDO=paint; }
