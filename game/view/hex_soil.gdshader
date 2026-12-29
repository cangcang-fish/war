shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;
uniform vec2 city_a;
uniform vec2 city_b;
uniform vec2 city_c;
uniform float front = -1.0;
uniform bool previous = false;
uniform vec2 columns[24];
uniform int column_count = 0;
uniform vec2 traveller = vec2(-9999.0);
uniform vec2 trail = vec2(0.0);
varying vec3 tint;
varying vec2 world;
varying float meadow;

float speck(vec2 p) {
	vec3 x=fract(p.xyx * vec3(.1031,.1030,.0973));
	x+=dot(x,x.yzx+33.33);
	return fract((x.x+x.y)*x.z);
}

float patch_noise(vec2 p) {
	vec2 a=floor(p);
	vec2 b=fract(p);
	b=b*b*(3.-2.*b);
	return mix(mix(speck(a),speck(a+vec2(1.,0.)),b.x),
	           mix(speck(a+vec2(0.,1.)),speck(a+1.),b.x),b.y);
}

float clearance(vec2 pos, vec2 group) {
	vec2 v=(pos-group-vec2(0.,4.))*vec2(.74,.74);
	return smoothstep(11.,17.,length(v));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	meadow = abs(VERTEX.y) < .001 && n.y > .99 ? 1. : 0.;
	if (VERTEX.y > .001) {
		// Keep the centre and the front of the party legible without
		// moving its feet or cutting a hole in the tile surface.
		float rank = clamp(dot(world - traveller, trail) / max(0.01, dot(trail, trail)), 0., 1.);
		float k = clearance(world, traveller + rank * trail);
		for (int i=0; i<column_count; ++i) k=min(k,clearance(world,columns[i]));
		VERTEX.y=mix(-.21,VERTEX.y,k);
	}
	float key = max(0.0, dot(n, normalize(vec3(-0.77, 1.0, -0.48))));
	tint = COLOR.rgb * (0.72 + 0.03 * n.y + 0.48 * key);
}

void fragment() {
	vec3 color = tint;
	if (meadow>.99) {
		float sunlight = patch_noise(world*.039);
		float meadow_tone = patch_noise(world*.104);
		float grain = speck(floor(world*1.9));
		float stroke = speck(floor(vec2(world.x+world.y*.47,world.y*.38)*1.57));
		float focus = 1.-smoothstep(.52,1.45,length(fwidth(world)));
		color *= .746 + sunlight*.33 + meadow_tone*.23 + (grain-.5)*.07*focus;
		color += vec3(.154,.129,.014)*smoothstep(.46,.98,sunlight)*meadow_tone;
		color += vec3(.21,.159,.064)*step(.949,stroke)*focus*meadow_tone;
		vec2 cell = world*vec2(.47,.77);
		vec2 v = fract(cell)-.5;
		float dot_id = speck(floor(cell));
		float petal = (1.-smoothstep(.22,.39,length(v)))*step(.967,dot_id);
		color += vec3(.245,.216,.14)*petal*focus;
	}
	if (front >= 0.0) {
		float d = min(distance(city_a, world), min(distance(city_b, world), distance(city_c, world)));
		d += 1.4 * sin(world.x*.33+world.y*.14) * sin(world.y*.47);
		if (previous == (d <= front)) discard;
		color = mix(color, vec3(1., .87, .52), .47 * (1. - smoothstep(.2, 5., abs(front - d))));
	}
	vec3 c = OUTPUT_IS_SRGB ? color : pow(color, vec3(2.2));
	vec3 shade = vec3(0.49, 0.56, 0.64);
	EMISSION = c * shade;
	ALBEDO = c * (1.0 - shade);
}
void light() {
	DIFFUSE_LIGHT += vec3(ATTENUATION);
}
