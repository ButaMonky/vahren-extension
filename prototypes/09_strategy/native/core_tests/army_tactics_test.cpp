// 軍の作戦（rules.vt.army_tactics、battle_army_tactics.cpp、2026-12-18）の試験。
//   作戦 1＝戦力が最小（最大）の敵の部隊に全部隊が集まる、作戦 2＝近い敵の部隊へ散らばる、作戦 3＝部隊の狙いを外し兵が1人で追う、
//   切っていれば今までどおり、原作のコマの換算（frames_per_sec）を見直しの間隔に使うこと、を確かめる。
// 組み立て：cd native/core && g++ -std=c++17 -O2 -fno-fast-math -ffp-contract=off -I. ../core_tests/army_tactics_test.cpp battle_*.cpp classic_core.cpp -o /tmp/at && /tmp/at
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <cmath>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

struct Field { std::vector<int> mine, foes; };

// 自軍（陣営 0、CPU）の部隊 mine_n と、敵（陣営 1、その場を守る）の部隊 3 つ（戦力 10・50・100）。
//   mode：1 か 2 に決まるように btl_battlemode を選び、作戦が切り替わらないよう L・U を極端にする。3 は L を大きくして作戦 3 へ。
static Field setup(Battle &b, int mode, int mine_n = 3, bool tactics = true) {
	const int W = 60, H = 40;
	b.set_map(W, H, std::vector<int>(W * H, 0), std::vector<uint8_t>(W * H, 1), std::vector<int>(W * H, 10),
			std::vector<uint32_t>(W * H, 0));
	b.rules.vt.army_tactics = tactics;
	b.rules.vt.army_kosen = 0.0f;   // くじの境目を btl_battlemode だけにする
	b.rules.vt.army_raidback = 0.0f;
	if (mode == 1) { b.rules.vt.army_battlemode = 1000.0f; b.rules.vt.army_chargemode = -1e6f; b.rules.vt.army_attackmode = -1e6f; }
	if (mode == 2) { b.rules.vt.army_battlemode = -1.0f; b.rules.vt.army_chargemode = -1e6f; b.rules.vt.army_attackmode = 1e6f; }
	if (mode == 3) { b.rules.vt.army_battlemode = 1000.0f; b.rules.vt.army_chargemode = 1e6f; b.rules.vt.army_attackmode = 1e6f; }
	UnitType blade; blade.hp = 300; blade.atk = 1; blade.reach = 0.3f; blade.cooldown = 1; blade.speed = 1.4f; blade.radius = 0.35f;
	blade.army_strength = 10;
	UnitType f10 = blade, f50 = blade, f100 = blade;
	f50.army_strength = 50; f100.army_strength = 100;
	const int tb = b.add_unit_type(blade), t10 = b.add_unit_type(f10), t50 = b.add_unit_type(f50), t100 = b.add_unit_type(f100);
	b.begin(1218);
	Field f;
	for (int i = 0; i < mine_n; i++) {
		const int s = b.add_squad(0, tb, Vec2(4, 8 + i * 12), Vec2(1, 0));
		b.set_squad_move_style(s, MOVE_STYLE_CLASSIC, false);
		b.add_troops(s, {tb, tb});
		f.mine.push_back(s);
	}
	const int types[3] = {t50, t10, t100};   // 真ん中の列が一番弱い
	for (int i = 0; i < 3; i++) {
		const int s = b.add_squad(1, types[i], Vec2(50, 8 + i * 12), Vec2(-1, 0));
		b.set_squad_hold(s, true);
		b.set_squad_move_style(s, MOVE_STYLE_CLASSIC, false);
		b.add_troops(s, {types[i], types[i]});
		f.foes.push_back(s);
	}
	b.finish_setup();
	return f;
}

static int target_squad(const Battle &b, int squad) {
	const int t = b.squads[squad].mv.target;
	return t >= 0 ? b.units[t].squad : -1;
}

