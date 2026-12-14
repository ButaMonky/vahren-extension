// #1383 成長⑤a：共通の対象選び（select_targets）と補助の技（resolve_ally_buffs）、途中保存 版29 の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/target_select_test.cpp battle_*.cpp classic_core.cpp -o /tmp/ts && /tmp/ts
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 40, H = 40;

static void map(Battle &b) {
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0.0f;
	b.auto_team[0] = b.auto_team[1] = false;
}

// 動かず攻撃もほぼしない的
static UnitType idle_type() {
	UnitType t; t.hp = 100; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f;
	return t;
}

// 補助の技の型（動かない）
static UnitType buff_type(float cooldown, float reach = 6) {
	UnitType t = idle_type(); t.cooldown = cooldown; t.reach = reach; t.ranged = true;
	return t;
}

static int leader(Battle &b, int team, int type, Vec2 p) {
	const int s = b.add_squad(team, type, p, Vec2(1, 0));
	return b.squads[s].leader;
}

static std::vector<int> pick(Battle &b, int caster, const TargetSpec &spec, int profile = -1, const TargetPickHandler *lua = nullptr) {
	std::vector<int> out;
	Vec2 c;
	if (b.target_base_point(b.units[caster], spec, c)) b.select_targets(b.units[caster], profile, spec, c, b.units[caster].facing, out, lua);
	return out;
}

static std::vector<std::pair<int, int>> buffs(const Battle &b) {
	std::vector<std::pair<int, int>> out;
	for (const Event &e : b.events) if (e.type == EV_BUFF) out.push_back({e.a, e.b});
	return out;
}

static bool same(const std::vector<int> &a, std::initializer_list<int> b) { return a == std::vector<int>(b); }

