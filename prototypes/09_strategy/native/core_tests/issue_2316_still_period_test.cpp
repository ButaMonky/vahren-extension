// #2316 原作互換：止まっている弾の next_interval（正の周期）。原作 0x54C728–768 は、更新前の経過が time 以下なら
// 足した後の経過を周期で割り、余り0で子を出す。time=3 の弾の1〜4更新目までの子の累計：周期1は 1,2,3,4、周期2は 0,1,1,2。
// step_chain を通る形（追尾なし）は前から同じ数え方。追尾（homing=origin など）で一般の更新を通る止まった弾も揃える。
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
static std::vector<int> run(int period, int time, int frames, float homing = 0.0f, bool first = false, float speed = 0.0f) {
	ClassicBook b; ClassicRunner r; W w;
	ClassicPart p; p.func = CLASSIC_MISSILE; p.w = p.h = 8; p.speed = speed; p.time = time; p.damage = -3; p.next_interval = period;
	p.homing = homing; p.next_first = first;
	p.next[CLASSIC_NEXT] = {1};
	ClassicPart c; c.func = CLASSIC_MISSILE; c.w = c.h = 8; c.speed = 0; c.time = 100; c.damage = -3;
	b.parts = {p, c};
	r.cast_part(b, 0, -1, 0, 0, {100, 100}, {200, 100}, 1, w);
	std::vector<int> out;
	for (int i = 1; i <= frames; i++) {
		r.step_frame(b, w);
		int n = 0;
		for (auto &s : r.shots) n += s.part == 1;
		out.push_back(n);
	}
	return out;
}
static void show(const char *name, const std::vector<int> &v) {
	std::printf("%s:", name);
	for (int n : v) std::printf(" %d", n);
	std::puts("");
	std::fflush(stdout);
}
int main() {
	for (float homing : {0.0f, -180.0f}) {
		auto a = run(1, 3, 4, homing);
		show("周期1", a);
		assert((a == std::vector<int>{1, 2, 3, 4}));
		auto b = run(2, 3, 4, homing);
		show("周期2", b);
		assert((b == std::vector<int>{0, 1, 1, 2}));
	}
	std::puts("ok 止まった弾は追尾の有無に関わらず、更新後の経過で数え、time の終わりの更新でも出す");
	// next_first＋周期12・time41（Issue コメントの MZNNYI と同じ形）：初回は next_first の1回だけ、次は経過12。
	auto m = run(12, 41, 13, -180.0f, true);
	show("next_first+周期12", m);
	assert(m[0] == 1 && m[10] == 1 && m[11] == 2);
	std::puts("ok next_first と周期が最初の更新で重ならない");
	return 0;
}
