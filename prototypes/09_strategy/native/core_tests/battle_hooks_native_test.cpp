// 合図 HA（BATTLE-HOOKS.md §5・§9 HA、#1668）：技を使った（EV_CAST）・踏みとどまる（endure・EV_ENDURE）・
// 時間で切れない状態（apply_effect の permanent）の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/battle_hooks_native_test.cpp battle_*.cpp classic_core.cpp -o /tmp/bh && /tmp/bh
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 1. notify_cast の型だけ、攻撃・連射（始めの1回）・回復・補助・台本の予約で EV_CAST が1回ずつ出る。普通の兵では出ない。
//    召喚の数の上限で止まったときは出ない。
// 2. endure の状態の人：倒れる攻撃で体力1で残り、EV_ENDURE が1つ、EV_DEATH は無い。状態が1重減り、0 で外れる。
//    次の倒れる攻撃では倒れる。建物には効かない。adjust_hp で倒しても同じ。
// 3. permanent の状態は 3600 秒を過ぎても残り、remove_effect で外れる。途中保存の往復で残る。版は変わらない。
#define private public
#include "battle_core.h"
#undef private
#include <cmath>
#include <cstdio>
#include <cstring>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 32, H = 32;

static void map(Battle &b) {
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0.0f;
	b.auto_team[0] = b.auto_team[1] = false;
}

static UnitType idle_type(float hp = 100) {
	UnitType t; t.hp = hp; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f;
	return t;
}

static int leader(Battle &b, int team, int type, Vec2 p) {
	const int s = b.add_squad(team, type, p, Vec2(1, 0));
	return b.squads[s].leader;
}

static int count_events(const Battle &b, int type, int a) {
	int n = 0;
	for (const Event &e : b.events) if (e.type == type && (a < 0 || e.a == a)) n++;
	return n;
}

static const Event *find_event(const Battle &b, int type, int a) {
	for (const Event &e : b.events) if (e.type == type && e.a == a) return &e;
	return nullptr;
}

static int stacks_of(const Unit &u, int def) {
	for (const ActiveEffect &a : u.active) if (a.def == def) return a.stacks;
	return 0;
}

