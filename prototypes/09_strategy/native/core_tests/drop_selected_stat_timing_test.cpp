// #2239: use the real ClassicRunner and production Vec2; isolate only the world input.
#include "battle_core.h"
#include <array>
#include <cmath>
#include <iostream>
#include <string>
#include <vector>
using namespace vx;
struct CheckWorld : ClassicWorld {
 std::array<bool,3> alive{{true,true,true}};
 std::array<Vec2,3> p{{Vec2(30,50),Vec2(90,50),Vec2(101,50)}};
 std::vector<int> affected;
 bool object=false;
 bool unit_alive(int u) const override {return u>=0 && u<3 && alive[u];}
 int unit_kind(int u) const override {return u==2 && object ? CLASSIC_DEATH_OBJECT : 0;}
 Vec2 unit_center_px(int u) const override {return p[u];}
 void units_in_rect(int,Vec2 box,float w,float h,bool first,std::vector<int>&out) const override {
  for (int u=1;u<3;++u) if (alive[u] && std::abs(p[u].x-box.x)<=w/2 && std::abs(p[u].y-box.y)<=h/2) {out.push_back(u);if(first)return;}
 }
 bool hit(const ClassicShot&,const ClassicPart &part,int victim) override {
  if(part.func==CLASSIC_HEAL)affected.push_back(victim);
  return false;
 }
 float rand01() override{return 0.5f;}
};
int main(){
 bool passed=true;
 for (std::string scenario: {"still","moved","missing","dead_at_spawn","dies_in_flight","fixed_object","unmarked","plain_afterhit"}){
  CheckWorld w;ClassicRunner r;ClassicBook book;ClassicPart p;
  p.func=CLASSIC_HEAL;p.movetype=CLASSIC_MOVE_DROP;p.speed=1;p.height=1;p.w=p.h=32;p.time=0;p.range=32;p.send_target=true;p.hard=1;
  p.stat=HEAL_STAT_LIST|(1<<STAT_DEFENSE)|(1<<STAT_DEXT);p.has_str=true;p.vt.str_pct=-2;p.damage=0;
#ifndef TEST_BASELINE
  p.vt_drop_selected_stat=scenario!="unmarked";
#endif
  book.parts.push_back(p);
  if(scenario=="dead_at_spawn")w.alive[2]=false;
  if(scenario=="fixed_object")w.object=true;
  if(scenario=="plain_afterhit"){
   ClassicPart root;root.func=CLASSIC_MISSILE;root.has_str=true;root.afterhit={0};book.parts.push_back(root);
   r.hit_now(book,1,-1,0,0,2,w);
   if(r.shots.size()!=1 || !r.shots[0].plain)return 2;
  }else{
   if(r.cast_part(book,0,-1,0,0,w.p[0],w.p[2],scenario=="missing"?-1:2,w)!=1)return 2;
   if(r.shots.size()!=1 || r.shots[0].plain || r.shots[0].z!=1)return 2;
  }
  auto initial=w.affected;
  if(scenario=="moved")w.p[2]=Vec2(170,50);
  if(scenario=="dies_in_flight")w.alive[2]=false;
  for(int i=0;i<8;++i)r.step_frame(book,w);
  bool retains=scenario=="still"||scenario=="moved"||scenario=="dies_in_flight";
  bool old=scenario=="unmarked"||scenario=="plain_afterhit";
  std::vector<int> want=retains?std::vector<int>{2}:std::vector<int>{};
  bool ok=initial==want && (old?w.affected==std::vector<int>{1}:w.affected==want);
  std::cout<<(ok?"ok ":"NG ")<<scenario<<" spawn";for(auto id:initial)std::cout<<" "<<id;
  std::cout<<" final";for(auto id:w.affected)std::cout<<" "<<id;
  std::cout<<" "<<(ok?"PASS":"FALSE")<<"\n";
  passed&=ok;
 }
 return passed?0:1;
}
