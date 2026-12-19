#include <algorithm>
#include <cstdio>
#include <vector>
#define private public
#include "battle_core.h"
#undef private
using namespace vx;

int main() {
 int unexpected=0, total=0;
 for (int status:{VT_ST_PARALYSIS,VT_ST_STONE}) for (int mode:{0,1,2,3,4}) for(bool buff:{false,true}) {
 Battle b; const int n=20*20;
 b.set_map(20,20,std::vector<int>(n),std::vector<uint8_t>(n,1),std::vector<int>(n,10),std::vector<uint32_t>(n));
 Rules::Vt v; v.enabled=true;v.status_recover=mode==2?30:0;v.status_recover_action=10;v.status_hp=100;v.action_border=100;v.action_reset_min=v.action_reset_max=9;v.poison_per=5;
 b.set_vt_rules(v);
 UnitType caster;caster.hp=1000;caster.vt.mp=300;caster.vt.skill_mp=17;caster.vt.action_speed=5;caster.vt.hprec=9;caster.vt.mprec=7;caster.reach=16;caster.ally_heal_amount=buff?0:70;caster.radius=.25f;
 UnitType target;target.hp=1000;target.vt.action_speed=0;target.radius=.25f;
 auto tc=b.add_unit_type(caster),tt=b.add_unit_type(target);
 EffectDef effect;effect.duration_ticks=30;effect.atk_mul=1.5f;
 int buff_id=b.add_effect_def(effect); effect.stun=true; int stun_id=b.add_effect_def(effect);
 if(buff){ TargetSpec spec;spec.shape=TS_ALL;spec.include_self=false;spec.count=1;spec.types={tt};b.set_unit_type_target(tc,spec); AllyBuffDef def;def.enabled=true;def.effect=buff_id;b.set_unit_type_ally_buff(tc,def); }
 b.begin(861);
 int sc=b.add_squad(0,tc,Vec2(4.5,4.5),Vec2(1,0));int st=b.add_squad(0,tt,Vec2(5.5,4.5),Vec2(1,0));int en=b.add_squad(1,tt,Vec2(12.5,4.5),Vec2(-1,0));b.finish_setup();
 b.auto_team[0]=b.auto_team[1]=false;
 auto &u=b.units[b.squads[sc].leader];auto &a=b.units[b.squads[st].leader];auto &enemy=b.units[b.squads[en].leader];
 a.hp=500;u.hp=1000;u.vt_mp=100;u.vt_action_gauge=100;u.vt_skill_gauge=100;
 a.vt_action_gauge=a.vt_skill_gauge=enemy.vt_action_gauge=enemy.vt_skill_gauge=0;
 if(mode<3){u.vt_status[status]=mode==0?-19:-10;u.vt_status[VT_ST_SILENCE]=-6;u.vt_status[VT_ST_POISON]=-3;}
 if(mode==3)b.apply_effect(u.id,stun_id,1);
 uint64_t r=b.rng.state;Rng once=b.rng;once.randf();Vec2 p=u.pos;
 auto fires=[&]{int count=0;for(const auto &e:b.events) if(e.type==(buff?EV_BUFF:EV_HEAL)&&e.a==u.id&&e.b==a.id) ++count;return count;};
 b.step();int first=fires(); const bool moved=(u.pos-p).length_sq()>0.000001f;
 bool initial_locked=u.vt_status[status]<0, once_rng=b.rng.state==once.state, unchanged_rng=b.rng.state==r;
 float first_hp=u.hp, first_mp=u.vt_mp, first_silence=u.vt_status[VT_ST_SILENCE], first_poison=u.vt_status[VT_ST_POISON];
 b.step();int second=fires(); float second_mp=u.vt_mp;
 int third=-1;
 if(mode==0){ u.vt_action_gauge=100; b.step();third=fires(); b.step(); }
 int fourth=mode==0?fires():-1;
 bool pass=true;
 if(mode==0||mode==1) pass=(first==0 && !moved && initial_locked==(mode==0) && once_rng && first_hp==1000 && first_mp==100 && first_silence==4 && first_poison==7 && second==(mode==1?1:0) && second_mp==(mode==1?83:100) && (mode!=0 || (third==0&&fourth==1)));
 if(mode==2) pass=first==0 && second==0 && initial_locked && unchanged_rng && first_mp==100 && first_silence==-5 && first_poison==-2;
 if(mode==3) pass=first==1 && second==0 && !initial_locked && unchanged_rng && first_mp==83;
 if(mode==4) pass=first==1 && second==0 && !initial_locked && once_rng && first_mp==90;
 printf("%s status=%d mode=%d buff=%d hits=%d,%d,%d,%d locked=%d moved=%d hp=%.0f mp=%.0f->%.0f statusS/P=%.1f,%.1f rng_once=%d unchanged=%d\n",pass?"ok":"NG",status,mode,buff,first,second,third,fourth,initial_locked,moved,first_hp,first_mp,second_mp,first_silence,first_poison,once_rng,unchanged_rng);
 total++;unexpected+=!pass;
 }
 printf("review %d/%d\n",total-unexpected,total);
 return unexpected;
}
