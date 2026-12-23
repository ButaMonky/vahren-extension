// #2232 原作互換：連射の間隔と角度。
//   間隔：既定5（ClassicPart の初期値）、0 は同じコマに全部、負（−2 以下）は1コマに1発、正はそのまま。
//   角度：固定角 rush_degree があれば乱数角を使わない（乱数も引かない）。中央補正は整数。
//         乱数角は trunc(乱数 × 幅) − 幅/2（整数）。幅120・乱数0.75 → +30 度（Ex は逆回りなので −30）。
#include "battle_core.h"
#include <cassert>
#include <cmath>
#include <cstdio>
#include <vector>
using namespace vx;
struct W : ClassicWorld {
	int draws = 0;
	bool unit_alive(int u) const override { return u == 0 || u == 1; }
	Vec2 unit_center_px(int u) const override { return Vec2{float(100 + u * 100), 100}; }
	void units_in_rect(int, Vec2, float, float, bool, std::vector<int> &) const override {}
	bool hit(const ClassicShot &, const ClassicPart &, int) override { return false; }
	float rand01() override { draws++; return .75f; }
	Vec2 field_px() const override { return {800, 800}; }
};
static ClassicPart base() {
	ClassicPart p; p.func = CLASSIC_MISSILE; p.w = p.h = 8; p.speed = 1; p.time = 60; p.damage = -2; p.rush = 4;
	return p;
}
static std::vector<int> waits(ClassicPart p) {
	ClassicBook b; ClassicRunner r; W w; b.parts = {p};
	r.cast_part(b, 0, -1, 0, 0, {100, 100}, {200, 100}, 1, w);
	std::vector<int> out;
	for (auto &s : r.shots) out.push_back(s.wait);
	return out;
}
static std::vector<float> angles(ClassicPart p, int &draws) {
	ClassicBook b; ClassicRunner r; W w; b.parts = {p};
	r.cast_part(b, 0, -1, 0, 0, {100, 100}, {200, 100}, 1, w);
	draws = w.draws;
	std::vector<float> out;
	for (auto &s : r.shots) out.push_back(std::round(std::atan2(s.dir.y, s.dir.x) * 180.0f / 3.14159265f * 100.0f) / 100.0f);
	return out;
}
int main() {
	ClassicPart p = base();
	assert(p.rush_interval == 5);
	assert((waits(p) == std::vector<int>{0, 5, 10, 15}));
	std::puts("ok 既定の間隔は5");
	p.rush_interval = 0;
	assert((waits(p) == std::vector<int>{0, 0, 0, 0}));
	std::puts("ok 間隔0は同じコマに全部");
	p.rush_interval = -2;
	assert((waits(p) == std::vector<int>{0, 1, 2, 3}));
	std::puts("ok 負の間隔は1コマに1発");
	p.rush_interval = 3;
	assert((waits(p) == std::vector<int>{0, 3, 6, 9}));
	std::puts("ok 正の間隔はそのまま");
	int draws = 0;
	ClassicPart a = base(); a.rush_interval = 0; a.rush_degree = 91; a.rush_random_degree = 120;
	auto fixed = angles(a, draws);
	// trunc(91×3/2)=136 → 各発 −136, −45, 46, 137（Ex の角度）
	assert(draws == 0 && (fixed == std::vector<float>{-136, -45, 46, 137}));
	std::puts("ok 固定角があれば乱数角を使わず、中央補正は整数");
	ClassicPart c = base(); c.rush_interval = 0; c.rush_random_degree = 120;
	auto rnd = angles(c, draws);
	assert(draws == 4 && (rnd == std::vector<float>{-30, -30, -30, -30}));
	std::puts("ok 乱数角は trunc(乱数×幅)−幅/2");
	return 0;
}
