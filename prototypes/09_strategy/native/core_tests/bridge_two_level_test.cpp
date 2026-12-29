// #49 橋の上と下の足場（下を通れる橋）の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/bridge_two_level_test.cpp battle_*.cpp classic_core.cpp -o /tmp/bt && /tmp/bt
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 地図 24×16（地面の高さ 0）。y=7 の x=2〜21 に橋（両端は 5・10・15 の坂、x=5〜18 は高さ 20 で下を通れる）。
// 道探し（下をくぐる・上を渡る・下の面から出発）、歩き（lv の移り変わり）、近接と押し合い、橋が壊れたとき、途中保存を確かめる。
// 続き：弾の高さ（橋の下は地面から撃つ・橋の板が上と下の間の弾を止める）、下の面の区域、
//   近接の部隊が橋の上の敵の真下で立ち止まらない（兵が隊長の面まで歩く・行けない橋の上の敵は狙わない）。
// 続き：跳ね返り・貫通の弾は撃った時の高さと面を持つ（橋の下から撃てば地面の高さ・橋の上の兵には当たらない、
//   撃った人が動いても高さは変わらない、途中保存に入る）。
// 続き：原作式の矢（classic_core.cpp の弾）も同じ（橋の下から撃てば板の下を飛び橋の上の兵に当たらない・地面の低い壁に止められる、
//   橋の上から撃てば橋の下の兵に当たらない、撃った人が橋の下から出て途中保存から読み戻しても撃った時の高さ）。
//   変える前のコードで組むと（-DBEFORE_CLASSIC_STOP）、数を出すだけで確かめない（前と後の比べ用）。
// 続き：爆風も橋の上と下を分ける（#3117 の続き）。橋の下で爆発すると橋の上の兵には当たらず、橋の下と岸の兵には当たる。
//   橋の上で爆発（山なりの弾の着弾）すると橋の下の兵には当たらない。変える前のコードで組むと（-DBEFORE_BLAST）数を出すだけ。
#define private public
#include "battle_core.h"
#undef private
#include <cmath>
#include <cstdio>
#include <string>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 24, H = 16, Y = 7;

struct World {
	Battle b;
	int soldier = -1, archer = -1;
};

static bool g_no_ramp = false;   // 坂の無い橋（どこからも上がれない）にする
static int g_bridge_from = 2, g_bridge_to = 21;   // 橋の西の端・東の端

static int deck_height(int x) {
	if (x < g_bridge_from || x > g_bridge_to) return 0;
	if (g_no_ramp) return 20;
	const int from_end = std::min(x - 2, 21 - x);
	return from_end >= 3 ? 20 : 5 * (from_end + 1);
}

// 下の面を送る（x=from〜to、既定 5〜18。下は地面の高さ 0、歩ける）。skip_from〜skip_to は入れない
static void send_under(Battle &b, int skip_from = -1, int skip_to = -1, int from = 5, int to = 18) {
	std::vector<int> cells, heights, cost;
	std::vector<uint8_t> walk;
	std::vector<float> speed;
	for (int x = from; x <= to; x++) {
		cells.push_back(Y * W + x);
		heights.push_back(0);
		const bool open = !(x >= skip_from && x <= skip_to);
		walk.push_back(open ? 1 : 0); walk.push_back(0);
		cost.push_back(10); cost.push_back(10);
		speed.push_back(1.0f); speed.push_back(1.0f);
	}
	b.set_under_grid(cells, heights, 2, walk, cost, speed);
}

static void make(World &w, bool under) {
	std::vector<int> hts(W * H, 0);
	std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10);
	std::vector<uint32_t> te(W * H, 0);
	for (int x = 0; x < W; x++) hts[Y * W + x] = deck_height(x);
	w.b.set_map(W, H, hts, walk, mc, te);
	w.b.rules.damage_random = 0;
	UnitType s; s.hp = 100; s.atk = 10; s.reach = 0.6f; s.speed = 2.0f; s.cooldown = 0.5f;
	UnitType a = s; a.ranged = true; a.reach = 8.0f;
	w.soldier = w.b.add_unit_type(s);
	w.archer = w.b.add_unit_type(a);
	w.b.begin(1);
}

static void finish(World &w, bool under) {
	w.b.finish_setup();
	if (under) send_under(w.b);
}

static bool path_has(const std::vector<Vec2> &path, int x, int y) {
	for (const Vec2 &p : path) if ((int)p.x == x && (int)p.y == y) return true;
	return false;
}

