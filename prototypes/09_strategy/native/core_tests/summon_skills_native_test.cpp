// 召喚 SA（BATTLE-SUMMON-SKILLS.md §7・§12 SA、#1717）の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/summon_skills_native_test.cpp battle_*.cpp classic_core.cpp -o /tmp/ss && /tmp/ss
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 1. summon_units：中心の近くに出る。join で使い手の部隊の兵になり隊列が並び直る。summon_source・summon_alive。勝敗の後は -1。
//    今の召喚の出る場所は前と同じ探し方（試験の中に前の関数の写しを置いて比べる）。
// 2. deferred：溜めの後に EV_SUMMON_DUE が1つ出てユニットは増えない。
// 3. dismiss_unit：EV_DEATH が無く、summon_alive が減り、隊長なら次の人が隊長になる。
// 4. untargetable：自動の狙い・台本の狙い・敵側の対象選びに入らない。範囲の技は当たる。味方の対象選びには入る。外れたら狙われる。
// 5. origins・same_origin_of の絞り込み。origin・leash・cpu_always は途中保存のバイト列に入らない（版は変わらない）。
// 6. leash：半径の外では戻り、中では戦い、つないだ先が倒れたら外れる。
// 7. begin の後に足した型で transform_unit・summon_units ができ、途中保存を往復できる。rng_index は同じ種で同じ。
// 7b. 足す前に取った保存へ戻せる（型の並びが今の先頭と同じとき）。型の多い保存・並びの違う保存は読まない。
// 8. 中立（team 2）：summon_units で出る。deploy_reserve は team 2 を拒む。cpu_always で auto_team[2] が偽でも動き、
//    地図に置いた team 2 の部隊は動かない。勝敗に数えない。青から見て敵。join で陣営違い・team 3 は -1。
// （9. 発動条件の7つ目の引数は tests/check_summon_native_bind.gd。10. 既存の core_tests と照合値は別に流す）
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

