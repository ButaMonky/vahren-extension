#include "battle_core.h"
#include <cassert>
#include <algorithm>
#include <cmath>
#include <cstdio>
using namespace vx;

namespace {
struct World : ClassicWorld {
	bool unit_alive(int id) const override { return id >= 0; }
	Vec2 unit_center_px(int id) const override { return {100.0f + 64.0f * id, 100.0f}; }
	void units_in_rect(int, Vec2, float, float, bool, std::vector<int> &) const override {}
	bool hit(const ClassicShot &, const ClassicPart &, int) override { assert(false); return false; }
	float rand01() override { return 0.5f; }
};
bool near(float a, float b) { return std::fabs(a - b) < 0.006f; }
void run(int range, bool marked, int last_update) {
	ClassicPart part;
	part.func = CLASSIC_MISSILE;
	part.damage = -3;
	part.time = 17;
	part.wait_time = 1;
	part.speed = 1.15f;
	part.range = float(range);
	part.alpha = 255;
	part.w = part.h = 0;
	part.vt_warning_post_range = marked;
	part.resize_w = {3, 0, 40, 40};
	part.resize_h = {2, 0, 35, 35};
	part.resize_a = {15, 10, 0, 255};
	part.resize_s = {1.05f, 26, 0.1f, -1};
	part.resize_reverse = 26;
	ClassicBook book;
	book.parts = {part};
	book.skills.push_back({0});
	World world;
	ClassicRunner runner;
	runner.cast(book, 0, 0, 0, {100, 100}, {164, 100}, 1, world);
	assert(runner.shots.size() == 1);
	runner.step_frame(book, world); // One waiting update, before active ageing.
	assert(runner.shots.size() == 1 && runner.shots.front().frame == 0);
	assert(runner.shots.front().alpha == (marked ? 0 : 255));
	float alpha = marked ? 0.0f : 255.0f;
	for (int age = 1; age < last_update; ++age) {
		runner.step_frame(book, world);
		assert(runner.shots.size() == 1);
		const ClassicShot &shot = runner.shots.front();
		assert(shot.frame == age);
		assert(shot.w == 40 && shot.h == 35);
		if (marked && age > 10) alpha = std::clamp(alpha + ((age / 26) % 2 ? -15.0f : 15.0f), 0.0f, 255.0f);
		if (shot.alpha != alpha) std::fprintf(stderr, "range=%d marked=%d age=%d alpha=%g expected=%g\n", range, marked, age, shot.alpha, alpha);
		assert(shot.alpha == alpha);
		if (marked && range == 30 && age >= 29)
			assert(near(shot.travel, 30.2f) && near(shot.speed, 0.1f));
	}
	runner.step_frame(book, world);
	assert(runner.shots.empty());
	printf("range=%d marked=%d expires on active update %d\n", range, marked, last_update);
}
}
int main() {
	run(20, true, 35);
	run(30, true, 45);
	run(40, true, 72);
	run(30, false, 18);
	puts("warning post-range: 4/4");
}
