shader_type canvas_item;
render_mode unshaded;
varying vec4 health;

void vertex() {
	health=INSTANCE_CUSTOM;
}

void fragment() {
	// Geometry is aligned to physical pixels. Never turn a tiny survivor
	// into an empty bar when the camera is at its far limit.
	vec2 total=vec2(abs(health.w),health.z);
	vec2 pixel=UV*total;
	float width=max(1.0,total.x-2.0);
	float x=pixel.x-1.0;
	float hp=clamp(floor(health.x*width+0.5),1.0,width-1.0);
	float after=health.y>health.x ? min(width,max(hp+1.0,health.y*width)) : hp;
	vec3 team=health.w>0.0 ? vec3(0.16,0.75,1.0) : vec3(1.0,0.29,0.22);
	vec3 tint=vec3(0.038,0.054,0.081);
	float opacity=0.98;
	if (x>=0.0 && x<width && pixel.y>=1.0 && pixel.y<total.y-1.0) {
		float shine=1.0-smoothstep(1.0,total.y-1.0,pixel.y);
		tint=vec3(0.115,0.12,0.16);
		if (x<hp) {
			tint=team*(0.76+0.31*shine)+vec3(0.17)*pow(shine,3.0);
		} else if (x<after) {
			tint=vec3(1.0,0.995,0.96);
		}
		// Five equal sections. Do not quantise HP or the draining edge.
		float cell=width/5.0;
		float tick=mod(x,cell);
		if (x>=cell && tick<1.0) {
			tint=mix(tint,vec3(0.018,0.028,0.05),0.78);
		} else if (x>=cell && tick<2.0) {
			tint+=vec3(0.055);
		}
	} else if (min(pixel.x,total.x-pixel.x)<1.0 && min(pixel.y,total.y-pixel.y)<1.0) {
		opacity=0.42;
	}
	COLOR=vec4(tint,opacity);
}
