// #49 橋の上と下の足場（下を通れる橋）の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/bridge_two_level_test.cpp battle_*.cpp classic_core.cpp -o /tmp/bt && /tmp/bt
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 地図 24×16（地面の高さ 0）。y=7 の x=2〜21 に橋（両端は 5・10・15 の坂、x=5〜18 は高さ 20 で下を通れる）。
// 道探し（下をくぐる・上を渡る・下の面から出発）、歩き（lv の移り変わり）、近接と押し合い、橋が壊れたとき、途中保存を確かめる。
#define private public
#include "battle_core.h"
#undef private
#include <cmath>
#include <cstdio>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 24, H = 16, Y = 7;

struct World {
	Battle b;
	int soldier = -1, archer = -1;
};

static int deck_height(int x) {
	if (x < 2 || x > 21) return 0;
	const int from_end = std::min(x - 2, 21 - x);
	return from_end >= 3 ? 20 : 5 * (from_end + 1);
}

// 下の面を送る（x=5〜18。下は地面の高さ 0、歩ける）。walk_x を除く
static void send_under(Battle &b, int skip_from = -1, int skip_to = -1) {
	std::vector<int> cells, heights, cost;
	std::vector<uint8_t> walk;
	std::vector<float> speed;
	for (int x = 5; x <= 18; x++) {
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

int main() {
	check_paths();
	check_walking();
	check_combat();
	check_break();
	check_plain();
	std::printf("%s\n", fails ? "失敗あり" : "すべて成功");
	return fails ? 1 : 0;
}
