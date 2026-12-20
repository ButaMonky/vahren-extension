#include "battle_core.h"
#include <vector>
#include <cstdio>
#include <cmath>
#include <cassert>
using namespace vx;
struct W : ClassicWorld {
 bool unit_alive(int u) const override{return u>=0;}
 Vec2 unit_center_px(int u) const override{return Vec2(100+60*u,100);}
 void units_in_rect(int,Vec2,float,float,bool,std::vector<int>&) const override{}
 bool hit(const ClassicShot&,const ClassicPart&,int) override{return false;}
 float rand01() override{return .35f;}
};
struct Row { float a,w,h,s,x,y; int gen,age,wait; bool done; };
std::vector<Row> run(bool marked, bool vt, int reverse, int wait, int st) {
 ClassicPart p;p.func=CLASSIC_MISSILE;
 p.damage=-3;p.h=p.w=32;p.range=600;p.time=99;p.speed=4;
 p.vt_chain=vt;p.vt_alpha_absolute_age=marked;p.alpha=160;
 p.wait_time=wait;p.resize_start=3;p.resize_interval=2;p.resize_reverse=reverse;
 p.resize_a.step=-10;p.resize_a.start=st;
 p.resize_w.step=1;p.resize_s.step=.25f;
 ClassicBook book;book.parts={p};book.skills.push_back({0});W w;ClassicRunner r;r.cast(book,0,0,0,{100,100},{160,100},1,w);
 std::vector<Row> result;
 for(int f=1;f<=24;f++){
  r.step_frame(book,w);assert(r.shots.size()==1);auto&s=r.shots.front();result.push_back({s.alpha,s.w,s.h,s.speed,s.pos.x,s.pos.y,int(r.shots.size()),s.frame,s.wait,s.done});
 }
 return result;
}
int main(){
 int cases=0;
 for(bool vt:{false,true}) for(int wait:{0,5}) for(int reverse:{0,6}) for(int start:{-1,0,1,4}){
  auto a=run(false,vt,reverse,wait,start);auto b=run(true,vt,reverse,wait,start);
  float expected=160;
  bool opt=vt && reverse && !wait;
  for(int i=0;i<24;++i){
   auto x=a[i],y=b[i]; int n=i+1;int threshold=start>0?start:3;
   assert(x.w==y.w&&x.h==y.h&&x.s==y.s&&x.x==y.x&&x.y==y.y&&x.gen==y.gen&&x.age==y.age&&x.wait==y.wait&&x.done==y.done);
   if(opt&&n>threshold&&n%2==0)expected+=((n/6)%2?10:-10);
   assert(y.a==(opt?expected:x.a));
  }
  printf("PASS vt=%d wait=%d reverse=%d start=%d\n",vt,wait,reverse,start);++cases;
 }
 printf("%d cases\n",cases);
}