static void check_paths() {
	World w;
	make(w, true);
	w.b.add_squad(1, w.soldier, Vec2(23.5f, 15.5f), Vec2(-1, 0));
	finish(w, true);
	CHECK(w.b.under_count() == 14, "下の面は 14 マス");
	const std::vector<Vec2> down = w.b.find_path_mt(10, 2, 10, 13, 0);
	CHECK(!down.empty() && path_has(down, 10, Y) && down.size() <= 12, "北から南へ、橋の下をまっすぐくぐる道");
	const std::vector<Vec2> along = w.b.find_path_mt(0, Y, 12, Y, 0, -1, false, 0);
	bool on_row = !along.empty();
	for (const Vec2 &p : along) on_row = on_row && (int)p.y == Y;
	CHECK(on_row, "西の端から橋の上の真ん中へは、坂から上がって橋の上を行く道");
	const std::vector<Vec2> from_below = w.b.find_path_mt(10, Y, 10, 13, 0, -1, true);
	CHECK(!from_below.empty() && from_below.size() <= 7, "橋の下から出発すると、そのまま南へ出る");
	const std::vector<Vec2> from_deck = w.b.find_path_mt(10, Y, 10, 13, 0, -1, false);
	CHECK(!from_deck.empty() && from_deck.size() > 10, "橋の上から出発すると、坂まで回って降りる");
	const std::vector<Vec2> to_below = w.b.find_path_mt(10, 2, 10, Y, 0, -1, false, 1);
	CHECK(!to_below.empty() && to_below.size() <= 6, "行き先が橋の下なら、まっすぐ下へ");
	const std::vector<Vec2> to_deck = w.b.find_path_mt(10, 2, 10, Y, 0, -1, false, 0);
	CHECK(!to_deck.empty() && to_deck.size() > 8, "行き先が橋の上なら、坂から上がる");
	// 下の面を消す（普通の橋）と、北から南へは坂まで回り込む
	w.b.set_under_grid({}, {}, 0, {}, {}, {});
	const std::vector<Vec2> plain = w.b.find_path_mt(10, 2, 10, 13, 0);
	CHECK(w.b.under_count() == 0 && !plain.empty() && !path_has(plain, 10, Y) && plain.size() > 12, "普通の橋では下をくぐれず回り込む");
}

static void check_walking() {
	World w;
	make(w, true);
	const int sb = w.b.add_squad(0, w.soldier, Vec2(10.5f, 4.5f), Vec2(0, 1));
	const int sd = w.b.add_squad(0, w.soldier, Vec2(0.5f, Y + 0.5f), Vec2(1, 0));
	w.b.add_squad(1, w.soldier, Vec2(23.5f, 15.5f), Vec2(-1, 0));
	finish(w, true);
	Unit &below = w.b.units[w.b.squads[sb].leader];
	Unit &deck = w.b.units[w.b.squads[sd].leader];
	int seen_below = 0, seen_deck = 0, wrong = 0;
	for (int i = 0; i < 600; i++) {
		w.b.move_to(below, Vec2(10.5f, 12.5f), 1.0f);
		w.b.move_to(deck, Vec2(23.5f, Y + 0.5f), 1.0f);
		if ((int)below.pos.y == Y) { below.lv == 2 ? seen_below++ : wrong++; }
		if ((int)deck.pos.x >= 5 && (int)deck.pos.x <= 18) { deck.lv == 1 ? seen_deck++ : wrong++; }
	}
	CHECK(seen_below > 0 && below.pos.y > 12.0f && below.lv == 0, "南へ歩く兵は橋の下（lv 2）を通って抜ける");
	CHECK(seen_deck > 0 && deck.pos.x > 21.0f && deck.lv == 0, "東へ歩く兵は橋の上（lv 1）を通って降りる");
	CHECK(wrong == 0, "途中で上と下が入れ替わらない");
	// 橋の下から真上の橋へは上がれない
	below.pos = Vec2(12.5f, Y + 0.5f);
	below.lv = 2;
	const int c = w.b.cidx(below.pos);
	CHECK(w.b.try_step(below, c, c + 1) == 2 && w.b.try_step(below, c, c + W) == 0, "橋の下からは横（下のまま）と外（地面）へだけ進める");
	deck.pos = Vec2(12.5f, Y + 0.5f);
	deck.lv = 1;
	CHECK(w.b.try_step(deck, c, c + W) == -1 && w.b.try_step(deck, c, c + 1) == 1, "橋の上からは下へ飛び降りられない（横は橋の上）");
}

static void check_combat() {
	World w;
	make(w, true);
	const int sd = w.b.add_squad(0, w.soldier, Vec2(10.5f, Y + 0.5f), Vec2(0, 1));
	const int su = w.b.add_squad(1, w.soldier, Vec2(10.6f, Y + 0.5f), Vec2(0, -1));
	const int sa = w.b.add_squad(1, w.archer, Vec2(12.5f, Y + 0.5f), Vec2(-1, 0));
	for (int s : { sd, su, sa }) w.b.set_squad_hold(s, true);
	finish(w, true);
	Unit &deck = w.b.units[w.b.squads[sd].leader];
	Unit &below = w.b.units[w.b.squads[su].leader];
	Unit &archer = w.b.units[w.b.squads[sa].leader];
	CHECK(deck.lv == 1 && below.lv == 1, "置かれた兵は今までどおり橋の上に立つ");
	below.lv = 2;
	archer.lv = 2;
	w.b.build_grid();
	CHECK(below.h == 0 && deck.h == 20 && below.lv == 2, "橋の下の兵の高さは地面、橋の上の兵は橋の上");
	CHECK(!w.b.can_attack(below, deck, 0, false) && !w.b.can_attack(deck, below, 0, false), "橋の上と下は近接では届かない");
	CHECK(!w.b.enemy_candidate(below, deck, false), "近接の兵は真上の敵を狙わない");
	CHECK(w.b.can_attack(archer, deck, 0, false) && w.b.enemy_candidate(archer, deck, false), "遠くから撃つ兵は橋の上の敵を狙える");
	const Vec2 a0 = deck.pos, b0 = below.pos;
	w.b.push_pair(deck, below);
	CHECK(deck.pos.x == a0.x && below.pos.x == b0.x, "橋の上と下は押し合わない");
	int hits = 0;
	for (int i = 0; i < 60; i++) {
		w.b.step();
		for (const Event &e : w.b.events) if (e.type == EV_HIT && e.b == deck.id && e.a == below.id) hits++;
	}
	CHECK(hits == 0, "60 刻み回しても下の兵は上の兵を殴らない");
}

