// #2298: Classic positive fixed-power damage with explicit original opt-in ignores intermediate resistance tiers.
// Synthetic flat map and one registered projectile; no original-game data or assets.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdint>
#include <vector>
#define private public
#include "battle_core.h"
#undef private

using namespace vx;

static int registered_fixed_mode(bool opt) {
#ifdef EX_2298_BASELINE_IGNORES_OPT_IN
 return VT_STR_FIXED;
#else
 return opt ? VT_STR_FIXED_VT_ORIGINAL : VT_STR_FIXED;
#endif
}

struct Hit {
 int fired = 0, tick = 0, flags = 0, hit_before_death = 0, notifications = 0;
 float before = 0, hp = 0, damage = 0, passive_hp = 0, poison = 0, moved = 0;
 uint64_t rng_at_hit = 0, rng_after = 0;
};

static Hit probe(int seed, int tier, float power, float capacity, float defense, bool opt) {
 Battle b;
 const int n = 32*32;
 b.set_map(32,32,std::vector<int>(n),std::vector<uint8_t>(n,1),std::vector<int>(n,10),std::vector<uint32_t>(n));
 Rules::Vt vt;
 vt.enabled = true;
 vt.lethal_damage = 50000;
 vt.status_recover = 0;
 vt.status_recover_action = 10;
 vt.status_rate.fill(1);
 vt.status_min = vt.status_max = 1;
 vt.status_guard_min = vt.status_guard_max = 0;
 b.set_vt_rules(vt);
 b.auto_team[0] = b.auto_team[1] = false;
 UnitType caster;
 caster.hp = 9000; caster.vt.dext = 110; caster.vt.action_speed = 0; caster.radius=.25f;
 UnitType target = caster;
 target.hp=capacity; target.def=defense; target.speed=2; target.vt.action_speed=100; target.vt.hprec=7; target.vt.dext = 0;
 target.vt.consti={(int8_t)tier,0};
 int ta=b.add_unit_type(caster), tb=b.add_unit_type(target);
 b.begin(seed);
 const int sa=b.add_squad(0,ta,Vec2(8,8),Vec2(1,0)), sb=b.add_squad(1,tb,Vec2(9.25f,8),Vec2(-1,0));
 const int owner=b.squads[sa].leader, receiver=b.squads[sb].leader;
 b.finish_setup();
 ClassicPart part;
 part.func=CLASSIC_MISSILE; part.onehit=true; part.w=part.h=12; part.speed=12; part.range=192;
 part.has_str=true; part.vt.str_type=registered_fixed_mode(opt);
 part.vt.str_pct=power; part.vt.attr=0;
 part.add_kind={VT_ST_POISON}; part.add_attr={1}; part.add_per=60;
 const int slot=b.add_classic_part(part);
 Hit out;
 out.fired=b.fire_classic_part(slot,owner,receiver,-1);
 Vec2 anchor;
 for (int tick=1;tick<=110;++tick) {
  const float hp_before=b.units[receiver].hp;
  b.step();
  const Unit &u=b.units[receiver];
  for (const Event &e:b.events) {
   if(e.type==EV_HIT&&e.a==owner&&e.b==receiver) {
    ++out.notifications;
    if(!out.tick) {
     out.before=hp_before;out.hp=u.hp;out.damage=e.value;out.tick=tick;out.flags=e.flags;
     out.poison=u.vt_status[VT_ST_POISON];out.rng_at_hit=b.rng.state;anchor=u.pos;
    }
   }
   if(e.type==EV_DEATH&&e.a==receiver)out.hit_before_death=out.tick==tick?1:-1;
  }
  if (out.tick==tick && u.alive) b.order_move(sb,Vec2(20,8));
  if (out.tick && tick==out.tick+45) {
   out.passive_hp=u.hp-out.hp;out.moved=(u.pos-anchor).length();out.rng_after=b.rng.state;
   break;
  }
 }
 return out;
}

