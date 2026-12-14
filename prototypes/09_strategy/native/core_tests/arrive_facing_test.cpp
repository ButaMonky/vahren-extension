// 移動命令に「着いたときの向き」を付けると、着いたあとにその向きを向くことを確かめる試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/arrive_facing_test.cpp battle_*.cpp classic_core.cpp -o /tmp/af && /tmp/af
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <cmath>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } } while (0)

static Battle *make(int &sq) {
	Battle *b = new Battle();
	const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b->set_map(W, H, hts, walk, mc, te);
	UnitType t; t.hp = 1000; t.atk = 0; t.speed = 4; t.cooldown = 100;
	const int tt = b->add_unit_type(t);
	b->begin(1);
	sq = b->add_squad(0, tt, Vec2(4, 12), Vec2(1, 0));
	b->add_squad(1, tt, Vec2(22, 22), Vec2(-1, 0));
	b->finish_setup();
	return b;
}
static void run(Battle &b, int n) { for (int i = 0; i < n; i++) b.step(); }

int main() {
	int sq = 0;
	Battle *b = make(sq);
	b->order_move_facing(sq, Vec2(4, 6), Vec2(0, 1));   // 北へ歩き、着いたら (0,1) を向く
	CHECK(b->squads[sq].has_arrive_facing, "向き付き命令は印を立てる");
	run(*b, 900);
	CHECK(b->squads[sq].order == ORDER_NONE, "着いたら移動命令は終わる");
	CHECK(std::fabs(b->squads[sq].facing.x) < 0.01f && b->squads[sq].facing.y > 0.99f, "着いたら指定した向きを向く");
	CHECK(!b->squads[sq].has_arrive_facing, "使ったら印を消す");
	delete b;

	b = make(sq);
	b->order_move_facing(sq, Vec2(4, 6), Vec2(0, 0));    // 長さ0は向きなし
	CHECK(!b->squads[sq].has_arrive_facing, "長さ0の向きは無視");
	b->order_move_facing(sq, Vec2(4, 6), Vec2(NAN, 1));
	CHECK(!b->squads[sq].has_arrive_facing, "非有限の向きは無視");
	b->order_move_facing(sq, Vec2(4, 6), Vec2(0, 1));
	b->order_move(sq, Vec2(10, 12));                     // 通常の移動命令で上書きされる
	CHECK(!b->squads[sq].has_arrive_facing, "通常の移動命令は向き指定を消す");
	b->order_move_facing(-1, Vec2(1, 1), Vec2(0, 1));    // 範囲外でも落ちない
	b->order_move_facing(99, Vec2(1, 1), Vec2(0, 1));
	delete b;

	// 別の命令で上書きされたら、向き指定は消える（あとで古い向きが突然効かない）
	b = make(sq);
	b->order_move_facing(sq, Vec2(4, 6), Vec2(0, 1));
	b->order_attack(sq, 1);
	CHECK(!b->squads[sq].has_arrive_facing, "攻撃命令は向き指定を消す");
	b->order_move_facing(sq, Vec2(4, 6), Vec2(0, 1));
	b->order_follow(b->squads[sq].leader, b->squads[1].leader);
	CHECK(!b->squads[sq].has_arrive_facing, "追従命令は向き指定を消す");
	delete b;
	std::printf(fails ? "FAIL\n" : "ok\n");
	return fails;
}
