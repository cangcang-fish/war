shader_type canvas_item;
render_mode unshaded;
uniform sampler2D cloud : repeat_enable, filter_linear;
uniform float seconds;
uniform float width_scale=1.;
uniform float density=1.;
uniform vec2 offset=vec2(0.);
uniform vec4 horizon : source_color;
uniform float fortress = 0.;
void fragment(){
	vec2 uv=UV;
	vec3 c=texture(TEXTURE,uv).rgb;
	vec2 p=(uv-.5)*vec2(width_scale,1.)+.5;
	vec2 ground=(p-.5)*density+offset;
	float t=seconds*.009;
	// Warm breaks in the cloud cover travel across the road. The gradient
	// stays in the field viewport and never samples the card or HUD layer.
	float n=texture(cloud,ground*.49+vec2(t,.31)).r;
	float wash=smoothstep(.26,.76,n);
	float value=dot(c,vec3(.24,.61,.15));
	float back=1.-smoothstep(.02,.40,uv.y);
	float foot=smoothstep(.69,1.,uv.y);
	float side=smoothstep(.26,.56,abs(uv.x-.5));
	vec3 shadow=vec3(.017,.032,.064);
	vec3 light=vec3(1.13,1.045,.925);
	c=mix(vec3(value),c,1.12);
	c=(c-.25)*1.055+.25;
	c*=mix(vec3(.87,.91,1.0),light,.18+.64*wash+.18*(1.-uv.x));
	c+=shadow*(1.-smoothstep(.04,.53,value));
	// Raking light and broken shafts, strongest at the treeline.
	float x=ground.x-.48*ground.y;
	float rays=texture(cloud,vec2(x*.94+t*.43,.24+t*.41)).r;
	float threads=texture(cloud,vec2(x*2.6+t*.37,.59+t*.19)).r;
	float falloff=exp(-2.85*uv.y)*exp(-2.7*pow(abs(p.x-.22-.38*uv.y),2.));
	float shaft=falloff*(.11+.24*smoothstep(.40,.69,rays)+.105*smoothstep(.46,.78,threads));
	vec3 air=mix(vec3(.39,.44,.57),vec3(.95,.61,.35),1.-smoothstep(.02,.75,p.x));
	air=mix(air,horizon.rgb,.42);
	c=mix(c,air,back*(.32+.11*wash)*(1.-.38*fortress));
	shaft*=1.-.64*fortress;
	c+=vec3(1.,.65,.28)*shaft*(1.-c*.74);
	c=mix(c,vec3(.025,.052,.095),clamp(foot*.56+side*.28,0.,.76));
	COLOR=vec4(c,1.);
}
