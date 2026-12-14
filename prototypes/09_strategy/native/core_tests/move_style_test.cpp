// 動き方の型（move_style、#1813）の試験。ex（今の動き）は何も変えず、classic（原作の動き、解析資料 §22）は
// 隊長が遠くから撃っていても部隊ごと進み、近接の兵は自分で敵を追い、射撃の兵は近づかれると下がることを確かめる。
// 組み立て：cd native/core && g++ -std=c++17 -O2 -fno-fast-math -ffp-contract=off -I. ../core_tests/move_style_test.cpp battle_*.cpp classic_core.cpp -o /tmp/ms && /tmp/ms
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <cmath>
#include <cstring>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

struct Layout { int ours = -1, foes = -1, leader = -1; std::vector<int> blades, bows; };

// 隊長（射程 10 マスの射撃）＋近接の兵 3＋射撃の兵 2 と、その場を守る敵の部隊（近接 4）。
static Layout setup(Battle &b, int style, bool bows_escape = false, bool keep_form = false) {
	const int W = 40, H = 24;
	b.set_map(W, H, std::vector<int>(W * H, 0), std::vector<uint8_t>(W * H, 1), std::vector<int>(W * H, 10),
			std::vector<uint32_t>(W * H, 0));
	UnitType caster; caster.hp = 400; caster.atk = 6; caster.ranged = true; caster.reach = 10; caster.cooldown = 1.5f;
	caster.speed = 1.2f; caster.radius = 0.4f;
	UnitType blade; blade.hp = 120; blade.atk = 8; blade.reach = 0.3f; blade.cooldown = 1; blade.speed = 1.4f; blade.radius = 0.35f;
	UnitType bow; bow.hp = 80; bow.atk = 5; bow.ranged = true; bow.reach = 4; bow.cooldown = 1.2f; bow.speed = 1.3f; bow.radius = 0.35f;
	if (bows_escape) { bow.move_tuning.escape_range = 96; bow.move_tuning.escape_run = 64; }
	UnitType foe; foe.hp = 150; foe.atk = 5; foe.reach = 0.3f; foe.cooldown = 1; foe.speed = 1.2f; foe.radius = 0.35f;
	const int tc = b.add_unit_type(caster), tb = b.add_unit_type(blade), tw = b.add_unit_type(bow), tf = b.add_unit_type(foe);
	b.begin(1813);
	Layout l;
	l.ours = b.add_squad(0, tc, Vec2(4, 12), Vec2(1, 0));
	b.set_squad_move_style(l.ours, style, keep_form);
	b.add_troops(l.ours, {tb, tb, tb, tw, tw});
	l.foes = b.add_squad(1, tf, Vec2(30, 12), Vec2(-1, 0));
	b.set_squad_hold(l.foes, true);
	b.set_squad_move_style(l.foes, style, false);
	b.add_troops(l.foes, {tf, tf, tf, tf});
	b.finish_setup();
	l.leader = b.squads[l.ours].leader;
	for (int id : b.squads[l.ours].members) {
		if (b.units[id].type == tb) l.blades.push_back(id);
		if (b.units[id].type == tw) l.bows.push_back(id);
	}
	return l;
}

static float nearest_foe(const Battle &b, int u) {
	float best = 1e9f;
	for (const Unit &o : b.units) if (o.alive && o.team != b.units[u].team) best = std::min(best, b.units[u].pos.distance_to(o.pos));
	return best;
}

