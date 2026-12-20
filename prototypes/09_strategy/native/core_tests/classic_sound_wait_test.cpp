#include "battle_core.h"
#include <cassert>
#include <cmath>
#include <vector>
#include <cstdio>
#include <tuple>
using namespace vx;
struct W : ClassicWorld {
 ClassicRunner *r; bool alive=true;
 std::vector<std::tuple<int,int,int>> audio;
 std::vector<int> rng, hit_seq;
 bool unit_alive(int u) const override {return u==1 || (u==0 && alive);}
 Vec2 unit_center_px(int u) const override {return Vec2{float(96+u*30),96};}
 void units_in_rect(int,Vec2,float,float,bool,std::vector<int>& out) const override {out.push_back(1);}
 bool hit(const ClassicShot& s,const ClassicPart&,int id) override {hit_seq.push_back(s.id*100+id);return false;}
 void sound(int n,int u) override {audio.emplace_back(r->frame_count,n,u);}
 float rand01() override {rng.push_back(r->frame_count);return .75f;}
 Vec2 field_px() const override {return {200,200};}
};
struct Result {
 std::vector<std::tuple<int,int,int>> snd;
 std::vector<std::tuple<int,int,int,int,int,int>> shots;
 std::vector<int> rng,hits;
};
Result go(bool flag,int wait,int wait2,int rush,int sound,bool end=false,bool dead=false,bool done=false) {
 ClassicBook b; ClassicRunner r; W w; w.r=&r; Result out;
 ClassicPart p; p.func=CLASSIC_MISSILE;p.vt_sound_at_wait_end=flag;p.wait_time=wait;p.wait_time2=wait2;p.rush=rush;p.rush_interval=5;
 p.sound=sound;p.w=p.h=64;p.speed=3;p.hard=1;p.damage=0;p.has_str=true;p.time=30;p.onehit=true;p.random_space=5;
 ClassicPart independent=p; independent.vt_sound_at_wait_end=false; independent.wait_time=0;independent.wait_time2=0;independent.rush=1;independent.sound=77;
 b.parts={p,independent};
 assert(r.cast_part(b,0,-1,0,0,{96,96},{126,96},1,w)==rush);
 assert(r.cast_part(b,1,-1,0,0,{96,96},{126,96},1,w)==1);
 for(int i=1;i<=12;i++){
  if(i==3 && end)r.clear();
  if(i==3 && dead)w.alive=false;
  if(i==3 && done)for(auto &s:r.shots)if(s.part==0)s.done=true;
  r.step_frame(b,w);
  for(auto s:r.shots)out.shots.emplace_back(i,s.id,s.part,s.wait,round(s.pos.x*1000),round(s.pos.y*1000));
 }
 out.snd=w.audio;out.rng=w.rng;out.hits=w.hit_seq;return out;
}
int main(){
 for(auto v:std::vector<std::tuple<int,int,int,int,bool,bool,bool,int>>{
  {6,0,1,10,false,false,false,6},{0,0,1,10,false,false,false,0},{6,0,1,-1,false,false,false,-1},
  {6,0,2,10,false,false,false,0},{6,2,1,10,false,false,false,0},{6,0,1,10,true,false,false,-1},
  {6,0,1,10,false,true,false,6},{6,0,1,10,false,false,true,-1}}) {
   auto [wait,w2,rush,snd,end,dead,done,want]=v;
   auto a=go(false,wait,w2,rush,snd,end,dead,done),b=go(true,wait,w2,rush,snd,end,dead,done);
   assert(a.shots==b.shots&&a.rng==b.rng&&a.hits==b.hits);
   int got=-1,n=0; for(auto [t,id,u]:b.snd){if(id==77){assert(t==0);continue;}got=t;n++;assert(u==0);}
   assert(n==(want>=0)&&got==want);
 }
 std::puts("ok 8 timing/guard cases x both flags; shot ids/coords/wait RNG calls/order, hits, independent sound invariant");
}