int main() {
	// ---- 1. 円・全員 ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type());
		b.begin(1);
		const int c = leader(b, 0, ti, Vec2(10, 10));
		const int a = leader(b, 0, ti, Vec2(13, 10));
		const int edge = leader(b, 0, ti, Vec2(14.5f, 10));     // 半径4 + 体0.5 ちょうど
		const int out = leader(b, 0, ti, Vec2(14.6f, 10));
		const int enemy = leader(b, 1, ti, Vec2(11, 10));
		b.add_fixed_structure(0, ti, Vec2(12, 10), false);
		const int wall = (int)b.units.size() - 1;
		const int dead = leader(b, 0, ti, Vec2(11, 11));
		b.units[dead].alive = false;
		const int s = b.squads[b.units[c].squad].id;
		b.add_troops(s, {ti});
		const int troop = (int)b.units.size() - 1;
		b.units[troop].pos = Vec2(10, 12);
		TargetSpec spec; spec.radius = 4;
		CHECK(same(pick(b, c, spec), {c, a, edge, troop}), "円：縁ちょうどを含み、敵・建物・倒れた人は入らない、番号順");
		(void)out; (void)enemy;
		spec.include_self = false;
		CHECK(same(pick(b, c, spec), {a, edge, troop}), "円：include_self 偽で自分を除く");
		spec.roles = ROLE_BUILDING;
		CHECK(same(pick(b, c, spec), {wall}), "円：roles に建物だけ");
		spec.roles = ROLE_TROOP;
		CHECK(same(pick(b, c, spec), {troop}), "円：roles に兵だけ");
		TargetSpec dflt; dflt.include_self = false;
		b.types[ti].reach = 3.1f;   // radius 省略 = 技の reach
		CHECK(same(pick(b, c, dflt), {a, troop}), "円：radius 省略で技の reach を使う");
		TargetSpec en; en.side = SIDE_ENEMY; en.radius = 4;
		CHECK(same(pick(b, c, en), {enemy}), "敵：friendly_fire 0 なら味方は入らない");
	}
	// ---- 2. 歌唱：skip_affected + nearest + count 1 ----
	{
		Battle b; map(b);
		EffectDef song; song.stack = 2; song.duration_ticks = 100000; song.atk_mul = 1.5f;
		const int es = b.add_effect_def(song);
		const int ti = b.add_unit_type(idle_type());
		const int tb = b.add_unit_type(buff_type(1));
		TargetSpec spec; spec.skip_affected = true; spec.pick = PICK_NEAREST; spec.count = 1; spec.include_self = false;
		CHECK(b.set_unit_type_target(tb, spec), "歌唱の対象を登録");
		AllyBuffDef def; def.enabled = true; def.effect = es;
		CHECK(b.set_unit_type_ally_buff(tb, def), "歌唱の補助を登録");
		b.begin(2);
		const int singer = leader(b, 0, tb, Vec2(10, 10));
		const int far = leader(b, 0, ti, Vec2(14, 10));
		const int near = leader(b, 0, ti, Vec2(12, 10));
		const int mid = leader(b, 0, ti, Vec2(10, 13));
		leader(b, 1, ti, Vec2(35, 35));   // 遠くの敵（戦闘を終わらせない）
		b.finish_setup();
		std::vector<int> order;
		int last_cast = -1;
		for (int i = 0; i < 200 && order.size() < 4; i++) {
			b.step();
			for (auto &e : buffs(b)) { order.push_back(e.second); last_cast = b.tick; }
		}
		CHECK(order.size() == 3 && order[0] == near && order[1] == mid && order[2] == far, "歌唱：3回が近い順に別々の人へ");
		(void)last_cast;
		const float cd = b.units[singer].cooldown;
		for (int i = 0; i < 60; i++) b.step();
		CHECK(buffs(b).empty() && b.units[singer].cooldown == 0 && cd >= 0, "全員かかったら使わず、待ち時間は 0 のまま");
		CHECK(b.units[singer].next_search > b.tick, "使わないときは next_search だけ進む");

		// 同じ刻みの2人の歌い手は別の人を選ぶ。
		Battle c; map(c);
		const int es2 = c.add_effect_def(song);
		const int ti2 = c.add_unit_type(idle_type());
		const int tb2 = c.add_unit_type(buff_type(1));
		TargetSpec only_idle = spec; only_idle.types = {ti2};   // 歌い手どうしは選ばない
		c.set_unit_type_target(tb2, only_idle);
		def.effect = es2;
		c.set_unit_type_ally_buff(tb2, def);
		c.begin(3);
		const int s1 = leader(c, 0, tb2, Vec2(10, 10));
		const int s2 = leader(c, 0, tb2, Vec2(10, 10.2f));
		const int x = leader(c, 0, ti2, Vec2(12, 10));     // 2人とも一番近いのは x
		const int y = leader(c, 0, ti2, Vec2(14, 10));
		leader(c, 1, ti2, Vec2(35, 35));
		c.finish_setup();
		for (int id : {s1, s2}) { c.units[id].cooldown = 0; c.units[id].next_search = 0; }
		c.step();
		const auto ev = buffs(c);
		CHECK(ev.size() == 2 && ev[0].first == s1 && ev[0].second == x && ev[1].first == s2 && ev[1].second == y,
				"同じ刻みの2人の歌い手は別の人へ");
	}
	// ---- 3. 全体と名指し ----
	{
		Battle b; map(b);
		EffectDef guard; guard.stack = 2; guard.duration_ticks = 100000;
		const int eg = b.add_effect_def(guard);
		const int ti = b.add_unit_type(idle_type());
		const int tb = b.add_unit_type(buff_type(5, 1));
		b.begin(4);
		const int c = leader(b, 0, tb, Vec2(0.5f, 0.5f));
		const int a = leader(b, 0, ti, Vec2(39.5f, 39.5f));
		const int king = leader(b, 0, ti, Vec2(39.5f, 0.5f));
		leader(b, 1, ti, Vec2(20, 20));
		b.finish_setup();
		TargetSpec all; all.shape = TS_ALL;
		CHECK(same(pick(b, c, all), {c, a, king}), "全体：地図の端と端でも味方全員");
		CHECK(b.set_unit_person(king, 3) && !b.set_unit_person(king, -2) && !b.set_unit_person(999, 1), "set_unit_person の範囲");
		TargetSpec named = all; named.persons = {3};
		CHECK(same(pick(b, c, named), {king}), "persons で名指しの1人だけ");
		TargetSpec unknown = all; unknown.persons = {-1};
		CHECK(pick(b, c, unknown).empty(), "名前の無い人材は誰にも当てはまらない");
		TargetSpec no_status = all; no_status.without_status = -2;
		CHECK(pick(b, c, no_status).empty(), "名前の無い状態の without_status は誰にも当てはまらない");
		b.set_unit_type_target(tb, named);
		AllyBuffDef def; def.enabled = true; def.effect = eg;
		b.set_unit_type_ally_buff(tb, def);
		b.units[c].cooldown = 0; b.units[c].next_search = 0;
		b.step();
		CHECK(buffs(b).size() == 1 && buffs(b)[0].second == king, "名指しの補助がかかる");
		b.units[king].alive = false;
		b.units[c].cooldown = 0; b.units[c].next_search = 0;
		b.units[c].active.clear();
		b.step();
		CHECK(buffs(b).empty() && b.units[c].cooldown == 0, "名指しの人が倒れたら使わない");
		TargetSpec on_person; on_person.base = TB_PERSON; on_person.base_ref = 3; on_person.radius = 2;
		Vec2 p;
		CHECK(!b.target_base_point(b.units[c], on_person, p), "基準の人材が倒れたら基準点なし");
	}
	// ---- 4. 扇・直線・区域の境目 ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type());
		const int mark = b.add_target_mark({1, Vec2(), 7, 7, 5, 5});   // 逆順で渡しても四角になる
		const int point = b.add_target_mark({0, Vec2(20, 20), 0, 0, 0, 0});
		b.begin(5);
		const int c = leader(b, 0, ti, Vec2(10, 10));
		const int on45 = leader(b, 0, ti, Vec2(13, 13));
		const int over = leader(b, 0, ti, Vec2(13, 13.3f));
		const int behind = leader(b, 0, ti, Vec2(8, 10));
		TargetSpec fan; fan.shape = TS_FAN; fan.radius = 10; fan.angle = 90; fan.include_self = false;
		CHECK(same(pick(b, c, fan), {on45}), "扇：角度ちょうどは入り、越える・後ろは入らない");
		fan.include_self = true;
		CHECK(same(pick(b, c, fan), {c, on45}), "扇：中心と同じ位置は入る");
		(void)over; (void)behind;
		Battle l; map(l);
		const int tl = l.add_unit_type(idle_type());
		l.add_target_mark({1, Vec2(), 5, 5, 7, 7});
		l.begin(6);
		const int lc = leader(l, 0, tl, Vec2(10, 10));
		const int end = leader(l, 0, tl, Vec2(15, 10));
		leader(l, 0, tl, Vec2(15.01f, 10));
		const int side = leader(l, 0, tl, Vec2(12, 11.5f));
		leader(l, 0, tl, Vec2(12, 11.51f));
		leader(l, 0, tl, Vec2(9.9f, 10));
		TargetSpec line; line.shape = TS_LINE; line.length = 5; line.width = 2; line.include_self = false;
		CHECK(same(pick(l, lc, line), {end, side}), "直線：長さちょうど・幅ちょうど（体の半径込み）は入る");
		const int in_lo = leader(l, 0, tl, Vec2(5.0f, 5.0f));
		const int in_hi = leader(l, 0, tl, Vec2(7.99f, 7.5f));
		leader(l, 0, tl, Vec2(8.0f, 7.5f));
		leader(l, 0, tl, Vec2(4.99f, 5.0f));
		TargetSpec area; area.shape = TS_AREA; area.area = 0;
		CHECK(same(pick(l, lc, area), {in_lo, in_hi}), "区域：四角の端のマスは入り、外は入らない");
		TargetSpec circle_in; circle_in.shape = TS_ALL; circle_in.in_area = 0;
		CHECK(same(pick(l, lc, circle_in), {in_lo, in_hi}), "in_area で区域の中だけ");
		circle_in.in_area = -2;
		CHECK(pick(l, lc, circle_in).empty(), "名前の無い区域は誰にも当てはまらない");
		TargetSpec at_point; at_point.base = TB_MARK; at_point.base_ref = point; at_point.radius = 1;
		Vec2 bp;
		CHECK(b.target_base_point(b.units[c], at_point, bp) && bp.x == 20 && bp.y == 20, "地点を基準にできる");
		at_point.base_ref = mark;
		CHECK(b.target_base_point(b.units[c], at_point, bp) && bp.x == 6.5f && bp.y == 6.5f, "区域を基準にすると中心");
		at_point.base_ref = 9;
		CHECK(!b.target_base_point(b.units[c], at_point, bp), "目印が無ければ基準点なし");
	}
	// ---- 5. hp_low・hurt の並び、回復と同じ人 ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type());
		UnitType heal = idle_type(); heal.ally_heal_amount = 5; heal.reach = 3; heal.cooldown = 1; heal.ranged = true;
		const int th = b.add_unit_type(heal);
		b.begin(7);
		const int c = leader(b, 0, th, Vec2(10, 10));
		const int u1 = leader(b, 0, ti, Vec2(12, 10));
		const int u2 = leader(b, 0, ti, Vec2(11, 10));
		const int u3 = leader(b, 0, ti, Vec2(10, 12));
		const int u4 = leader(b, 0, ti, Vec2(13, 10));
		b.units[u1].hp = 50; b.units[u2].hp = 80; b.units[u3].hp = 50; b.units[u4].hp = 50;
		b.units[u4].max_hp = 200; b.units[u4].hp = 150;   // 減った量 50、割合 0.75
		TargetSpec low; low.radius = 6; low.pick = PICK_HP_LOW; low.count = 4; low.include_self = false;
		CHECK(same(pick(b, c, low), {u1, u3, u4, u2}), "hp_low：割合の低い順、同じなら番号順");
		TargetSpec hurt = low; hurt.pick = PICK_HURT;
		CHECK(same(pick(b, c, hurt), {u1, u3, u4, u2}), "hurt：減った量の多い順→隙間→番号順");
		b.units[u3].pos = Vec2(10, 11.5f);   // u1 と同じ減り、近い
		CHECK(same(pick(b, c, hurt), {u3, u1, u4, u2}), "hurt：同じ減りなら近い方");
		TargetSpec as_heal; as_heal.radius = heal.reach + b.units[c].radius; as_heal.pick = PICK_HURT; as_heal.count = 1;
		const std::vector<int> mine = pick(b, c, as_heal);
		b.units[c].cooldown = 0;
		b.events.clear();
		b.resolve_ally_heals(SkillCastGate{});
		int healed = -1;
		for (const Event &e : b.events) if (e.type == EV_HEAL) healed = e.b;
		CHECK(mine.size() == 1 && mine[0] == healed, "hurt＋count 1＋射程の円が resolve_ally_heals と同じ人");
	}
	// ---- 6. random ----
	{
		auto run = [](uint64_t seed, int count, uint64_t &before, uint64_t &after) {
			Battle b; map(b);
			const int ti = b.add_unit_type(idle_type());
			b.begin(seed);
			const int c = leader(b, 0, ti, Vec2(10, 10));
			for (int i = 0; i < 6; i++) leader(b, 0, ti, Vec2(11.0f + i, 10));
			TargetSpec r; r.shape = TS_ALL; r.pick = PICK_RANDOM; r.count = count;
			before = b.rng.state;
			const std::vector<int> out = pick(b, c, r);
			after = b.rng.state;
			return out;
		};
		uint64_t b1, a1, b2, a2, b3, a3;
		const std::vector<int> x = run(11, 3, b1, a1), y = run(11, 3, b2, a2);
		CHECK(x == y && x.size() == 3 && a1 != b1, "random：同じ種なら同じ結果");
		const std::vector<int> z = run(11, 7, b3, a3);
		CHECK(z.size() == 7 && a3 == b3, "random：候補が count 以下なら乱数を使わない");
		// 補助の技の型・目印を登録しても、補助を持つユニットがいない戦闘は同じ結果。
		auto fight = [](bool with_buff) {
			Battle b; map(b);
			b.auto_team[0] = b.auto_team[1] = true;
			b.rules.damage_random = 0.1f;
			UnitType f; f.hp = 100; f.atk = 12; f.def = 2; f.reach = 1.5f; f.cooldown = 1; f.speed = 2;
			const int tf = b.add_unit_type(f);
			if (with_buff) {
				const int tb = b.add_unit_type(buff_type(3));
				AllyBuffDef d; d.enabled = true;
				b.set_unit_type_ally_buff(tb, d);
				b.add_target_mark({0, Vec2(1, 1), 0, 0, 0, 0});
			}
			b.begin(21);
			for (int i = 0; i < 4; i++) {
				const int s0 = b.add_squad(0, tf, Vec2(8, 8.0f + i * 3), Vec2(1, 0));
				b.add_troops(s0, {tf, tf, tf});
				const int s1 = b.add_squad(1, tf, Vec2(20, 8.0f + i * 3), Vec2(-1, 0));
				b.add_troops(s1, {tf, tf, tf});
			}
			b.finish_setup();
			for (int i = 0; i < 600 && b.winner == -1; i++) b.step();
			return b.checksum();
		};
		CHECK(fight(false) == fight(true), "補助の技を使わない戦闘の結果は変わらない");
	}
	// ---- 7. Luaで選ぶ ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type());
		const int tb = b.add_unit_type(buff_type(2));
		b.begin(8);
		const int c = leader(b, 0, tb, Vec2(10, 10));
		const int a = leader(b, 0, ti, Vec2(11, 10));
		const int d = leader(b, 0, ti, Vec2(12, 10));
		const int e = leader(b, 0, ti, Vec2(13, 10));
		leader(b, 1, ti, Vec2(10, 11));
		b.finish_setup();
		TargetSpec spec; spec.pick = PICK_LUA; spec.count = 2; spec.include_self = false;
		std::vector<TargetPickRow> seen;
		TargetPickHandler handler = [&](const Unit &, int, const std::vector<TargetPickRow> &rows) {
			seen = rows;
			return std::vector<int>{999, e, e, -1, a, d};
		};
		CHECK(same(pick(b, c, spec, -1, &handler), {e, a}), "Lua：候補に無い・重複・count 越えを除き、返った順");
		CHECK(seen.size() == 3 && seen[0].unit == a && seen[2].unit == e && seen[0].leader && seen[1].distance == 2,
				"Lua：候補は番号順で値が入る");
		CHECK(pick(b, c, spec, -1, nullptr).empty(), "Lua：Callable 無しなら空");
		b.set_unit_type_target(tb, spec);
		AllyBuffDef def; def.enabled = true;
		def.cast_when_missing = false;
		b.set_unit_type_ally_buff(tb, def);
		TargetPickHandler none = [](const Unit &, int, const std::vector<TargetPickRow> &) { return std::vector<int>{}; };
		b.units[c].cooldown = 0; b.units[c].next_search = 0;
		b.step(nullptr, 0, {}, {}, none);
		CHECK(buffs(b).empty() && b.units[c].cooldown == 0, "Lua：空なら使わない");
		b.units[c].next_search = 0;
		b.step();
		CHECK(buffs(b).empty(), "Lua：Callable 無しの刻みでも落ちない");
		b.units[c].next_search = 0;
		b.step(nullptr, 0, {}, {}, handler);
		const auto ev = buffs(b);
		CHECK(ev.size() == 2 && ev[0].second == e && ev[1].second == a, "Lua：選んだ人にかかる（状態なしでも通知）");
	}
	// ---- 8. かける ----
	{
		Battle b; map(b);
		EffectDef up; up.stack = 0; up.max_stacks = 3; up.duration_ticks = 100000; up.atk_mul = 2;
		EffectDef haste; haste.stack = 2; haste.duration_ticks = 100000; haste.cooldown_mul = 0.5f;
		const int eu = b.add_effect_def(up), eh = b.add_effect_def(haste);
		UnitType target = idle_type();
		const int ti = b.add_unit_type(target);
		UnitType caster = buff_type(4); caster.atk = 50; caster.reach = 6;
		const int tb = b.add_unit_type(caster);
		TargetSpec spec; spec.pick = PICK_NEAREST; spec.count = 3; spec.include_self = false;
		b.set_unit_type_target(tb, spec);
		AllyBuffDef def; def.enabled = true; def.effect = eu; def.stacks = 2; def.first_delay = 0.5f;
		CHECK(!b.set_unit_type_ally_buff(tb, AllyBuffDef{true, 99, 1, true, 0}) && !b.set_unit_type_ally_buff(tb, AllyBuffDef{true, eu, 17, true, 0}),
				"補助の登録：範囲外の状態・重ね数は偽");
		CHECK(b.set_unit_type_ally_buff(tb, def), "補助の登録");
		b.begin(9);
		const int c = leader(b, 0, tb, Vec2(10, 10));
		CHECK(std::abs(b.units[c].cooldown - 0.5f) < 1e-6f, "first_delay が最初の待ちになる");
		const int far = leader(b, 0, ti, Vec2(13, 10));
		const int near = leader(b, 0, ti, Vec2(11, 10));
		const int enemy = leader(b, 1, ti, Vec2(10, 10.9f));   // 隣の敵（攻撃できる距離）
		b.finish_setup();
		b.apply_effect(c, eh, 1);
		int cast_tick = -1;
		for (int i = 0; i < 60 && cast_tick < 0; i++) {
			b.step();
			const auto ev = buffs(b);
			if (!ev.empty()) {
				cast_tick = b.tick;
				CHECK(ev.size() == 2 && ev[0].second == near && ev[1].second == far, "EV_BUFF が選んだ順（近い順）に出る");
				CHECK(b.units[near].m_atk == 1, "かけた刻みはまだ能力が変わらない");
				CHECK(std::abs(b.units[c].cooldown - 4 * b.units[c].m_cooldown) < 1e-6f && b.units[c].m_cooldown == 0.5f,
						"待ち時間が 型の cooldown × m_cooldown");
				const ActiveEffect *a = nullptr;
				for (const ActiveEffect &x : b.units[near].active) if (x.def == eu) a = &x;
				CHECK(a && a->stacks == 2, "状態が重ね数ぶんかかる");
			}
		}
		CHECK(cast_tick > 0 && cast_tick >= 15, "first_delay の後に使う");
		b.step();
		CHECK(b.units[near].m_atk > 1, "次の刻みから m_atk に効く");
		for (int i = 0; i < 200; i++) b.step();
		int stacks = 0;
		for (const ActiveEffect &x : b.units[near].active) if (x.def == eu) stacks = x.stacks;
		CHECK(stacks == 3, "重ねられる状態は上限まで重なる");
		bool hit = false;
		for (int i = 0; i < 120; i++) { b.step(); for (const Event &e : b.events) hit |= e.type == EV_HIT && e.a == c; }
		CHECK(!hit && b.units[enemy].hp == b.units[enemy].max_hp, "補助の隊長は攻撃しない");
		Battle q; map(q);
		const int qx = q.add_unit_type(buff_type(5));
		const int qb = q.add_unit_type(buff_type(5));
		const int qi = q.add_unit_type(idle_type());
		AllyBuffDef qd; qd.enabled = true; qd.first_delay = 2.5f;
		q.set_unit_type_ally_buff(qb, qd);
		q.begin(10);
		leader(q, 0, qb, Vec2(5, 5));
		const int later = leader(q, 0, qi, Vec2(6, 5));
		Battle r; map(r);
		r.add_unit_type(buff_type(5)); r.add_unit_type(buff_type(5)); r.add_unit_type(idle_type());
		r.begin(10);
		leader(r, 0, qx, Vec2(5, 5));
		leader(r, 0, qi, Vec2(6, 5));
		CHECK(q.units[0].cooldown == 2.5f && q.units[later].cooldown == r.units[later].cooldown, "first_delay でも他の兵の乱数の列は同じ");
	}
	// ---- 9. 途中保存 ----
	{
		auto setup = [](Battle &b, bool with_person, float growth) {
			map(b);
			EffectDef song; song.stack = 2; song.duration_ticks = 100000;
			const int es = b.add_effect_def(song);
			const int ti = b.add_unit_type(idle_type());
			const int tb = b.add_unit_type(buff_type(1));
			TargetSpec spec; spec.shape = TS_ALL; spec.persons = {2, 5}; spec.skip_affected = true; spec.pick = PICK_NEAREST;
			b.set_unit_type_target(tb, spec);
			AllyBuffDef def; def.enabled = true; def.effect = es;
			b.set_unit_type_ally_buff(tb, def);
			b.types[tb].friendly_fire = 2;
			b.add_target_mark({0, Vec2(3, 3), 0, 0, 0, 0});
			b.begin(12);
			leader(b, 0, tb, Vec2(10, 10));
			const int p2 = leader(b, 0, ti, Vec2(20, 20));
			const int p5 = leader(b, 0, ti, Vec2(15, 15));
			if (with_person) { b.set_unit_person(p2, 2); b.set_unit_person(p5, 5); }
			if (growth != 0) b.set_unit_growth(p2, growth, 0, 0, 0);
			leader(b, 1, ti, Vec2(35, 35));
			b.finish_setup();
		};
		Battle b; setup(b, true, 0);
		for (int i = 0; i < 15; i++) b.step();
		const std::vector<uint8_t> bytes = b.capture_checkpoint();
		uint32_t version = 0;
		if (bytes.size() > 8) std::memcpy(&version, bytes.data() + 4, 4);
		CHECK(!bytes.empty() && version == 29, "人材の番号がある戦闘は版29で保存");
		Battle r; setup(r, false, 0);
		CHECK(r.restore_checkpoint(bytes.data(), bytes.size()), "版29を読める");
		CHECK(r.units[1].person == 2 && r.units[2].person == 5 && r.units[0].person == -1, "往復で person が同じ");
		CHECK(r.units[0].cooldown == b.units[0].cooldown && r.units[0].next_search == b.units[0].next_search &&
				r.units[2].active.size() == b.units[2].active.size(), "往復で待ち時間・状態が同じ");
		CHECK(r.types[1].ally_buff.enabled && r.types[1].target.persons.size() == 2 && r.target_marks.size() == 1 && r.has_ally_buffers,
				"復元しても登録し直した補助・対象・目印が残る");
		CHECK(r.types[1].friendly_fire == 2, "復元しても登録し直した friendly_fire が残る");
		std::vector<std::pair<int, int>> eb, er;
		for (int i = 0; i < 60; i++) {
			b.step(); r.step();
			for (auto &e : buffs(b)) eb.push_back(e);
			for (auto &e : buffs(r)) er.push_back(e);
		}
		CHECK(eb == er && !eb.empty() && r.checksum() == b.checksum(), "復元後も同じ人にかかる");
		Battle g; setup(g, false, 10);
		const std::vector<uint8_t> v28 = g.capture_checkpoint();
		uint32_t v = 0;
		if (v28.size() > 8) std::memcpy(&v, v28.data() + 4, 4);
		Battle h; setup(h, false, 0);
		CHECK(v == 28 && h.restore_checkpoint(v28.data(), v28.size()) && h.units[1].person == -1 && h.units[1].add_hp == 10,
				"版28の保存を読める（person = -1）");
		Battle n; setup(n, false, 0);
		const std::vector<uint8_t> plain = n.capture_checkpoint();
		uint32_t pv = 0;
		if (plain.size() > 8) std::memcpy(&pv, plain.data() + 4, 4);
		CHECK(!plain.empty() && pv <= 28, "人材の番号が無い戦闘は版28以下で保存");
	}
	// ---- 型の検査 ----
	{
		Battle b; map(b);
		const int t = b.add_unit_type(idle_type());
		TargetSpec bad; bad.radius = 0.01f;
		TargetSpec line; line.shape = TS_LINE;
		TargetSpec count; count.count = 65;
		TargetSpec angle; angle.angle = 0.5f;
		TargetSpec hp; hp.hp_below = 101;
		TargetSpec nan; nan.radius = std::nanf("");
		CHECK(!b.set_unit_type_target(t, bad) && !b.set_unit_type_target(t, line) && !b.set_unit_type_target(t, count) &&
				!b.set_unit_type_target(t, angle) && !b.set_unit_type_target(t, hp) && !b.set_unit_type_target(t, nan) &&
				!b.set_unit_type_target(9, TargetSpec{}), "不正な対象選びは偽");
		TargetSpec ok; ok.persons = {5, 1, 5};
		CHECK(b.set_unit_type_target(t, ok) && b.types[t].target.persons == std::vector<int>({1, 5}), "persons は小さい順に並べ直す");
		b.begin(13);
		const int c = leader(b, 0, t, Vec2(5, 5));
		TargetSpec lua; lua.pick = PICK_LUA;
		TargetSpec scr; scr.shape = TS_ALL;
		CHECK(b.select_for_script(c, lua).empty() && b.select_for_script(c, scr) == std::vector<int>({c}) && b.select_for_script(-1, scr).empty(),
				"select_for_script：lua は空、範囲外は空");
	}
	std::printf(fails ? "FAIL\n" : "ok\n");
	return fails;
}
