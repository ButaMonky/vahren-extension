// #2534 原作互換：wait_time=0 でも wait_time2 の抽選で待ちが出た弾は、生成時と待ち終わりの2回鳴る
// （原作 0x582006 生成・0x54BA38 通常の更新）。抽選で待ち0・音なし・連射・W2=0 は生成時の1回だけ（または0回）。
#include "battle_core.h"
#include <cassert>
#include <cstdio>
#include <vector>
using namespace vx;
struct W : ClassicWorld {
	ClassicRunner *r;
	std::vector<int> frames;
	bool unit_alive(int u) const override { return u == 0 || u == 1; }
	Vec2 unit_center_px(int u) const override { return Vec2{float(96 + u * 30), 96}; }
	void units_in_rect(int, Vec2, float, float, bool, std::vector<int> &) const override {}
	bool hit(const ClassicShot &, const ClassicPart &, int) override { return false; }
	void sound(int n, int) override { frames.push_back(n == 9 ? r->frame_count : -100); }
	float rand01() override { return .75f; }
	Vec2 field_px() const override { return {400, 400}; }
};
static std::vector<int> go(int wait2, int sound, int rush, int &made_wait) {
	ClassicBook b; ClassicRunner r; W w; w.r = &r;
	ClassicPart p; p.func = CLASSIC_MISSILE; p.wait_time = 0; p.wait_time2 = wait2; p.rush = rush; p.rush_interval = 5;
	p.sound = sound; p.w = p.h = 16; p.speed = 1; p.time = 40;
	b.parts = {p};
	assert(r.cast_part(b, 0, -1, 0, 0, {96, 96}, {126, 96}, 1, w) == rush);
	made_wait = r.shots.empty() ? -1 : r.shots[0].wait;
	for (int i = 1; i <= 20; i++) r.step_frame(b, w);
	return w.frames;
}
int main() {
	int wt = 0;
	// W2=5・乱数0.75 → 待ち3。生成（0）と待ち終わり（3）の2回。
	auto a = go(5, 9, 1, wt);
	assert(wt == 3 && a.size() == 2 && a[0] == 0 && a[1] == 3);
	std::puts("ok 待ちが出た弾は生成と待ち終わりの2回");
	// W2=1 → 抽選の待ち0。生成の1回だけ。
	auto b = go(1, 9, 1, wt);
	assert(wt == 0 && b.size() == 1 && b[0] == 0);
	std::puts("ok 抽選で待ち0なら1回");
	// W2=0 → 待ちなし。1回。
	auto c = go(0, 9, 1, wt);
	assert(c.size() == 1 && c[0] == 0);
	std::puts("ok wait_time2=0 は1回");
	// 音なし → 0回。
	auto d = go(5, -1, 1, wt);
	assert(d.empty());
	std::puts("ok 音なしは0回");
	// 連射は今回の対象外（生成の1回のまま）。
	auto e = go(5, 9, 2, wt);
	assert(e.size() == 1 && e[0] == 0);
	std::puts("ok 連射は生成の1回のまま");
	return 0;
}