int main() {
	// ---- 1. 型の番号と既定 ----
	{
		Battle b; const Layout l = setup(b, MOVE_STYLE_EX);
		CHECK(b.squad_move_style(l.ours) == MOVE_STYLE_EX && b.squad_move_style(99) == -1, "既定の型は ex、範囲外は −1");
		CHECK(!b.set_squad_move_style(l.ours, MOVE_STYLE_COUNT, false) && !b.set_squad_move_style(-1, 0, false)
				&& b.squad_move_style(l.ours) == MOVE_STYLE_EX, "知らない型・範囲外の部隊は受け付けない");
	}
	// ---- 2. ex：隊長は射程の所で止まり、近接の兵は隊形のまま届かない（今の動きのまま） ----
	float ex_blade_gap = 0, ex_hp_lost = 0;
	{
		Battle b; const Layout l = setup(b, MOVE_STYLE_EX);
		for (const Unit &u : b.units) if (u.team == 1) ex_hp_lost += u.hp;
		for (int i = 0; i < 900; i++) b.step();
		for (const Unit &u : b.units) if (u.team == 1) ex_hp_lost -= std::max(0.0f, u.hp);
		for (int id : l.blades) ex_blade_gap = std::max(ex_blade_gap, nearest_foe(b, id));
		CHECK(nearest_foe(b, l.leader) > 9.0f, "ex：隊長は射程（10 マス）の所で止まる");
		CHECK(ex_blade_gap > 8.0f, "ex：近接の兵は敵から離れたまま（今の動き）");
		bool any_chase = false;
		for (const Unit &u : b.units) any_chase |= u.mv.chase || u.mv.escape;
		CHECK(!any_chase, "ex：classic の状態は使わない");
	}
	// ---- 3. classic：戦場全体の敵を狙い、部隊ごと進み、近接の兵が追って戦う ----
	{
		Battle b; const Layout l = setup(b, MOVE_STYLE_CLASSIC);
		b.step();
		CHECK(b.units[l.blades[0]].target >= 0, "classic：遠く（26 マス先）の敵も狙う（距離の上限なし）");
		bool chased = false;
		float foe_hp_before = 0, foe_hp_after = 0;
		for (const Unit &u : b.units) if (u.team == 1) foe_hp_before += u.hp;
		for (int i = 0; i < 900; i++) {
			b.step();
			for (int id : l.blades) chased |= b.units[id].mv.chase;
		}
		for (const Unit &u : b.units) if (u.team == 1) foe_hp_after += std::max(0.0f, u.hp);
		float gap = 0;
		for (int id : l.blades) if (b.units[id].alive) gap = std::max(gap, nearest_foe(b, id));
		CHECK(chased, "classic：近接の兵が隊列を離れて目標を追う");
		CHECK(gap < 3.0f, "classic：近接の兵は敵のそばまで行く");
		std::printf("  敵の体力の減り classic %.0f／ex %.0f\n", foe_hp_before - foe_hp_after, ex_hp_lost);
		CHECK(foe_hp_before - foe_hp_after > 2.0f * ex_hp_lost, "classic：ex の2倍より多く敵に当たる");
	}
	// ---- 4. classic：射撃の兵は escape_range より近づかれると下がる（書かなければ下がらない） ----
	{
		Battle b; const Layout l = setup(b, MOVE_STYLE_CLASSIC, true);
		bool escaped = false;
		for (int i = 0; i < 900 && !escaped; i++) {
			b.step();
			for (int id : l.bows) {
				const Unit &u = b.units[id];
				if (!u.mv.escape) continue;
				const Unit &o = b.units[u.target];
				// 下がる先は目標から離れる向き
				escaped = u.mv.escape_to.distance_to(o.pos) > u.pos.distance_to(o.pos);
			}
		}
		CHECK(escaped, "classic：近づかれた射撃の兵は目標から離れる向きへ下がる");
		Battle c; const Layout m = setup(c, MOVE_STYLE_CLASSIC, false);
		bool any = false;
		for (int i = 0; i < 600; i++) { c.step(); for (int id : m.bows) any |= c.units[id].mv.escape; }
		CHECK(!any, "classic：escape_range を書かない射撃の兵は下がらない（既定 0）");
	}
	// ---- 5. 途中保存：classic の状態は版35に入り、読み戻して続けると同じになる。ex だけの戦闘は今までの版のまま ----
	{
		Battle b; setup(b, MOVE_STYLE_CLASSIC, true);
		for (int i = 0; i < 400; i++) b.step();
		const std::vector<uint8_t> bytes = b.capture_checkpoint();
		uint32_t version = 0;
		if (bytes.size() >= 8) std::memcpy(&version, bytes.data() + 4, 4);
		Battle r; setup(r, MOVE_STYLE_EX);
		CHECK(version == 35 && r.restore_checkpoint(bytes.data(), bytes.size()), "classic の戦闘は版35で保存し、読み戻せる");
		CHECK(r.squad_move_style(0) == MOVE_STYLE_CLASSIC, "読み戻した部隊の型は classic");
		for (int i = 0; i < 300; i++) { b.step(); r.step(); }
		bool same_state = true;
		for (size_t i = 0; i < b.units.size(); i++) {
			same_state = same_state && b.units[i].mv.chase == r.units[i].mv.chase && b.units[i].mv.escape == r.units[i].mv.escape;
		}
		CHECK(r.checksum() == b.checksum() && same_state, "読み戻して続けると、続けた戦闘と同じ照合値・状態");
		Battle e; setup(e, MOVE_STYLE_EX);
		for (int i = 0; i < 10; i++) e.step();
		const std::vector<uint8_t> ex_bytes = e.capture_checkpoint();
		uint32_t ex_version = 0;
		if (ex_bytes.size() >= 8) std::memcpy(&ex_version, ex_bytes.data() + 4, 4);
		CHECK(ex_version < 35, "ex だけの戦闘は今までの版で保存する");
	}
	// ---- 6. keep_form：まとまっていない部隊は組み直し、まとまったら進み直す ----
	{
		Battle b; const Layout l = setup(b, MOVE_STYLE_CLASSIC, false, true);
		for (int id : b.squads[l.ours].members) {
			if (id != l.leader) b.units[id].pos = Vec2(4.0f + (float)(id % 3), 2.0f + (float)(id % 2));   // 隊長から遠くへ散らす
		}
		CHECK(!b.classic_cohesive(b.squads[l.ours]), "散らばった部隊はまとまっていない");
		bool regrouped = false, resumed = false;
		for (int i = 0; i < 600; i++) {
			b.step();
			if (b.squads[l.ours].mv.regroup) regrouped = true;
			else if (regrouped) resumed = true;
		}
		CHECK(regrouped && resumed, "keep_form：組み直してから、まとまったら進み直す");
		Battle c; const Layout m = setup(c, MOVE_STYLE_CLASSIC, false, false);
		for (int id : c.squads[m.ours].members) if (id != m.leader) c.units[id].pos = Vec2(4.0f, 2.0f);
		bool any = false;
		for (int i = 0; i < 300; i++) { c.step(); any |= c.squads[m.ours].mv.regroup; }
		CHECK(!any, "keep_form が無い部隊は組み直さない（原作どおり）");
	}
	// ---- 7. wake_range：目標がこれより遠い間は動かない ----
	{
		Battle b; const Layout l = setup(b, MOVE_STYLE_CLASSIC);
		for (int t = 0; t < (int)b.types.size(); t++) b.types[t].move_tuning.wake_range = 320;   // 10 マス
		const Vec2 start = b.units[l.leader].pos;
		for (int i = 0; i < 120; i++) b.step();
		CHECK(b.units[l.leader].pos.distance_to(start) < 0.01f && !b.units[l.leader].mv.woke,
				"wake_range：目標が 10 マスより遠い間、隊長は動かない");
	}
	// ---- 8. 召喚で新しくできた部隊は、呼んだ人の部隊の型を受け継ぐ ----
	{
		Battle b; const Layout l = setup(b, MOVE_STYLE_CLASSIC);
		std::vector<int> out;
		const int made = b.summon_units(l.leader, {b.units[l.blades[0]].type}, b.units[l.leader].pos + Vec2(1.5f, 0), false, 0, out);
		CHECK(made >= 0 && b.squad_move_style(made) == MOVE_STYLE_CLASSIC, "召喚した部隊は classic を受け継ぐ");
	}
	std::printf(fails == 0 ? "ALL OK\n" : "FAILED %d\n", fails);
	return fails == 0 ? 0 : 1;
}
