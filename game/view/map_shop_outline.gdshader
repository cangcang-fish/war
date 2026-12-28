shader_type canvas_item;
render_mode unshaded;

uniform sampler2D stall : filter_linear, repeat_disable;
uniform vec2 size;
uniform bool mini;
uniform float strength;

float body(vec2 p) {
	// Match the same region used to draw the shop. Ignore the faint shadow.
	vec2 uv = (vec2(156.0,187.0) + (p/size + .5)*vec2(408.0,473.0)) / vec2(textureSize(stall, 0));
	return smoothstep(.46,.8,texture(stall,uv).a);
}

float expanded(vec2 p, float r) {
	vec2 x = vec2(r,0.0);
	vec2 y = x.yx;
	vec2 a = (x+y)*.7071;
	vec2 b = (x-y)*.7071;
	float h = max(body(p+x),body(p-x));
	float v = max(body(p+y),body(p-y));
	float d = max(body(p+a),body(p-a));
	float e = max(body(p+b),body(p-b));
	return max(max(h,v),max(d,e));
}

void fragment() {
	vec2 p = (UV-.5)*(size+8.0);
	float gold;
	float stroke;
	if (mini) {
		float r = length(p);
		gold = 1.0-smoothstep(14.25,15.0,r);
		stroke = 1.0-smoothstep(15.0,15.85,r);
	} else {
		gold = expanded(p,1.67);
		stroke = max(gold,expanded(p,2.5));
	}
	COLOR = vec4(mix(vec3(.23,.134,.085),vec3(1.0,.913,.645),gold),stroke*strength);
}
