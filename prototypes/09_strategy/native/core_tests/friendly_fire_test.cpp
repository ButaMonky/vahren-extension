// #1314 味方への当たり方（friendly_fire 0/1/2）の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/friendly_fire_test.cpp battle_*.cpp classic_core.cpp -o /tmp/ff && /tmp/ff
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 円範囲の技で、敵の兵・敵の城壁には必ず当たり、味方・自分への当たり方が 0/1/2 のとおりになることを確かめる。
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } } while (0)
struct Result { float ally, ally_wall, enemy, enemy_wall, caster; };
static Result run(int ff, int kind = 0) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 0);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	UnitType caster; caster.hp = 1000; caster.atk = 50; caster.reach = 12; caster.ranged = true; caster.cooldown = 0.5f;
	caster.friendly_fire = ff;
	if (kind == 0) { caster.area_burst.windup = 0.1; caster.area_burst.radius = 5; }
	if (kind == 1) { caster.instant_beam.width = 1.0f; caster.reach = 20; }
	if (kind == 2) { caster.piercing.speed = 200; caster.piercing.distance = 20; caster.piercing.max_hits = 8; }
	UnitType dummy; dummy.hp = 1000; dummy.atk = 0; dummy.speed = 0; dummy.cooldown = 100;
	UnitType wall = dummy; 
	const int tc = b.add_unit_type(caster), td = b.add_unit_type(dummy), tw = b.add_unit_type(wall);
	b.begin(1);
	const int sc = b.add_squad(0, tc, Vec2(4, 12), Vec2(1, 0));
	const int se = b.add_squad(1, td, Vec2(14, 12), Vec2(-1, 0));
	const bool line = kind != 0;   // 光線・貫通弾は、一直線上に並べる
	const int sa = b.add_squad(0, td, line ? Vec2(8, 12) : Vec2(15, 13), Vec2(1, 0));
	const int sw_ally = b.add_fixed_structure(0, tw, line ? Vec2(10, 12) : Vec2(14, 10), false);
	const int sw_enemy = b.add_fixed_structure(1, tw, line ? Vec2(12, 12) : Vec2(13, 14), false);
	b.finish_setup();
	for (int i = 0; i < 40; i++) { b.step(); if (0) { const Unit &c = b.units[b.squads[sc].leader]; std::printf("i=%d tgt=%d cd=%g ab=%d pend=%d pos=%g,%g winner=%d\n", i, c.target, c.cooldown, c.area_burst.start_tick, b.pending_area_bursts, c.pos.x, c.pos.y, b.winner);} }
	auto hp = [&](int sq) { return b.units[b.squads[sq].leader].hp; };
	Result r{1000 - hp(sa), 1000 - hp(sw_ally), 1000 - hp(se), 1000 - hp(sw_enemy), 1000 - hp(sc)};
	return r;
}
static void verify(int kind, const char *name) {
	Result r0 = run(0, kind), r1 = run(1, kind), r2 = run(2, kind);
	std::printf("%s ff0 ally=%g allywall=%g enemy=%g enemywall=%g caster=%g\n", name, r0.ally, r0.ally_wall, r0.enemy, r0.enemy_wall, r0.caster);
	std::printf("%s ff1 ally=%g allywall=%g enemy=%g enemywall=%g caster=%g\n", name, r1.ally, r1.ally_wall, r1.enemy, r1.enemy_wall, r1.caster);
	std::printf("%s ff2 ally=%g allywall=%g enemy=%g enemywall=%g caster=%g\n", name, r2.ally, r2.ally_wall, r2.enemy, r2.enemy_wall, r2.caster);
	CHECK(r0.enemy > 0 && r0.enemy_wall > 0, "敵の兵と敵の城壁には必ず当たる");
	CHECK(r0.ally == 0 && r0.ally_wall == 0, "ff0 は味方に当たらない");
	CHECK(r1.ally == 0 && r1.ally_wall > 0 && r1.enemy_wall > 0, "ff1 は味方の建物だけ");
	CHECK(r2.ally > 0 && r2.ally_wall > 0, "ff2 は味方の兵と建物");
	CHECK(r0.caster == 0 && r1.caster == 0 && r2.caster == 0, "自分には当たらない");
}
int main() {
	verify(0, "area");
	verify(1, "beam");
	verify(2, "pierce");
	std::printf(fails ? "FAIL\n" : "ok\n");
	return fails;
}
