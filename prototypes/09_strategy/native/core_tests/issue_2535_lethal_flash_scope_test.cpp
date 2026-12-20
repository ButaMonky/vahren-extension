// #2535: 同じ更新内の致死フラッシュだけを抑え、後続の通知と表示用部品を保つ。
#include <algorithm>
#include <cstdio>
#include <vector>
#define private public
#include "battle_core.h"
#undef private
using namespace vx;
int main() {
 Battle b; const int n=30*30;
 b.set_map(30,30,std::vector<int>(n),std::vector<uint8_t>(n,1),std::vector<int>(n,10),std::vector<uint32_t>(n));
 Rules::Vt v;v.enabled=true;v.damage_min=v.damage_max=1;v.status_rate.fill(1);v.status_min=v.status_max=1;v.death_threshold=25;v.frames_per_sec=60;
 b.set_vt_rules(v);
 UnitType a;a.hp=5000;a.atk=100;a.speed=0;a.vt.action_speed=0;a.vt.dext=150;a.radius=.25f;
 UnitType z;z.hp=5000;z.atk=0;z.speed=0;z.vt.action_speed=0;z.vt.dext=0;z.radius=.25f;z.vt.consti={0};
 auto aa=b.add_unit_type(a),zz=b.add_unit_type(z);
 ClassicPart base;base.w=base.h=36;base.bom=true;base.hard=2;base.time=20;base.range=250;base.homing=-180;base.flash_hit=true;base.exp_per=50;base.has_str=true;base.vt.str_type=VT_STR_ATTACK;base.vt.str_pct=90;
 ClassicPart child;child.w=child.h=20;child.time=30;child.damage=-3;
 int p_end=b.add_classic_part(base),p_second=b.add_classic_part(base);
 base.add_kind={VT_ST_DEATH};base.add_attr={0};base.add_per=100;base.vt.str_pct=3;
 int p_status=b.add_classic_part(base);base.add_kind.clear();
 int p_healthy=b.add_classic_part(base);
 int p_death_fx=b.add_classic_part(child),p_alive_fx=b.add_classic_part(child);
 b.set_classic_part_next(p_second,CLASSIC_AFTERDEATH_LIST,{p_death_fx});
 b.set_classic_part_next(p_status,CLASSIC_AFTERDEATH_LIST,{p_death_fx});
 b.set_classic_part_next(p_end,CLASSIC_AFTERHIT_LIST,{p_alive_fx});
 b.set_classic_part_next(p_healthy,CLASSIC_AFTERHIT_LIST,{p_alive_fx});
 EffectDef endure;endure.endure=true;endure.duration_ticks=60;int shield=b.add_effect_def(endure);
 b.begin(577);std::vector<int> actors,foes;
 for(int x:{4,12,20}){
   int qa=b.add_squad(0,aa,Vec2(x,4),Vec2(1,0)), qz=b.add_squad(1,zz,Vec2(x+.45f,4),Vec2(-1,0));
   actors.push_back(b.squads[qa].leader);foes.push_back(b.squads[qz].leader);
 }
 b.finish_setup();b.auto_team[0]=b.auto_team[1]=false;for(auto &u:b.units){u.vt_skill_gauge=0;u.vt_action_gauge=0;u.cooldown=999;}
 b.units[foes[0]].hp=1;b.apply_effect(foes[0],shield,1,true);
 int f1=b.fire_classic_part(p_end,actors[0],foes[0],foes[0]),f2=b.fire_classic_part(p_second,actors[0],foes[0],foes[0]);
 int f3=b.fire_classic_part(p_status,actors[1],foes[1],foes[1]),f4=b.fire_classic_part(p_healthy,actors[2],foes[2],foes[2]);
 // 三組を離し、同じ更新で踏みとどまり→直撃死、状態即死、通常命中を同時に判別する。
 // 配布物から使うのはゲーム内と同じ構造だけ。数値と画像なしの部品はこの試験で指定する。
 bool ok=f1==1 && f2==1 && f3==1 && f4==1;
 const int hit=EV_HIT, flash=EV_CLASSIC_FLASH, death=EV_DEATH, effect=EV_EFFECT;
 struct Row { int type, subject, part; };
 for(int frame=1;frame<=4;frame++) {
  b.step();
  std::vector<Row> rows;
  for(const Event &e:b.events) {
   if(e.type==flash) rows.push_back({flash,e.a,(int)e.value});
   else if(e.type==hit) rows.push_back({hit,e.b,-1});
   else if(e.type==death) rows.push_back({death,e.a,-1});
   else if(e.type==effect) rows.push_back({effect,e.b,-1});
   else rows.push_back({e.type,e.a,-1});
  }
  const std::vector<Row> first={
   {hit,foes[0],-1},{flash,foes[0],p_end},{EV_ENDURE,foes[0],-1},
   {hit,foes[0],-1},{death,foes[0],-1},
   {hit,foes[1],-1},{flash,foes[1],p_status},{effect,foes[1],-1},{death,foes[1],-1},
   {hit,foes[2],-1},{flash,foes[2],p_healthy}};
  const std::vector<Row> rest={{hit,foes[2],-1},{flash,foes[2],p_healthy}};
  const auto &want=frame==1?first:rest;
  const bool notices=rows.size()==want.size() && std::equal(rows.begin(),rows.end(),want.begin(),[](const Row &a,const Row &z){return a.type==z.type && a.subject==z.subject && a.part==z.part;});
  bool survives=!b.units[foes[0]].alive && !b.units[foes[1]].alive && b.units[foes[2]].alive &&
   b.units[foes[0]].hp==0 && b.units[foes[1]].hp==0 && b.units[foes[2]].hp==5000-3*frame;
  int after_death=0,after_hit=0;
  for(const ClassicShot &q:b.classic_shots()) {
   if(q.part==p_death_fx && q.target==-1 && (q.owner==actors[0] || q.owner==actors[1])) ++after_death;
   if(q.part==p_alive_fx && ((q.owner==actors[0] && q.target==foes[0]) || (q.owner==actors[2] && q.target==foes[2]))) ++after_hit;
  }
  const bool children=after_death==2 && after_hit==1+frame;
  const bool pass=notices && survives && children;
  printf("%s frame=%d notices=%d hp_and_survival=%d afterdeath=%d afterhit=%d\n",pass?"ok":"NG",frame,notices,survives,after_death,after_hit);
  ok=ok && pass;
 }
 return ok?0:1;
}