int main() {
	// ---- 1a. 攻撃：notify_cast の型だけ、技を始めた刻みに EV_CAST が1回。普通の兵では出ない ----
	{
		Battle b; map(b);
		UnitType m = idle_type(100000); m.atk = 10; m.cooldown = 0.5f; m.reach = 0.6f;
		const int tm = b.add_unit_type(m);
		const int tp = b.add_unit_type(m);   // 同じ攻撃の普通の兵
		const int ti = b.add_unit_type(idle_type(100000));
		CHECK(b.set_unit_type_notify_cast(tm, true) && b.types[tm].notify_cast, "印：notify_cast を付けると true");
		CHECK(!b.set_unit_type_notify_cast(-1, true) && !b.set_unit_type_notify_cast((int)b.types.size(), true), "印：範囲外は false");
		b.begin(1);
		const int a = leader(b, 0, tm, Vec2(10, 10));
		const int plain = leader(b, 0, tp, Vec2(10, 14));
		const int e = leader(b, 1, ti, Vec2(11, 10));
		leader(b, 1, ti, Vec2(11, 14));
		b.finish_setup();
		int casts = 0, hits = 0, plain_casts = 0, plain_hits = 0;
		bool order_ok = true, fields_ok = true;
		for (int i = 0; i < 60; i++) {
			b.step();
			int seen_cast = -1, seen_hit = -1;
			for (size_t k = 0; k < b.events.size(); k++) {
				const Event &ev = b.events[k];
				if (ev.type == EV_CAST && ev.a == a) {
					seen_cast = (int)k;
					fields_ok &= ev.b == e && ev.cast_profile == tm;
				}
				if (ev.type == EV_HIT && ev.a == a && seen_hit < 0) seen_hit = (int)k;
			}
			if (seen_hit >= 0 && seen_cast > seen_hit) order_ok = false;
			casts += count_events(b, EV_CAST, a);
			hits += count_events(b, EV_HIT, a);
			plain_casts += count_events(b, EV_CAST, plain);
			plain_hits += count_events(b, EV_HIT, plain);
		}
		CHECK(hits > 0 && casts == hits, "攻撃：命中1回ごとに技を使ったが1回（印の型）");
		CHECK(fields_ok, "攻撃：a=使った人 b=狙った相手 cast_profile=技の型");
		CHECK(order_ok, "攻撃：技を使ったは命中より前に並ぶ");
		CHECK(plain_hits > 0 && plain_casts == 0, "攻撃：印の無い型（普通の兵）では出ない");
	}
	// ---- 1b. 連射：始めの1回だけ ----
	{
		Battle b; map(b);
		UnitType v = idle_type(100000); v.atk = 1; v.ranged = true; v.reach = 8; v.cooldown = 100;
		v.homing.speed = 10; v.homing.distance = 20;
		v.projectile_volley.count = 3; v.projectile_volley.windup = 0.1; v.projectile_volley.interval = 0.1;
		const int tv = b.add_unit_type(v);
		const int ti = b.add_unit_type(idle_type(100000));
		b.set_unit_type_notify_cast(tv, true);
		b.begin(2);
		const int a = leader(b, 0, tv, Vec2(10, 10));
		leader(b, 1, ti, Vec2(14, 10));
		b.finish_setup();
		b.units[a].cooldown = 0;   // 待ち時間なしで始める（待ちは長くして2回目を撃たせない）
		int casts = 0, shots = 0;
		for (int i = 0; i < 60; i++) {
			b.step();
			casts += count_events(b, EV_CAST, a);
			shots += count_events(b, EV_HIT, a);
		}
		CHECK(shots >= 3 && casts == 1, "連射：3発撃っても技を使ったは始めの1回");
	}
	// ---- 1c. 回復・補助 ----
	{
		Battle b; map(b);
		UnitType h = idle_type(); h.ranged = true; h.reach = 5; h.cooldown = 100; h.ally_heal_amount = 5;
		const int th = b.add_unit_type(h);
		EffectDef song; song.stack = 2; song.duration_ticks = 100000; song.atk_mul = 1.5f;
		const int es = b.add_effect_def(song);
		UnitType s = idle_type(); s.ranged = true; s.reach = 6; s.cooldown = 100;
		const int ts = b.add_unit_type(s);
		TargetSpec spec; spec.include_self = false; spec.radius = 6;
		b.set_unit_type_target(ts, spec);
		AllyBuffDef def; def.enabled = true; def.effect = es;
		b.set_unit_type_ally_buff(ts, def);
		const int ti = b.add_unit_type(idle_type());
		b.set_unit_type_notify_cast(th, true);
		b.set_unit_type_notify_cast(ts, true);
		b.begin(3);
		const int healer = leader(b, 0, th, Vec2(10, 10));
		const int hurt = leader(b, 0, ti, Vec2(12, 10));
		const int singer = leader(b, 0, ts, Vec2(10, 12));
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		b.units[hurt].hp = 10;
		b.units[healer].cooldown = 0;
		b.units[singer].cooldown = 0;
		int heal_casts = 0, heals = 0, buff_casts = 0, buffs = 0;
		bool heal_target = false;
		for (int i = 0; i < 60; i++) {
			b.step();
			heal_casts += count_events(b, EV_CAST, healer);
			heals += count_events(b, EV_HEAL, healer);
			buff_casts += count_events(b, EV_CAST, singer);
			buffs += count_events(b, EV_BUFF, singer) > 0 ? 1 : 0;
			const Event *c = find_event(b, EV_CAST, healer);
			if (c) heal_target = c->b == hurt && c->cast_profile == th;
		}
		CHECK(heals == 1 && heal_casts == 1 && heal_target, "回復：技を使ったが1回、狙った相手は回復した人");
		CHECK(buffs == 1 && buff_casts == 1, "補助：技を使ったが1回（かけた人数によらない）");
	}
	// ---- 1d. 台本の予約：指定の型で1回 ----
	{
		Battle b; map(b);
		UnitType m = idle_type(100000); m.atk = 10; m.cooldown = 100; m.reach = 0.6f;
		const int tm = b.add_unit_type(m);
		UnitType skill = m; skill.atk = 30;
		const int tk = b.add_unit_type(skill);
		const int ti = b.add_unit_type(idle_type(100000));
		b.set_unit_type_notify_cast(tk, true);
		b.begin(4);
		const int a = leader(b, 0, tm, Vec2(10, 10));
		const int e = leader(b, 1, ti, Vec2(11, 10));
		b.finish_setup();
		b.units[a].cooldown = 0;
		b.units[a].next_search = 1 << 30;
		b.queue_person_skill(a, e, tk);
		b.step();
		const Event *c = find_event(b, EV_CAST, a);
		CHECK(count_events(b, EV_CAST, a) == 1 && c && c->cast_profile == tk && c->b == e, "予約：指定した技の型で技を使ったが1回");
	}
	// ---- 1e. 召喚：数の上限で止まったときは出ない ----
	{
		Battle b; map(b);
		const int tchild = b.add_unit_type(idle_type(10));
		UnitType c = idle_type(100000); c.ranged = true; c.reach = 8; c.cooldown = 0.2f;
		c.summon_wave.unit_type = tchild; c.summon_wave.count = 1; c.summon_wave.alive_cap = 1; c.summon_wave.windup = 0.1;
		const int tc = b.add_unit_type(c);
		const int ti = b.add_unit_type(idle_type(100000));
		b.set_unit_type_notify_cast(tc, true);
		b.begin(5);
		const int a = leader(b, 0, tc, Vec2(10, 10));
		leader(b, 1, ti, Vec2(14, 10));
		b.finish_setup();
		int casts = 0;
		for (int i = 0; i < 120; i++) { b.step(); casts += count_events(b, EV_CAST, a); }
		CHECK(b.units[a].summon_alive == 1 && casts == 1, "召喚：1体呼んだ後は上限で止まり、技を使ったは1回だけ");
	}
	// ---- 2a. 踏みとどまる：倒れる攻撃で体力1、EV_ENDURE、EV_DEATH 無し、1重減る、0 で外れ、次は倒れる ----
	{
		Battle b; map(b);
		EffectDef stand; stand.stack = 0; stand.max_stacks = 4; stand.duration_ticks = 100000; stand.endure = true;
		stand.def_add = 2;
		EffectDef other; other.stack = 2; other.duration_ticks = 100000;
		const int eo = b.add_effect_def(other);
		const int es = b.add_effect_def(stand);
		UnitType m = idle_type(100000); m.atk = 500; m.cooldown = 0.5f; m.reach = 0.6f;
		const int tm = b.add_unit_type(m);
		const int ti = b.add_unit_type(idle_type(100));
		b.begin(6);
		const int a = leader(b, 0, tm, Vec2(10, 10));
		const int o = leader(b, 1, ti, Vec2(11, 10));
		b.finish_setup();
		b.apply_effect(o, eo, 1);
		b.apply_effect(o, es, 2);
		b.step();   // 補正が付く
		CHECK(stacks_of(b.units[o], es) == 2 && b.units[o].m_def == 2.0f, "踏みとどまる：2重かかり、守りの補正も付く");
		int endures = 0, deaths = 0, first_tick = -1;
		bool hp_one = true, kept_hit = true, no_anchor = true, endure_fields = true;
		for (int i = 0; i < 200 && b.units[o].alive; i++) {
			b.step();
			for (const Event &ev : b.events) {
				if (ev.type == EV_ENDURE && ev.a == o) {
					endures++;
					endure_fields &= ev.b == es;
					hp_one &= b.units[o].hp == 1.0f;
					if (first_tick < 0) first_tick = b.tick;
				}
				if (ev.type == EV_HIT && ev.a == a && ev.value < 400) kept_hit = false;
				if (ev.type == EV_DEATH && ev.a == o) deaths++;
			}
			if (endures == 1 && deaths == 0 && b.units[o].alive) {
				no_anchor &= !b.units[o].defeat_anchor;
				if (stacks_of(b.units[o], es) != 1 && endures == 1) hp_one = false;
			}
		}
		CHECK(endures == 2 && endure_fields && hp_one, "踏みとどまる：2重で2回、体力1で残り、出来事の b は状態の番号");
		CHECK(kept_hit, "踏みとどまる：命中の値は元のダメージのまま");
		CHECK(deaths == 1 && !b.units[o].alive, "踏みとどまる：使い切った後の倒れる攻撃では倒れる");
		CHECK(no_anchor, "踏みとどまる：倒れた地点を立てない");
		CHECK(stacks_of(b.units[o], es) == 0 && stacks_of(b.units[o], eo) == 1, "踏みとどまる：使い切ると外れ、ほかの状態は残る");
	}
	// ---- 2b. 補正が外れる・建物には効かない・adjust_hp でも同じ ----
	{
		Battle b; map(b);
		EffectDef stand; stand.stack = 2; stand.duration_ticks = 100000; stand.endure = true; stand.def_add = 3;
		const int es = b.add_effect_def(stand);
		const int ti = b.add_unit_type(idle_type(100));
		b.begin(7);
		const int o = leader(b, 0, ti, Vec2(10, 10));
		leader(b, 1, ti, Vec2(20, 20));
		b.finish_setup();
		b.apply_effect(o, es, 1);
		b.step();
		CHECK(b.units[o].m_def == 3.0f, "adjust_hp：補正が付いている");
		b.events.clear();
		const float changed = b.adjust_hp(o, -1000);
		CHECK(b.units[o].alive && b.units[o].hp == 1.0f && changed == 1.0f - 100.0f, "adjust_hp：倒れる量でも体力1で残り、変わった量を返す");
		CHECK(count_events(b, EV_ENDURE, o) == 1 && count_events(b, EV_DEATH, o) == 0, "adjust_hp：踏みとどまったが1つ、倒れたは無い");
		CHECK(stacks_of(b.units[o], es) == 0 && b.units[o].m_def == 0.0f, "adjust_hp：1重の状態は外れ、守りの補正も戻る");
		CHECK(b.adjust_hp(o, -1000) < 0 && !b.units[o].alive && count_events(b, EV_DEATH, o) == 1, "adjust_hp：次は倒れる");
		// 建物（fixed）には効かない
		b.units[o].alive = true;   // 試験のため、別の人で確かめる
		Battle c; map(c);
		const int es2 = c.add_effect_def(stand);
		const int ti2 = c.add_unit_type(idle_type(100));
		c.begin(8);
		const int w = leader(c, 0, ti2, Vec2(10, 10));
		leader(c, 1, ti2, Vec2(20, 20));
		c.finish_setup();
		c.add_stacks(c.units[w], es2, 1, false);   // apply_effect は生きている人なら建物にもかけられる。直接かける
		c.units[w].fixed = true;
		c.events.clear();
		c.kill(c.units[w]);
		CHECK(!c.units[w].alive && count_events(c, EV_ENDURE, w) == 0 && count_events(c, EV_DEATH, w) == 1, "建物：踏みとどまらずに倒れる");
	}
	// ---- 3. 時間で切れない状態：3600 秒を過ぎても残り、remove_effect で外れる。途中保存の往復で残る ----
	{
		Battle b; map(b);
		EffectDef shield; shield.stack = 0; shield.max_stacks = 4; shield.duration_ticks = 30; shield.def_add = 1;
		const int eh = b.add_effect_def(shield);
		const int ti = b.add_unit_type(idle_type(100));
		b.begin(9);
		const int o = leader(b, 0, ti, Vec2(10, 10));
		const int t = leader(b, 0, ti, Vec2(12, 10));
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		b.step();
		const std::vector<uint8_t> plain = b.capture_checkpoint();
		uint32_t plain_version = 0;
		if (plain.size() >= 8) std::memcpy(&plain_version, plain.data() + 4, 4);
		b.apply_effect(o, eh, 2, true);
		b.apply_effect(t, eh, 1);
		CHECK(b.units[o].active.size() == 1 && b.units[o].active[0].expire_tick == EXPIRE_NEVER, "常に：切れる刻みが EXPIRE_NEVER");
		const int steps = 3600 * b.rules.tick_rate + 5;
		for (int i = 0; i < steps; i++) b.step();
		CHECK(stacks_of(b.units[o], eh) == 2 && stacks_of(b.units[t], eh) == 0, "常に：3600 秒を過ぎても残り、ふつうの状態は切れる");
		b.apply_effect(o, eh, 1);   // 重ねがけでも切れない
		CHECK(stacks_of(b.units[o], eh) == 3 && b.units[o].active[0].expire_tick == EXPIRE_NEVER, "常に：重ねがけしても切れない");
		const std::vector<uint8_t> saved = b.capture_checkpoint();
		uint32_t version = 0;
		if (saved.size() >= 8) std::memcpy(&version, saved.data() + 4, 4);
		CHECK(version == plain_version, "途中保存：版は変わらない");
		Battle r; map(r);
		r.add_effect_def(shield);
		r.add_unit_type(idle_type(100));
		CHECK(r.restore_checkpoint(saved.data(), saved.size()) && stacks_of(r.units[o], eh) == 3
				&& r.units[o].active[0].expire_tick == EXPIRE_NEVER, "途中保存：往復で残る");
		for (int i = 0; i < 100; i++) r.step();
		CHECK(stacks_of(r.units[o], eh) == 3, "途中保存：読み込んだ後も切れない");
		CHECK(b.remove_effect(o, eh) && stacks_of(b.units[o], eh) == 0, "常に：remove_effect で外れる");
	}
	// ---- 4. 型の notify_cast と状態の endure は途中保存に入らない：同じ戦闘への読み込みでは残り、空の戦闘では登録し直す ----
	{
		Battle b; map(b);
		EffectDef guard; guard.stack = 0; guard.max_stacks = 2; guard.duration_ticks = 30;
		const int plain_def = b.add_effect_def(EffectDef());
		const int eg = b.add_effect_def(guard);
		const int ti = b.add_unit_type(idle_type(100));
		b.begin(5);
		leader(b, 0, ti, Vec2(10, 10));
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		CHECK(b.set_unit_type_notify_cast(ti, true) && b.set_effect_def_endure(eg, true) && !b.set_effect_def_endure(99, true),
				"登録：notify_cast と endure を付けられる（範囲外は false）");
		b.step();
		const std::vector<uint8_t> saved = b.capture_checkpoint();
		b.step();
		CHECK(b.restore_checkpoint(saved.data(), saved.size()) && b.types[ti].notify_cast && b.effect_defs[eg].endure
				&& !b.effect_defs[plain_def].endure, "同じ戦闘へ読み込み：notify_cast と endure は残る");
		Battle e;
		CHECK(e.restore_checkpoint(saved.data(), saved.size()) && !e.types[ti].notify_cast && !e.effect_defs[eg].endure,
				"空の戦闘へ読み込み：notify_cast と endure は保存に入らない");
		CHECK(e.set_unit_type_notify_cast(ti, true) && e.set_effect_def_endure(eg, true) && e.effect_defs[eg].endure,
				"空の戦闘へ読み込み：後から登録し直せる");
	}
	std::printf("%s 失敗 %d\n", fails ? "NG" : "OK", fails);
	return fails ? 1 : 0;
}
