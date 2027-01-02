// 戦場の降水列。ゲームの乱数を消費せず、同じ時刻・座標では同じ配置を復元する。
// 上空から最初に当たる面を保持する。戦闘の通行やダメージには触れない。
#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/variant/rid.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <algorithm>
#include <cmath>
#include <vector>
namespace godot {
class WeatherField : public RefCounted {
 GDCLASS(WeatherField, RefCounted);
 int width=0, rows=0, peak=0;
 std::vector<int> top;
 std::vector<uint8_t> surface;
 PackedFloat32Array stream;
 static uint32_t mix32(uint32_t n) {
  n ^= n>>16; n*=0x7feb352dU; n^=n>>15; n*=0x846ca68bU; return n^(n>>16);
 }
 static float unit(uint32_t x){return float(x>>8)*(1.f/16777216.f);}
 static float noise(float x,float y,int period){
  int i=int(x),j=int(y);
  auto at=[period](int a,int b){return unit(mix32(uint32_t(a%period)+uint32_t(b%period)*8191u+uint32_t(period)*277u));};
  float u=x-i,v=y-j; u=u*u*(3-2*u);v=v*v*(3-2*v);
  return (at(i,j)*(1-u)+at(i+1,j)*u)*(1-v)+(at(i,j+1)*(1-u)+at(i+1,j+1)*u)*v;
 }
protected:
 static void _bind_methods(){
  ClassDB::bind_method(D_METHOD("used_materials","selected","count"),&WeatherField::used_materials);
  ClassDB::bind_method(D_METHOD("impact_cells","selected","materials","ground","walk","decks","empty"),&WeatherField::impact_cells);
  ClassDB::bind_method(D_METHOD("clouds"),&WeatherField::clouds);
  ClassDB::bind_method(D_METHOD("prepare","width","ground","decks","water","roofs"),&WeatherField::prepare);
  ClassDB::bind_method(D_METHOD("emit_field","mesh","area","tile","weather","clock"),&WeatherField::emit_field);
  ClassDB::bind_method(D_METHOD("top_at","index"),&WeatherField::top_at);
 }
public:
 // 移動判定で解決した覆いを含む地形番号を使う。高さゼロの橋も床として扱う。
 // 今回の地形番号だけを集計し、未配置の素材の文字列解析を省く。
 PackedByteArray used_materials(const PackedInt32Array &selected,int count) const {
  PackedByteArray used;
  if(count<=0 || count>1048576 || selected.is_empty())return used;
  if(used.resize(count)!=0)return {};
  used.fill(0);
  auto flags=used.ptrw();
  const auto ids=selected.ptr();
  const int64_t n=selected.size();
  for(int64_t i=0;i<n;++i){
   const int id=ids[i];
   if(id>=0 && id<count)flags[id]=1;
  }
  return used;
 }
 PackedByteArray impact_cells(const PackedInt32Array &selected,const PackedByteArray &materials,const PackedInt32Array &ground,const PackedByteArray &walk,const PackedInt32Array &decks,const PackedByteArray &empty) const {
  PackedByteArray out;
  int64_t n=ground.size();
  const int64_t kinds=materials.size(),hole_count=empty.size();
  if(!n || selected.size()!=n || decks.size()!=n || walk.size()!=n)return out;
  out.resize(2*n);
  const auto ids=selected.ptr(),h=ground.ptr(),lift=decks.ptr();
  const auto props=materials.ptr(),floor=walk.ptr(),holes=empty.ptr();
  auto p=out.ptrw();
  for(int64_t i=0;i<n;i++){
   int id=ids[i];
   uint8_t kind=id>=0 && id<kinds?props[id]:0;
   if(floor[i] || lift[i]>0 || (i<hole_count && holes[i]))kind=5;
   p[2*i]=kind;p[2*i+1]=uint8_t(std::clamp(h[i],0,255));
  }
  return out;
 }
 int top_at(int index) const {return index>=0 && index<int(top.size())?top[index]:-1;}
 PackedByteArray clouds() const {
  PackedByteArray out;out.resize(256*256);auto p=out.ptrw();
  for(int i=0;i<65536;i++){
   float x=float(i%256)/256.f,y=float(i/256)/256.f;
   p[i]=uint8_t(255*(.5f*noise(5*x,5*y,5)+.27f*noise(11*x,11*y,11)+.16f*noise(23*x,23*y,23)+.07f*noise(47*x,47*y,47)));
  }
  return out;
 }
 void prepare(int w,const PackedInt32Array &ground,const PackedInt32Array &decks,const PackedByteArray &water,const PackedInt32Array &roofs){
  width=rows=peak=0;top.clear();surface.clear();
  int n=ground.size(); if(w<=0||!n||n%w)return;
  width=w; rows=n/w;top.resize(n);surface.resize(n);
  const auto g=ground.ptr(),d=decks.ptr();const auto wet=water.ptr();
  for(int i=0;i<n;i++){
   int lift=i<decks.size()?std::max(0,d[i]):0;
   surface[i]=lift?2:((i*2<water.size()&&wet[i*2]==1)?1:0);
   top[i]=g[i]+lift;peak=std::max(peak,top[i]);
  }
  const auto r=roofs.ptr();
  for(int k=0;k+1<roofs.size();k+=2){
   int i=r[k];if(i<0||i>=n)continue;
   if(r[k+1]>top[i]){top[i]=r[k+1];surface[i]=2;peak=std::max(peak,top[i]);}
  }
 }
 int emit_field(const Ref<RefCounted> &mesh,Rect2 area,Vector4 tile,Vector4 weather,double clock){
  // CIの限定構成でも使えるRenderingServerに、兵と同じ形式で一括送信する。
  // 呼び出し側は従来どおりMultiMeshを渡す。頂点の形式を検査してからRIDを使う。
  if(mesh.is_null() || !mesh->is_class("MultiMesh"))return 0;
  RenderingServer *rs=RenderingServer::get_singleton();
  if(!rs)return 0;
  RID mm=mesh->call("get_rid");
  if(!mm.is_valid())return 0;
  if(!width||tile.x<=0||tile.y<=0||tile.z<=0||!area.has_area()){
   rs->multimesh_set_visible_instances(mm,0);return 0;
  }
  int cap=rs->multimesh_get_instance_count(mm);
  if(cap<=0||cap>65536||!bool(mesh->get("use_colors"))||!bool(mesh->get("use_custom_data"))
     ||int(mesh->get("transform_format"))!=RenderingServer::MULTIMESH_TRANSFORM_2D)return 0;
  if(stream.size()!=cap*16)stream.resize(cap*16);
  auto buf=stream.ptrw();int count=0;
  // weather_catalog.gd と共通の番号。格子の密度と落下周期は種類ごとに固定する。
  const int kind=int(weather.x);
  const bool flakes=kind==3 || (kind>=13 && kind<=15);
  const bool gust=kind==6 || kind==19;
  const bool dust=kind==20, ash=kind==21, fire=kind==22;
  const bool mote=kind>=23 && kind<=27;
  const bool afloat=dust || ash || fire || mote;
  float density=.73f,step=25.f,drift=33.f,rate=2.45f,ceiling=200.f,drop=13.f;
  switch(kind){
   case 9:step=35;density=.55f;drop=8;rate=1.85f;break;
   case 10:step=22;density=.92f;drop=17;rate=2.85f;drift=48;break;
   case 11:step=19;density=1;drop=22;rate=3.3f;drift=58;break;
   case 2:case 12:step=23;density=1;rate=2.95f;drift=72;drop=19;break;
   case 13:step=26;density=.67f;rate=.19f;drift=56;drop=1.9f;break;
   case 3:step=29;density=.82f;rate=.29f;drift=38;drop=2.8f;break;
   case 14:step=21;density=.96f;rate=.34f;drift=57;drop=4.1f;break;
   case 15:step=20;density=1;rate=.59f;drift=212;drop=3.7f;break;
   case 16:step=25;density=.85f;rate=2.1f;drift=50;drop=11;break;
   case 6:case 19:step=kind==6?62:45;density=.65f;rate=kind==6?1.2f:1.7f;ceiling=18;drift=kind==6?96:150;break;
   case 20:step=31;density=.72f;rate=1.05f;ceiling=115;drift=220;break;
   case 21:step=35;density=.8f;rate=.21f;ceiling=165;drift=86;break;
   case 22:step=53;density=.66f;rate=.45f;ceiling=142;drift=60;break;
   case 23:case 24:case 25:case 26:case 27:
    step=kind==25?58:82;density=.7f;rate=.24f;ceiling=kind<25?45:120;drift=25;break;
  }
  density*=std::clamp(float(weather.y),0.f,1.f);
  const float wind=weather.z;
  const float zoom=std::clamp(float(weather.w),.4f,4.f);
  // 4Kでも下側が予算切れにならないよう、世界格子の間隔を画面全体で一様に変える。
  float size=std::max(step/std::min(1.f,zoom),std::sqrt(area.size.x*area.size.y/(cap*.78f)));
  if(flakes)ceiling=154;
  float pad=drift+24;
  float minx=area.position.x,maxx=minx+area.size.x,miny=area.position.y,maxy=miny+area.size.y;
  int left=int(std::floor((minx-pad)/size)),right=int(std::ceil((maxx+pad)/size));
  int upper=int(std::floor((miny-20)/size)),lower=int(std::ceil((maxy+ceiling+peak*tile.z+18)/size));
  if((int64_t(right)-left)*(int64_t(lower)-upper)>2000000)return 0;
  for(int iy=upper;iy<=lower && count<cap;iy++)for(int ix=left;ix<=right && count<cap;ix++){
   uint32_t a=mix32(uint32_t(ix)*0x9e3779b1U+uint32_t(iy)*0x85ebca77U);
   float q=unit(a);if(q>=density)continue;
   uint32_t b=mix32(a+17), c=mix32(b+7);
   float scale=.65f+unit(c)*.71f;
   const bool snow=flakes || (kind==16 && (c&1));
   double phase=clock*(snow && kind==16?.53:rate)*(.72+.44*scale)+unit(b);
   int cycle=int(std::floor(phase));float t=float(phase-cycle);
   uint32_t seed=mix32(c+uint32_t(cycle)*293u);
   float x=(ix+unit(seed))*size,y=(iy+unit(mix32(seed+1)))*size;
   float gx=(y/tile.y+x/tile.x)*.5f,gy=(y/tile.y-x/tile.x)*.5f;
   if(gx<0||gy<0||gx>=width||gy>=rows)continue;
   int i=int(gx)+int(gy)*width;
   float impact=y-top[i]*tile.z;
   if(impact<miny-14||impact>maxy+ceiling+14)continue;
   float contact=snow?.94f:.82f;
   float along=t/contact;
   bool hit=t>=contact && !gust && !afloat;
   float z=hit?0.f:(gust?5.f+9.f*std::sin(t*3.141593f):ceiling*(1.f-along));
   if(afloat)z=5+ceiling*(ash?1-t:(dust?scale*.65f:t));
   float lean=wind*drift;
   if(snow)lean+=16.f*std::sin(4.f*t+scale*11.f);
   float px=x+(gust?(t-.5f)*2.f*lean:(hit?0.f:(along-1.f)*lean));
   if(afloat)px=x+(t-.5f)*lean*(dust?2.f:1.f)+(dust?0.f:10.f*std::sin(6*t+scale*9));
   float py=impact-z;
   if(px<minx-pad||px>maxx+pad||py<miny-20||py>maxy+20)continue;
   float age=hit?(t-contact)/(1-contact):t;
   float mode=gust?5.f:(hit?(snow?4.f:(surface[i]==1?2.f:3.f)):(snow?1.f:0.f));
   if(afloat)mode=dust?6:(ash?7:(fire?8:9));
   float len=gust?6.f:(hit?(mode==2?13.f:6.f):(snow?(flakes?drop:2.6f):drop));
   float h=len*scale, w=(gust?9.f:(hit?(mode==2?17.f:8.f):(snow?(flakes?drop:2.6f):1.55f)))*scale;
   float tilt=(!hit&&!snow&&!gust)?lean*h/ceiling:0;
   if(kind==15 && !hit){tilt=wind*h*2.7f;h*=1.9f;}
   if(afloat){tilt=0;w=scale*(dust?9.f:(ash?2.6f:(fire?12.f:16.f)));h=dust?1.4f:w;}
   float opacity=std::clamp((density-q)*12.f,0.f,1.f)*std::min(1.f,t*9.f);
   if(afloat)opacity*=std::min(1.f,(1-t)*6.f);
   if(!hit&&!gust&&!afloat)h=std::min(h,z+0.3f);
   float *p=buf+16*count++;
   p[0]=w;p[1]=tilt;p[2]=0;p[3]=px-(w+tilt)*.5f;
   p[4]=0;p[5]=h;p[6]=0;p[7]=py-h*.5f;
   p[8]=p[9]=p[10]=p[11]=1;
   p[12]=gx+gy+tile.w+(surface[i]==2?1.9f:.22f);p[13]=mode;p[14]=age;p[15]=opacity*scale;
  }
  rs->multimesh_set_buffer(mm,stream);rs->multimesh_set_visible_instances(mm,count);
  return count;
 }
};
}
