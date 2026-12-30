shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, skip_vertex_transform;

// Each instance holds a world-space contact, board timestamp, initial velocity
// and tint. Sampling the trajectory analytically keeps pause and 2x identical.
uniform float seconds;
uniform float pixel_scale;
uniform bool solid;
varying vec4 ink;
varying float heat;

vec3 spin(vec3 p, vec3 axis, float angle) {
	float c=cos(angle);
	return p*c+cross(axis,p)*sin(angle)+axis*dot(axis,p)*(1.0-c);
}

void vertex() {
	vec3 origin=MODEL_MATRIX[3].xyz;
	vec3 v=INSTANCE_CUSTOM.yzw;
	float age=seconds-INSTANCE_CUSTOM.x;
	float scatter=fract(dot(v,vec3(13.82,41.19,5.73)));
	float life=solid ? 0.47+0.23*scatter : (0.27+0.28*scatter)*MODEL_MATRIX[1].y;
	ink=vec4(COLOR.rgb,0.0);
	heat=0.0;
	if (age<0.0 || age>=life) {
		VERTEX=vec3(0.0,0.0,1.0);
	} else {
		float g=9.6*MODEL_MATRIX[0].x;
		float h=max(0.0,origin.y-0.009);
		float fall=sqrt(v.y*v.y+2.0*g*h);
		float ground=(v.y+fall)/g;
		float rebound=fall*(solid ? 0.26 : 0.34);
		float bounce=clamp(age-ground,0.0,2.0*rebound/g);
		float t=min(age,ground);
		float drag=solid ? 1.75 : 2.65;
		float travel=(1.0-exp(-drag*t))/drag;
		travel+=bounce*0.52*exp(-drag*t);
		vec3 center=vec3(origin.x,0.009,origin.z);
		center.xz+=v.xz*travel;
		center.y+=max(0.0,h+(v.y-0.5*g*t)*t)+(rebound-0.5*g*bounce)*bounce;
		float fade=1.0-smoothstep(0.48,1.0,age/life);
		heat=(1.0-smoothstep(0.01,0.34,age))*(age>ground ? 0.45 : 1.0);
		float size=COLOR.a*pixel_scale;
		ink.a=fade*(1.0-smoothstep(0.0,0.115,age-ground-2.0*rebound/g));
		if (solid) {
			// Paired light and dark facets make individually tumbling flakes.
			vec3 axis=normalize(vec3(v.x,0.35+scatter,v.z));
			float phase=scatter*6.283+(t+bounce)*(14.0+scatter*31.0);
			vec3 norm=spin(normalize(NORMAL*vec3(MODEL_MATRIX[2].z,1.0/MODEL_MATRIX[2].z,1.0)),axis,phase);
			float light=abs(dot(norm,vec3(-0.48,0.80,0.36)));
			ink.rgb=ink.rgb*(0.48+0.58*light)+vec3(0.21)*pow(light,12.0);
			float aspect=MODEL_MATRIX[2].z;
			vec3 shape=vec3(1.0/aspect,aspect,1.0);
			vec3 offset=spin(VERTEX*shape,axis,phase)*size*1.16*(0.65+0.35*fade);
			offset.y=max(offset.y,0.003-center.y);
			VERTEX=(VIEW_MATRIX*vec4(center+offset,1.0)).xyz;
		} else {
			vec3 vel=vec3(v.x,0.0,v.z)*exp(-drag*t);
			vel.y=v.y-g*t;
			if (age>ground) {
				vel.xz*=0.52;
				vel.y=rebound-g*bounce;
			}
			vec2 projected=(VIEW_MATRIX*vec4(vel,0.0)).xy;
			float speed=length(projected);
			vec2 axis=speed>0.001 ? projected/speed : vec2(1.0,0.0);
			float width=size*0.026*(0.65+0.35*heat);
			float leg=age<ground ? age : bounce;
			float trail=speed*min(leg,0.019+0.026*scatter)*MODEL_MATRIX[2].z*fade;
			if (age>=ground+2.0*rebound/g) { trail=0.0; }
			VERTEX=(VIEW_MATRIX*vec4(center,1.0)).xyz;
			VERTEX.xy+=axis*(width*0.52-UV.x*(width+trail))
					+vec2(-axis.y,axis.x)*(UV.y*2.0-1.0)*width;
		}
	}
}

void fragment() {
	vec3 tint=ink.rgb;
	float opacity=ink.a;
	if (!solid) {
		// Feathered penumbra, very small incandescent tip and tapered tail.
		float d=abs(UV.y*2.0-1.0)/(1.0-0.68*UV.x);
		float head=smoothstep(0.0,0.19,UV.x);
		float core=1.0-smoothstep(0.08,0.48,d);
		float halo=1.0-smoothstep(0.05,1.0,d);
		opacity*=head*(1.0-smoothstep(0.26,1.0,UV.x))*(0.71*core+0.34*halo);
		tint=mix(tint*0.76,min(tint*1.13+vec3(0.095,0.064,0.029),vec3(1.0)),
			heat*(0.38+0.62*core)*(1.0-UV.x));
	}
	ALBEDO=tint;
	ALPHA=opacity;
}
