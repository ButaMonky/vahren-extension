// #2834 系統C：新方式のほかの技（skill_alternates）の光線・固定の突き（lunge）も、主技と同じ規則で
//   敵を探す距離（Ex の choose_target）に入れることを確かめる C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/issue_2834_alt_search_radius_test.cpp battle_*.cpp classic_core.cpp -o /tmp/t2834c && /tmp/t2834c
// 条件（Issue の合成条件）：平地・敵を探す距離 E=1・半径は各 0.25・自分は (10,10)・動かない。
//   光線：主技は近接（届く距離 0.6）、ほかの技に光線（届く距離 5・幅 1・前へ 4）、敵は (18,10)。
//         主技の規則なら探す距離 1+5+4+0.5=10.5、ほかの技は届く距離だけ見ると 6 で、隙間 7.5 の敵を拾えない。
//   突き：主技は遠く（届く距離 1）、ほかの技に固定の突き（届く距離 0.6・突き 3）、敵は (13,10)。
//         主技の規則なら探す距離 1+3=4、ほかの技を数えないと 2 で、隙間 2.5 の敵を拾えない。
// 対照：同じ技を主技に置いたとき（陽性）、ほかの技で近い敵（今までも拾える）。
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <vector>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 32, H = 32;

static void map(Battle &b) {
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0.0f;
	b.rules.engage_radius = 1.0f;
	b.auto_team[0] = b.auto_team[1] = false;
}

// 動かず攻撃もしない的
static UnitType target_type() {
	UnitType t; t.hp = 1000000; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 1000; t.reach = 0.1f; t.radius = 0.25f;
	return t;
}

// 動かない近接の技（届く距離 0.6）
static UnitType melee_type() {
	UnitType t; t.hp = 1000; t.atk = 10; t.def = 0; t.speed = 0; t.cooldown = 0.2f; t.reach = 0.6f; t.radius = 0.25f;
	return t;
}

// すぐ当たる遠くの技
static UnitType ranged_type(float reach) {
	UnitType t = melee_type(); t.ranged = true; t.reach = reach;
	return t;
}

// 光線（届く距離 5・幅 1・前へ 4）
static UnitType beam_type() {
	UnitType t = ranged_type(5); t.instant_beam.width = 1; t.instant_beam.forward = 4;
	return t;
}

// 固定の突き（届く距離 0.6・突き 3）
static UnitType lance_type() {
	UnitType t = melee_type();
	FixedStrike &f = t.fixed_strike;
	f.duration = 0.5f; f.hit_start = 0.1f; f.hit_end = 0.3f; f.radius = 0.5f;
	f.lunge_start = 0; f.lunge_end = 0.2; f.lunge_hit_start = 0.1; f.lunge_hit_end = 0.3; f.lunge_distance = 3;
	return t;
}

struct Run { bool targeted = false; bool cast = false; };

// main_type の人を (10,10)、的を enemy に置き、alt を一覧に入れて 60 刻み進める。
// 敵を狙ったか、prof（−1=自分の技）の技を始めた・当てたかを返す。
static Run run(const UnitType &main_def, const UnitType *alt_def, Vec2 enemy) {
	Battle b; map(b);
	const int base = b.add_unit_type(main_def);
	int alt = -1;
	if (alt_def) {
		alt = b.add_unit_type(*alt_def);
		if (!b.set_unit_type_skill_alternates(base, {alt})) { std::printf("NG 一覧を付けられない\n"); fails++; }
	}
	const int tt = b.add_unit_type(target_type());
	b.begin(1);
	const int a = b.squads[b.add_squad(0, base, Vec2(10, 10), Vec2(1, 0))].leader;
	const int e = b.squads[b.add_squad(1, tt, enemy, Vec2(-1, 0))].leader;
	b.finish_setup();
	Run r;
	for (int i = 0; i < 60; i++) {
		b.step(nullptr, 0, {}, {});
		const Unit &u = b.units[a];
		if (u.target == e) r.targeted = true;
		if (u.strike.start_tick >= 0 && u.strike.cast_profile == alt) r.cast = true;
		for (const Event &ev : b.events) if (ev.type == EV_HIT && ev.a == a && ev.cast_profile == alt) r.cast = true;
	}
	return r;
}

int main() {
	const UnitType melee = melee_type(), shooter = ranged_type(1), beam = beam_type(), lance = lance_type();
	// 陽性対照：同じ技を主技に置くと拾える
	{
		const Run r = run(beam, nullptr, Vec2(18, 10));
		CHECK(r.targeted && r.cast, "陽性対照：主技の光線は (18,10) の敵を狙って撃つ");
	}
	{
		const Run r = run(lance, nullptr, Vec2(13, 10));
		CHECK(r.targeted && r.cast, "陽性対照：主技の突きは (13,10) の敵を狙って突く");
	}
	// 本題：ほかの技でも同じ敵を拾う
	{
		const Run r = run(melee, &beam, Vec2(18, 10));
		CHECK(r.targeted, "ほかの技の光線：前へ・幅の分も探す距離に入り (18,10) の敵を狙う");
		CHECK(r.cast, "ほかの技の光線：狙った敵へ光線を撃つ");
	}
	{
		const Run r = run(shooter, &lance, Vec2(13, 10));
		CHECK(r.targeted, "ほかの技の突き：突きの距離も探す距離に入り (13,10) の敵を狙う");
		CHECK(r.cast, "ほかの技の突き：狙った敵へ突く");
	}
	// 近い対照：今までも拾えた距離はそのまま
	{
		const Run r = run(melee, &beam, Vec2(15, 10));
		CHECK(r.targeted && r.cast, "近い対照：ほかの技の光線は (15,10) の敵を撃つ");
	}
	{
		const Run r = run(shooter, &lance, Vec2(11.9f, 10));
		CHECK(r.targeted && r.cast, "近い対照：ほかの技の突きは (11.9,10) の敵を突く（主技の射撃は届かない）");
	}
	// 遠すぎる対照：主技の規則でも届かない敵は狙わない
	{
		const Run r = run(melee, &beam, Vec2(25, 10));
		CHECK(!r.targeted, "遠すぎる対照：ほかの技の光線でも (25,10) の敵は狙わない");
	}
	std::printf(fails ? "失敗 %d\n" : "全部 ok\n", fails);
	return fails ? 1 : 0;
}
