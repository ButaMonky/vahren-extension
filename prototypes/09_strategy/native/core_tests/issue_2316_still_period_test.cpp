// #2316 原作互換：止まっている弾の next_interval（正の周期）。原作 0x54C728–768 は、更新前の経過が time 以下なら
// 足した後の経過を周期で割り、余り0で子を出す。time=3 の弾の1〜4更新目までの子の累計：周期1は 1,2,3,4、周期2は 0,1,1,2。
#include "battle_core.h"
#include <cassert>
#include <cstdio>
#include <vector>
using namespace vx;
struct W : ClassicWorld {
	bool unit_alive(int u) const override { return u == 0 || u == 1; }
	Vec2 unit_center_px(int u) const override { return Vec2{float(100 + u * 100), 100}; }
	void units_in_rect(int, Vec2, float, float, bool, std::vector<int> &) const override {}
	bool hit(const ClassicShot &, const ClassicPart &, int) override { return false; }
	float rand01() override { return .5f; }
	Vec2 field_px() const override { return {800, 800}; }
};
static std::vector<int> run(int period, float speed = 0.0f) {
	ClassicBook b; ClassicRunner r; W w;
	ClassicPart p; p.func = CLASSIC_MISSILE; p.w = p.h = 8; p.speed = speed; p.time = 3; p.damage = -3; p.next_interval = period;
	p.next[CLASSIC_NEXT] = {1};
	ClassicPart c; c.func = CLASSIC_MISSILE; c.w = c.h = 8; c.speed = 0; c.time = 100; c.damage = -3;
	b.parts = {p, c};
	r.cast_part(b, 0, -1, 0, 0, {100, 100}, {200, 100}, 1, w);
	std::vector<int> out;
	for (int i = 1; i <= 4; i++) {
		r.step_frame(b, w);
		int n = 0;
		for (auto &s : r.shots) n += s.part == 1;
		out.push_back(n);
	}
	return out;
}
int main() {
	auto a = run(1);
	std::printf("周期1: %d %d %d %d\n", a[0], a[1], a[2], a[3]);
	assert((a == std::vector<int>{1, 2, 3, 4}));
	std::puts("ok 周期1は更新ごと、time の終わりの更新でも出す");
	auto b = run(2);
	std::printf("周期2: %d %d %d %d\n", b[0], b[1], b[2], b[3]);
	assert((b == std::vector<int>{0, 1, 1, 2}));
	std::puts("ok 周期2は経過2・4で出す（初回は経過1なので出ない）");
	return 0;
}
