// #2246: signed stat notifications from real Classic hits and no duplicate on the existing support arc.
#include <algorithm>
#include <vector>
#include <cstdio>
#define private public
#include "battle_core.h"
#undef private
using namespace vx;
static UnitType body(int stat) {
 UnitType u;u.hp=1000;u.atk=u.def=100;u.speed=2;u.reach=0;u.vt.action_speed=100;
 u.vt.magic=u.vt.magdef=u.vt.dext=100; u.vt.hprec=stat==STAT_HPREC?50:0;u.vt.mprec=stat==STAT_MPREC?50:0;u.vt.stat_max_pct.fill(200);u.vt.mp=500;
 return u;
}
static int check_signed_hits(){
 int fails=0;
 for(int stat=STAT_HP;stat<STAT_COUNT;++stat)for(int sign:{1,-1}){
 Battle b;const int n=32*32;b.set_map(32,32,std::vector<int>(n),std::vector<uint8_t>(n,1),std::vector<int>(n,10),std::vector<uint32_t>(n));
 Rules::Vt vt;vt.enabled=true;b.set_vt_rules(vt);b.auto_team[0]=b.auto_team[1]=false;
 const int type=b.add_unit_type(body(stat)); b.begin(7);
 int owner=b.squads[b.add_squad(0,type,Vec2(8,8),Vec2(1,0))].leader;
 int target=b.squads[b.add_squad(0,type,Vec2(8,10),Vec2(1,0))].leader;
 b.add_squad(1,type,Vec2(20,20),Vec2(-1,0));b.finish_setup();
 auto &u=b.units[target];u.hp=800;u.vt_mp=250;
 const float before=b.unit_stat(u,b.types[u.type],stat);
 ClassicPart heal;heal.func=CLASSIC_HEAL;heal.stat=stat;heal.movetype=CLASSIC_MOVE_DROP;
 heal.speed=5;heal.w=16;heal.h=16;heal.attack_us=1;heal.vt_chain=true;heal.has_str=true;heal.vt.str_type=VT_STR_FIXED;heal.vt.str_pct=10*sign;heal.range=320;
 const int child=b.add_classic_part(heal); ClassicPart parent;parent.func=CLASSIC_MISSILE;parent.speed=12;parent.w=parent.h=16;parent.range=192;parent.onehit=true;parent.attack_us=1;parent.vt_chain=true;parent.has_str=true;parent.vt.str_type=VT_STR_FIXED;parent.vt.str_pct=0; const int id=b.add_classic_part(parent);b.set_classic_part_next(id,CLASSIC_NEXT3,{child});b.fire_classic_part(id,owner,target,-1);
 int icons=0,hp=0; bool exact=true; float after=0.0f;
 for(int tick=1;tick<=30;++tick){
  b.step();
  for(const auto &e:b.events)if((e.type==EV_SUPPORT_ICON&&e.a==target)||(e.type==EV_HEAL&&e.b==target)){
   if(e.type==EV_SUPPORT_ICON){icons++; exact &= (e.flags == (SUPPORT_ICON_DIRECT | (sign < 0 ? SUPPORT_ICON_DOWN : 0)) && e.value == stat);}
   else {hp++; exact &= (e.flags == 0 && e.value == 10);}
  }
 }
 after=b.unit_stat(u,b.types[u.type],stat);
 if(stat==STAT_HP)after=u.hp;
 if(stat==STAT_MP)after=u.vt_mp;
 const float reference=stat==STAT_HP?800.f:stat==STAT_MP?250.f:before;
 bool ok = exact && (sign>0?after>reference:after<reference) && icons==(stat>=STAT_ATTACK?1:0) && hp==(stat==STAT_HP&&sign>0?1:0);
 printf("%s stat=%d sign=%d before=%g after=%g icons=%d hp=%d\n",ok?"ok":"NG",stat,sign,reference,after,icons,hp);
 fails+=!ok;
 }
 return fails;
}




static int check_existing_arc(){
 Battle b;const int n=32*32;b.set_map(32,32,std::vector<int>(n),std::vector<uint8_t>(n,1),std::vector<int>(n,10),std::vector<uint32_t>(n));
 Rules::Vt vt;vt.enabled=true;b.set_vt_rules(vt);b.auto_team[0]=b.auto_team[1]=false;
 UnitType healer;healer.hp=1000;healer.atk=1;healer.speed=0;healer.reach=8;healer.ranged=true;healer.vt.action_speed=4000;
 UnitType target=healer;target.atk=100;target.vt.action_speed=0;target.reach=0;target.vt.stat_max_pct[STAT_ATTACK]=120;
 const int a=b.add_unit_type(healer), z=b.add_unit_type(target);
 ClassicPart heal;heal.func=CLASSIC_HEAL;heal.stat=STAT_ATTACK;heal.movetype=CLASSIC_MOVE_STRAIGHT;heal.speed=12;
 heal.range=192;heal.w=heal.h=16;heal.has_str=true;heal.vt.str_type=VT_STR_FIXED;heal.vt.str_pct=20;
 const int id=b.add_classic_part(heal);const int skill=b.add_classic_skill(id);b.set_unit_type_classic_skill(a,skill,0,192);
 b.begin(7);b.add_squad(0,a,Vec2(8,8),Vec2(1,0));const int u=b.squads[b.add_squad(0,z,Vec2(11,8),Vec2(1,0))].leader;
 b.add_squad(1,z,Vec2(20,20),Vec2(-1,0));b.finish_setup();
 int changed=0,arrived=0,icons=0;
 for(int k=1;k<=80;++k){b.step();if(!changed&&b.unit_stat(b.units[u],b.types[z],STAT_ATTACK)==120)changed=k;
 for(auto &e:b.events)if(e.type==EV_SUPPORT_ICON&&e.a==u){icons++;if(!arrived)arrived=k;if(e.flags!=0)return 2;}}
 const bool ok = changed == 1 && arrived == 5 && icons == 1;
 printf("%s arc stat_change=%d arrive=%d icons=%d\n",ok?"ok":"NG",changed,arrived,icons);
 return !ok;
}

