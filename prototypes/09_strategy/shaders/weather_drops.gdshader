// 降水・水輪・着地点のしぶき・風に飛ぶ葉。描画の深度と同じ尺度で遮蔽する。
shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/battle_surface_depth.gdshaderinc"
uniform sampler2D surface:filter_nearest;
uniform int variant_id;
uniform vec2 origin;
uniform vec2 map_offset;
uniform vec4 tile;
uniform sampler2D impacts:filter_nearest,repeat_disable;
uniform vec3 light_color=vec3(1.);
varying flat vec4 data;
varying vec2 at;
void vertex(){
 data=INSTANCE_CUSTOM;
 at=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
}
void fragment(){
 ivec2 ij=ivec2(floor(at-origin));
 if(any(lessThan(ij,ivec2(0)))||any(greaterThanEqual(ij,textureSize(surface,0))))discard;
 vec4 z=texelFetch(surface,ij,0);
 if(z.b<0.5 || unpack_battle_depth(z.rg,z.b)>data.x+0.65)discard;
 vec2 p=UV*2.-1.;
 float t=data.z;
 int k=int(data.y+0.5);
 vec3 c=vec3(.78,.89,1.);
 float a=0.;
 if(k==0){
  a=(1.-smoothstep(.3,1.,abs(p.x)))*(.10+.42*UV.y);
 }else if(k==1){
  c=vec3(.965,.983,1.);
  a=(1.-smoothstep(.58,1.,length(p)))*.91;
 }else if(k==2 || k==3){
  // 着地点の判定に加えて輪の一画素ごとに受け面を確認。陸地や崖、足場へのはみ出しを切る。
  float diag=unpack_battle_depth(z.rg,z.b)-tile.w;
  float side=(floor(at.x)+.5-map_offset.x)/tile.x;
  ivec2 cell=ivec2(floor(.5*vec2(diag+side,diag-side)));
  if(any(lessThan(cell,ivec2(0)))||any(greaterThanEqual(cell,textureSize(impacts,0))))discard;
  vec2 info=texelFetch(impacts,cell,0).rg;
  int material_id=int(round(info.r*255.));
  if(k==2){
   float ground=round(info.g*255.)*tile.z;
   float alt=diag*tile.y-(floor(at.y)+.5-map_offset.y);
   if(material_id!=1 || abs(alt-ground)>1.15)discard;
  float ring=abs(length(p*vec2(1.,1.5))-(.15+.79*t));
  a=(1.-smoothstep(.035,.17,ring))*(1.-t)*.68;
  }else{
  if(material_id==1)discard;
  if(material_id==2){p*=1.45;c=vec3(.65,.80,.65);}
  if(material_id==3){p.y*=1.65;c=vec3(.69,.58,.44);}
  if(material_id==4)c=vec3(.88,.98,1.);
  if(material_id==5)p.x*=1.18;
  float d=length(vec2(abs(p.x)-t*.8,p.y+sin(t*3.14)*.57));
  a=(1.-smoothstep(.1,.34,d))*(1.-t)*.75;
  }
 }else if(k==4){
  a=(1.-smoothstep(.04,.18,length(p)))*(1.-t)*.7;
 }else if(k==5){
  float spin=t*12.+data.w*18.;
  vec2 v=mat2(vec2(cos(spin),sin(spin)),vec2(-sin(spin),cos(spin)))*p;
  c=mix(vec3(.54,.32,.09),vec3(.98,.82,.31),step(0.,v.y));
  a=(1.-smoothstep(.67,.94,abs(v.x)+abs(v.y)*(2.1+sin(spin))))*sin(t*3.14159)*.86;
 }
 if(k==6){
  c=vec3(1.,.76,.37);
  a=.62*(1.-smoothstep(.25,1.,dot(p,p)));
 }else if(k==7){
  c=mix(vec3(.17,.13,.13),vec3(.95,.88,.79),step(1.,data.w));
  a=.86*(1.-smoothstep(.34,.97,abs(p.x)+abs(p.y)*.82));
 }else if(k>=8){
  float r=dot(p,p);
  float core=1.-smoothstep(.003,.047,r);
  float glint=max(0.,1.-abs(p.x*p.y)*62.)*max(0.,1.-r);
  vec3 tone=variant_id==23?vec3(.7,1.,.18):(variant_id==24?vec3(.87,.42,1.):vec3(.22,.95,1.));
  if(variant_id==26)tone=vec3(1.,.85,.45);
  if(k==8)tone=vec3(1.,.27,.03);
  c=mix(tone,vec3(1.,.99,.74),core);
  a=(.32*max(0.,1.-r*1.6)+core+.5*glint)*sin(3.14159*t);
 }
 if(variant_id==9)a*=.72;
 COLOR=vec4(k>=8?c:c*light_color,clamp(a*data.w,0.,1.));
}
