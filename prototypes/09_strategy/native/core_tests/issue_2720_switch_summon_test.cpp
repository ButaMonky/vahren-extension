// #2720：戦闘中の地図切替で、召喚の光が着くのを待つ注文（classic_summon_orders）は取り消す（作者決定 2026-12-24）。
//   光と一緒に注文も消え、呼び手が数えた分は戻る。切替の後に旧地図の座標へ召喚されない。
//   対照：切替が無ければ、同じ注文は光が着いた後に出る。自作の平らな地図と自作の部品だけを使う。
#include <cmath>
#include <cstdio>
#include <vector>
#define private public
#include "battle_core.h"
#undef private

using namespace vx;

static const int W = 32, H = 32;
static int fails = 0;
static void check(bool ok, const char *label) { printf("%s %s\n", ok ? "ok" : "NG", label); fails += !ok; }

static void flat(Battle &b) {
	const int n = W * H;
	b.set_map(W, H, std::vector<int>(n, 0), std::vector<uint8_t>(n, 1), std::vector<int>(n, 10), std::vector<uint32_t>(n));
	b.rules.damage_random = 0.0f;
	b.auto_team[0] = b.auto_team[1] = false;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f;
	b.set_vt_rules(v);
}

static UnitType idle_type(float hp) {
	UnitType t; t.hp = hp; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f;
	t.vt.action_speed = 0;
	return t;
}

struct Fixture { Battle b; int caller = -1, foe = -1; };

static void make(Fixture &f) {
	Battle &b = f.b;
	flat(b);
	UnitType a = idle_type(1000); a.reach = 8; a.ranged = true; a.vt.action_speed = 4000; a.classic_summon_max = 3;
	const int ta = b.add_unit_type(a);
	const int tf = b.add_unit_type(idle_type(100000));
	const int tc = b.add_unit_type(idle_type(50));
	ClassicPart p; p.func = CLASSIC_SUMMON; p.rush = 2; p.summon_type = tc; p.summon_level = 50;
	b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(p)), 0, 320);
	b.begin(2720);
	f.caller = b.squads[b.add_squad(0, ta, Vec2(5.5f, 5.5f), Vec2(1, 0))].leader;
	f.foe = b.squads[b.add_squad(1, tf, Vec2(12.5f, 5.5f), Vec2(-1, 0))].leader;
	b.finish_setup();
	b.units[f.caller].target = f.foe;
}

static int summoned(const Battle &b, int caller) {
	int made = 0;
	for (const Unit &u : b.units) made += u.summon_source == caller ? 1 : 0;
	return made;
}

int main() {
	// 対照：切替なしなら注文どおり出る。
	{
		Fixture f; make(f);
		bool ordered = false;
		for (int i = 0; i < 60 && !ordered; i++) {
			f.b.step();
			ordered = !f.b.classic_summon_orders.empty() && summoned(f.b, f.caller) == 0;
		}
		check(ordered, "対照：召喚の光を待つ注文ができる");
		for (int i = 0; i < 120 && summoned(f.b, f.caller) == 0; i++) f.b.step();
		check(summoned(f.b, f.caller) > 0, "対照：切替なしなら光が着いた後に出る");
	}
	// 切替：注文を取り消し、数えた分を戻す。旧座標に出ない。
	{
		Fixture f; make(f);
		bool ordered = false;
		for (int i = 0; i < 60 && !ordered; i++) {
			f.b.step();
			ordered = !f.b.classic_summon_orders.empty() && summoned(f.b, f.caller) == 0;
		}
		check(ordered && f.b.units[f.caller].classic_summons > 0, "切替の前：注文があり、呼んだ数に入っている");
		std::vector<Vec2> positions;
		for (const Unit &u : f.b.units) positions.push_back(u.pos);
		// 新しい地図では敵を技の届かない所に置き、呼び手が新しく呼ばないようにする。
		positions[f.foe] = Vec2(28.5f, 28.5f);
		const int n = W * H;
		f.b.switch_map(W, H, std::vector<int>(n, 0), std::vector<uint8_t>(n, 1), std::vector<int>(n, 10), std::vector<uint32_t>(n), positions);
		check(f.b.classic_summon_orders.empty(), "切替で召喚の注文を取り消す");
		check(f.b.classic.shots.empty(), "切替で召喚の光も消える");
		check(f.b.units[f.caller].classic_summons == 0, "取り消した分の呼んだ数を戻す");
		for (int i = 0; i < 200; i++) f.b.step();
		check(summoned(f.b, f.caller) == 0, "切替の後に旧地図の座標へ召喚されない");
	}
	printf("%s\n", fails ? "NG" : "ok all");
	return fails ? 1 : 0;
}
