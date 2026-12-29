shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/battle_surface_depth.gdshaderinc"
uniform sampler2D cells : filter_nearest;
uniform sampler2D surface : filter_nearest;
uniform sampler2D planes : filter_nearest, repeat_disable;
uniform int index_mask;
uniform int max_probes;
uniform vec2 origin;
uniform vec2 offset_px;
uniform vec2 half_tile;
uniform float bias;
uniform float clock_s;
varying vec2 pos;
varying flat vec2 anchor;
varying vec4 region;
varying flat vec4 contact;
varying vec2 local_px;
varying vec3 source_test;

vec4 contact_line(ivec2 xy, vec2 size) {
 int key=int((uint(xy.x)*73856093u) ^ (uint(xy.y)*19349663u)) & index_mask;
 for(int n=0;n<max_probes;n++){
  ivec2 at=ivec2((key%512)*2,key/512);
  vec4 entry=texelFetch(planes,at,0);
  if(entry.w<0.5)break;
  if(all(equal(ivec2(entry.xy),xy)))return texelFetch(planes,at+ivec2(1,0),0);
  key=(key+1)&index_mask;
 }
 return vec4(size.x*0.5,size.y,0.,0.);
}

void vertex(){
 region=INSTANCE_CUSTOM;
 float kind=floor(COLOR.b*4.0);
 vec2 size=max(vec2(1.0),round(region.zw/TEXTURE_PIXEL_SIZE));
 contact=contact_line(ivec2(round(region.xy/TEXTURE_PIXEL_SIZE)),size);
 // 壁の両端から手前の角の鏡像までを覆う。左右反転した兵の向きは保つ。
 float top=max(0.,contact.y-max(contact.x,size.x-contact.x)*abs(contact.z));
 if(contact.w>0.)top=0.;
 local_px=vec2(UV.x*size.x,mix(top,min(contact.y*2.0+size.y*0.4,size.y*1.83),UV.y));
 VERTEX=local_px/size;
 source_test=vec3(MODEL_MATRIX[1].xy/size.y,floor(COLOR.r*255.0+0.5)+COLOR.g+COLOR.a*4.0);
 if(kind==2.0 || min(region.z,region.w)<=0.0 || (kind==1.0 && COLOR.a*4.0<=0.31))VERTEX=vec2(0.);
 anchor=(MODEL_MATRIX*vec4(contact.xy/size,0.,1.)).xy;
 pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
}

vec4 sample_art(sampler2D art,vec2 src,vec2 size,vec2 pixel){
 if(any(lessThan(src,vec2(0.0))) || any(greaterThanEqual(src,size)))return vec4(0.);
 vec4 c=textureLod(art,region.xy+(floor(src)+0.5)*pixel,0.);
 return vec4(c.rgb*c.a,c.a);
}