static void check_break() {
	World w;
	make(w, true);
	const int s1 = w.b.add_squad(0, w.soldier, Vec2(9.5f, Y + 0.5f), Vec2(1, 0));    // 川の上（壊れると入れない）
	const int s2 = w.b.add_squad(0, w.soldier, Vec2(14.5f, Y + 0.5f), Vec2(1, 0));   // 地面の上
	const int s3 = w.b.add_squad(0, w.soldier, Vec2(16.5f, Y + 0.5f), Vec2(1, 0));   // 橋の下
	w.b.add_squad(1, w.soldier, Vec2(23.5f, 15.5f), Vec2(-1, 0));
	for (int s : { s1, s2, s3 }) w.b.set_squad_hold(s, true);
	w.b.finish_setup();
	send_under(w.b, 9, 10);
	Unit &river = w.b.units[w.b.squads[s1].leader];
	Unit &grass = w.b.units[w.b.squads[s2].leader];
	Unit &low = w.b.units[w.b.squads[s3].leader];
	low.lv = 2;
	// 途中保存に下の面と lv が入る
	const std::vector<uint8_t> bytes = w.b.capture_checkpoint();
	const std::vector<int> kept = w.b.under_cells;
	w.b.set_under_grid({}, {}, 0, {}, {}, {});
	w.b.under_fall_pending = false;
	low.lv = 0;
	CHECK(w.b.restore_checkpoint(bytes.data(), bytes.size()), "途中保存を読み戻せる");
	CHECK(w.b.under_cells == kept && w.b.under_count() == 14 && w.b.units[low.id].lv == 2, "途中保存に下の面と lv が入っている");
	Unit &river2 = w.b.units[river.id];
	Unit &grass2 = w.b.units[grass.id];
	Unit &low2 = w.b.units[low.id];
	w.b.step();
	CHECK(river2.lv == 1 && grass2.lv == 1 && low2.lv == 2, "壊れる前：川と地面の上は lv 1、下は lv 2");
	// 橋が壊れる：橋のマスは地面の高さになり、x=9・10 は川（入れない）。下の面も無くなる
	std::vector<int> cells, heights, cost;
	std::vector<uint8_t> walk;
	std::vector<uint32_t> fx;
	for (int x = 2; x <= 21; x++) {
		cells.push_back(Y * W + x); heights.push_back(0); cost.push_back(10); fx.push_back(0);
		walk.push_back(x == 9 || x == 10 ? 0 : 1);
	}
	w.b.set_cells(cells, heights, walk, cost, fx);
	w.b.set_under_grid({}, {}, 0, {}, {}, {});
	w.b.step();
	CHECK(!river2.alive, "川の上にいた兵は落ちて倒れる");
	CHECK(grass2.alive && grass2.lv == 0 && grass2.h == 0, "地面の上にいた兵は降りる");
	CHECK(low2.alive && low2.lv == 0, "橋の下にいた兵はそのまま地面の兵");
}

// 下を通れる橋の無い地図は lv がいつも 0 で、道は今までと同じ
static void check_plain() {
	World w;
	make(w, false);
	const int s = w.b.add_squad(0, w.soldier, Vec2(10.5f, 4.5f), Vec2(0, 1));
	w.b.add_squad(1, w.soldier, Vec2(23.5f, 15.5f), Vec2(-1, 0));
	finish(w, false);
	w.b.set_under_grid({}, {}, 0, {}, {}, {});
	CHECK(!w.b.has_under() && w.b.a_g.size() == (size_t)(W * H), "空の下の面を送っても何も作らない");
	Unit &u = w.b.units[w.b.squads[s].leader];
	for (int i = 0; i < 100; i++) w.b.move_to(u, Vec2(10.5f, 12.5f), 1.0f);
	CHECK(u.lv == 0 && u.pos.y < (float)Y, "普通の橋では南へ歩いても橋の壁で止まる");
}

