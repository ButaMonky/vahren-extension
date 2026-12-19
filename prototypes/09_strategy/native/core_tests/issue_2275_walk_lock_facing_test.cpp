// #2275: Classic skill movement lock must preserve unit facing until an actual step.
#include <vector>
#include <cstdio>
#define private public
#include "battle_core.h"
#undef private
using namespace vx;
int main() {
 int failures=0;
 for(bool vt:{false,true})for(float pct:{-1.f,0.f,80.f})for(int rounds:{0,2}) {
  Battle b;const int n=32*32;b.set_map(32,32,std::vector<int>(n),std::vector<uint8_t>(n,1),std::vector<int>(n,10),std::vector<uint32_t>(n));
  Rules::Vt rules;rules.enabled=vt;rules.frames_per_sec=25;b.set_vt_rules(rules);
  b.auto_team[0]=b.auto_team[1]=false;
  UnitType a;a.hp=5000;a.atk=100;a.speed=2.0f;a.radius=.25f;a.vt.action_speed=60;a.reach=7;a.ranged=true;
  UnitType z=a;z.speed=0;
  const int ta=b.add_unit_type(a),tz=b.add_unit_type(z);
  ClassicPart p;p.func=CLASSIC_MISSILE;p.range=192;p.speed=8;p.w=p.h=16;p.slow_time=rounds;p.slow_per=pct;
  p.has_str=true;p.vt.str_type=VT_STR_FIXED;p.vt.str_pct=23;
  int part=b.add_classic_part(p),entry=b.add_classic_skill(part);
  b.set_unit_type_classic_skill(ta,entry,0,192);
  b.begin(29);const int sa=b.add_squad(0,ta,Vec2(8,8),Vec2(1,0));
  const int u=b.squads[sa].leader,v=b.squads[b.add_squad(1,tz,Vec2(13,8),Vec2(-1,0))].leader;b.finish_setup();
  b.start_attack(b.units[u],&b.units[v],b.units[v].pos,0,-1);
  const bool cast=b.units[u].classic_slow_time==rounds&&!b.classic_shots().empty();
  b.order_move(sa,Vec2(8,16));
  const Vec2 origin=b.units[u].pos;
  bool paused_frames=true,old_direction=true;
  for(int k=0;k<3;++k){if(vt)b.step();else b.move_to(b.units[u],Vec2(8,16),1.0f);const Unit &body=b.units[u];paused_frames&=(body.pos-origin).length_sq()<1e-7f;old_direction&=body.facing.x>0.99f;}
  bool ok=cast;
  const bool stopped=pct<=0&&rounds>0;
  ok &= paused_frames==stopped && old_direction==(vt&&stopped);
  for(int i=0;i<rounds;++i)b.classic_gun_tick(b.units[u]);
  const Vec2 before_release=b.units[u].pos;
  if(vt)b.step();else b.move_to(b.units[u],Vec2(8,16),1.0f);
  ok &= (b.units[u].pos-before_release).length_sq()>1e-7f && b.units[u].facing.y>0.5f;
  printf("%s vt=%d pct=%.0f rounds=%d paused=%d same_facing=%d resumed=%.4f\n",ok?"ok":"NG",vt,pct,rounds,paused_frames,old_direction,(b.units[u].pos-before_release).length());
  failures+=!ok;
 }
 return failures?1:0;
}
