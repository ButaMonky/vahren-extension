// 回復役（治療・回復・能力強化の兵）の CPU の相手の選び方（rules.vt.classic_support_ai、#2425 ⑥）の試験。
//   原作 0x57F570・0x599330〜0x599580・0x44A800（研究 REF_BATTLE_AI_MORALE §O・§P・§Q）。
//   1人を選ぶ回復：体力は割合の低い順・戻せる残り（heal_max）が尽きた人は外す、状態は値 ≤ 0（0 も入る）の近い順、
//   候補が5人以上なら先頭4人を混ぜる、届く最初の1人、魔力は割合の低い順、能力強化は今の値の大きい順、
//   全体の回復は距離の両端を含む、決まりを切る・人の操作なら今までどおり、軍の治療役の需要の数と割り当ての順、を確かめる。
// 組み立て：cd native/core && g++ -std=c++17 -O2 -fno-fast-math -ffp-contract=off -I. ../core_tests/support_ai_test.cpp battle_*.cpp classic_core.cpp -o /tmp/sa && /tmp/sa
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <cmath>
#include <set>
#include <functional>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static void map(Battle &b, bool rule = true) {
	const int W = 40, H = 40;
	b.set_map(W, H, std::vector<int>(W * H, 0), std::vector<uint8_t>(W * H, 1), std::vector<int>(W * H, 10),
			std::vector<uint32_t>(W * H, 0));
	b.rules.damage_random = 0.0f;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f;
	v.classic_support_ai = rule;
	b.set_vt_rules(v);
}

static UnitType idle_type(float hp) {
	UnitType t; t.hp = hp; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f;
	t.vt.action_speed = 0;
	return t;
}

// 1人の部隊を置く（動き方 classic、その場を守る）。
static int put(Battle &b, int team, int type, Vec2 p) {
	const int s = b.add_squad(team, type, p, Vec2(1, 0));
	b.set_squad_move_style(s, MOVE_STYLE_CLASSIC, false);
	b.set_squad_hold(s, true);
	return b.squads[s].leader;
}

// 回復の部品（attr = stat）。range・random_space_min は px。
static ClassicPart heal_part(int stat, float range, float space_min = 0.0f, bool all = false) {
	ClassicPart p; p.func = CLASSIC_HEAL; p.has_str = true; p.vt.str_type = VT_STR_FIXED; p.vt.str_pct = 10;
	p.stat = stat; p.range = range; p.random_space_min = space_min; p.allfunc = all;
	return p;
}

// 回復役 1 人 + 味方 n 人（術者の右へ dx マスずつ）。返り値は味方の番号。
struct Field { int healer = -1; std::vector<int> allies; int part = -1; int healer_type = -1; };
static Field field(Battle &b, const ClassicPart &part, int n, bool human = false, const std::function<void()> &more = nullptr) {
	UnitType h = idle_type(1000); h.vt.magic = 40; h.reach = 20;
	const int th = b.add_unit_type(h);
	UnitType a = idle_type(1000); a.vt.mp = 100;
	const int ta = b.add_unit_type(a);
	Field f;
	f.part = b.add_classic_part(part);
	b.set_unit_type_classic_skill(th, b.add_classic_skill(f.part), 0, 0);
	f.healer_type = th;
	b.begin(7);
	if (human) b.auto_team[0] = false;
	f.healer = put(b, 0, th, Vec2(3.5f, 5.5f));
	for (int i = 0; i < n; i++) f.allies.push_back(put(b, 0, ta, Vec2(3.5f + (i + 1), 5.5f)));
	if (more) more();
	put(b, 1, ta, Vec2(35.5f, 35.5f));
	b.finish_setup();
	return f;
}