// 弾の高さ：橋の下の兵は地面の高さから撃つ。橋の上と下の間の弾は橋の板が止める（blocks_shots の物が無くても）。
static void check_shot_heights() {
	World w;
	make(w, true);
	const int sa = w.b.add_squad(0, w.archer, Vec2(10.5f, Y + 0.5f), Vec2(0, 1));    // 橋の下で撃つ弓
	const int sg = w.b.add_squad(1, w.soldier, Vec2(10.5f, 13.5f), Vec2(0, -1));   // 南の岸の地面
	const int sd = w.b.add_squad(1, w.soldier, Vec2(14.5f, Y + 0.5f), Vec2(-1, 0)); // 橋の上
	const int su = w.b.add_squad(1, w.soldier, Vec2(16.5f, Y + 0.5f), Vec2(-1, 0)); // 橋の下（離れた所）
	for (int s : { sa, sg, sd, su }) w.b.set_squad_hold(s, true);
	finish(w, true);
	Unit &archer = w.b.units[w.b.squads[sa].leader];
	Unit &ground = w.b.units[w.b.squads[sg].leader];
	Unit &deck = w.b.units[w.b.squads[sd].leader];
	Unit &under = w.b.units[w.b.squads[su].leader];
	archer.lv = 2;
	under.lv = 2;
	w.b.build_grid();
	CHECK(deck.lv == 1 && archer.h == 0 && deck.h == 20, "弓は橋の下（高さ 0）、敵の1人は橋の上（高さ 20）");
	CHECK(!w.b.shot_line_stops(archer, ground), "橋の下から岸の地面の敵へは止まらない");
	CHECK(!w.b.shot_line_stops(archer, under), "橋の下どうしは止まらない（板の下を通る）");
	CHECK(w.b.shot_line_stops(archer, deck), "橋の下から橋の上の敵へは橋の板が止める（blocks_shots の物が無くても）");
	CHECK(w.b.shot_line_stops(deck, archer), "橋の上から橋の下の敵へも橋の板が止める");
	const Vec2 kept = deck.pos;
	deck.pos = Vec2(10.6f, Y + 0.5f);
	CHECK(w.b.shot_block_units(archer, deck) == 0.0 && w.b.shot_reach(archer, deck.id, 10.0f) == 0.0f, "真上の敵への弾はすぐ板で止まる");
	deck.pos = kept;
	CHECK(w.b.shot_reach(archer, deck.id, 10.0f) < archer.pos.distance_to(deck.pos) - deck.radius, "追いかける弾も橋の上の敵の手前で終わる");
	// 地面に低い壁（高さ 6）を (10, 10) に置く：橋の下（地面 0＋2）から撃つ線は止まり、橋の上（20＋2）からなら越える
	std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
	block[10 * W + 10] = 6;
	w.b.set_shot_grid(block, cover);
	CHECK(w.b.shot_line_stops(archer, ground), "橋の下の兵は地面の高さから撃つので、地面の低い壁に止められる");
	archer.lv = 1;
	CHECK(!w.b.shot_line_stops(archer, ground), "同じ所でも橋の上からなら低い壁を越える（今までの高さ）");
	archer.lv = 2;
	w.b.set_shot_grid({}, {});
	// 本当に戦わせる：橋の下の弓は、板で止まる橋の上の敵ではなく、線の通る岸の敵を狙って当てる。止められた弾は無い
	int deck_hits = 0, ground_hits = 0;
	const int blocked_before = w.b.shots_blocked;   // 上で直に呼んだ shot_reach の分は数えない
	for (int i = 0; i < 90; i++) {
		w.b.step();
		for (const Event &e : w.b.events) {
			if (e.type != EV_HIT || e.a != archer.id) continue;
			if (e.b == deck.id) deck_hits++;
			if (e.b == ground.id) ground_hits++;
		}
	}
	char msg[160];
	std::snprintf(msg, sizeof msg, "橋の下の弓は岸の敵に当てる（%d 回）・橋の上の敵には当てない（%d 回）・止められた弾 %d", ground_hits, deck_hits,
			w.b.shots_blocked - blocked_before);
	CHECK(ground_hits > 0 && deck_hits == 0 && w.b.shots_blocked == blocked_before && archer.lv == 2, msg);
}

// 跳ね返り・貫通の弾を1発撃って 20 刻み回す。撃つ人（10.5, 7.5）は動かない兵（技は撃たない）で、弾は直に撃たせる。
//   敵：南の岸の地面（10.5, 13.5）、橋の上（14.5, 7.5、deck_enemy のときだけ）、橋の下（16.5, 7.5）。
//   wall なら地面の (10, 10) に低い壁（高さ 6）。move_after なら撃った後に撃つ人を北の岸へ動かす。
//   checkpoint なら撃った後に途中保存し、弾の高さを壊してから読み戻す。
struct LaunchSetup {
	bool ricochet = true;
	int lv = 2;
	Vec2 facing = Vec2(0, 1);
	bool wall = false, deck_enemy = true, move_after = false, checkpoint = false;
};
struct LaunchRun { int ground = 0, deck = 0, under = 0, blocked = 0; };

static LaunchRun run_launch(const LaunchSetup &s) {
	World w;
	Battle &b = w.b;
	std::vector<int> hts(W * H, 0);
	std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10);
	std::vector<uint32_t> te(W * H, 0);
	for (int x = 0; x < W; x++) hts[Y * W + x] = deck_height(x);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	UnitType idle; idle.hp = 100; idle.atk = 0; idle.reach = 0.3f; idle.speed = 2.0f; idle.cooldown = 1000;
	UnitType shot = idle; shot.atk = 10; shot.ranged = true; shot.reach = 8.0f;
	if (s.ricochet) {
		shot.ricochet.speed = 20; shot.ricochet.distance = 15; shot.ricochet.max_bounces = 0;
	} else {
		shot.piercing.speed = 20; shot.piercing.distance = 15;
	}
	const int ti = b.add_unit_type(idle), ts = b.add_unit_type(shot);
	b.begin(1);
	const int sa = b.add_squad(0, ti, Vec2(10.5f, Y + 0.5f), s.facing);
	const int sg = b.add_squad(1, ti, Vec2(10.5f, 13.5f), Vec2(0, -1));
	const int sd = s.deck_enemy ? b.add_squad(1, ti, Vec2(14.5f, Y + 0.5f), Vec2(-1, 0)) : -1;
	const int su = b.add_squad(1, ti, Vec2(16.5f, Y + 0.5f), Vec2(-1, 0));
	for (int q : { sa, sg, sd, su }) if (q >= 0) b.set_squad_hold(q, true);
	b.finish_setup();
	send_under(b);
	Unit &shooter = b.units[b.squads[sa].leader];
	const int ground = b.squads[sg].leader, deck = sd >= 0 ? b.squads[sd].leader : -1, under = b.squads[su].leader;
	shooter.lv = s.lv;
	b.units[under].lv = 2;
	b.build_grid();
	if (s.wall) {
		std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
		block[10 * W + 10] = 6;
		b.set_shot_grid(block, cover);
	}
	shooter.set_facing(s.facing);
	b.launch_projectile(shooter, -1, b.types[ts], ts);
	if (s.move_after) {
		shooter.pos = Vec2(10.5f, 3.5f);
		shooter.lv = 0;
		b.build_grid();
	}
	if (s.checkpoint) {
		const std::vector<uint8_t> bytes = b.capture_checkpoint();
#ifndef BEFORE_AIM_TEST   // 変える前のコード（-DBEFORE_AIM_TEST、前と後の比べ用）には弾の高さが無い
		for (RicochetShot &r : b.ricochets) { r.eye = 99; r.layer = 0; }
		for (PiercingShot &p : b.piercings) { p.eye = 99; p.layer = 0; }
#endif
		CHECK(b.restore_checkpoint(bytes.data(), bytes.size()), "弾が飛んでいる所で途中保存を読み戻せる");
	}
	LaunchRun r;
	for (int i = 0; i < 20; i++) {
		b.step();
		for (const Event &e : b.events) {
			if (e.type != EV_HIT || e.a != shooter.id) continue;
			if (e.b == ground) r.ground++;
			if (e.b == deck) r.deck++;
			if (e.b == under) r.under++;
		}
	}
	r.blocked = b.shots_blocked;
	return r;
}

