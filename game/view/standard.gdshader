shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
uniform sampler2D paint : source_color, filter_nearest, repeat_disable;
uniform sampler2D mr : filter_nearest, repeat_disable;
uniform sampler2D zones : filter_nearest, repeat_disable;
uniform bool red = false;
uniform bool fabric = false;
uniform float seconds = 0.0;

void vertex(){
	if(fabric){
		// Each mesh has a split hoist seam; local +Y is up, -X flies free.
		float w=UV.x*smoothstep(.36,.92,abs(normalize(MODEL_MATRIX[1].xyz).y));
		float phase=seconds*5.8+dot(NODE_POSITION_WORLD.xz,vec2(.93,.73));
		float ripples=sin(7.2*w-phase)+.33*sin(15.5*w-1.58*phase+1.6*UV.y);
		VERTEX.z+=.023*w*ripples;
		VERTEX.y+=.006*w*sin(5.7*w-phase+.4);
		VERTEX.x+=.004*w*(1.+ripples);
		NORMAL=normalize(NORMAL+vec3(.64*cos(7.2*w-phase)*w,0.,0.));
	}
}
uniform vec4 masonry : source_color = vec4(1.0);
void fragment(){
	vec3 ink=texture(paint,UV).rgb;
	vec2 region=texture(zones,UV).rg;
	vec2 surface=texture(mr,UV).gb;
	if (red && region.r>.5) ink=ink.bgr*vec3(.96,.38,.59);
	vec3 tint=ink*COLOR.rgb*masonry.rgb;
	if(!FRONT_FACING) NORMAL=-NORMAL;
	ALBEDO=tint;
	ROUGHNESS=clamp(surface.x,.23,1.);
	METALLIC=surface.y*(region.g>.5?.52:.32);
	if(fabric){
		EMISSION=tint*(region.g>.5?.28:.23);
	}else{
		EMISSION=tint*(region.g>.5?.19:.023);
	}
}