static int check_compound_caps() {
 int fails=0;
 for (int cap : {0,1,2,3}) for (int sign : {1,-1}) {
 const int stat = STAT_ATTACK;
 Battle b;const int n=32*32;b.set_map(32,32,std::vector<int>(n),std::vector<uint8_t>(n,1),std::vector<int>(n,10),std::vector<uint32_t>(n));
 Rules::Vt vt;vt.enabled=true;b.set_vt_rules(vt);b.auto_team[0]=b.auto_team[1]=false;
 const int type=b.add_unit_type(body(stat)); b.begin(7);
 int owner=b.squads[b.add_squad(0,type,Vec2(8,8),Vec2(1,0))].leader;
 int target=b.squads[b.add_squad(0,type,Vec2(8,10),Vec2(1,0))].leader;
 b.add_squad(1,type,Vec2(20,20),Vec2(-1,0));b.finish_setup();
 auto &u=b.units[target];u.hp=800;u.vt_mp=250;
 if(cap&1)u.stat_bonus[STAT_ATTACK]=100*sign;
 if(cap&2)u.stat_bonus[STAT_MAGIC]=100*sign;
 const float base_magic=b.unit_stat(u,b.types[u.type],STAT_MAGIC);
 const float before=b.unit_stat(u,b.types[u.type],stat);
 ClassicPart heal;heal.func=CLASSIC_HEAL;heal.stat=HEAL_STAT_LIST|(1<<STAT_ATTACK)|(1<<STAT_MAGIC);heal.movetype=CLASSIC_MOVE_DROP;
 heal.speed=5;heal.w=16;heal.h=16;heal.attack_us=1;heal.vt_chain=true;heal.has_str=true;heal.vt.str_type=VT_STR_FIXED;heal.vt.str_pct=10*sign;heal.range=320;
 const int child=b.add_classic_part(heal); ClassicPart parent;parent.func=CLASSIC_MISSILE;parent.speed=12;parent.w=parent.h=16;parent.range=192;parent.onehit=true;parent.attack_us=1;parent.vt_chain=true;parent.has_str=true;parent.vt.str_type=VT_STR_FIXED;parent.vt.str_pct=0; const int id=b.add_classic_part(parent);b.set_classic_part_next(id,CLASSIC_NEXT3,{child});b.fire_classic_part(id,owner,target,-1);
 int icons=0,hp=0;float after=0.0f;
 std::vector<int> received, event_ticks;bool signed_correct=true;
 for(int tick=1;tick<=30;++tick){
  b.step();
  for(const auto &e:b.events)if((e.type==EV_SUPPORT_ICON&&e.a==target)||(e.type==EV_HEAL&&e.b==target)){
   if(e.type==EV_SUPPORT_ICON){icons++;received.push_back(int(e.value));event_ticks.push_back(tick);signed_correct&=e.flags==(SUPPORT_ICON_DIRECT | (sign<0?SUPPORT_ICON_DOWN:0));}
   else {hp++;printf("event %d %d %d %d %d %.0f\n",e.type,e.a,e.b,e.flags,stat,e.value);}
  }
 }
 after=b.unit_stat(u,b.types[u.type],stat);
 if(stat==STAT_HP)after=u.hp;
 if(stat==STAT_MP)after=u.vt_mp;
 const float reference=stat==STAT_HP?800.f:stat==STAT_MP?250.f:before;
 std::vector<int> expected;
 if(!(cap&1))expected.push_back(STAT_ATTACK);
 if(!(cap&2))expected.push_back(STAT_MAGIC);
 const float magic=b.unit_stat(u,b.types[u.type],STAT_MAGIC);
 const bool same_tick=event_ticks.empty()||event_ticks.front()==event_ticks.back();
 const bool ok = (after-reference)==((cap&1)?0:10*sign) && (magic-base_magic)==((cap&2)?0:10*sign)
   && hp==0 && received==expected && signed_correct && same_tick;
 printf("%s capmask=%d sign=%d events=%d attack_delta=%g magic_delta=%g tick=%d\n",ok?"ok":"NG",cap,sign,icons,after-reference,magic-base_magic,event_ticks.empty()?-1:event_ticks.front());
 fails+=!ok;
 }
 return fails;
}




int main() { const int signed_hits = check_signed_hits(); const int existing_arc = check_existing_arc(); const int caps = check_compound_caps(); return signed_hits || existing_arc || caps ? 1 : 0; }