static void check_launch_heights() {
	char msg[200];
	const char *names[] = {"跳ね返りの弾", "貫通の弾"};
	for (int k = 0; k < 2; k++) {
		LaunchSetup east; east.ricochet = k == 0; east.facing = Vec2(1, 0);
		const LaunchRun a = run_launch(east);
		std::snprintf(msg, sizeof msg, "%s：橋の下から東へ撃つと、橋の上の敵には当たらず（%d）橋の下の敵に当たる（%d）", names[k], a.deck, a.under);
		CHECK(a.deck == 0 && a.under > 0, msg);
		LaunchSetup south; south.ricochet = k == 0;
		const LaunchRun g = run_launch(south);
		std::snprintf(msg, sizeof msg, "%s：橋の下から南の岸の敵へは板の下を通って当たる（%d）", names[k], g.ground);
		CHECK(g.ground > 0 && g.blocked == 0, msg);
		LaunchSetup low = south; low.wall = true;
		const LaunchRun l = run_launch(low);
		std::snprintf(msg, sizeof msg, "%s：橋の下からは地面の高さで飛ぶので、地面の低い壁に止められる（当たり %d・止められた弾 %d）", names[k], l.ground, l.blocked);
		CHECK(l.ground == 0 && l.blocked == 1, msg);
		LaunchSetup top = low; top.lv = 1;
		const LaunchRun t = run_launch(top);
		std::snprintf(msg, sizeof msg, "%s：同じ所でも橋の上から撃てば低い壁を越える（%d）", names[k], t.ground);
		CHECK(t.ground > 0 && t.blocked == 0, msg);
		LaunchSetup over = east; over.lv = 1; over.deck_enemy = false;
		const LaunchRun o = run_launch(over);
		std::snprintf(msg, sizeof msg, "%s：橋の上から撃つと、橋の下の敵には当たらない（%d）", names[k], o.under);
		CHECK(o.under == 0, msg);
		LaunchSetup moved = low; moved.move_after = true;
		const LaunchRun m = run_launch(moved);
		std::snprintf(msg, sizeof msg, "%s：撃った人が橋の下から出ても、弾は撃った時の高さのまま（当たり %d・止められた弾 %d）", names[k], m.ground, m.blocked);
		CHECK(m.ground == 0 && m.blocked == 1, msg);
		LaunchSetup saved = low; saved.checkpoint = true;
		const LaunchRun c = run_launch(saved);
		std::snprintf(msg, sizeof msg, "%s：弾の高さは途中保存に入る（読み戻しても止められる：当たり %d・止められた弾 %d）", names[k], c.ground, c.blocked);
		CHECK(c.ground == l.ground && c.blocked == l.blocked, msg);
	}
}

// 原作式の矢を1発、狙い（choose_target）を通さずに直に撃って 30 刻み回す。撃つ人・敵の並びと wall・move_after は run_launch と同じ。
//   east なら橋の下の敵（16.5, 7.5）を、でなければ南の岸の敵（10.5, 13.5）を狙う。
//   checkpoint なら撃った後（move_after の後）に途中保存し、弾の高さを壊してから読み戻す。
struct ClassicLaunchSetup { int lv = 2; bool east = false, wall = false, deck_enemy = true, move_after = false, checkpoint = false; };

