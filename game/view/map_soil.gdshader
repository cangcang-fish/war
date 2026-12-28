shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;
uniform float tm=0.;
uniform sampler2D nearby : filter_nearest,repeat_disable;
uniform vec4 districts[48];
uniform float unit_px=1.;
uniform int capture=-1;
uniform int former=-1;
uniform float advance=0.;
varying vec3 pos;
varying vec3 tint;
float hash(vec2 p){
 vec3 p3=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
 p3+=dot(p3,p3.yzx+33.33);
 return fract((p3.x+p3.y)*p3.z);
}
float grain(vec2 p){vec2 f=fract(p),i=floor(p);f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void vertex(){
 vec3 n=normalize(mat3(MODEL_MATRIX)*NORMAL);
 float k=max(0.,dot(n,normalize(vec3(-.92,1.,-.44))));
 tint=COLOR.rgb*(.70+.04*n.y+.53*k);
 pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
vec3 kingdom(float id){
 if(id<.5) return vec3(.306,.741,1.);
 if(id<1.5) return vec3(1.,.404,.267);
 if(id<2.5) return vec3(.757,.541,1.);
 return vec3(.310,.922,.690);
}
// Only compare borders between different kingdoms. At a three-way corner
// select the closest foreign boundary, even when the nearest pair is allied.
vec3 claim(vec3 c, vec2 p,float n,float tuft){
 vec2 q=p+vec2(n-.5,grain(p*.038)-.5)*8.;
 ivec4 ids=ivec4(texture(nearby,(q+140.)/1280.)*255.+.5);
 vec4 dist=vec4(0.);
 vec4 owners=vec4(0.);
 int nearest=0;
 for(int i=0;i<4;i++){
  vec4 city=districts[ids[i]];
  dist[i]=distance(city.xy,q);
  owners[i]=ids[i]==capture && dist[i]>advance ? float(former) : city.z;
  if(dist[i]<dist[nearest]) nearest=i;
 }
 float owner=owners[nearest];
 float base=dist[nearest];
 if (base<38.) c=mix(c,vec3(.55,.414,.26),(.50+.20*tuft)*(1.-smoothstep(18.,38.,base)));
 if(owner<-.5) return c;
 float d=32.;
 for(int i=0;i<4;i++){
  if(owners[i]!=owner) d=min(d,(dist[i]-base)*.5);
 }
 float w=clamp(1.2/unit_px,.38,1.65);
 vec3 dye=mix(kingdom(owner),vec3(.80,.72,.53),.22);
 c=mix(c,dye,.048+.125*(1.-smoothstep(w,w+7.,d)));
 c=mix(c,vec3(.082,.10,.13),.32*(1.-smoothstep(w,w+1.05,d)));
 return mix(c,dye,.78*(1.-smoothstep(w-.17,w+.20,d)));
}
void fragment(){
 vec2 p=pos.xz;
 vec3 c=tint;
 float n=grain(p*.126)*.46+grain(p*.038)*.54;
 float tuft=grain(p*.81);
 float sandy=grain(p*2.7);
 bool road=abs(pos.y-.35)<.009;
 if(pos.y> -6.4){
  if(!road){
   c=mix(c,vec3(.94,.69,.31),.26*smoothstep(.48,.79,n)+.09*tuft);
   c=mix(c,vec3(.12,.31,.24),.33*(1.-smoothstep(.26,.58,n)));

   c*=.88+.15*tuft+.095*sandy;
   c=claim(c,p,n,tuft);
  }else{
   float rut=1.-smoothstep(.01,.12,abs(.54+tuft*.06-.596));
   c*=.90+.125*tuft+.115*sandy-.13*rut;
   c=mix(c,vec3(.95,.80,.54),smoothstep(.7,.88,tuft)*.44);
  }
 }
 float cloud=smoothstep(.23,.8,grain(p*.008+vec2(1.7-tm*.043,3.3+tm*.018)));
 c*=mix(vec3(.80,.87,.94),vec3(1.064,1.028,.98),cloud);
 if (!OUTPUT_IS_SRGB) c=pow(c,vec3(2.2));
 vec3 shade=vec3(.55,.62,.76);
 EMISSION=c*shade;
 ALBEDO=c*(1.-shade);
}
void light(){DIFFUSE_LIGHT+=vec3(ATTENUATION);}
