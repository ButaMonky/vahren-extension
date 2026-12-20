// #2425：接敵したての先制（原作 Unit_UpdateBattleFrame 0x57AD56〜0x57AEAD → 0x57BBA0）の C++ 単体試験。自作の数値だけを使う。
// 歩いてきた兵が隣の敵に新しく出会ったら、行動のゲージを待たずに近接の技を出す。近接型はいつも、ほかは brave の確率。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/first_strike_test.cpp classic_core.cpp battle_*.cpp -o /tmp/fst && /tmp/fst
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 32, H = 32;

struct Field { Battle b; int me = -1, foe = -1; };

// me（陣営 0）を (5.5, 5.5)、敵（陣営 1）を (6.5, 5.5)（隣のマス）に置く。行動のゲージは溜まらない（action_speed 0）。
//   ranged：me を射撃型（区分 1）にし、2つ目の技として剣を持たせる。cpu：me の陣営を CPU にする。
static void setup(Field &f, bool first_strike, bool ranged, int brave, bool cpu, int walked) {
	Battle &b = f.b;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	b.set_map(W, H, hts, walk, std::vector<int>(W * H, 10), std::vector<uint32_t>(W * H, 0));
	b.rules.damage_random = 0.0f;
	b.auto_team[0] = cpu; b.auto_team[1] = false;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f; v.first_strike = first_strike;
	b.set_vt_rules(v);
	UnitType t; t.hp = 1000; t.atk = 30; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f;
	t.vt.action_speed = 0; t.vt.brave = brave;
	UnitType foe = t; foe.def = 10;
	ClassicPart sword; sword.func = CLASSIC_SWORD; sword.has_str = true; sword.vt.str_type = VT_STR_ATTACK; sword.vt.str_pct = 100;
	sword.range = 32;
	ClassicPart arrow; arrow.func = CLASSIC_MISSILE; arrow.has_str = true; arrow.vt.str_type = VT_STR_ATTACK; arrow.vt.str_pct = 100;
	arrow.speed = 10; arrow.range = 320; arrow.w = 8; arrow.h = 8;
	if (ranged) { t.ranged = true; t.reach = 10; }
	const int tm = b.add_unit_type(t), tf = b.add_unit_type(foe);
	const int sk_sword = b.add_classic_skill(b.add_classic_part(sword));
	if (ranged) {
		const int sk_arrow = b.add_classic_skill(b.add_classic_part(arrow));
		b.set_unit_type_classic_skill(tm, sk_arrow, 0, 320);
		UnitType melee = t; melee.ranged = false; melee.reach = 0.3f;
		const int tsw = b.add_unit_type(melee);
		b.set_unit_type_classic_skill(tsw, sk_sword, 0, 32);
		b.set_unit_type_classic_alternates(tm, {tsw});
	} else {
		b.set_unit_type_classic_skill(tm, sk_sword, 0, 32);
	}
	b.begin(11);
	f.me = b.squads[b.add_squad(0, tm, Vec2(5.5f, 5.5f), Vec2(1, 0))].leader;
	f.foe = b.squads[b.add_squad(1, tf, Vec2(6.5f, 5.5f), Vec2(-1, 0))].leader;
	b.set_squad_hold(b.units[f.foe].squad, true);
	b.set_squad_hold(b.units[f.me].squad, true);
	b.finish_setup();
	b.units[f.me].classic_charge = walked;   // 歩いてきた歩数（原作 +0x1868C）
	b.units[f.me].vt_action_gauge = b.units[f.me].vt_skill_gauge = 0.0f;   // ゲージは空（ふだんの技選びは来ない）
	b.units[f.me].classic_latch = -1;   // 前の刻みは隣に敵がいなかった
}

static bool struck(const Battle &b, int me) {
	const Unit &u = b.units[me];
	if (u.strike.start_tick >= 0) return true;
	for (const Event &e : b.events) if (e.a == me && e.type == EV_HIT) return true;
	return false;
}

int main() {
	{
		Field f; setup(f, true, false, 50, true, 2);
		f.b.step();
		CHECK(struck(f.b, f.me), "近接型：歩いてきて隣に敵が現れたら、ゲージを待たずに斬りかかる");
		CHECK(f.b.units[f.me].classic_latch == f.foe, "隣の敵を覚える");
	}
	{
		Field f; setup(f, true, false, 50, true, 0);
		f.b.step();
		CHECK(!struck(f.b, f.me), "歩いていない（歩数 0）なら先制しない");
	}
	{
		Field f; setup(f, false, false, 50, true, 2);
		f.b.step();
		CHECK(!struck(f.b, f.me), "決まりを切れば先制しない");
	}
	{
		Field f; setup(f, true, false, 50, true, 2);
		f.b.units[f.me].classic_latch = f.foe;   // 前の刻みから隣にいた
		f.b.step();
		CHECK(!struck(f.b, f.me), "前から隣にいた敵には先制しない（新しく出会った時だけ）");
	}
	{
		Field f; setup(f, true, true, 1000, true, 2);
		f.b.step();
		CHECK(struck(f.b, f.me), "射撃型：剣の技があり brave の確率に当たれば先制する");
	}
	{
		Field f; setup(f, true, true, 0, true, 2);
		f.b.step();
		CHECK(!struck(f.b, f.me), "射撃型：brave 0 なら先制しない");
	}
	{
		Field f; setup(f, true, true, 1000, false, 2);
		f.b.step();
		CHECK(!struck(f.b, f.me), "射撃型：人が動かす兵は先制しない（近接型だけ）");
	}
	{
		Field f; setup(f, true, false, 50, true, 2);
		f.b.units[f.me].classic_latch = -2;   // 開き直した直後（前の刻みを見ていない）
		f.b.step();
		CHECK(!struck(f.b, f.me), "開き直した直後は先制しない（前の刻みが分からない）");
	}
	{
		Field f; setup(f, true, false, 50, true, 2);
		const std::vector<uint8_t> saved = f.b.capture_checkpoint();
		CHECK(f.b.restore_checkpoint(saved.data(), saved.size()), "途中保存から開き直せる");
		f.b.units[f.me].vt_action_gauge = f.b.units[f.me].vt_skill_gauge = 0.0f;
		f.b.step();
		CHECK(!struck(f.b, f.me), "途中保存から開き直した最初の刻みは先制しない");
	}
	{
		Field f; setup(f, true, false, 50, true, 5);
		Unit &u = f.b.units[f.me];
		u.classic_knock.left = 64.0f; u.classic_knock.speed = 1.0f; u.classic_knock.dir = Vec2(-1, 0);
		f.b.has_classic_knocks = true;
		f.b.step();
		CHECK(f.b.units[f.me].classic_charge == 4, "吹き飛ばされている間は歩数が減る（1刻みに1）");
		CHECK(!struck(f.b, f.me), "吹き飛ばされている間は先制しない");
	}
	std::printf(fails ? "失敗 %d\n" : "全部成功\n", fails);
	return fails ? 1 : 0;
}