static LaunchRun run_classic_launch(const ClassicLaunchSetup &s) {
	World w;
	Battle &b = w.b;
	std::vector<int> hts(W * H, 0);
	std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10);
	std::vector<uint32_t> te(W * H, 0);
	for (int x = 0; x < W; x++) hts[Y * W + x] = deck_height(x);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f;   // 原作式の技は新方式の能力の計算で使う
	b.set_vt_rules(v);
	UnitType idle; idle.hp = 100; idle.atk = 10; idle.reach = 0.3f; idle.speed = 2.0f; idle.cooldown = 1000;
	UnitType arrow = idle; arrow.ranged = true; arrow.reach = 8.0f;
	const int ti = b.add_unit_type(idle), ta = b.add_unit_type(arrow);
	ClassicPart p; p.func = CLASSIC_MISSILE; p.has_str = true; p.vt.str_type = VT_STR_ATTACK; p.vt.str_pct = 100;
	p.speed = 10; p.range = 600; p.w = 8; p.h = 8;
	b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(p)), 0, 600);
	b.begin(1);
	const int sa = b.add_squad(0, ti, Vec2(10.5f, Y + 0.5f), Vec2(0, 1));
	const int sg = b.add_squad(1, ti, Vec2(10.5f, 13.5f), Vec2(0, -1));
	const int sd = s.deck_enemy ? b.add_squad(1, ti, Vec2(14.5f, Y + 0.5f), Vec2(-1, 0)) : -1;
	const int su = b.add_squad(1, ti, Vec2(16.5f, Y + 0.5f), Vec2(-1, 0));
	for (int q : { sa, sg, sd, su }) if (q >= 0) b.set_squad_hold(q, true);
	b.finish_setup();
	send_under(b);
	Unit &shooter = b.units[b.squads[sa].leader];
	const int ground = b.squads[sg].leader, deck = sd >= 0 ? b.squads[sd].leader : -1, under = b.squads[su].leader;
	shooter.lv = s.lv;
	b.units[under].lv = 2;
	b.build_grid();
	if (s.wall) {
		std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
		block[10 * W + 10] = 6;
		b.set_shot_grid(block, cover);
	}
	const int aim = s.east ? under : ground;
	LaunchRun r;
	if (!b.cast_classic(shooter, &b.units[aim], Vec2(), b.types[ta])) return r;
	if (s.move_after) {
		shooter.pos = Vec2(10.5f, 3.5f);
		shooter.lv = 0;
		b.build_grid();
	}
	if (s.checkpoint) {
		const std::vector<uint8_t> bytes = b.capture_checkpoint();
#ifndef BEFORE_CLASSIC_STOP   // 変える前のコードには弾の高さが無い
		for (ClassicShot &shot : b.classic.shots) { shot.eye = 99; shot.layer = 0; }
#endif
		CHECK(b.restore_checkpoint(bytes.data(), bytes.size()), "原作式の矢が飛んでいる所で途中保存を読み戻せる");
	}
	for (int i = 0; i < 30; i++) {
		b.step();
		for (const Event &e : b.events) {
			if (e.type != EV_HIT || e.a != shooter.id) continue;
			if (e.b == ground) r.ground++;
			if (e.b == deck) r.deck++;
			if (e.b == under) r.under++;
		}
	}
	r.blocked = b.shots_blocked;
	return r;
}

#ifdef BEFORE_CLASSIC_STOP
#define CHECK_CLASSIC(c, msg) std::printf("前 %s\n", msg)
#else
#define CHECK_CLASSIC(c, msg) CHECK(c, msg)
#endif

static void check_classic_launch() {
	char msg[220];
	ClassicLaunchSetup east; east.east = true;
	const LaunchRun a = run_classic_launch(east);
	std::snprintf(msg, sizeof msg, "原作式の矢：橋の下から東の橋の下の敵へ撃つと、間の橋の上の敵には当たらず（%d）橋の下の敵に当たる（%d）", a.deck, a.under);
	CHECK_CLASSIC(a.deck == 0 && a.under == 1, msg);
	ClassicLaunchSetup south;
	const LaunchRun g = run_classic_launch(south);
	std::snprintf(msg, sizeof msg, "原作式の矢：橋の下から南の岸の敵へは板の下を通って当たる（%d・止められた弾 %d）", g.ground, g.blocked);
	CHECK(g.ground == 1 && g.blocked == 0, msg);
	ClassicLaunchSetup low = south; low.wall = true;
	const LaunchRun l = run_classic_launch(low);
	std::snprintf(msg, sizeof msg, "原作式の矢：橋の下からは地面の高さで飛ぶので、地面の低い壁に止められる（当たり %d・止められた弾 %d）", l.ground, l.blocked);
	CHECK_CLASSIC(l.ground == 0 && l.blocked == 1, msg);
	ClassicLaunchSetup top = low; top.lv = 1;
	const LaunchRun t = run_classic_launch(top);
	std::snprintf(msg, sizeof msg, "原作式の矢：同じ所でも橋の上から撃てば低い壁を越える（当たり %d・止められた弾 %d）", t.ground, t.blocked);
	CHECK(t.ground == 1 && t.blocked == 0, msg);
	ClassicLaunchSetup over = east; over.lv = 1; over.deck_enemy = false;
	const LaunchRun o = run_classic_launch(over);
	std::snprintf(msg, sizeof msg, "原作式の矢：橋の上から撃つと、橋の下の敵には当たらない（%d）", o.under);
	CHECK_CLASSIC(o.under == 0, msg);
	ClassicLaunchSetup saved = low; saved.move_after = true; saved.checkpoint = true;
	const LaunchRun c = run_classic_launch(saved);
	std::snprintf(msg, sizeof msg, "原作式の矢：撃った人が橋の下から出て途中保存から読み戻しても、撃った時の高さのまま（当たり %d・止められた弾 %d）",
			c.ground, c.blocked);
	CHECK_CLASSIC(c.ground == 0 && c.blocked == 1, msg);
}

