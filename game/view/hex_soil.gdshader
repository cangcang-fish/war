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
uniform float breeze_time = 0.;
uniform float wind_strength = 0.;
uniform int wake_count = 0;
uniform vec3 wake[7];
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

// Signed push across the path. After a hoof has passed, release the
// blades with one small overshoot. Use the closest part of a curved trail.
vec3 brush(vec2 root) {
	vec2 d=root-traveller;
	d-=trail*clamp(dot(d,trail)/max(.01,dot(trail,trail)),0.,1.);
	float age=0.;
	float best=dot(d,d);
	if (wake_count>0 && distance(root,wake[max(wake_count-1,0)].xy)<140.) {
		for (int i=0; i<wake_count; ++i) {
			vec3 a=wake[i];
			vec3 seg=wake[min(i+1,wake_count-1)]-a;
			float t=clamp(dot(root-a.xy,seg.xy)/max(.001,dot(seg.xy,seg.xy)),0.,1.);
			vec2 offset=root-(a.xy+seg.xy*t);
			float dist2=dot(offset,offset);
			if (dist2<=best) {
				d=offset;
				best=dist2;
				age=max(0.,breeze_time-(a.z+seg.z*t));
			}
		}
	}
	float force=1.-smoothstep(3.,20.,sqrt(best));
	float release=cos(min(age*10.,4.71))*(1.-smoothstep(.04,.5,age));
	return vec3(d/max(1.,length(d)),1.)*force*release;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	float kind=UV2.x;
	meadow = kind<.5 && abs(VERTEX.y)<.001 && n.y>.99 ? 1. : 0.;
	bool tree=kind>1.5 && kind<2.5;
	bool flag=kind>2.5 && kind<3.5;
	if (kind>.5 && UV2.y>0. && wind_strength>0.) {
		vec3 push=brush(UV);
		float arm=UV2.y;
		float phase=dot(UV,vec2(.058,.032));
		float wind=sin(2.55*breeze_time-phase)+.38*sin(4.36*breeze_time-phase*1.81+UV.y*.15);
		float bend=arm*arm*wind_strength;
		if (flag) {
			float ripples=sin(7.4*breeze_time-phase-4.9*arm);
			VERTEX.z+=bend*(wind*.69+ripples*.62+push.y*1.51);
			VERTEX.y+=bend*(ripples*.39+abs(push.z)*.65);
			VERTEX.x+=bend*(wind*.31+push.x*.54);
		} else {
			float extent=tree ? clamp(VERTEX.y*.048,.31,1.25) : (kind>3.5 ? .37 : clamp(VERTEX.y*.33,.17,.91));
			vec2 air=vec2(wind,.26*sin(breeze_time*2.2-phase));
			VERTEX.xz+=bend*extent*(air+push.xy*(tree ? 1.75 : 2.64));
			if (!tree) VERTEX.y-=bend*extent*(1.38*max(0.,push.z)+.12*wind*wind);
		}
	}
	if (VERTEX.y>.001 && (kind<.5 || tree)) {
		// Let tall cover yield to a column. Ground cover bends above
		// the soil and a tree keeps its silhouette from root to crown.
		vec2 p=tree ? UV : world;
		float rank=clamp(dot(p-traveller,trail)/max(.01,dot(trail,trail)),0.,1.);
		float k=clearance(p,traveller+rank*trail);
		for (int i=0; i<column_count; ++i) k=min(k,clearance(p,columns[i]));
		VERTEX.y=tree ? VERTEX.y*mix(.16,1.,k) : mix(-.21,VERTEX.y,k);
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
