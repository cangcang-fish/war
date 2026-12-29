shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

varying vec3 crest;
varying vec3 tint;
varying float heat;

void vertex(){
	float age=INSTANCE_CUSTOM.x;
	float key=INSTANCE_CUSTOM.y;
	float kind=INSTANCE_CUSTOM.z;
	float sign_y=2.*UV.y-1.;
	float u=UV.x;
	float growth=smoothstep(-.025,.29,age);
	float fade=1.-smoothstep(.46,1.,age);
	float h=u*growth;
	float width=(.26+.74*sin(3.14159*u))*(.47+.53*fade);
	float bark=sin(h*37.+key)*.067+sin(h*15.-key)*.13;
	float head=exp(-abs(h-1.51*age)*7.);
	tint=COLOR.rgb;
	heat=head;
	crest=vec3(age,key,kind);
	if(kind>4.5){
		// Flame ribbons are oriented along the fissure, not towards the camera.
		float surge=smoothstep(-.09,.21,age)*(1.-smoothstep(.19,.99,age));
		float flutter=sin(u*7.4-age*12.+key)+.44*sin(u*17.-age*19.+key);
		float w=(1.-u)*(.64+.23*flutter)*(.6+.4*fade);
		VERTEX=vec3(sign_y*w+u*(.56*flutter+age*.54),u*surge,.57*u*sin(key+age*6.+u*5.));
		heat=flutter;
	} else {
		float unwind=smoothstep(.49,.98,age);
		float turns=8.9+1.21*sin(key);
		float twist=key+h*turns+age*5.93+bark;
		float radius=(1.18-.46*h+bark)*(.67+.33*growth);
		float y=h*.94+.051;
		if(kind<.5){
			twist=key+h*6.9+growth*.55+1.35*bark;
			y=h*(.72+.18*sin(key))+.062;
			radius=1.14-h*.47+bark;
			// Short barbs catching the light along an uneven stem.
			float thorn=pow(max(.0,sin(h*23.+key)),10.);
			radius+=thorn*.32;
			width*=1.+thorn*1.84;
		} else if(kind<1.5){
			radius*=1.1-.57*smoothstep(.24,.82,age);
			y+=.29*unwind;
			twist+=age*2.1;
		} else if(kind<2.5){
			y+=.69*unwind;
			twist-=h*3.;
			radius*=1.-.53*h;
		} else if(kind<3.5){
			twist=key-h*9.7+age*7.1+bark;
			y+=.11*sin(5.*h+key);
			radius+=.25*unwind;
		} else {
			y=.062+.67*sin(h*2.68)*(1.-.71*unwind);
			radius=.38+age*1.15+.17*h;
			twist=key+h*5.5+age*2.5;
		}
		float w=length(MODEL_MATRIX[2].xyz)*width*sign_y;
		float dy=w/max(.001,length(MODEL_MATRIX[1].xyz));
		float dr=w/max(.001,length(MODEL_MATRIX[0].xyz));
		VERTEX=vec3(cos(twist)*(radius+dr*.5),y+dy,sin(twist)*(radius+dr*.5)*length(MODEL_MATRIX[0].xyz)/max(.001,length(MODEL_MATRIX[2].xyz)));
	}
}

void fragment(){
	float age=crest.x;
	float key=crest.y;
	float kind=crest.z;
	float u=UV.x;
	float edge=abs(UV.y*2.-1.);
	float grain=.51+.26*sin(u*37.+key-age*22.)+.22*sin(u*65.-age*13.);
	float fade=smoothstep(.0,.046,age)*(1.-smoothstep(.43,.99,age));
	float mask=1.-smoothstep(.63,.99,edge);
	float ash=smoothstep(age*.78-.1,age*.78+.23,grain+.5-age*.38);
	if(kind>4.5){
		float fire=1.-u+.18*heat+.14*grain-.48*edge-.21*age;
		vec3 hue=mix(vec3(.61,.034,.008),vec3(1.,.35,.019),smoothstep(.11,.71,fire));
		ALBEDO=mix(hue,vec3(1.,.98,.62),smoothstep(.66,1.12,fire));
		ALPHA=fade*mask*ash*smoothstep(-.09,.42,fire);
	} else {
		float line=1.-smoothstep(.04,.49,abs(UV.y-.35)*2.);
		float spec=heat*.65+.35*grain;
		vec3 shadow=tint*vec3(.1,.18,.2);
		vec3 glow=mix(tint,vec3(1.,.96,.74),spec*.54);
		ALBEDO=mix(shadow,glow,min(1.,line+.39*spec));
		ALPHA=mask*fade*ash*(.61+.39*line)*smoothstep(.0,.064,u)*(1.-smoothstep(.89,1.,u));
	}
}
