// #2270: An action-recovery-only battle must release Classic paralysis and stone.
// Synthetic flat arena; no game assets, scripts or private scenario data.
#include <algorithm>
#include <cstdio>
#include <vector>
#define private public
#include "battle_core.h"
#undef private
using namespace vx;
enum RecoveryMode { ACTION_ONLY, TIME_AND_ACTION, NO_RECOVERY, GENERIC_STUN };

int main() {
 int fails=0;
 for(int st:{VT_ST_PARALYSIS,VT_ST_STONE})for(bool moving:{false,true})for(int mode:{ACTION_ONLY,TIME_AND_ACTION,NO_RECOVERY,GENERIC_STUN}){
 float sec=mode==TIME_AND_ACTION?30:0;
 Battle b; const int n=32*32;
 b.set_map(32,32,std::vector<int>(n),std::vector<uint8_t>(n,1),std::vector<int>(n,10),std::vector<uint32_t>(n));
 Rules::Vt v; v.enabled=true;v.status_recover=sec;v.status_recover_action=mode==NO_RECOVERY?0:10;v.damage_min=v.damage_max=1.0f;v.status_rate.fill(1);v.status_min=v.status_max=1;b.set_vt_rules(v);
 UnitType a;a.hp=50000;a.atk=0;a.speed=0;a.vt.action_speed=0;a.vt.dext=140;a.ranged=true;a.radius=.25f;
 UnitType z;z.hp=5000;z.atk=10;z.speed=moving?3:0;z.reach=5;z.ranged=true;z.radius=.25f;z.vt.action_speed=150;z.vt.dext=0;z.vt.hprec=9;z.vt.mprec=7;z.vt.mp=500;
 z.vt.consti={0};auto aa=b.add_unit_type(a), zz=b.add_unit_type(z);
 ClassicPart p;p.func=CLASSIC_MISSILE;p.range=192;p.speed=12;p.w=p.h=16;p.has_str=true;p.vt.str_type=VT_STR_ATTACK;p.vt.str_pct=0;p.onehit=true;if(mode!=GENERIC_STUN)p.add_kind={st};p.add_attr={0};p.add_per=100;z.vt.consti={0};
 int direct=b.add_classic_part(p);
 p.speed=8;p.w=p.h=12;p.add_kind.clear();p.vt.str_pct=100;
 int gun=b.add_classic_part(p); int s=b.add_classic_skill(gun); b.set_unit_type_classic_skill(zz,s,0,192);
 EffectDef fx;fx.stun=true;fx.duration_ticks=40;int stun=b.add_effect_def(fx);
 b.begin(5301);int qa=b.add_squad(0,aa,Vec2(4.5,4.5),Vec2(1,0)), qz=b.add_squad(1,zz,Vec2(7.5,4.5),Vec2(-1,0));
 b.finish_setup();b.auto_team[0]=b.auto_team[1]=false;
 const int ai=b.squads[qa].leader, zi=b.squads[qz].leader;
 b.order_attack(qz,ai);b.fire_classic_part(direct,ai,zi,-1,false,false);
 int hit=0,end=0,shot=0,out=0,hits=0,still=0,locked=0;float maxd=0;Vec2 anchor;
 for(int k=1;k<=150;++k){b.step();auto &u=b.units[zi];
 for(auto &e:b.events)if(e.type==EV_HIT&&e.a==ai&&e.b==zi){hits++;if(!hit){hit=k;anchor=u.pos;u.hp=4000;u.vt_mp=250;if(mode==GENERIC_STUN)b.apply_effect(zi,stun,1);if(moving)b.order_move(qz,Vec2(15.5,4.5));}}
 if(!hit)continue;
 if(!end&&(mode==GENERIC_STUN?!b.effect_ailment(u,Battle::AIL_STUN):u.vt_status[st]>=0))end=k;
 for(auto &q:b.classic_shots()) if(q.owner==zi&&!shot)shot=k;
 if(!end||k==end){still += (u.pos-anchor).length_sq()>0.000001f;if (!end || sec==0) locked += (u.hp!=4000 || u.vt_mp!=250);}
 else maxd=std::max(maxd,(u.pos-anchor).length());
 for(auto &e:b.events)if(e.type==EV_HIT&&e.a==zi&&e.b==ai){if(!out)out=k;}
 }
 bool ok=hit>0&&hits==1&&end>hit&&still==0&&locked==0&&(moving?maxd>1.0f:shot>end&&out>shot)&&(mode!=TIME_AND_ACTION||end-hit==40);
 if (mode == ACTION_ONLY) ok = ok && end == 36 && b.units[zi].hp > 4000 && b.units[zi].vt_mp > 250;
 if(mode==NO_RECOVERY)ok=hits==1&&end==0&&shot==0&&out==0&&still==0&&locked==0;
 printf("%s status=%d move=%d mode=%d sec=%.0f hits=%d hit=%d end=%d shot=%d out=%d still=%d locked=%d moved=%.3f\n",ok?"ok":"NG",st,moving,mode,sec,hits,hit,end,shot,out,still,locked,maxd);
 fails+=!ok;
 }
 return fails;
}
