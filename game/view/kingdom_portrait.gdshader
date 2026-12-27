shader_type canvas_item;
render_mode unshaded;
uniform vec3 crop;
uniform vec3 top : source_color;
uniform vec3 bottom : source_color;
void fragment(){
	vec4 face=texture(TEXTURE,crop.xy+(UV-.5)*crop.z);
	vec3 bg=mix(top,bottom,UV.y);
	COLOR=vec4(mix(bg,face.rgb,face.a),1.-smoothstep(.49,.50,length(UV-.5)));
}
