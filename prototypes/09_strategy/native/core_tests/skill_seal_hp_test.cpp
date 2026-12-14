// #1468 段階A：技の封印（Unit::skill_sealed）と刻みの外の体力の増減（adjust_hp）の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/skill_seal_hp_test.cpp battle_*.cpp classic_core.cpp -o /tmp/ssh && /tmp/ssh
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 封じた人は通常の攻撃・回復・補助・台本の予約・倒れたときの技を出さず、外すと出すこと、
// 封印は途中保存に入らないこと（バイト列が同じ・復元で外れる・版29のまま）、
// adjust_hp の増減・最大で止まる・0 で倒れる（刻みの中で倒れたときと同じ後始末）・0 を返す場合を確かめる。
#define private public
#include "battle_core.h"
#undef private
#include <cmath>
#include <cstdio>
#include <cstring>
#include <limits>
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

// 動かず攻撃もほぼしない的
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

// 封じている間は何刻み進めても出さない。外した後、limit 刻み以内に出した刻みの数を返す（出なければ -1）。
template <class F> static int first_after_unseal(Battle &b, int unit, int limit, F fired) {
	for (int i = 1; i <= limit; i++) {
		b.step();
		if (fired()) return i;
	}
	(void)unit;
	return -1;
}

int main() {
	// ---- 1. 通常の攻撃：封じた人だけ止まり、ほかの人は変わらない ----
	{
		Battle b; map(b);
		UnitType m = idle_type(100000); m.atk = 10; m.cooldown = 0.2f; m.reach = 0.6f;
		const int tm = b.add_unit_type(m);
		const int ti = b.add_unit_type(idle_type(100000));
		b.begin(1);
		const int a = leader(b, 0, tm, Vec2(10, 10));
		const int other = leader(b, 0, tm, Vec2(10, 14));
		leader(b, 1, ti, Vec2(11, 10));
		leader(b, 1, ti, Vec2(11, 14));
		b.finish_setup();
		CHECK(b.set_unit_skill_sealed(a, true) && b.units[a].skill_sealed, "封印：付けると true");
		CHECK(!b.set_unit_skill_sealed(-1, true) && !b.set_unit_skill_sealed((int)b.units.size(), true), "封印：範囲外は false");
		const Vec2 before = b.units[a].pos;
		int hits_a = 0, hits_other = 0;
		for (int i = 0; i < 90; i++) {
			b.step();
			hits_a += count_events(b, EV_HIT, a);
			hits_other += count_events(b, EV_HIT, other);
		}
		CHECK(hits_a == 0, "攻撃：封じた人は射程の中でも攻撃しない");
		CHECK(hits_other > 0, "攻撃：ほかの人は今までどおり攻撃する");
		CHECK(b.units[a].pos.x == before.x && b.units[a].pos.y == before.y, "攻撃：封じた人は射程の中で立ち止まる");
		b.set_unit_skill_sealed(a, false);
		CHECK(first_after_unseal(b, a, 1, [&] { return count_events(b, EV_HIT, a) > 0; }) == 1, "攻撃：外すと次の刻みから攻撃する");
	}
	// ---- 2. 回復の技 ----
	{
		Battle b; map(b);
		UnitType h = idle_type(); h.ranged = true; h.reach = 5; h.cooldown = 0.2f; h.ally_heal_amount = 5;
		const int th = b.add_unit_type(h);
		const int ti = b.add_unit_type(idle_type());
		b.begin(2);
		const int healer = leader(b, 0, th, Vec2(10, 10));
		const int hurt = leader(b, 0, ti, Vec2(12, 10));
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		b.units[hurt].hp = 10;
		b.set_unit_skill_sealed(healer, true);
		int heals = 0;
		for (int i = 0; i < 60; i++) { b.step(); heals += count_events(b, EV_HEAL, healer); }
		CHECK(heals == 0 && b.units[hurt].hp == 10, "回復：封じた人は回復しない");
		b.set_unit_skill_sealed(healer, false);
		CHECK(first_after_unseal(b, healer, 1, [&] { return count_events(b, EV_HEAL, healer) > 0; }) == 1, "回復：外すと次の刻みから回復する");
	}
	// ---- 3. 補助の技（発動条件が偽のときと同じく、探し直しの間隔だけ待つ） ----
	{
		Battle b; map(b);
		EffectDef song; song.stack = 2; song.duration_ticks = 100000; song.atk_mul = 1.5f;
		const int es = b.add_effect_def(song);
		const int ti = b.add_unit_type(idle_type());
		UnitType s = idle_type(); s.ranged = true; s.reach = 6; s.cooldown = 1;
		const int ts = b.add_unit_type(s);
		TargetSpec spec; spec.include_self = false; spec.radius = 6;
		b.set_unit_type_target(ts, spec);
		AllyBuffDef def; def.enabled = true; def.effect = es;
		b.set_unit_type_ally_buff(ts, def);
		b.begin(3);
		const int singer = leader(b, 0, ts, Vec2(10, 10));
		leader(b, 0, ti, Vec2(12, 10));
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		b.set_unit_skill_sealed(singer, true);
		int buffs = 0;
		for (int i = 0; i < 60; i++) { b.step(); buffs += count_events(b, EV_BUFF, singer); }
		CHECK(buffs == 0, "補助：封じた人は補助をかけない");
		b.set_unit_skill_sealed(singer, false);
		const int wait = first_after_unseal(b, singer, b.rules.retarget_interval_ticks + 1,
				[&] { return count_events(b, EV_BUFF, singer) > 0; });
		CHECK(wait >= 1 && wait <= b.rules.retarget_interval_ticks + 1, "補助：外すと探し直しの間隔のうちにかける");
	}
	// ---- 4. 台本の予約（queue_person_skill） ----
	{
		Battle b; map(b);
		UnitType m = idle_type(100000); m.atk = 10; m.cooldown = 100; m.reach = 0.6f;
		const int tm = b.add_unit_type(m);
		const int ti = b.add_unit_type(idle_type(100000));
		b.begin(4);
		const int a = leader(b, 0, tm, Vec2(10, 10));
		const int e = leader(b, 1, ti, Vec2(11, 10));
		b.finish_setup();
		b.units[a].cooldown = 0;
		b.units[a].next_search = 1 << 30;   // ふだんの攻撃は探さない（予約だけを見る）
		b.set_unit_skill_sealed(a, true);
		int hits = 0;
		for (int i = 0; i < 30; i++) { b.queue_person_skill(a, e); b.step(); hits += count_events(b, EV_HIT, a); }
		CHECK(hits == 0 && b.scripted_casts.empty(), "予約：封じた人は予約の技を出さない（予約はその刻みで捨てる）");
		b.set_unit_skill_sealed(a, false);
		b.queue_person_skill(a, e);
		b.step();
		CHECK(count_events(b, EV_HIT, a) == 1, "予約：外すと次の刻みに予約の技を出す");
	}
	// ---- 5. 倒れたときの技（queue_defeated_skill） ----
	{
		Battle b; map(b);
		UnitType burst = idle_type(); burst.atk = 10; burst.ranged = true; burst.reach = 8; burst.cooldown = 100;
		burst.area_burst.windup = 1.0; burst.area_burst.radius = 2;
		const int tb = b.add_unit_type(burst);
		const int ti = b.add_unit_type(idle_type());
		b.begin(5);
		b.enable_defeated_skills();   // begin が切るので、その後で入れる
		const int c = leader(b, 0, tb, Vec2(10, 10));
		leader(b, 0, ti, Vec2(5, 5));
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		b.set_unit_skill_sealed(c, true);
		CHECK(b.adjust_hp(c, -1000) < 0 && !b.units[c].alive && b.units[c].defeat_anchor, "倒れたとき：adjust_hp で倒れると倒れた地点が使える");
		CHECK(b.set_unit_skill_sealed(c, true) && b.units[c].skill_sealed, "封印：倒れた人にも付けられる");
		bool started = false;
		for (int i = 0; i < 10; i++) {
			b.queue_defeated_skill(c, -1, Vec2(13, 10), -1);
			b.step();
			started |= b.units[c].area_burst.start_tick >= 0;
		}
		CHECK(!started, "倒れたとき：封じた人は倒れたときの技を出さない");
		b.set_unit_skill_sealed(c, false);
		b.queue_defeated_skill(c, -1, Vec2(13, 10), -1);
		b.step();
		CHECK(b.units[c].area_burst.start_tick == b.tick, "倒れたとき：外すと次の刻みに倒れたときの技を出す");
	}
	// ---- 6. 途中保存：封印は入らず、バイト列は変わらない。版29のまま ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type());
		b.begin(6);
		const int a = leader(b, 0, ti, Vec2(10, 10));
		leader(b, 1, ti, Vec2(20, 20));
		b.finish_setup();
		b.set_unit_person(a, 3);   // 人材の番号があると版29で保存する
		b.step();
		const std::vector<uint8_t> plain = b.capture_checkpoint();
		b.set_unit_skill_sealed(a, true);
		const std::vector<uint8_t> sealed = b.capture_checkpoint();
		CHECK(!plain.empty() && plain == sealed, "途中保存：封印の有無でバイト列が変わらない");
		uint32_t version = 0;
		if (plain.size() >= 8) std::memcpy(&version, plain.data() + 4, 4);
		CHECK(version == 29, "途中保存：版は29のまま");
		CHECK(b.restore_checkpoint(sealed.data(), sealed.size()) && !b.units[a].skill_sealed, "途中保存：復元すると封印は外れる");
	}
	// ---- 7. adjust_hp：増減・最大で止まる・0 を返す場合 ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type(100));
		b.begin(7);
		const int a = leader(b, 0, ti, Vec2(10, 10));
		const int e = leader(b, 1, ti, Vec2(20, 20));
		b.finish_setup();
		b.step();
		CHECK(b.adjust_hp(a, -30) == -30 && b.units[a].hp == 70, "体力：減らす");
		CHECK(b.adjust_hp(a, 10) == 10 && b.units[a].hp == 80, "体力：増やす");
		CHECK(b.adjust_hp(a, 500) == 20 && b.units[a].hp == 100, "体力：最大で止まる");
		CHECK(b.adjust_hp(a, 5) == 0 && b.units[a].hp == 100, "体力：最大のときの回復は 0");
		CHECK(b.adjust_hp(-1, -10) == 0 && b.adjust_hp((int)b.units.size(), -10) == 0, "体力：範囲外は 0");
		CHECK(b.adjust_hp(a, std::numeric_limits<float>::quiet_NaN()) == 0 &&
				b.adjust_hp(a, -std::numeric_limits<float>::infinity()) == 0 && b.units[a].hp == 100, "体力：非有限の量は 0");
		b.events.clear();
		CHECK(b.adjust_hp(e, -100) == -100 && !b.units[e].alive && b.units[e].hp == 0, "体力：0 で倒れる");
		CHECK(count_events(b, EV_DEATH, e) == 1 && b.events.size() == 1, "体力：倒れた知らせ（EV_DEATH）が1つだけ");
		CHECK(b.adjust_hp(e, 50) == 0 && b.adjust_hp(e, -50) == 0 && !b.units[e].alive, "体力：倒れた人は 0（生き返らない）");
		CHECK(b.winner == -1, "体力：勝敗は次の刻みの計算で決まる");
		b.step();
		CHECK(b.winner == 0, "体力：次の刻みで勝敗が決まる");
		CHECK(b.adjust_hp(a, -10) == 0 && b.units[a].hp == 100, "体力：勝敗の後は 0");
	}
	// ---- 8. adjust_hp で倒れたときの後始末は、刻みの中で倒れたときと同じ ----
	{
		struct Out { int promote_leader = -1, squad_leader = -1, summon_alive = -1, deaths = 0; bool anchor = false, queued = false, sq2_alive = true; };
		auto run = [](bool in_tick) {
			Battle b; map(b);
			EffectDef doom; doom.stack = 0; doom.max_stacks = 1; doom.duration_ticks = 100; doom.period_ticks = 1; doom.hp_per_period = -1000;
			const int ed = b.add_effect_def(doom);
			const int ti = b.add_unit_type(idle_type(100));
			UnitType burst = idle_type(100); burst.ranged = true; burst.reach = 8; burst.area_burst.windup = 1.0; burst.area_burst.radius = 2;
			const int tb = b.add_unit_type(burst);
			b.begin(8);
			b.enable_defeated_skills();
			const int lead = leader(b, 0, tb, Vec2(10, 10));
			const int s = b.units[lead].squad;
			b.add_troops(s, {ti, ti});
			const int summoner = leader(b, 0, ti, Vec2(5, 20));
			const int minion = b.add_unit(b.squads[b.units[summoner].squad], ti, Vec2(6, 20), summoner);
			b.units[summoner].summon_alive = 1;
			const int lonely = leader(b, 0, ti, Vec2(20, 5));   // 1人だけの部隊（倒れると部隊が全滅）
			leader(b, 1, ti, Vec2(28, 28));
			b.finish_setup();
			Out o;
			int deaths = 0;
			if (in_tick) {
				for (int id : {lead, minion, lonely}) b.apply_effect(id, ed, 1);
				for (int i = 0; i < 40 && b.units[lead].alive; i++) { b.step(); deaths += count_events(b, EV_DEATH, -1); }
			} else {
				b.step();
				b.events.clear();
				for (int id : {lead, minion, lonely}) b.adjust_hp(id, -1000);
				deaths = count_events(b, EV_DEATH, -1);
			}
			o.deaths = deaths;
			o.anchor = b.units[lead].defeat_anchor;
			o.summon_alive = b.units[summoner].summon_alive;
			b.queue_defeated_skill(lead, -1, Vec2(13, 10), -1);
			o.queued = !b.scripted_casts.empty();
			b.scripted_casts.clear();
			b.step();
			for (const Event &e : b.events) if (e.type == EV_PROMOTE && e.a == s) o.promote_leader = e.b;
			o.squad_leader = b.squads[s].leader;
			o.sq2_alive = b.squads[b.units[lonely].squad].alive;
			return o;
		};
		const Out in = run(true), out = run(false);
		CHECK(in.deaths == 3 && out.deaths == 3, "後始末：倒れた知らせは1人1つ（刻みの中・外とも）");
		CHECK(in.anchor && out.anchor, "後始末：倒れた地点が使える（刻みの中・外とも）");
		CHECK(in.queued && out.queued, "後始末：倒れたときの技を予約できる（刻みの中・外とも）");
		CHECK(in.summon_alive == 0 && out.summon_alive == 0, "後始末：召喚の数が減る（刻みの中・外とも）");
		CHECK(in.promote_leader >= 0 && in.promote_leader == out.promote_leader && in.squad_leader == out.squad_leader,
				"後始末：次の刻みで同じ兵が隊長を継ぐ");
		CHECK(!in.sq2_alive && !out.sq2_alive, "後始末：1人だけの部隊は次の刻みで全滅になる");
	}
	std::printf(fails == 0 ? "ALL OK\n" : "FAILED %d\n", fails);
	return fails == 0 ? 0 : 1;
}