void fragment(){
 ivec2 p=ivec2(floor(pos-origin));
 ivec2 bounds=textureSize(surface,0);
 if(any(lessThan(p,ivec2(0))) || any(greaterThanEqual(p,bounds)))discard;
 vec4 z=texelFetch(surface,p,0);
 if(z.b<0.5)discard;
 float sum=unpack_battle_depth(z.rg,z.b)-bias;
 float dif=(floor(pos.x)+0.5-offset_px.x)/half_tile.x;
 ivec2 cell=ivec2(floor(vec2(sum+dif,sum-dif)*0.5));
 if(any(lessThan(cell,ivec2(0))) || any(greaterThanEqual(cell,textureSize(cells,0))))discard;
 vec2 floor_data=texelFetch(cells,cell,0).rg;
 int id=int(round(floor_data.r*255.));
 if(id==0)discard;
 // 高さだけを反転。左右の壁で接地線が異なるので、窓枠や軒の勾配を保てる。
 vec2 size=round(region.zw/TEXTURE_PIXEL_SIZE);
 float base=contact.y-abs(local_px.x-contact.x)*abs(contact.z);
 float band=0.;
 vec2 rail=vec2(0.);
 float facade=0.;
 if(contact.w>0.){
  int column=int(contact.w)+clamp(int(local_px.x),0,int(size.x)-1);
  vec4 edge=texelFetch(planes,ivec2(column%1024,column/1024),0);
  base=edge.x;
  band=max(edge.y,0.);
  facade=max(-edge.y,0.);
  rail=edge.zw;
  if(base<1.)discard;
 }else if(contact.z<0.){
  float radius=size.x*0.46;
  float u=clamp((local_px.x-contact.x)/radius,-1.,1.);
  base=contact.y-abs(contact.z)*radius*(1.-sqrt(max(0.,1.-u*u)));
 }
 // 地面の奥行きから接地点と受光面の標高差を復元する。
 // 水位より h ピクセル高い位置の像は、平地の像より 2h 下に出る。
 float delta_y=local_px.y-base;
 float lift=0.;
 if(delta_y<0.)discard;
 ivec2 foot=ivec2(floor(anchor-origin));
 if(all(greaterThanEqual(foot,ivec2(0))) && all(lessThan(foot,bounds))){
  vec4 floor_z=texelFetch(surface,foot,0);
  if(floor_z.b>0.5){
   float foot_sum=unpack_battle_depth(floor_z.rg,floor_z.b)-bias;
   float foot_dif=(float(foot.x)+origin.x+0.5-offset_px.x)/half_tile.x;
   ivec2 start=ivec2(floor(vec2(foot_sum+foot_dif,foot_sum-foot_dif)*0.5));
   if(all(greaterThanEqual(start,ivec2(0))) && all(lessThan(start,textureSize(cells,0)))){
    // 深度は遮蔽物も含む。同じ標高なら奥行きの差を段差として扱わない。
    float levels=round((texelFetch(cells,start,0).g-floor_data.g)*255.);
    float dz=(foot_sum-sum)*half_tile.y+float(p.y-foot.y);
    if(levels*dz>0.)lift=round(dz)/max(abs(source_test.y),0.001);
   }
  }
 }
 float height=delta_y-2.*lift;
 if(height<0.0)discard;
 bool tower=band>0. && contact.z<0.;
 float inset=(band>0. && height>=band)?(tower?2.*(base-rail.x):contact.z):0.;
 vec2 src=vec2(local_px.x,base-height-inset);
 // 地形の向こうに隠れた兵や物の像が壁面に透けないよう元絵側でも深度を照合。
 if(source_test.z>=0.0){
  ivec2 obj=ivec2(floor(pos-origin-source_test.xy*(delta_y+height+inset)));
  if(all(greaterThanEqual(obj,ivec2(0))) && all(lessThan(obj,bounds))){
   vec4 d=texelFetch(surface,obj,0);
   if(d.b>0.5 && unpack_battle_depth(d.rg,d.b)>source_test.z) discard;
  }
 }
 float extent=base;
 float under=1.;
 if(band>0.){
  if(tower){
   if(height>=band && (rail.y<=0. || src.y>=rail.y))discard;
   extent=max(band,2.*rail.x-base);
  }else if(height>=band){
   float raised=height+contact.z;
   if(raised<rail.x || raised>=rail.y)discard;
  }
  if(!tower)extent=max(band,rail.y-contact.z);
  under=0.78;
 }else if(facade>0.){
  extent=facade;
  if(height>=extent)discard;
 }else if(contact.z>0.){
  // 壁の見える高さから奥行きを引く。下面から見えない屋根の上面を映さない。
  float wall=max(contact.y*0.34,contact.y-size.x*contact.z);
  float dx=local_px.x-contact.x;
  float wing=dx<0.?contact.x:size.x-contact.x;
  float peak=wing<size.x*0.48 ? max(0.,min(abs(dx),wing-abs(dx)))*0.48:0.;
  extent=wall+peak;
  if(height>extent)discard;
  under=mix(1.,0.62,smoothstep(wall*0.91,wall+2.,height));
 }
 float t=clamp(height/max(extent,1.),0.,1.);
 float wave=0.;
 if(id==1){
  wave=sin(pos.y*0.83+pos.x*0.043+clock_s*2.9)+sin(pos.y*0.26-pos.x*0.021-clock_s*1.7);
  src+=vec2(wave*((facade>0. || tower)?0.48:1.15),0.45*sin(pos.y*0.68+clock_s*2.1))*smoothstep(0.,8.,height);
 }
 // 薄い側面では波とぼかしが床の色を拾わないようにする。
 if(band>0. && (!tower || height<band)){
  vec2 limits=height<band?vec2(0.,band):rail;
  // 水だけ、欄干と同じ列の範囲内で波を加える。隣の床色は混ぜない。
  float ripple=height>=band?wave*0.52:0.;
  src=vec2(local_px.x,clamp(src.y+ripple,base-limits.y+0.5,base-limits.x-0.5));
 }
 if(tower && height>=band){
  src.x=local_px.x;
  src.y=min(src.y,rail.y-0.5);
 }
 vec4 c=sample_art(TEXTURE,src,size,TEXTURE_PIXEL_SIZE);
 if(id!=2 && band==0.){
  float spread=(id==4?2.6:(id==3?1.1:0.85))*smoothstep(0.,0.75,t);
  vec2 d=vec2(spread,0.);
  vec2 edge=min(fract(src),1.-fract(src));
  if(spread>=min(edge.x,edge.y))c=c*0.4+0.15*(sample_art(TEXTURE,src+d,size,TEXTURE_PIXEL_SIZE)+sample_art(TEXTURE,src-d,size,TEXTURE_PIXEL_SIZE)+sample_art(TEXTURE,src+d.yx,size,TEXTURE_PIXEL_SIZE)+sample_art(TEXTURE,src-d.yx,size,TEXTURE_PIXEL_SIZE));
 }
 if(c.a<=0.001)discard;
 float a=id==1?0.41+wave*0.038:(id==2?0.74:(id==3?0.54:0.28));
 float fade=id==2?1.-0.20*t:1.-smoothstep(0.02,id==4?0.82:1.10,t)*(id==1?0.79:0.94);
 if(id==1 && (facade>0. || rail.y>0.))fade=max(fade,0.48);
 if(id==3)fade=1.-0.68*smoothstep(0.12,1.0,t);
 // 画面外破壊の既存の除外範囲を超えない。像が長い時だけ遠端を減衰。
 if(contact.y*2.0+2.*lift>size.y*1.83)fade*=1.-smoothstep(1.69,1.83,local_px.y/size.y);
 COLOR=vec4(c.rgb/c.a*under*(id==3?vec3(0.94,0.97,1.):vec3(1.)),c.a*a*fade);
}