int main() {
	{   // 切っていれば作戦は動かない（今までの原作の動き）
		Battle b; setup(b, 1, 3, false);
		b.step();
		CHECK(b.army_mode[0] == 0, "army_tactics を切れば作戦は 0 のまま");
	}
	{   // 作戦 1・弱い方：kosen 0 なら B1＝battlemode なので「強い方」は選ばれず、戦力の合計が最小の部隊に全部隊が向かう
		Battle b; const Field f = setup(b, 1);
		b.step();
		CHECK(b.army_mode[0] == 1, "battlemode が大きいと最初の見直しで作戦 1");
		bool all = true;
		for (int s : f.mine) all = all && target_squad(b, s) == f.foes[1];
		CHECK(all, "作戦 1（弱い方）：全部隊が一番弱い敵の部隊を狙う");
	}
	{   // 作戦 1・強い方：battlemode を負にすると B1 < 0 なので必ず「強い方」
		Battle b; const Field f = setup(b, 1);
		b.rules.vt.army_battlemode = -1.0f;   // 作戦 0 → 2 になってしまうので、作戦 1 を直接回す
		b.army_mode[0] = 1;
		b.step();
		bool all = true;
		for (int s : f.mine) all = all && target_squad(b, s) == f.foes[2];
		CHECK(all, "作戦 1（強い方）：全部隊が一番強い敵の部隊を狙う");
	}
	{   // 作戦 2：3 部隊がそれぞれ別の敵の部隊を狙う（敵も 3 つ）。敵が尽きるまで同じ敵を選ばない。
		Battle b; const Field f = setup(b, 2);
		b.step();
		CHECK(b.army_mode[0] == 2, "battlemode が負なら最初の見直しで作戦 2");
		bool seen[3] = {false, false, false};
		bool spread = true;
		for (int s : f.mine) {
			const int t = target_squad(b, s);
			int k = -1;
			for (int i = 0; i < 3; i++) if (f.foes[i] == t) k = i;
			if (k < 0 || seen[k]) spread = false;
			else seen[k] = true;
		}
		CHECK(spread, "作戦 2：3 部隊が 3 つの敵の部隊に1つずつ散らばる");
	}
	{   // 作戦 2・敵より多い部隊：4 部隊なら、敵が尽きた後は最初から選び直す（全部隊が狙いを持つ）
		Battle b; const Field f = setup(b, 2, 4);
		b.step();
		bool all = true;
		for (int s : f.mine) all = all && target_squad(b, s) >= 0;
		CHECK(all, "作戦 2：敵の部隊より多くても全部隊が狙いを持つ");
	}
	{   // 作戦 3：L が大きいと 1 → 3 に移り、部隊の狙いが外れ、兵が1人で敵を追う
		Battle b; const Field f = setup(b, 3);
		b.step();
		CHECK(b.army_mode[0] == 3, "戦力の比が L より小さいと作戦 3 へ移る");
		bool cleared = true;
		for (int s : f.mine) cleared = cleared && b.squads[s].mv.target < 0 && b.squads[s].order == ORDER_NONE;
		CHECK(cleared, "作戦 3：部隊の狙いと命令を外す");
		const int blade = b.squads[f.mine[0]].members.back();
		const Vec2 start = b.units[blade].pos;
		for (int i = 0; i < 120; i++) b.step();
		CHECK(b.units[blade].mv.chase && b.units[blade].pos.x > start.x + 2.0f, "作戦 3：兵は遠い敵でも1人で追う");
	}
	{   // 見直しの間隔：200 コマ・1 秒 25 コマ・30 刻み/秒なら 240 刻みごと。classic_ticks も 25 コマで換算する。
		Battle b; setup(b, 2);
		b.rules.vt.frames_per_sec = 25.0f;
		b.rules.vt.army_review_frames = 200.0f;
		CHECK(b.classic_ticks(100.0f) == b.rules.tick_rate * 4, "classic_ticks：25 コマの作品では 100 コマ＝4 秒");
		b.army_mode[0] = 1;   // 作戦 1 で、2 回目の見直しまで作戦 2 の割り当てにならないことを見る
		b.rules.vt.army_battlemode = 1000.0f;
		b.step();
		const int first = b.squads[0].mv.target;
		b.army_mode[0] = 2;
		bool same = true;
		for (int i = 0; i < 238; i++) { b.step(); same = same && (b.squads[0].mv.target == first || b.squads[0].mv.target < 0); }
		CHECK(same, "次の見直しまで部隊の狙いを変えない");
		b.army_mode[0] = 1;
		b.rules.vt.army_battlemode = -1.0f;   // 2 回目の見直し（241 刻み目）は作戦 1 の強い方：一番強い部隊へ
		b.step(); b.step();
		CHECK(b.tick == 241 && b.units[b.squads[0].mv.target].squad == 5, "240 刻み後の見直しで狙いが変わる");
	}
	{   // btl_raidback の印：近接の部隊は、戦力の合計でなく魔法の兵の戦力が最小（弱い方）の部隊を狙う
		Battle b; Field f = setup(b, 1);
		b.army_raid[0] = true;
		b.army_mode[0] = 1;
		b.step();
		CHECK(target_squad(b, f.mine[0]) == f.foes[0], "印があると近接の部隊は魔法の兵の戦力で選ぶ（全部 0 なら先頭の部隊）");
	}
	{   // 撤退中の陣営は作戦を見直さない
		Battle b; setup(b, 2);
		b.army_retreating[0] = true;
		b.step();
		CHECK(b.army_mode[0] == 0, "全軍の撤退中は作戦を見直さない");
	}
	{   // 進み方（②）：狙いの位置に隊列の枠を作り、兵それぞれが自分の枠へ自分の速さで歩く（速い兵が先に進む）
		Battle b;
		const int W = 60, H = 30;
		b.set_map(W, H, std::vector<int>(W * H, 0), std::vector<uint8_t>(W * H, 1), std::vector<int>(W * H, 10),
				std::vector<uint32_t>(W * H, 0));
		b.rules.vt.army_tactics = true;
		b.rules.vt.army_kosen = 0.0f;
		b.rules.vt.army_battlemode = 1000.0f; b.rules.vt.army_chargemode = -1e6f; b.rules.vt.army_attackmode = -1e6f;
		UnitType slow; slow.hp = 300; slow.atk = 1; slow.reach = 0.3f; slow.cooldown = 1; slow.speed = 1.0f; slow.radius = 0.35f;
		UnitType fast = slow; fast.speed = 3.0f;
		const int ts = b.add_unit_type(slow), tf = b.add_unit_type(fast);
		b.begin(7);
		const int me = b.add_squad(0, ts, Vec2(4, 15), Vec2(1, 0));
		b.set_squad_move_style(me, MOVE_STYLE_CLASSIC, false);
		b.add_troops(me, {ts, tf});
		const int foe = b.add_squad(1, ts, Vec2(50, 15), Vec2(-1, 0));
		b.set_squad_hold(foe, true);
		b.set_squad_move_style(foe, MOVE_STYLE_CLASSIC, false);
		b.finish_setup();
		b.step();
		const Squad &sq = b.squads[me];
		bool all_march = true;
		for (int id : sq.members) all_march = all_march && b.units[id].mv.marching && b.units[id].mv.march_goal.x > 40.0f;
		CHECK(all_march, "進み方：隊長も兵も、狙いの近くの自分の枠へ歩き始める");
		int slow_id = -1, fast_id = -1;
		for (int id : sq.members) {
			if (id == sq.leader) continue;
			if (b.units[id].type == ts) slow_id = id; else fast_id = id;
		}
		const float slow_x = b.units[slow_id].pos.x, fast_x = b.units[fast_id].pos.x;
		for (int i = 0; i < 150; i++) b.step();
		CHECK(b.units[fast_id].pos.x - fast_x > (b.units[slow_id].pos.x - slow_x) * 2.0f, "進み方：速い兵は遅い兵より先に進む（列が伸びる）");
	}
	{   // 着いたら次の命令まで立って待つ／道が無い兵は隊列に付いて行く
		Battle b;
		const int W = 60, H = 30;
		std::vector<uint8_t> walk(W * H, 1);
		for (int y = 0; y < H; y++) for (int x = 30; x < 36; x++) walk[y * W + x] = 0;   // 縦の壁（向こうへは行けない）
		b.set_map(W, H, std::vector<int>(W * H, 0), walk, std::vector<int>(W * H, 10), std::vector<uint32_t>(W * H, 0));
		b.rules.vt.army_tactics = true;
		b.rules.vt.army_kosen = 0.0f;
		b.rules.vt.army_battlemode = 1000.0f; b.rules.vt.army_chargemode = -1e6f; b.rules.vt.army_attackmode = -1e6f;
		UnitType t; t.hp = 300; t.atk = 1; t.reach = 0.3f; t.cooldown = 1; t.speed = 2.0f; t.radius = 0.35f;
		const int tt = b.add_unit_type(t);
		b.rules.vt.army_review_frames = 1e6f;   // 見直しで命令し直さない（この試験は進み方だけを見る）
		b.begin(9);
		b.move_params.classic.order_delay_frames = 1;   // 最初の命令をすぐ出す
		const int me = b.add_squad(0, tt, Vec2(4, 15), Vec2(1, 0));
		b.set_squad_move_style(me, MOVE_STYLE_CLASSIC, false);
		b.add_troops(me, {tt, tt});
		const int foe = b.add_squad(1, tt, Vec2(55, 15), Vec2(-1, 0));
		b.set_squad_hold(foe, true);
		b.set_squad_move_style(foe, MOVE_STYLE_CLASSIC, false);
		b.finish_setup();
		for (int i = 0; i < 10; i++) b.step();   // 最初の命令（待ち R(0,100) コマ）を済ませる
		Squad &sq = b.squads[me];
		b.army_march(sq, Vec2(20, 15), Vec2(1, 0));   // 壁の手前へ歩かせる
		for (int i = 0; i < 500; i++) b.step();
		const Unit &L = b.units[sq.leader];
		CHECK(!L.mv.marching && L.mv.march_waiting, "進み方：枠に着いたら待つ印が付く");
		const Vec2 p0 = L.pos;
		for (int i = 0; i < 20; i++) b.step();
		CHECK(b.units[sq.leader].pos.distance_to(p0) < 0.05f, "進み方：着いた後は次の命令まで立って待つ");
		// 枠が壁の向こう（道が無い）なら、その兵は枠へ歩かず待つ印も付かない＝隊列に付いて行く
		b.army_march(sq, Vec2(45, 15), Vec2(1, 0));
		bool none = true;
		for (int id : sq.members) if (id != sq.leader) none = none && !b.units[id].mv.marching && !b.units[id].mv.march_waiting;
		CHECK(none, "進み方：道が見つからない兵は枠へ歩かず、隊列に付いて行く");
	}
	{   // 隊列の枠の並べ方（原作 0x5699C0）
		const std::vector<Vec2> o = Battle::army_form_offsets(std::vector<float>(5, 1.0f), 3);
		const bool front = o[0].x == 0 && o[0].y == 0 && o[1].x == 0 && o[1].y == 1 && o[2].x == 0 && o[2].y == -1;
		const bool back = o[3].x == -1 && o[3].y == 0.5f && o[4].x == -1 && o[4].y == -0.5f;
		CHECK(front, "隊列：1 列目は真ん中・右・左の順");
		CHECK(back, "隊列：残りが列の数より少なく空きが奇数なら半分ずらす");
		Battle b;
		CHECK(b.army_form_columns(5) == 3 && b.army_form_columns(9) == 3 && b.army_form_columns(10) == 4 && b.army_form_columns(1) == 1,
				"隊列：列の数は人数の平方根の切り上げ");
	}
	std::printf(fails ? "失敗 %d\n" : "全部成功\n", fails);
	return fails ? 1 : 0;
}