// 下の面の区域：坂の無い橋の上は橋の下から行けない。橋が壁のように南北を分けても、下をくぐれば南北は同じ区域。
static void check_regions() {
	{
		g_no_ramp = true;
		World w;
		make(w, true);
		const int sb = w.b.add_squad(0, w.soldier, Vec2(10.5f, Y + 0.5f), Vec2(0, 1));
		const int sg = w.b.add_squad(0, w.soldier, Vec2(10.5f, 12.5f), Vec2(0, 1));
		const int sd = w.b.add_squad(1, w.soldier, Vec2(11.5f, Y + 0.5f), Vec2(0, 1));
		w.b.set_squad_hold(sd, true);
		finish(w, true);
		g_no_ramp = false;
		Unit &below = w.b.units[w.b.squads[sb].leader];
		below.lv = 2;
		w.b.build_grid();
		const Unit &ground = w.b.units[w.b.squads[sg].leader];
		const Unit &deck = w.b.units[w.b.squads[sd].leader];
		CHECK(deck.lv == 1 && !w.b.same_region(below, deck) && !w.b.same_region(ground, deck), "坂の無い橋の上の敵は、橋の下・岸から行けない区域");
		CHECK(w.b.same_region(below, ground) && w.b.same_region(ground, below), "橋の下と岸の地面は同じ区域");
		// 部隊（Ex の CPU）は行けない橋の上の敵を狙わず、真下で立ち止まらない
		for (int i = 0; i < 300; i++) w.b.step();
		const Squad &sq = w.b.squads[sb];
		CHECK(!(sq.order == ORDER_ATTACK && sq.target_squad == sd), "行けない橋の上の敵の部隊には攻めて行かない");
	}
	{
		World w;
		make(w, true);
		const int sb = w.b.add_squad(0, w.soldier, Vec2(10.5f, Y + 0.5f), Vec2(0, 1));
		const int sd = w.b.add_squad(1, w.soldier, Vec2(11.5f, Y + 0.5f), Vec2(0, 1));
		w.b.set_squad_hold(sd, true);
		finish(w, true);
		Unit &below = w.b.units[w.b.squads[sb].leader];
		below.lv = 2;
		w.b.build_grid();
		CHECK(w.b.same_region(below, w.b.units[w.b.squads[sd].leader]), "坂のある橋の上へは、橋の下から（岸と坂を回って）行ける");
	}
	{
		// 地図の端から端までの坂の無い橋（南北を壁のように分ける）。下をくぐれるときだけ南北がつながる
		g_no_ramp = true;
		g_bridge_from = 0;
		g_bridge_to = W - 1;
		World w;
		make(w, true);
		const int sn = w.b.add_squad(0, w.soldier, Vec2(10.5f, 2.5f), Vec2(0, 1));
		const int ss = w.b.add_squad(1, w.soldier, Vec2(10.5f, 12.5f), Vec2(0, -1));
		for (int s : { sn, ss }) w.b.set_squad_hold(s, true);
		w.b.finish_setup();
		g_no_ramp = false;
		g_bridge_from = 2;
		g_bridge_to = 21;
		const Unit &north = w.b.units[w.b.squads[sn].leader];
		const Unit &south = w.b.units[w.b.squads[ss].leader];
		CHECK(!w.b.same_region(north, south), "下をくぐれない壁のような橋では、南北は別の区域");
		send_under(w.b, -1, -1, 0, W - 1);
		CHECK(w.b.same_region(north, south), "下をくぐれる橋なら、南北は同じ区域（下の面でつながる）");
	}
}

// 近接の部隊が、橋の上で止まっている敵の真下に入っても、兵は隊長の面（橋の上）まで歩いて加わる（真下で立ち止まらない）。
static void check_troops_climb() {
	World w;
	make(w, true);
	UnitType post = w.b.types[w.soldier];
	post.hp = 2000;
	post.atk = 0;
	post.speed = 0;
	const int tp = w.b.add_unit_type(post);
	const int sa = w.b.add_squad(0, w.soldier, Vec2(10.5f, Y + 0.5f), Vec2(0, -1));
	w.b.add_troops(sa, { w.soldier, w.soldier, w.soldier, w.soldier });
	const int se = w.b.add_squad(1, tp, Vec2(11.5f, Y + 0.5f), Vec2(0, 1));
	w.b.set_squad_hold(se, true);
	finish(w, true);
	for (int id : w.b.squads[sa].members) w.b.units[id].lv = 2;   // 全員、橋の下から始める
	const int enemy = w.b.squads[se].leader;
	std::vector<int> hits(w.b.units.size(), 0);
	std::vector<uint8_t> saved;
	std::string later;
	int saved_at = -1;
	for (int i = 0; i < 1200; i++) {
		// 兵が隊長の面へ自分の道を歩いている最初の刻みで保存する
		if (saved_at < 0) {
			for (int id : w.b.squads[sa].members) {
				if (!w.b.units[id].face_path.empty()) saved_at = i;
			}
			if (saved_at == i) saved = w.b.capture_checkpoint();
		}
		w.b.step();
		for (const Event &e : w.b.events) if (e.type == EV_HIT && e.b == enemy) hits[e.a]++;
		if (saved_at >= 0 && i == saved_at + 249) later = w.b.checksum();
	}
	// 途中保存から読み戻して同じ刻みまで回すと、同じ照合値になる（兵の道も保存に入っている）
	World again;
	make(again, true);
	again.b.add_unit_type(post);
	const int sa2 = again.b.add_squad(0, again.soldier, Vec2(10.5f, Y + 0.5f), Vec2(0, -1));
	again.b.add_troops(sa2, { again.soldier, again.soldier, again.soldier, again.soldier });
	again.b.set_squad_hold(again.b.add_squad(1, tp, Vec2(11.5f, Y + 0.5f), Vec2(0, 1)), true);   // その場で止まるのは呼ぶ側が入れ直す
	again.b.finish_setup();
	const bool restored = !saved.empty() && again.b.restore_checkpoint(saved.data(), saved.size());
	bool kept_path = false;
	for (int id : again.b.squads[sa2].members) kept_path = kept_path || !again.b.units[id].face_path.empty();
	for (int i = 0; i < 250 && restored; i++) again.b.step();
	std::printf("  保存した刻み %d・読み戻した道あり %d・照合値 %s / %s\n", saved_at, kept_path, again.b.checksum().c_str(), later.c_str());
	CHECK(saved_at >= 0 && restored && kept_path && again.b.checksum() == later, "兵の道の途中で保存・読み戻しても、同じ照合値になる");
	int hitters = 0, below = 0;
	for (int id : w.b.squads[sa].members) {
		if (hits[id] > 0) hitters++;
		if (w.b.units[id].alive && w.b.units[id].lv == 2) below++;
	}
	char msg[160];
	std::snprintf(msg, sizeof msg, "橋の下から始めた5人のうち、橋の下に残る兵 %d 人・敵を殴った兵 %d 人", below, hitters);
	CHECK(below == 0 && hitters >= 3, msg);
}