// 術者に1回回復させて、体力（または魔力）が増えた味方の番号を返す（いなければ −1）。
static int heal_once(Battle &b, const Field &f, bool mp = false) {
	std::vector<float> before;
	for (const Unit &u : b.units) before.push_back(mp ? u.vt_mp : u.hp);
	std::vector<Unit *> wounded;
	for (Unit &u : b.units) if (u.alive && u.team == 0 && u.hp < u.max_hp) wounded.push_back(&u);
	Unit &c = b.units[f.healer];
	b.resolve_classic_heal(c, b.types[c.type], b.classic_book.parts[f.part], wounded, SkillCastGate{});
	for (size_t i = 0; i < b.units.size(); i++) {
		if ((mp ? b.units[i].vt_mp : b.units[i].hp) > before[i]) return (int)i;
	}
	return -1;
}

int main() {
	{   // 体力：割合の低い順（決まりを切ると失った量の多い順）
		for (int rule = 1; rule >= 0; rule--) {
			Battle b; map(b, rule == 1);
			UnitType small = idle_type(200);
			const int ts = b.add_unit_type(small);
			int weak = -1;   // 2 人目は最大 200 の兵（割合 0.3・失った量 140）
			Field f = field(b, heal_part(STAT_HP, 0), 1, false, [&] { weak = put(b, 0, ts, Vec2(5.5f, 5.5f)); });
			b.units[f.allies[0]].hp = 500;   // 割合 0.5・失った量 500
			b.units[weak].hp = 60;
			const int got = heal_once(b, f);
			if (rule) CHECK(got == weak, "on：体力の割合のいちばん低い味方（0.3）を選ぶ");
			else CHECK(got == f.allies[0], "off：今までどおり、失った量のいちばん多い味方（500）を選ぶ");
		}
	}
	{   // 体力：同じ割合なら近い順。満タンの人と、戻せる残り（heal_max）が尽きた人は選ばない
		Battle b; map(b);
		Field f = field(b, heal_part(STAT_HP, 0), 3);
		b.units[f.allies[0]].hp = 1000;   // 満タン
		b.units[f.allies[1]].hp = 400;
		b.units[f.allies[2]].hp = 400;
		CHECK(b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]) == &b.units[f.allies[1]],
				"同じ割合なら近い方");
		b.units[f.allies[1]].classic_suck_used = 1000.0f;   // heal_max 0 → 最大体力ぶん戻し終えた
		CHECK(b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]) == &b.units[f.allies[2]],
				"戻せる残りが尽きた人は外す（原作 +0xD8 ≤ 0）");
		b.units[f.allies[2]].classic_suck_used = 1000.0f;
		CHECK(b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]) == nullptr, "候補が無ければ選ばない");
		CHECK(!b.classic_choice_usable(b.units[f.healer], b.units[f.healer], -1, 0, false),
				"残りが尽きた人しかいなければ、回復の技は使えない扱い");
	}
	{   // heal_max（%）：最大体力 1000 × 10% = 100 まで
		Battle b; map(b);
		UnitType capped = idle_type(1000); capped.vt.heal_max = 10;
		const int tc = b.add_unit_type(capped);
		int u = -1;
		Field f = field(b, heal_part(STAT_HP, 0), 0, false, [&] { u = put(b, 0, tc, Vec2(4.5f, 5.5f)); });
		b.units[u].hp = 100;
		b.units[u].classic_suck_used = 99.0f;
		CHECK(b.classic_heal_room(b.units[u]) == 1.0f, "戻せる残り＝100 − 99");
		CHECK(b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]) == &b.units[u], "残りが正なら選ぶ");
		b.units[u].classic_suck_used = 100.0f;
		CHECK(b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]) == nullptr, "残り 0 なら選ばない");
	}
	{   // 候補が5人以上なら先頭4人を混ぜる。5人目より後は選ばない。4人以下なら乱数を使わない
		std::set<int> seen;
		bool outside = false;
		for (uint64_t seed = 1; seed <= 60; seed++) {
			Battle b; map(b);
			Field f = field(b, heal_part(STAT_HP, 0), 6);
			for (int i = 0; i < 6; i++) b.units[f.allies[i]].hp = 100.0f + 100.0f * i;   // 割合の低い順＝番号の順
			b.rng.seed(seed);
			const Unit *p = b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]);
			const int got = p ? p->id : -1;
			seen.insert(got);
			if (got != f.allies[0] && got != f.allies[1] && got != f.allies[2] && got != f.allies[3]) outside = true;
		}
		CHECK(!outside, "6人の候補：選ぶのは先頭4人のどれか");
		CHECK(seen.size() >= 3, "6人の候補：先頭4人が混ざる（いつも同じ人ではない）");
		Battle b; map(b);
		Field f = field(b, heal_part(STAT_HP, 0), 4);
		for (int i = 0; i < 4; i++) b.units[f.allies[i]].hp = 100.0f + 100.0f * i;
		const Rng before = b.rng;
		const Unit *p = b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]);
		CHECK(p == &b.units[f.allies[0]] && b.rng.state == before.state, "4人以下：混ぜず、乱数も使わず、いちばん割合の低い人");
	}
	{   // 届く最初の1人：先頭4人が届かなければ後ろを調べる。距離の両端（random_space_min・range）を含む
		Battle b; map(b);
		Field f = field(b, heal_part(STAT_HP, 160.0f, 64.0f), 6);   // 1マス＝32px。2〜5マス目が届く
		for (int i = 0; i < 6; i++) b.units[f.allies[i]].hp = 900.0f - 100.0f * i;   // 遠いほど割合が低い
		b.units[f.allies[0]].hp = 1000;   // 1マス目は満タン（64px より近いので、どのみち届かない）
		// 割合の低い順：6・5・4・3・2マス目（候補5人 → 先頭4人を混ぜる）。6マス目（192px）だけ range の外。
		std::set<int> seen;
		for (uint64_t seed = 1; seed <= 40; seed++) {
			b.rng.seed(seed);
			const Unit *p = b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]);
			seen.insert(p ? p->id : -1);
		}
		CHECK(!seen.count(f.allies[5]) && !seen.count(-1), "range（160px）の外の人は選ばず、届く人を選ぶ");
		b.units[f.allies[2]].hp = 1000; b.units[f.allies[3]].hp = 1000; b.units[f.allies[4]].hp = 1000;
		b.units[f.allies[5]].hp = 1000;
		b.units[f.allies[1]].hp = 990;   // 2マス目（ちょうど 64px）
		CHECK(b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]) == &b.units[f.allies[1]],
				"ちょうど random_space_min の距離は届く（両端を含む）");
	}
	{   // 状態の治療：値 ≤ 0（0 ちょうども）、体力満タンでも選ぶ、近い順
		Battle b; map(b);
		Field f = field(b, heal_part(HEAL_STAT_STATUS + VT_ST_POISON, 0), 3);
		b.units[f.allies[0]].vt_status[VT_ST_POISON] = 5.0f;
		b.units[f.allies[1]].vt_status[VT_ST_POISON] = 0.0f;
		b.units[f.allies[2]].vt_status[VT_ST_POISON] = -30.0f;
		CHECK(b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]) == &b.units[f.allies[1]],
				"毒の値 0 ちょうども候補。値の小ささでなく近い順");
		ClassicPart all = heal_part(HEAL_STAT_ALL, 0);
		CHECK(b.classic_support_pick(b.units[f.healer], all) == &b.units[f.allies[1]], "all：7つのどれかが ≤ 0 の近い人");
	}
	{   // 魔力：割合の低い順（決まりを切ると今までどおり体力の傷で選ぶ）
		Battle b; map(b);
		Field f = field(b, heal_part(STAT_MP, 0), 3);
		b.units[f.allies[0]].vt_mp = 100; b.units[f.allies[1]].vt_mp = 50; b.units[f.allies[2]].vt_mp = 10;
		b.units[f.allies[0]].hp = 500;
		CHECK(heal_once(b, f, true) == f.allies[2], "on：魔力の割合のいちばん低い味方");
		Battle c; map(c, false);
		Field g = field(c, heal_part(STAT_MP, 0), 3);
		c.units[g.allies[0]].vt_mp = 100; c.units[g.allies[1]].vt_mp = 50; c.units[g.allies[2]].vt_mp = 10;
		c.units[g.allies[0]].hp = 500;
		CHECK(heal_once(c, g, true) == -1 && c.units[g.allies[0]].vt_mp == 100, "off：今までどおり（体力の傷ついた人を選び、魔力は満タンで増えない）");
	}
	{   // 全体の体力：heal_max が尽きた人には当たらない（満タンの人も外す）
		Battle b; map(b);
		Field f = field(b, heal_part(STAT_HP, 0, 0.0f, true), 3);
		for (int id : f.allies) b.units[id].hp = 500;
		b.units[f.allies[1]].classic_suck_used = 1000.0f;
		b.units[f.allies[2]].hp = b.units[f.allies[2]].max_hp;
		heal_once(b, f);
		CHECK(b.units[f.allies[0]].hp > 500 && b.units[f.allies[1]].hp == 500 && b.units[f.allies[2]].hp == b.units[f.allies[2]].max_hp,
				"全体の体力：heal_max が尽きた人・満タンの人には当たらない");
	}
	{   // heal_max が負：戻せる残りが 0 以下なので選ばない
		Battle b; map(b);
		Field f = field(b, heal_part(STAT_HP, 0), 1);
		b.types[b.units[f.allies[0]].type].vt.heal_max = -10.0f;
		b.units[f.allies[0]].hp = 500;
		CHECK(b.classic_heal_room(b.units[f.allies[0]]) <= 0.0f && b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]) == nullptr,
				"heal_max が負：戻せる残りは 0 以下、選ばない");
	}
	{   // 状態の治療：候補5人以上なら先頭4人を混ぜる（5人目より後は選ばない）
		std::set<int> seen;
		bool outside = false;
		for (uint64_t seed = 1; seed <= 60; seed++) {
			Battle b; map(b);
			Field f = field(b, heal_part(HEAL_STAT_STATUS + VT_ST_POISON, 0), 6);
			for (int id : f.allies) b.units[id].vt_status[VT_ST_POISON] = 0.0f;
			b.rng.seed(seed);
			const Unit *p = b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]);
			const int got = p ? p->id : -1;
			seen.insert(got);
			if (got != f.allies[0] && got != f.allies[1] && got != f.allies[2] && got != f.allies[3]) outside = true;
		}
		CHECK(!outside && seen.size() >= 3, "状態の治療：候補6人でも先頭4人だけが混ざる");
	}
	{   // 単体 all（HEAL_STAT_ALL）：7つのどれかが ≤ 0 の近い人に当たる（heal_once 経由）
		Battle b; map(b);
		Field f = field(b, heal_part(HEAL_STAT_ALL, 0), 2);
		for (int i = 0; i < 7; i++) b.units[f.allies[0]].vt_status[i] = 5.0f;
		b.units[f.allies[1]].vt_status[VT_ST_FEAR] = -1.0f;
		CHECK(b.classic_support_pick(b.units[f.healer], b.classic_book.parts[f.part]) == &b.units[f.allies[1]], "単体 all：どれかが ≤ 0 の人");
		std::vector<Unit *> none;
		Unit &c = b.units[f.healer];
		b.resolve_classic_heal(c, c.type >= 0 ? b.types[c.type] : b.types[0], b.classic_book.parts[f.part], none, SkillCastGate{});
		CHECK(b.units[f.allies[0]].vt_status[VT_ST_FEAR] == 5.0f, "単体 all：選ばれなかった人の状態は変わらない");
	}
	{   // 全体の魔力回復：足りない全員（満タンの人は外す）
		Battle b; map(b);
		Field f = field(b, heal_part(STAT_MP, 0, 0.0f, true), 3);
		b.units[f.allies[0]].vt_mp = 100; b.units[f.allies[1]].vt_mp = 50; b.units[f.allies[2]].vt_mp = 10;
		heal_once(b, f, true);
		CHECK(b.units[f.allies[0]].vt_mp == 100 && b.units[f.allies[1]].vt_mp > 50 && b.units[f.allies[2]].vt_mp > 10,
				"全体の魔力回復：足りない人全員に当たり、満タンの人は外す");
	}
	{   // 能力強化：今の値の大きい順（不足の大きい順ではない）
		Battle b; map(b);
		Field f = field(b, heal_part(STAT_ATTACK, 0), 3);
		for (int id : f.allies) {
			b.types[b.units[id].type].vt.stat_max_pct[STAT_ATTACK] = 200;   // 攻撃 10 の 200% まで上げられる
			b.types[b.units[id].type].atk = 10;
		}
		const UnitType &at = b.types[b.units[f.allies[0]].type];
		const float base = b.unit_stat(b.units[f.allies[0]], at, STAT_ATTACK);
		b.units[f.allies[0]].stat_bonus[STAT_ATTACK] = 1;
		b.units[f.allies[1]].stat_bonus[STAT_ATTACK] = 5;
		b.units[f.allies[2]].stat_bonus[STAT_ATTACK] = 3;
		std::vector<Unit *> none;
		Unit &c = b.units[f.healer];
		b.resolve_classic_heal(c, b.types[c.type], b.classic_book.parts[f.part], none, SkillCastGate{});
		CHECK(base > 0.0f && b.units[f.allies[1]].stat_bonus[STAT_ATTACK] > 5 && b.units[f.allies[0]].stat_bonus[STAT_ATTACK] == 1 &&
				b.units[f.allies[2]].stat_bonus[STAT_ATTACK] == 3, "攻撃の強化は今の値のいちばん大きい味方へ");
	}
	{   // 全体の回復：距離の両端を含む（off は今までどおり random_space_min ちょうどは外す）
		for (int rule = 1; rule >= 0; rule--) {
			Battle b; map(b, rule == 1);
			Field f = field(b, heal_part(STAT_HP, 0, 64.0f, true), 3);
			for (int id : f.allies) b.units[id].hp = 500;
			heal_once(b, f);
			const bool edge = b.units[f.allies[1]].hp > 500;   // 2マス目＝ちょうど 64px
			if (rule) CHECK(edge && b.units[f.allies[0]].hp == 500 && b.units[f.allies[2]].hp > 500, "on：全体の回復はちょうど random_space_min も入る");
			else CHECK(!edge && b.units[f.allies[2]].hp > 500, "off：今までどおり、ちょうど random_space_min は外す");
		}
	}
	{   // 人が操作する部隊（auto_team でない陣営）には効かない：今までどおり失った量の多い順
		Battle b; map(b);
		UnitType small = idle_type(200);
		const int ts = b.add_unit_type(small);
		int weak = -1;
		Field f = field(b, heal_part(STAT_HP, 0), 1, true, [&] { weak = put(b, 0, ts, Vec2(5.5f, 5.5f)); });
		b.units[f.allies[0]].hp = 500;
		b.units[weak].hp = 60;
		CHECK(!b.classic_support_applies(b.units[f.healer]), "人の陣営の兵には使わない");
		CHECK(heal_once(b, f) == f.allies[0], "人の陣営：失った量のいちばん多い味方（今までどおり）");
		Battle c; map(c);
		Field g = field(c, heal_part(STAT_HP, 0), 1);
		c.squads[c.units[g.healer].squad].manual = true;
		CHECK(!c.classic_support_applies(c.units[g.healer]), "人が命令中（manual）の部隊にも使わない");
		Battle d; map(d);
		Field h = field(d, heal_part(STAT_HP, 0), 1);
		d.set_squad_move_style(d.units[h.healer].squad, MOVE_STYLE_EX, false);
		CHECK(!d.classic_support_applies(d.units[h.healer]), "動き方 ex の部隊には使わない");
	}
	{   // 軍の治療役の割り当て（0x44A800）：需要の数と順番
		Battle b; map(b);
		UnitType base = idle_type(1000);
		auto healer_of = [&](int stat) {
			UnitType t = base;
			const int ty = b.add_unit_type(t);
			b.set_unit_type_classic_skill(ty, b.add_classic_skill(b.add_classic_part(heal_part(stat, 0))), 0, 0);
			return ty;
		};
		const int t_hp = healer_of(STAT_HP), t_all = healer_of(HEAL_STAT_ALL);
		const int t_poi = healer_of(HEAL_STAT_STATUS + VT_ST_POISON), t_stone = healer_of(HEAL_STAT_STATUS + VT_ST_STONE);
		const int ta = b.add_unit_type(base);
		b.begin(9);
		const int h_hp1 = put(b, 0, t_hp, Vec2(2.5f, 2.5f)), h_hp2 = put(b, 0, t_hp, Vec2(3.5f, 2.5f));
		const int h_hp3 = put(b, 0, t_hp, Vec2(4.5f, 2.5f));
		const int h_poi = put(b, 0, t_poi, Vec2(5.5f, 2.5f)), h_all = put(b, 0, t_all, Vec2(6.5f, 2.5f));
		const int h_stone = put(b, 0, t_stone, Vec2(7.5f, 2.5f));
		const int a1 = put(b, 0, ta, Vec2(2.5f, 6.5f)), a2 = put(b, 0, ta, Vec2(3.5f, 6.5f)), a3 = put(b, 0, ta, Vec2(4.5f, 6.5f));
		put(b, 1, ta, Vec2(35.5f, 35.5f));
		b.finish_setup();
		b.units[a1].hp = 499;                                   // 0.499 < 0.5 → 体力の需要 2
		b.units[a2].hp = 500;                                   // ちょうど 0.5 は数えない
		b.units[a1].vt_status[VT_ST_POISON] = -1.0f;            // 毒 1
		b.units[a2].vt_status[VT_ST_POISON] = -5.0f;            // 毒 2
		b.units[a3].vt_status[VT_ST_POISON] = 0.0f;             // 0 ちょうどは数えない
		b.units[a3].vt_status[VT_ST_STONE] = -1.0f;             // 石化 1
		const Battle::CurePlan plan = b.army_cure_plan(0);
		CHECK(plan.need[0] == 1 && plan.need[5] == 2 && plan.need[7] == 2 && plan.need[1] == 0,
				"需要：石化 1・毒 2（0 は数えない）・体力 = 半分未満の人数 × 2（0.5 ちょうどは数えない）");
		// 順番：石化 → … → 毒 → … → 体力。石化は all の兵を先に、毒は all が使用済みなので毒の兵、体力は体力の兵 2 人。
		const std::vector<std::pair<int, int>> want = {
			{h_all, HEAL_STAT_ALL}, {h_poi, HEAL_STAT_STATUS + VT_ST_POISON}, {h_hp1, STAT_HP}, {h_hp2, STAT_HP}};
		CHECK(plan.picks == want, "割り当て：石化に all の兵、毒に毒の兵（同じ兵は2度使わない）、体力に体力の兵を需要の数まで");
		(void)h_hp3; (void)h_stone;
		b.auto_team[0] = false;
		CHECK(b.army_cure_plan(0).picks.empty(), "人の陣営の兵は割り当てない");
	}
	std::printf("%s（失敗 %d）\n", fails ? "NG" : "ok 全部", fails);
	return fails ? 1 : 0;
}
