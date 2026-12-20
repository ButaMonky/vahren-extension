#include <cstdio>
#define private public
#include "battle_core.h"
#undef private
using namespace vx;
static int fails=0;
#define CHECK(c,m) do { if(c)printf("ok %s\n",m); else {printf("NG %s\n",m);++fails;} }while(0)
static void map(Battle &b) {
	std::vector<int> h(32*32,0),mc(32*32,10); std::vector<uint8_t> walk(32*32,1); std::vector<uint32_t> te(32*32,0);
	b.set_map(32,32,h,walk,mc,te);
	Rules::Vt v;v.enabled=true;v.damage_min=v.damage_max=1.0f;b.set_vt_rules(v);
	b.auto_team[0]=b.auto_team[1]=false;
}
static UnitType idle_type(float hp){UnitType t;t.hp=hp;t.atk=0;t.def=0;t.speed=0;t.cooldown=100;t.reach=.3f;t.vt.action_speed=0;return t;}
static int leader(Battle &b,int team,int type,Vec2 p){return b.squads[b.add_squad(team,type,p,{1,0})].leader;}
static ClassicPart arrow(){ClassicPart t;t.func=CLASSIC_MISSILE;t.has_str=true;t.vt.str_type=VT_STR_ATTACK;t.vt.str_pct=100;t.speed=10;t.range=320;t.w=8;t.h=8;return t;}


static int hitmask(int deg, bool opt, bool d360, float height, float rotation) {
	Battle b; map(b);
	UnitType a=idle_type(20000); a.atk=100; a.reach=10; a.ranged=true; a.vt.action_speed=4000;
	int at=b.add_unit_type(a), ft=b.add_unit_type(idle_type(20000));
	ClassicPart p=arrow(); p.w=24;p.h=height;p.time=8;p.speed=0;p.bom=true;p.d360=d360;p.d360_adj=deg;p.vt_d360_hitbox=opt;p.rotate=rotation;
	int part=b.add_classic_part(p), book=b.add_classic_skill(part);
	if(!b.set_unit_type_classic_skill(at,book,0,320)) return 9;
	b.begin(7);
	int src=leader(b,0,at,{10.5f,10.5f});
	int east=leader(b,1,ft,{12.2f,10.5f});
	int north=leader(b,1,ft,{10.5f,8.8f});
	int ne=leader(b,1,ft,{11.8f,9.2f});
	int se=leader(b,1,ft,{11.8f,11.8f});
	b.finish_setup();b.units[src].target=east;
	b.step();
	float eh=b.units[east].hp, nh=b.units[north].hp;
	printf("adj=%d opt=%d d360=%d h=%.0f rotate=%.0f east=%.2f north=%.2f\n",deg,opt,d360,height,rotation,20000-eh,20000-nh);
	printf("diagonal NE=%.2f SE=%.2f\n",20000-b.units[ne].hp,20000-b.units[se].hp);
	return (eh<20000?1:0) | (nh<20000?2:0) | (b.units[ne].hp<20000?4:0) | (b.units[se].hp<20000?8:0);
}
int main(){
	CHECK(hitmask(0,true,true,196,0)==1,"opt-in adj0 east");
	CHECK(hitmask(90,true,true,196,0)==2,"opt-in adj90 north");
	CHECK(hitmask(-90,true,true,196,0)==2,"opt-in negative angle same symmetric axis");
	CHECK(hitmask(45,true,true,196,0)==4,"opt-in +45 is NE");
	CHECK(hitmask(-45,true,true,196,0)==8,"opt-in -45 is SE");
	CHECK(hitmask(90,false,true,196,0)==1,"EX default unaffected");
	CHECK(hitmask(90,true,true,56,0)==0,"short d360 unaffected");
	CHECK(hitmask(90,true,false,196,0)==2,"non-d360 is still AABB");
	CHECK(hitmask(90,true,true,196,1)==2,"rotate path uses its pre-existing angle with offset");
	return fails?1:0;
}