// 爆風の面（#3117 の続き）：橋の下の兵（10.5, 7.5、lv 2）が撃ち手。橋の上の敵（11.5, 7.5）・橋の下の敵（12.5, 7.5）・
//   南の岸の敵（11.0, 9.5）。中心（11.0, 7.5）・半径 2.5 の範囲の当たりを、爆発の面の手がかり layer で起こす。
struct LayerBlast { float deck = 0, under = 0, ground = 0; };
static LayerBlast run_layer_blast(int layer, bool bridge) {
	World w;
	make(w, true);
	UnitType idle; idle.hp = 100; idle.atk = 30; idle.reach = 0.3f; idle.speed = 0; idle.cooldown = 1000;
	const int ti = w.b.add_unit_type(idle);
	const int sa = w.b.add_squad(0, ti, Vec2(10.5f, Y + 0.5f), Vec2(1, 0));
	const int sd = w.b.add_squad(1, ti, Vec2(11.5f, Y + 0.5f), Vec2(-1, 0));
	const int su = w.b.add_squad(1, ti, Vec2(12.5f, Y + 0.5f), Vec2(-1, 0));
	const int sg = w.b.add_squad(1, ti, Vec2(11.0f, 9.5f), Vec2(0, -1));
	for (int s : { sa, sd, su, sg }) w.b.set_squad_hold(s, true);
	finish(w, bridge);
	Unit &caster = w.b.units[w.b.squads[sa].leader];
	Unit &deck = w.b.units[w.b.squads[sd].leader];
	Unit &under = w.b.units[w.b.squads[su].leader];
	Unit &ground = w.b.units[w.b.squads[sg].leader];
	if (bridge) { caster.lv = 2; under.lv = 2; }
	w.b.build_grid();
#ifndef BEFORE_BLAST
	w.b.resolve_area_impact(caster, -1, Vec2(11.0f, Y + 0.5f), 2.5f, -1, layer);
#else
	(void)layer;
	w.b.resolve_area_impact(caster, -1, Vec2(11.0f, Y + 0.5f), 2.5f, -1);
#endif
	return {100 - deck.hp, 100 - under.hp, 100 - ground.hp};
}

#ifdef BEFORE_BLAST
#define CHECK_LAYER(c, msg) do { std::printf("前 %s\n", msg); if (!(c)) fails++; } while (0)
#else
#define CHECK_LAYER(c, msg) CHECK(c, msg)
#endif

static void check_blast_layers() {
	char msg[220];
	const LayerBlast low = run_layer_blast(2, true), top = run_layer_blast(1, true), plain = run_layer_blast(2, false);
	std::snprintf(msg, sizeof msg, "橋の下の爆発は橋の上の兵に当たらず（%.0f）、橋の下（%.0f）と岸（%.0f）には当たる", low.deck, low.under, low.ground);
	CHECK_LAYER(low.deck == 0 && low.under > 0 && low.ground > 0, msg);
	std::snprintf(msg, sizeof msg, "橋の上の爆発は橋の下の兵に当たらず（%.0f）、橋の上（%.0f）と岸（%.0f）には当たる", top.under, top.deck, top.ground);
	CHECK_LAYER(top.under == 0 && top.deck > 0 && top.ground > 0, msg);
	std::snprintf(msg, sizeof msg, "下を通れる橋の無い地図では全員に当たる（%.0f・%.0f・%.0f）", plain.deck, plain.under, plain.ground);
	CHECK(plain.deck > 0 && plain.under > 0 && plain.ground > 0, msg);
}

int main() {
	check_paths();
	check_walking();
	check_combat();
	check_break();
	check_plain();
	check_shot_heights();
	check_launch_heights();
	check_classic_launch();
	check_blast_layers();
	check_regions();
	check_troops_climb();
	std::printf("%s\n", fails ? "失敗あり" : "すべて成功");
	return fails ? 1 : 0;
}