static int unchanged_edges() {
 Battle b;
 Rules::Vt vt; vt.enabled=true;vt.lethal_damage=50000;b.set_vt_rules(vt);
 UnitType t;t.hp=5000;t.def=100;
 t.vt.consti={5};
 const int type=b.add_unit_type(t);
 Unit a,o; a.type=o.type=type;
 VtStats s;s.str_type=VT_STR_FIXED;s.attr=0;
 int fails=0;
 for (int tier=0;tier<=10;++tier) {
  b.types[type].vt.consti[0]=(int8_t)tier;
  for (float power : {0.0f, -40.0f, 100.4f, 100.5f, 100.0f}) {
   s.str_pct=power;
   const auto rng=b.rng.state;
   float general=b.vt_damage_of(a,o,s,10,1,false);
   float legacy=tier==0?vt.lethal_damage:tier==10?0.0f:std::round(power*vt.consti_rate[tier]);
   const float authored=b.vt_damage_of(a,o,s,10,1,true);
   s.str_type=registered_fixed_mode(true);
   const float orig=b.vt_damage_of(a,o,s,10,1,true);
   const float ordinary_with_enum=b.vt_damage_of(a,o,s,10,1,false);
   s.str_type=VT_STR_FIXED;
   float want=tier==0?vt.lethal_damage:tier==10?0.0f:power<=0?legacy:std::floor(power+0.5f);
   bool ok=general==legacy && authored==legacy && ordinary_with_enum==legacy && orig==want && b.rng.state==rng;
   printf("%s direct tier=%d power=%.1f ex=%.0f classic=%.0f\n",ok?"ok":"NG",tier,power,general,orig);
   fails+=!ok;
  }
 }
 return fails;
}

static bool actual_heal_result(bool use_marker_enum) {
 Battle b;
 const int n=16*16;
 b.set_map(16,16,std::vector<int>(n),std::vector<uint8_t>(n,1),std::vector<int>(n,10),std::vector<uint32_t>(n));
 Rules::Vt vt;vt.enabled=true;b.set_vt_rules(vt);
 b.auto_team[0]=b.auto_team[1]=false;
 UnitType t;t.hp=500;t.radius=.25f;t.vt.action_speed=0;t.speed=0;
 UnitType caster=t;caster.vt.action_speed=4000;
 const int ty=b.add_unit_type(t),ct=b.add_unit_type(caster);
 ClassicPart h;h.func=CLASSIC_HEAL;h.stat=STAT_HP;h.vt.str_type=registered_fixed_mode(use_marker_enum);
 h.vt.str_pct=40;h.has_str=true;h.range=160;
 const int id=b.add_classic_part(h);
 if(!b.set_unit_type_classic_skill(ct,b.add_classic_skill(id),0,160)) return false;
 b.begin(7);
 const int u=b.squads[b.add_squad(0,ct,Vec2(6,6),Vec2(1,0))].leader;
 const int v=b.squads[b.add_squad(0,ty,Vec2(7,6),Vec2(1,0))].leader;
 b.add_squad(1,ty,Vec2(12,12),Vec2(-1,0));b.finish_setup();b.adjust_hp(v,-100);
 for(int k=0;k<60;++k) {
  b.step();
  for(auto &e:b.events)if(e.type==EV_HEAL && e.a==u && e.b==v) return e.value==40 && b.units[v].hp==440;
 }
 return false;
}
int main() {
 int fails=unchanged_edges();
 const bool heal=actual_heal_result(false) && actual_heal_result(true);
 printf("%s independent registered fixed healing (40; both enum cases)\n",heal?"ok":"NG");
 fails+=!heal;
 for (const int seed : {7,13,29}) {
  const Hit control=probe(seed,5,100,9000,100,true);
  for (int tier=0;tier<=10;++tier) {
   const float hp=tier%2?6000:7000;
   const float defense=tier%2?5:900;
   const Hit h = probe(seed,tier,100,hp,defense,true);
   const Hit authored = probe(seed,tier,100,hp,defense,false);
   Rules::Vt base; base.lethal_damage=50000;
   const float want_authored = tier == 0 ? base.lethal_damage : tier == 10 ? 0 : std::round(100*base.consti_rate[tier]);
   const float want = tier==0?50000:tier==10?0:100;
   bool ok=h.fired==1&&h.tick==control.tick&&h.flags==control.flags&&h.notifications==1&&h.damage==want && authored.damage==want_authored && authored.tick==h.tick && authored.flags==h.flags && authored.notifications==1;
   if(tier==0) ok &= h.hp==0&&h.hit_before_death==1&&h.moved==0;
   else {
    ok &= h.hp==h.before-want&&h.hit_before_death==0&&h.poison==control.poison;
    ok &= h.rng_at_hit==control.rng_at_hit&&h.rng_after==control.rng_after;
    ok &= h.moved==control.moved&&h.moved>0;
    ok &= authored.moved==h.moved && authored.poison==h.poison &&
          authored.rng_at_hit==h.rng_at_hit && authored.rng_after==h.rng_after;
    if(tier<10)ok &= h.passive_hp==control.passive_hp&&h.passive_hp>0;
    else ok &= h.passive_hp==0;
   }
   printf("%s registered tier=%d seed=%d hp=%.0f->%.0f amount=%.0f regen=%.0f moved=%.3f death_order=%d\n",
       ok?"ok":"NG",tier,seed,h.before,h.hp,h.damage,h.passive_hp,h.moved,h.hit_before_death);
   fails+=!ok;
  }
 }
 return fails?1:0;
}