static UnitType walker(float hp = 100) {
	UnitType t = idle_type(hp); t.speed = 3; t.atk = 5; t.cooldown = 0.5f; t.reach = 0.6f;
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

static uint32_t version_of(const std::vector<uint8_t> &bytes) {
	uint32_t v = 0;
	if (bytes.size() >= 8) std::memcpy(&v, bytes.data() + 4, 4);
	return v;
}

// 変更前の summon_positions の写し（今の召喚の場所が変わらないことを比べる）。
static std::vector<Vec2> old_positions(const Battle &b, const Unit &source, const UnitType &child, int count) {
	std::vector<Vec2> spots;
	const int cx = (int)std::floor(source.pos.x), cy = (int)std::floor(source.pos.y);
	const int mt = child.fly ? 1 : (b.layer(child.mt) != nullptr ? child.mt : 0);
	for (int ring = 1; ring <= 3; ring++) {
		for (int y = std::max(0, cy - ring); y <= std::min(b.H - 1, cy + ring); y++) {
			for (int x = std::max(0, cx - ring); x <= std::min(b.W - 1, cx + ring); x++) {
				if (std::max(std::abs(x - cx), std::abs(y - cy)) != ring) continue;
				const int cell = y * b.W + x;
				if (b.walk[cell] == 2 || !b.walkable(cell, mt) ||
						(!child.fly && cell < (int)b.gate_team.size() && b.gate_team[cell] >= 0 && b.gate_team[cell] != source.team)) continue;
				const Vec2 p(x + 0.5f, y + 0.5f);
				const bool occupied = std::any_of(b.units.begin(), b.units.end(), [&](const Unit &u) {
					const float radius = u.radius + child.radius;
					return u.alive && (u.pos - p).length_sq() < radius * radius;
				});
				if (occupied || std::any_of(spots.begin(), spots.end(), [&](Vec2 spot) {
						return (spot - p).length_sq() < 4 * child.radius * child.radius;
					})) continue;
				spots.push_back(p);
				if ((int)spots.size() == count) return spots;
			}
		}
	}
	return spots;
}

static bool same_spots(const std::vector<Vec2> &a, const std::vector<Vec2> &b) {
	if (a.size() != b.size()) return false;
	for (size_t i = 0; i < a.size(); i++) if (a[i].x != b[i].x || a[i].y != b[i].y) return false;
	return true;
}

int main() {
	// ---- 1. summon_units ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type(100));
		UnitType small = idle_type(50); small.radius = 0.4f;
		const int ts = b.add_unit_type(small);
		b.begin(3);
		const int a = leader(b, 0, ti, Vec2(5.5f, 5.5f));
		b.add_troops(b.units[a].squad, {ti});
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		std::vector<int> out;
		const int sq = b.summon_units(a, {ts, ts, ti}, Vec2(20.5f, 20.5f), false, 0, out);
		bool near = out.size() == 3;
		for (int id : out) near &= std::max(std::abs(b.units[id].pos.x - 20.5f), std::abs(b.units[id].pos.y - 20.5f)) <= 3.01f;
		CHECK(sq >= 0 && near, "summon_units：使い手から離れた中心のまわりに出る");
		CHECK(b.squads[sq].leader == out[0] && b.squads[sq].team == 0 && b.units[out[1]].squad == sq
				&& b.units[out[2]].type == ti, "summon_units：新しい部隊は先頭が隊長、並べた型の順");
		bool src = true;
		for (int id : out) src &= b.units[id].summon_source == a;
		CHECK(src && b.units[a].summon_alive == 3, "summon_units：summon_source と summon_alive が増える");
		const int own = b.units[a].squad;
		const size_t before = b.squads[own].members.size();
		std::vector<int> joined;
		const int js = b.summon_units(a, {ts, ts}, b.units[a].pos, true, 0, joined);
		bool slots_ok = js == own && b.squads[own].members.size() == before + 2;
		std::vector<Vec2> slots;
		for (int id : b.squads[own].members) if (id != a) slots.push_back(b.units[id].slot);
		const std::vector<Vec2> expect = b.formation((int)slots.size(), b.squads[own].form);
		slots_ok &= same_spots(slots, expect);
		CHECK(slots_ok && b.units[a].summon_alive == 5 && b.units[joined[0]].team == 0,
				"summon_units：join で使い手の部隊の兵になり、隊列が並び直る");
		std::vector<int> none;
		CHECK(b.summon_units(a, {99}, Vec2(10, 10), false, 0, none) == -1 && b.summon_units(77, {ts}, Vec2(10, 10), false, 0, none) == -1
				&& b.summon_units(a, {ts}, Vec2(-3, 10), false, 0, none) == -1 && none.empty(), "summon_units：型・使い手・中心が範囲外は -1");
		b.resolve_battle(0);
		CHECK(b.summon_units(a, {ts}, Vec2(10, 10), false, 0, none) == -1, "summon_units：勝敗の後は -1");
	}
	// ---- 1b. 今の召喚の場所は前と同じ探し方（障害物・ほかの人がいる所でも） ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type(100));
		UnitType child = idle_type(30); child.radius = 0.45f;
		const int tc = b.add_unit_type(child);
		b.begin(4);
		const int a = leader(b, 0, ti, Vec2(10.3f, 10.6f));
		leader(b, 0, ti, Vec2(11.5f, 10.5f));
		leader(b, 1, ti, Vec2(9.5f, 12.5f));
		const int edge = leader(b, 0, ti, Vec2(0.5f, 0.5f));
		b.walk[9 * W + 10] = 2;
		b.walk[11 * W + 11] = 0;
		b.finish_setup();
		bool same = true;
		for (int n : {1, 4, 12, 40}) {
			same &= same_spots(b.summon_positions(b.units[a], b.types[tc], n), old_positions(b, b.units[a], b.types[tc], n));
			same &= same_spots(b.summon_positions(b.units[edge], b.types[tc], n), old_positions(b, b.units[edge], b.types[tc], n));
		}
		CHECK(same, "今の召喚：場所の探し方が前と同じ");
	}
	// ---- 1c. 今の召喚の技（deferred 無し）は今まで通り部隊を足す ----
	{
		Battle b; map(b);
		const int tchild = b.add_unit_type(idle_type(10));
		UnitType c = idle_type(100000); c.ranged = true; c.reach = 8; c.cooldown = 0.2f;
		c.summon_wave.unit_type = tchild; c.summon_wave.count = 2; c.summon_wave.alive_cap = 2; c.summon_wave.windup = 0.1;
		const int tc = b.add_unit_type(c);
		const int ti = b.add_unit_type(idle_type(100000));
		b.begin(5);
		const int a = leader(b, 0, tc, Vec2(10, 10));
		leader(b, 1, ti, Vec2(14, 10));
		b.finish_setup();
		const size_t before = b.units.size();
		int due = 0;
		for (int i = 0; i < 60; i++) { b.step(); due += count_events(b, EV_SUMMON_DUE, -1); }
		CHECK(b.units.size() == before + 2 && b.units[a].summon_alive == 2 && due == 0, "今の召喚：deferred が無ければ今まで通り出る");
	}
	// ---- 2. deferred ----
	{
		Battle b; map(b);
		const int tchild = b.add_unit_type(idle_type(10));
		UnitType c = idle_type(100000); c.ranged = true; c.reach = 8; c.cooldown = 0.2f;
		c.summon_wave.unit_type = tchild; c.summon_wave.count = 2; c.summon_wave.alive_cap = 2; c.summon_wave.windup = 0.1;
		c.summon_wave.deferred = true;
		const int tc = b.add_unit_type(c);
		const int ti = b.add_unit_type(idle_type(100000));
		b.begin(5);
		const int a = leader(b, 0, tc, Vec2(10, 10));
		leader(b, 1, ti, Vec2(14, 10));
		b.finish_setup();
		const size_t before = b.units.size();
		int due = 0, first_tick = -1;
		bool fields = true;
		for (int i = 0; i < 12; i++) {
			b.step();
			for (const Event &e : b.events) {
				if (e.type != EV_SUMMON_DUE) continue;
				due++;
				if (first_tick < 0) first_tick = b.tick;
				fields &= e.a == a && e.cast_profile == tc;
			}
		}
		CHECK(due >= 1 && fields && b.units.size() == before && b.units[a].summon_alive == 0 && b.pending_summons == 0,
				"deferred：溜めの後に EV_SUMMON_DUE（使い手・技の型）が出て、ユニットは増えない");
		Battle once; map(once);
		once.add_unit_type(idle_type(10)); once.add_unit_type(c); once.add_unit_type(idle_type(100000));
		once.begin(5);
		const int oa = leader(once, 0, tc, Vec2(10, 10));
		leader(once, 1, ti, Vec2(14, 10));
		once.finish_setup();
		int per_tick_max = 0;
		for (int i = 0; i < 12; i++) { once.step(); per_tick_max = std::max(per_tick_max, count_events(once, EV_SUMMON_DUE, oa)); }
		CHECK(per_tick_max == 1, "deferred：1回の溜めで EV_SUMMON_DUE は1つ");
	}
	// ---- 3. dismiss_unit ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type(100));
		b.begin(6);
		const int a = leader(b, 0, ti, Vec2(5, 5));
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		std::vector<int> out;
		const int sq = b.summon_units(a, {ti, ti, ti}, Vec2(15, 15), false, 0, out);
		b.step();
		b.events.clear();
		CHECK(b.dismiss_unit(out[0]) && !b.units[out[0]].alive, "dismiss：外れる");
		CHECK(count_events(b, EV_DEATH, -1) == 0 && b.units[a].summon_alive == 2, "dismiss：EV_DEATH が無く、summon_alive が減る");
		CHECK(b.squads[sq].leader == out[1] && count_events(b, EV_PROMOTE, sq) == 1, "dismiss：隊長なら次の人が隊長になる");
		b.step();
		CHECK(count_events(b, EV_DEATH, out[0]) == 0, "dismiss：次の刻みにも倒れた知らせは出ない");
		CHECK(b.dismiss_unit(out[1]) && b.dismiss_unit(out[2]) && !b.squads[sq].alive && b.units[a].summon_alive == 0,
				"dismiss：全員外すと部隊も終わる");
		CHECK(!b.dismiss_unit(out[1]) && !b.dismiss_unit(-1) && !b.dismiss_unit(999), "dismiss：もう外れた人・範囲外は false");
	}
	// ---- 4. untargetable ----
	{
		Battle b; map(b);
		EffectDef hide; hide.untargetable = true; hide.stack = 2; hide.duration_ticks = 0;
		const int eh = b.add_effect_def(EffectDef());
		const int ev = b.add_effect_def(hide);
		CHECK(b.has_untargetable_defs, "狙われない：定義を足すと印が立つ");
		UnitType m = walker(100000); m.speed = 0;
		const int tm = b.add_unit_type(m);
		const int ti = b.add_unit_type(idle_type(100000));
		b.begin(7);
		const int atk = leader(b, 1, tm, Vec2(10, 10));
		const int hidden = leader(b, 0, ti, Vec2(10.8f, 10));
		const int mate = leader(b, 0, ti, Vec2(10, 12));
		b.finish_setup();
		b.apply_effect(hidden, ev, 1, true);
		b.build_grid();
		CHECK(b.untargetable(b.units[hidden]) && !b.untargetable(b.units[mate]), "狙われない：かかっている人だけ");
		CHECK(b.nearest_enemy(b.units[atk], 4.0f) == mate, "狙われない：自動の狙いに選ばない");
		TargetSpec enemy; enemy.side = SIDE_ENEMY; enemy.radius = 6;
		std::vector<int> picked;
		b.select_targets(b.units[atk], -1, enemy, b.units[atk].pos, Vec2(1, 0), picked, nullptr);
		CHECK(std::find(picked.begin(), picked.end(), hidden) == picked.end() && !picked.empty(), "狙われない：敵側の対象選びに入らない");
		TargetSpec ally; ally.side = SIDE_ALLY; ally.radius = 6;
		b.select_targets(b.units[mate], -1, ally, b.units[mate].pos, Vec2(1, 0), picked, nullptr);
		CHECK(std::find(picked.begin(), picked.end(), hidden) != picked.end(), "狙われない：味方の対象選び（補助・回復）には入る");
		b.queue_person_skill(atk, hidden);
		const float hp_before = b.units[hidden].hp;
		b.step();
		CHECK(count_events(b, EV_HIT, atk) == 0 || b.units[hidden].hp == hp_before, "狙われない：台本の狙いでも撃たない");
		const float area_before = b.units[hidden].hp;
		b.resolve_area_impact(b.units[atk], -1, b.units[hidden].pos, 1.0f);
		CHECK(b.units[hidden].hp < area_before, "狙われない：範囲の技には当たる");
		CHECK(b.remove_effect(hidden, ev), "狙われない：外せる");
		b.build_grid();
		CHECK(b.nearest_enemy(b.units[atk], 4.0f) == hidden, "狙われない：外れたら狙われる");
		CHECK(b.set_effect_def_untargetable(eh, true) && b.effect_defs[eh].untargetable && !b.set_effect_def_untargetable(9, true),
				"狙われない：後から印を付けられる（範囲外は false）");
	}
	// ---- 5. origins・same_origin_of、保存に入らない ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type(100));
		b.begin(8);
		const int a = leader(b, 0, ti, Vec2(10, 10));
		const int c1 = leader(b, 0, ti, Vec2(11, 10));
		const int c2 = leader(b, 1, ti, Vec2(12, 10));
		const int other = leader(b, 0, ti, Vec2(10, 11));
		const int plain = leader(b, 1, ti, Vec2(13, 10));
		b.finish_setup();
		b.step();
		const std::vector<uint8_t> before = b.capture_checkpoint();
		CHECK(b.set_unit_origin(a, 4) && b.set_unit_origin(c1, 4) && b.set_unit_origin(c2, 4) && b.set_unit_origin(other, 2)
				&& !b.set_unit_origin(a, -2) && !b.set_unit_origin(99, 1), "origin：付けられる（範囲外は false）");
		TargetSpec spec; spec.side = SIDE_BOTH; spec.radius = 10; spec.origins = {4};
		std::vector<int> picked;
		b.select_targets(b.units[a], -1, spec, b.units[a].pos, Vec2(1, 0), picked, nullptr);
		CHECK(picked == std::vector<int>({a, c1, c2}), "origins：同じ元の人材の本人と写しだけ");
		spec.origins = {2, 4};
		b.select_targets(b.units[a], -1, spec, b.units[a].pos, Vec2(1, 0), picked, nullptr);
		CHECK(picked == std::vector<int>({a, c1, c2, other}) && std::find(picked.begin(), picked.end(), plain) == picked.end(),
				"origins：複数の番号（元の人材の無い人は当たらない）");
		spec.origins.clear(); spec.same_origin_of = c1;
		b.select_targets(b.units[a], -1, spec, b.units[a].pos, Vec2(1, 0), picked, nullptr);
		CHECK(picked == std::vector<int>({a, c2}), "same_origin_of：その人以外の同じ人物");
		spec.same_origin_of = plain;
		b.select_targets(b.units[a], -1, spec, b.units[a].pos, Vec2(1, 0), picked, nullptr);
		CHECK(picked.empty(), "same_origin_of：元の人材の無い人なら誰もいない");
		TargetSpec script; script.side = SIDE_BOTH; script.radius = 10; script.origins = {4, 2};
		CHECK(b.select_for_script(a, script) == std::vector<int>({a, c1, c2, other}), "origins：並べていない番号も select_for_script で使える");
		CHECK(b.set_squad_leash(b.units[c1].squad, a, 3.0f) && b.set_squad_cpu_always(b.units[c2].squad, true)
				&& !b.set_squad_leash(99, a, 3) && !b.set_squad_leash(0, a, -1) && !b.set_squad_cpu_always(99, true),
				"leash・cpu_always：付けられる（範囲外は false）");
		const std::vector<uint8_t> after = b.capture_checkpoint();
		CHECK(before == after && version_of(after) == version_of(before), "途中保存：origin・leash・cpu_always はバイト列に入らない（版も同じ）");
		CHECK(b.restore_checkpoint(after.data(), after.size()) && b.units[a].origin == -1 && b.squads[b.units[c1].squad].leash_unit == -1
				&& !b.squads[b.units[c2].squad].cpu_always, "途中保存：読み込むと既定に戻る（GDScript が入れ直す）");
	}
	// ---- 6. leash ----
	{
		Battle b; map(b);
		b.auto_team[0] = true;
		const int ti = b.add_unit_type(idle_type(100000));
		const int tw = b.add_unit_type(walker(100000));
		b.begin(9);
		const int anchor = leader(b, 0, ti, Vec2(6, 6));
		b.squads[b.units[anchor].squad].hold = true;
		const int far_enemy = leader(b, 1, ti, Vec2(20, 6));
		std::vector<int> out;
		const int sq = b.summon_units(anchor, {tw}, Vec2(6, 6), false, 0, out);
		b.finish_setup();
		b.set_squad_leash(sq, anchor, 3.0f);
		for (int i = 0; i < 200; i++) b.step();
		const float d_in = (b.units[out[0]].pos - b.units[anchor].pos).length();
		CHECK(d_in <= 3.5f && b.units[far_enemy].hp == b.units[far_enemy].max_hp, "leash：遠い敵を追わず、半径の中にいる");
		b.units[out[0]].pos = Vec2(14, 6);
		bool returned = false;
		for (int i = 0; i < 200 && !returned; i++) {
			b.step();
			returned = (b.units[out[0]].pos - b.units[anchor].pos).length() <= 3.0f;
		}
		CHECK(returned, "leash：半径の外では戻る");
		const int near_enemy = leader(b, 1, ti, Vec2(8, 6));
		b.units[near_enemy].h = 0;
		b.next.resize(b.units.size(), -1);
		float hp0 = b.units[near_enemy].hp;
		for (int i = 0; i < 120; i++) b.step();
		CHECK(b.units[near_enemy].hp < hp0, "leash：半径の中の敵とは戦う");
		b.dismiss_unit(anchor);
		b.step();
		CHECK(b.squads[sq].leash_unit == -1, "leash：つないだ先が倒れたら外れる");
	}
	// ---- 7. begin の後に足した型、rng_index ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type(100));
		b.begin(10);
		const int a = leader(b, 0, ti, Vec2(10, 10));
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		b.step();
		const int late = b.add_unit_type(idle_type(321));
		CHECK(b.transform_unit(a, late) && b.units[a].max_hp == 321, "後から足した型：transform_unit できる");
		std::vector<int> out;
		CHECK(b.summon_units(a, {late}, Vec2(15, 15), false, 0, out) >= 0 && b.units[out[0]].type == late, "後から足した型：summon_units できる");
		b.step();
		const std::vector<uint8_t> saved = b.capture_checkpoint();
		b.step();
		CHECK(b.restore_checkpoint(saved.data(), saved.size()) && b.units[out[0]].type == late && (int)b.types.size() == 2,
				"後から足した型：途中保存を往復できる");
		Battle e;
		CHECK(e.restore_checkpoint(saved.data(), saved.size()) && e.units[a].type == late, "後から足した型：空の戦闘へも読める");
		Battle r1, r2; map(r1); map(r2);
		r1.begin(42); r2.begin(42);
		bool same = true, in_range = true;
		for (int i = 0; i < 50; i++) {
			const int x = r1.rng_index(7), y = r2.rng_index(7);
			same &= x == y;
			in_range &= x >= 0 && x < 7;
		}
		const Rng keep = r1.rng;
		CHECK(same && in_range, "rng_index：同じ種で同じ、0〜count-1");
		CHECK(r1.rng_index(0) == -1 && r1.rng_index(-3) == -1 && r1.rng.state == keep.state, "rng_index：count <= 0 は -1 で乱数を引かない");
	}
	// ---- 7b. 足す前の保存へ戻す（BATTLE-SUMMON-SKILLS §8・段階 S1：保存の型の並びが今の先頭と同じなら読める） ----
	{
		Battle b; map(b);
		const int ti = b.add_unit_type(idle_type(100));
		b.begin(11);
		const int a = leader(b, 0, ti, Vec2(10, 10));
		leader(b, 1, ti, Vec2(28, 28));
		b.finish_setup();
		b.step();
		const std::vector<uint8_t> before = b.capture_checkpoint();
		const int late = b.add_unit_type(idle_type(321));
		CHECK(b.transform_unit(a, late), "足す前の保存：足した型へ変える");
		b.step();
		const std::vector<uint8_t> after = b.capture_checkpoint();
		CHECK(b.restore_checkpoint(before.data(), before.size()) && b.units[a].type == ti && (int)b.types.size() == 2
				&& b.types[late].hp == 321.0f, "足す前の保存へ戻せる（型は消えず、ユニットは元の型）");
		CHECK(b.transform_unit(a, late) && b.units[a].max_hp == 321, "戻した後も足した型を使える");
		CHECK(b.restore_checkpoint(after.data(), after.size()) && b.units[a].type == late, "足した後の保存へも戻せる");
		Battle s; map(s);
		s.add_unit_type(idle_type(100));
		s.begin(11);
		leader(s, 0, ti, Vec2(10, 10));
		leader(s, 1, ti, Vec2(28, 28));
		s.finish_setup();
		CHECK(!s.restore_checkpoint(after.data(), after.size()), "型の少ない戦闘へ、型の多い保存は読まない");
		Battle d; map(d);
		d.add_unit_type(idle_type(100));
		d.begin(11);
		leader(d, 0, ti, Vec2(10, 10));
		leader(d, 1, ti, Vec2(28, 28));
		d.finish_setup();
		d.add_unit_type(idle_type(999));
		d.add_unit_type(idle_type(321));
		CHECK(!d.restore_checkpoint(after.data(), after.size()), "先頭の並びが違う型の保存は読まない");
	}
	// ---- 8. 中立（team 2）・cpu_always ----
	{
		Battle b; map(b);
		b.auto_team[0] = b.auto_team[1] = false;
		const int ti = b.add_unit_type(idle_type(100000));
		const int tw = b.add_unit_type(walker(100000));
		b.begin(11);
		const int a = leader(b, 0, ti, Vec2(4, 4));
		const int red = leader(b, 1, ti, Vec2(4, 20));
		const int map_neutral = leader(b, 2, tw, Vec2(26, 26));
		const Vec2 neutral_start = b.units[map_neutral].pos;
		b.finish_setup();
		std::vector<int> none;
		CHECK(b.deploy_reserve(2, tw, Vec2(10, 10), Vec2(1, 0), {}, 0, false) == -1, "中立：deploy_reserve は team 2 を拒む（今のまま）");
		CHECK(b.summon_units(a, {tw}, Vec2(10, 10), false, 3, none) == -1 && b.summon_units(a, {tw}, Vec2(10, 10), true, 2, none) == -1
				&& b.summon_units(a, {tw}, Vec2(10, 10), false, -1, none) == -1, "中立：team 3・負、join で陣営違いは -1");
		std::vector<int> out;
		const int sq = b.summon_units(a, {tw, tw}, Vec2(12, 12), false, 2, out);
		CHECK(sq >= 0 && b.squads[sq].team == 2 && b.units[out[0]].team == 2 && b.units[a].summon_alive == 2,
				"中立：team 2 の新しい部隊が出て、呼び手の数に入る");
		TargetSpec enemy; enemy.side = SIDE_ENEMY; enemy.radius = 40;
		std::vector<int> picked;
		b.select_targets(b.units[a], -1, enemy, b.units[a].pos, Vec2(1, 0), picked, nullptr);
		const bool blue_sees = std::find(picked.begin(), picked.end(), out[0]) != picked.end();
		b.select_targets(b.units[out[0]], -1, enemy, b.units[out[0]].pos, Vec2(1, 0), picked, nullptr);
		const bool neutral_sees = std::find(picked.begin(), picked.end(), a) != picked.end()
				&& std::find(picked.begin(), picked.end(), red) != picked.end()
				&& std::find(picked.begin(), picked.end(), map_neutral) == picked.end();
		CHECK(blue_sees && neutral_sees, "中立：青から見て中立は敵、中立から見て青・赤は敵（同じ team 2 は敵でない）");
		const std::vector<uint8_t> plain = b.capture_checkpoint();
		CHECK(b.set_squad_cpu_always(sq, true), "cpu_always：付けられる");
		CHECK(b.capture_checkpoint() == plain && !b.auto_team[2], "cpu_always：バイト列に入らず、auto_team[2] は偽のまま");
		const Vec2 start = b.units[out[0]].pos;
		for (int i = 0; i < 150; i++) b.step();
		const bool moved = (b.units[out[0]].pos - start).length() > 2.0f;
		const bool map_still = (b.units[map_neutral].pos - neutral_start).length() < 0.01f;
		CHECK(moved && map_still, "cpu_always：中立の召喚物は CPU で動き、地図の team 2 の部隊は動かない");
		Battle e; map(e);
		e.add_unit_type(idle_type(100000)); e.add_unit_type(walker(100000));
		e.begin(12);
		const int ea = leader(e, 0, ti, Vec2(4, 4));
		leader(e, 1, ti, Vec2(4, 20));
		e.finish_setup();
		std::vector<int> foe;
		const int fs = e.summon_units(ea, {tw}, Vec2(12, 12), false, 1, foe);
		const Vec2 fstart = e.units[foe[0]].pos;
		for (int i = 0; i < 150; i++) e.step();
		const bool still = (e.units[foe[0]].pos - fstart).length() < 0.01f;
		e.set_squad_cpu_always(fs, true);
		for (int i = 0; i < 150; i++) e.step();
		CHECK(still && (e.units[foe[0]].pos - fstart).length() > 2.0f, "cpu_always：敵の陣営（team 1）に出た部隊も動かせる");
		// 勝敗に中立を数えない
		Battle w; map(w);
		w.add_unit_type(idle_type(100)); w.add_unit_type(walker(100));
		w.begin(13);
		const int wa = leader(w, 0, ti, Vec2(4, 4));
		const int wr = leader(w, 1, ti, Vec2(4, 20));
		w.finish_setup();
		std::vector<int> n2;
		w.summon_units(wa, {tw}, Vec2(12, 12), false, 2, n2);
		w.adjust_hp(wr, -1000);
		w.step();
		CHECK(w.winner == 0 && w.units[n2[0]].alive, "中立：勝敗に数えない（赤が全滅すれば中立が残っていても青の勝ち）");
	}
	std::printf(fails == 0 ? "すべて合格\n" : "失敗 %d\n", fails);
	return fails == 0 ? 0 : 1;
}
