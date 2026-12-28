// Shared by the surface and its depth-tested hover pass. The mesh in the
// silhouette viewport already shares the surface material and its clock.
void landmark_pose(inout vec3 point, inout vec3 rgb, int type_id, float elapsed, float origin_x) {
	float phase = elapsed + origin_x * .03;
	// Local coordinates are relative to the GLB's Keep and Habitat pivots.
	if (type_id == 1) {
		vec2 v = point.xy - vec2(-.08,.51);
		if (abs(point.z-.21)<.022 && length(v)<.38 && (distance(rgb,vec3(.089,.042,.044))<.012 || distance(rgb,vec3(1.,.855,.604))<.02)) {
			float a = -.46*elapsed;
			point.xy += mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*v - v;
		}
	} else if (type_id == 2) {
		point.x += sign(point.x)*.045*sin(phase*2.)*smoothstep(.34,.63,point.y)*(1.-smoothstep(.49,.61,abs(point.x)));
	} else if (type_id == 3) {
		point.x += .055*sin(phase*1.7)*smoothstep(.31,.71,point.y)*(1.-smoothstep(.33,.51,abs(point.x)))*smoothstep(-.4,-.18,point.z);
	} else if (type_id == 4) {
		point.y += .035*sin(phase*1.5)*smoothstep(.36,.68,point.y)*smoothstep(-.25,-.07,point.z);
	} else if (type_id == 5 && rgb.r>.9) {
		rgb *= 1.1+.38*sin(phase*3.+point.y);
		point.y += .07*sin(phase*2.+point.x*9.)*smoothstep(.72,1.,point.y);
	} else if (type_id == 6) {
		point.x += .042*sin(phase*2.6+point.x*6.)*smoothstep(.04,.2,point.y)*smoothstep(.64,.84,length(point.xz));
	} else if (type_id == 7) {
		point.y += .09*sin(phase*1.6)*smoothstep(.31,1.,abs(point.x))*smoothstep(.33,.6,point.y);
	}
}
