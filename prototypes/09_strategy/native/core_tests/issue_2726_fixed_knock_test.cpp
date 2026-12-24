// #2726：城門などの動かない物（fixed）は、原作式の技の吹き飛ばし（knock）で動かない。
//   当たり（体力が減る）はそのまま。ふつうの兵は今までどおり吹き飛ぶ（対照）。
//   自作の平らな地図と自作の部品だけを使う（原作のデータ・素材は使わない）。
#include <cmath>
#include <cstdio>
#include <vector>
#define private public
#include "battle_core.h"
#undef private

using namespace vx;

struct Result { bool hit = false; float hp_before = 0, hp_after = 0, moved = 0; bool knock_left = false; };

static Result probe(bool fixed, int knock) {
	Battle b;
	const int n = 32 * 32;
	b.set_map(32, 32, std::vector<int>(n), std::vector<uint8_t>(n, 1), std::vector<int>(n, 10), std::vector<uint32_t>(n));
	Rules::Vt vt;
	vt.enabled = true;
	vt.lethal_damage = 50000;
	b.set_vt_rules(vt);
	b.auto_team[0] = b.auto_team[1] = false;
	UnitType caster;
	caster.hp = 9000; caster.vt.action_speed = 0; caster.radius = .25f; caster.speed = 0;
	UnitType target = caster;
	target.hp = 700; target.speed = 0;
	const int ta = b.add_unit_type(caster), tb = b.add_unit_type(target);
	b.begin(2726);
	const int sa = b.add_squad(0, ta, Vec2(8, 8), Vec2(1, 0));
	const int owner = b.squads[sa].leader;
	// 動かない物は城門と同じく add_fixed_structure で置く。対照のふつうの兵は部隊で置く。
	const int receiver = fixed ? b.add_fixed_structure(1, tb, Vec2(10, 8), true)
			: b.squads[b.add_squad(1, tb, Vec2(10, 8), Vec2(-1, 0))].leader;
	if (fixed) b.add_squad(1, tb, Vec2(28, 28), Vec2(-1, 0));   // 勝敗が決まらないよう、遠くに敵の部隊を置く
	b.finish_setup();
	ClassicPart part;
	part.func = CLASSIC_MISSILE; part.onehit = true; part.w = part.h = 12; part.speed = 12; part.range = 192;
	part.has_str = true; part.vt.str_type = VT_STR_FIXED; part.vt.str_pct = 17; part.vt.attr = 0;
	part.knock = knock;
	const int slot = b.add_classic_part(part);
	Result out;
	out.hp_before = b.units[receiver].hp;
	const Vec2 start = b.units[receiver].pos;
	b.fire_classic_part(slot, owner, receiver, -1);
	for (int tick = 0; tick < 120; ++tick) {
		b.step();
		for (const Event &e : b.events) if (e.type == EV_HIT && e.b == receiver) out.hit = true;
	}
	out.hp_after = b.units[receiver].hp;
	out.moved = (b.units[receiver].pos - start).length();
	out.knock_left = b.units[receiver].classic_knock.active();
	return out;
}

int main() {
	int fails = 0;
	auto check = [&](bool ok, const char *label) { printf("%s %s\n", ok ? "ok" : "NG", label); fails += !ok; };
	const Result unit = probe(false, 50);
	check(unit.hit && unit.hp_after < unit.hp_before, "対照：ふつうの兵に当たって体力が減る");
	check(unit.moved > 0.5f, "対照：ふつうの兵は吹き飛ぶ");
	const Result gate = probe(true, 50);
	check(gate.hit && gate.hp_after < gate.hp_before, "動かない物にも当たって体力が減る");
	check(gate.hp_before - gate.hp_after == unit.hp_before - unit.hp_after, "減る量は吹き飛ばしの有無で変わらない");
	check(gate.moved < 1e-4f && !gate.knock_left, "動かない物は吹き飛ばしで動かない（予約も残らない）");
	const Result pull = probe(true, -50);
	check(pull.moved < 1e-4f && !pull.knock_left, "動かない物は引き寄せ（負の knock）でも動かない");
	const Result plain = probe(true, 0);
	check(plain.hp_after == gate.hp_after, "吹き飛ばしの無い弾と同じ体力になる");
	printf("%s\n", fails ? "NG" : "ok all");
	return fails ? 1 : 0;
}
