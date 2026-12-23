// #1493 段階2：原作式の技の弾（ClassicRunner）の C++ 単体試験。自作の数値だけを使う。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/classic_shot_test.cpp classic_core.cpp battle_*.cpp -o classic_shot_test && ./classic_shot_test
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 解析資料 §11 の当たりの規則ごとに1件ずつ：動く弾の hard、止まった弾の hard=0 で1回、damage −1、−2 以下、
// onehit、bom、next_first・next_interval・next_last・当たったとき、rush、部品の輪の上限。
#include "battle_core.h"
#include <cmath>
#include <cstdio>
#include <vector>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

// 試しの世界：敵は四角の中心が並ぶ点（px）。半径 r の円と四角の重なりで当たりを見る。
struct FakeWorld : ClassicWorld {
	struct U { Vec2 p; int team; bool alive = true; int hits = 0; int hp = 0; int kind = 0; };   // hp 0＝倒れない
	std::vector<U> units;
	std::vector<int> hit_log;      // 当たった部品の番号
	float r = 8;
	Rng rng;
	bool unit_alive(int u) const override { return u >= 0 && u < (int)units.size() && units[u].alive; }
	Vec2 unit_center_px(int u) const override { return units[u].p; }
	void units_in_rect(int team, Vec2 c, float w, float h, bool first, std::vector<int> &out) const override {
		for (int i = 0; i < (int)units.size(); i++) {
			const U &u = units[i];
			if (!u.alive || u.team == team) continue;
			const float dx = std::max(0.0f, std::fabs(u.p.x - c.x) - w * 0.5f);
			const float dy = std::max(0.0f, std::fabs(u.p.y - c.y) - h * 0.5f);
			if (dx * dx + dy * dy <= r * r) {
				out.push_back(i);
				if (first) return;
			}
		}
	}
	bool hit(const ClassicShot &, const ClassicPart &part, int victim) override {
		units[victim].hits++;
		hit_log.push_back((int)(&part - parts_base));
		if (units[victim].hp > 0 && --units[victim].hp == 0) {
			units[victim].alive = false;
			return true;
		}
		return false;
	}
	int unit_kind(int u) const override { return units[u].kind; }
	float rand01() override { return rng.randf(); }
	const ClassicPart *parts_base = nullptr;
};

static ClassicPart missile(float speed, float range) {
	ClassicPart p;
	p.func = CLASSIC_MISSILE;
	p.has_str = true;
	p.speed = speed;
	p.range = range;
	p.w = 8;
	p.h = 8;
	return p;
}

static int run(ClassicBook &book, FakeWorld &w, ClassicRunner &r, int frames) {
	w.parts_base = book.parts.data();
	for (int i = 0; i < frames; i++) r.step_frame(book, w);
	int total = 0;
	for (auto &u : w.units) total += u.hits;
	return total;
}

static ClassicBook one(const ClassicPart &p) {
	ClassicBook b;
	b.parts.push_back(p);
	b.skills.push_back({0});
	return b;
}

int main() {
	// 入口の向きが斜めのときも、目標なしの出口は移動予定距離だけ離れる。
	// 射程の違う静止子・目標を明示的に渡す子はずらさない。
	for (int mode = 0; mode < 3; ++mode) {
		FakeWorld w;
		w.units.push_back({Vec2(40, 60), 1});
		ClassicPart p = missile(0, 0);
		p.has_str = false;
		p.damage = -3;
		p.time = 0;
		p.slide_stamp = true;
		p.slide = 100;
		p.next_last = true;
		p.send_target = mode == 2;
		p.next[CLASSIC_NEXT].push_back(1);
		ClassicBook b = one(p);
		ClassicPart child = missile(0, mode == 1 ? 0 : 100);
		child.has_str = false;
		child.damage = -3;
		child.time = 9;
		b.parts.push_back(child);
		ClassicRunner r;
		r.cast(b, 0, -1, 0, Vec2(10, 20), Vec2(40, 60), 0, w);
		run(b, w, r, 2);
		const Vec2 expected = mode == 0 ? Vec2(70, 100) : Vec2(10, 20);
		CHECK(r.shots.size() == 1 && r.shots[0].part == 1 &&
				(r.shots[0].pos - expected).length_sq() < 0.001f, "留まる移動の出口だけをずらす");
	}
	{   // 動く弾 hard=0：最初の敵に1回当たって消える（貫かない）。
		ClassicBook b = one(missile(10, 400));
		FakeWorld w; w.units = {{Vec2(100, 0), 1}, {Vec2(140, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 60);
		CHECK(w.units[0].hits == 1 && w.units[1].hits == 0, "hard=0 の弾は最初の1体で止まる");
		CHECK(r.shots.empty(), "当たった弾は消える");
	}
	{   // 動く弾 hard=4：貫いて、4コマごとに当たり直す。
		ClassicPart p = missile(2, 400); p.hard = 4;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(100, 0), 1}, {Vec2(200, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 200);
		CHECK(w.units[0].hits >= 2 && w.units[1].hits >= 2, "hard の弾は貫いて当たり直す");
		CHECK(w.units[0].hits <= 3, "当たり直しは hard コマおき（重なる 8+8+4px を 2px ずつ ≒ 2〜3回）");
	}
	{   // 止まった弾 hard=0：経過 == damage+1 の1回だけ調べる（bom で範囲の全員）。
		ClassicPart p = missile(0, 0); p.time = 20; p.damage = 3; p.bom = true; p.w = 64; p.h = 64;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(10, 0), 1}, {Vec2(-10, 5), 1}, {Vec2(300, 0), 1}, {Vec2(0, 0), 0}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 30);
		CHECK(w.units[0].hits == 1 && w.units[1].hits == 1, "止まった bom は範囲の全員に1回");
		CHECK(w.units[2].hits == 0 && w.units[3].hits == 0, "範囲の外と味方には当たらない");
	}
	{   // 止まった弾 hard=5：5コマごと。time 20 なら f=20 のコマは先に終わるので f=0,5,10,15 の4回。
		ClassicPart p = missile(0, 0); p.time = 20; p.hard = 5; p.bom = true; p.w = 64; p.h = 64;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(10, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 40);
		CHECK(w.units[0].hits == 4, "止まった弾の hard は hard コマごと（終わりの判定が先）");
	}
	{   // damage −1：当たるがダメージなし。−2：調べない。
		ClassicPart p = missile(10, 400); p.damage = -1;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(100, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 60);
		CHECK(w.units[0].hits == 0 && r.shots.empty(), "damage −1 は当たって消えるがダメージなし");
		ClassicPart q = missile(10, 400); q.damage = -2;
		ClassicBook b2 = one(q);
		FakeWorld w2; w2.units = {{Vec2(100, 0), 1}};
		ClassicRunner r2; r2.cast(b2, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w2);
		run(b2, w2, r2, 25);
		CHECK(w2.units[0].hits == 0 && r2.shots.size() == 1, "damage −2 は当たりを調べず飛び続ける");
	}
	{   // range：進んだ距離が range 以上で終わり、next_last の部品を出す。
		ClassicPart a = missile(10, 100); a.next_last = true; a.next[CLASSIC_NEXT] = {1};
		ClassicPart c = missile(0, 0); c.time = 2; c.damage = -2;
		ClassicBook b; b.parts = {a, c}; b.skills = {{0}};
		FakeWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		run(b, w, r, 9);
		CHECK(r.shots.size() == 1 && r.shots[0].part == 0, "range の前は飛んでいる");
		run(b, w, r, 1);
		CHECK(r.shots.size() == 1 && r.shots[0].part == 1, "range で終わって next_last を出す");
		CHECK(std::fabs(r.shots[0].pos.x - 100.0f) < 0.01f, "次の部品は終わった所から");
	}
	{   // 当たったとき・next_first・next_interval。
		ClassicPart a = missile(10, 400); a.next[CLASSIC_NEXT] = {1};
		ClassicPart c = missile(0, 0); c.time = 10; c.damage = -2;
		ClassicBook b; b.parts = {a, c}; b.skills = {{0}};
		FakeWorld w; w.units = {{Vec2(100, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 12);
		CHECK(r.shots.size() == 1 && r.shots[0].part == 1 && std::fabs(r.shots[0].pos.x - 100.0f) < 0.01f,
				"当たったとき：当たった相手の所から次の部品");
		ClassicPart f = missile(10, 50); f.next_first = true; f.next[CLASSIC_NEXT] = {1};
		ClassicBook bf; bf.parts = {f, c}; bf.skills = {{0}};
		FakeWorld wf;
		ClassicRunner rf; rf.cast(bf, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, wf);
		run(bf, wf, rf, 2);
		CHECK(rf.shots.size() == 2 && rf.shots[1].part == 1 && std::fabs(rf.shots[1].pos.x) < 0.01f, "next_first は最初のコマ");
		// #2293 原作0.67の追試。活動更新を1から数え、周期と解除が重なると解除を優先。
		auto periods = [](float speed, float range) {
			ClassicPart iv = missile(speed, range);
			iv.time = 30; iv.next_interval = 10; iv.next[CLASSIC_NEXT] = {1}; iv.damage = -2;
			ClassicPart kid = missile(0, 0); kid.time = 1; kid.damage = -2;
			ClassicBook bi; bi.parts = {iv, kid}; bi.skills = {{0}};
			FakeWorld wi;
			ClassicRunner ri; ri.cast(bi, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, wi);
			std::vector<int> ticks;
			for (int i = 1; i <= 61; i++) {
				ri.step_frame(bi, wi);
				for (const auto &s : ri.shots) if (s.part == 1 && s.frame == 0) ticks.push_back(i);
			}
			return ticks;
		};
		CHECK(periods(1, 0) == std::vector<int>({10, 20}), "直進・射程0は30回目の周期より先に消える");
		CHECK(periods(0, 0) == std::vector<int>({10, 20, 30}), "静止は30回目の周期が残る");
		CHECK(periods(1, 5) == std::vector<int>({10, 20, 30}), "射程5の直進は35回目に消える");
		CHECK(periods(1, 30) == std::vector<int>({10, 20, 30, 40, 50}), "直進の寿命は射程端から数える");
	}
	{   // PR130 の静止・移動・接触。子の時刻だけでなく、元の弾が消える更新も比較。
		auto trace = [](float speed, int hard, bool overlap, bool first, int interval) {
			ClassicPart p = missile(speed, 5);
			p.time = 4; p.next_last = true; p.next_first = first; p.next_interval = interval;
			p.hard = hard; p.next[CLASSIC_NEXT] = {1};
			ClassicPart kid = missile(0, 0); kid.time = 1; kid.damage = -2;
			ClassicBook b; b.parts = {p, kid}; b.skills = {{0}};
			FakeWorld w;
			if (overlap) w.units = {{Vec2(0, 0), 1}};
			w.parts_base = b.parts.data();
			ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
			std::vector<int> events;
			for (int i = 1; i <= 10; i++) {
				r.step_frame(b, w);
				bool parent = false;
				for (const auto &s : r.shots) {
					if (s.part == 0) parent = true;
					if (s.part == 1 && s.frame == 0) events.push_back(i);
				}
				if (!parent) { events.push_back(-i); break; }
			}
			return events;
		};
		CHECK(trace(0, 0, false, true, 2) == std::vector<int>({1, 2, 4, 6, -6}), "静止の初回・周期・終了");
		CHECK(trace(2, 0, false, true, 2) == std::vector<int>({1, 2, 4, 4, 6, -7}), "射程端と周期を同じ更新で出す");
		CHECK(trace(0, 0, true, false, 0) == std::vector<int>({1, -6}), "接触時に出し、期限に再発火しない");
		CHECK(trace(0, 2, true, false, 0) == std::vector<int>({1, 3, 5, 6, -6}), "再接触と期限が両立");
		CHECK(trace(0, 0, true, false, 2) == std::vector<int>({2, 4, -6}), "接触後も周期は残る");
	}
	{   // #2231 通常弾の選択。生成した子の番号だけを比較し、乱数列には依存しない。
		ClassicPart p = missile(0, 0);
		p.time = 10; p.damage = -2; p.next_first = true;
		p.next[CLASSIC_NEXT2] = {1, 1, 2};
		auto children = [](ClassicPart parent, int cursor = 0, int *after = nullptr) {
			ClassicPart kid = missile(0, 0); kid.time = 5; kid.damage = -2;
			ClassicPart blank; blank.vt_blank = true;
			ClassicBook b; b.parts = {parent, kid, kid, blank}; b.skills = {{0}};
			FakeWorld w; ClassicRunner r;
			r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
			r.shots[0].order_cursor = cursor;
			run(b, w, r, 1);
			if (after) *after = r.shots[0].order_cursor;
			std::vector<int> ids;
			for (const auto &s : r.shots) if (s.part != 0) ids.push_back(s.part);
			return ids;
		};
		using Ids = std::vector<int>;
		CHECK(children(p) == Ids({1,1,2}), "従来の作品では全件");
		p.vt_chain = true;
		const auto choice = children(p);
		CHECK(choice == Ids({1}) || choice == Ids({2}), "重複のある抽選も1件だけ");
		p.next_order = true; int after = 0;
		CHECK(children(p, 2, &after) == Ids({2}) && after == 3, "順次の末尾");
		CHECK(children(p, 5, &after) == Ids({1}) && after == 1, "範囲外は先頭に戻す");
		p.next[CLASSIC_NEXT2] = {1,3,2};
		CHECK(children(p, 1, &after).empty() && after == 2, "空き枠も位置を進める");
		p.next[CLASSIC_NEXT] = {2};
		CHECK(children(p, 0, &after) == Ids({2}) && after == 0, "nextはnext2より優先");
		p.next[CLASSIC_NEXT3] = {1,2};
		CHECK(children(p, 1, &after) == Ids({1,2}) && after == 1, "next3は順次指定でも全件を優先");
		p.next[CLASSIC_NEXT3] = {1,3,2};
		CHECK(children(p) == Ids({1}), "next3の空き枠で残りを打ち切る");
		p.next[CLASSIC_NEXT4] = {2};
		CHECK(children(p) == Ids({2,2,2}), "未接触のnext4はnext3の件数だけ再選択");
		p.next[CLASSIC_NEXT4] = {3};
		CHECK(children(p).empty(), "未接触のnext4が空き枠なら発生しない");
	}
	{   // 接触経路と期限経路を別の子で見分ける。範囲内の2体は移動前の位置でのみ重なる。
		ClassicPart p = missile(40, 40);
		p.time = 4; p.next_last = true; p.bom = true;
		p.next[CLASSIC_NEXT3] = {1}; p.next[CLASSIC_NEXT4] = {2};
		ClassicPart kid = missile(0, 0); kid.time = 5; kid.damage = -2;
		ClassicBook b; b.parts = {p, kid, kid}; b.skills = {{0}};
		FakeWorld w; w.units = {{Vec2(0, 0), 1}, {Vec2(2, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		run(b, w, r, 1);
		CHECK(r.shots.size() == 3 && r.shots[1].part == 1 && r.shots[2].part == 1, "移動前の2体の接触ではnext3だけ");
		run(b, w, r, 4);
		CHECK(r.shots.size() == 2 && r.shots[0].part == 1 && r.shots[1].part == 1, "接触停止後にnext4を出さない");
		FakeWorld empty;
		ClassicRunner miss; miss.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, empty);
		run(b, empty, miss, 2);
		CHECK(miss.shots.size() == 2 && miss.shots[1].part == 2 && miss.shots[1].pos.x == 40 &&
				miss.shots[0].pos.x == 80, "未接触では射程端のnext4だけ、親はその後も移動");
	}
	{   // onehit：hard があっても1回で終わる。
		ClassicPart p = missile(2, 400); p.hard = 2; p.onehit = true;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(100, 0), 1}, {Vec2(150, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 200);
		CHECK(w.units[0].hits == 1 && w.units[1].hits == 0, "onehit は貫く弾でも1回で終わる");
	}
	{   // rush 3・rush_interval 5：3発、5コマずつずれて出る。rush_degree で開く。
		ClassicPart p = missile(10, 400); p.rush = 3; p.rush_interval = 5; p.rush_degree = 10; p.damage = -2;
		ClassicBook b = one(p);
		FakeWorld w;
		ClassicRunner r;
		const int made = r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		run(b, w, r, 1);
		CHECK(made == 3 && r.shots.size() == 3, "rush 3 で3発");
		CHECK(r.shots[1].wait == 4 && r.shots[2].wait == 9, "rush_interval でずれる");
		CHECK(r.shots[0].dir.y < -0.1f && std::fabs(r.shots[1].dir.y) < 1e-4f && r.shots[2].dir.y > 0.1f, "rush_degree で左右に開く");
	}
	{   // 部品の輪：自分を next_interval ごとに出し続けても、1つの発動の弾の数は上限で止まる。
		ClassicPart p = missile(1, 0); p.time = 5; p.next_interval = 1; p.next[CLASSIC_NEXT] = {0}; p.damage = -2;
		ClassicBook b = one(p);
		FakeWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		run(b, w, r, 200);
		CHECK(r.cast_counts.back() == ClassicRunner::SHOTS_PER_CAST_MAX, "輪の弾は1つの発動につき上限まで");
		run(b, w, r, 20);
		CHECK(r.shots.empty(), "上限の後は増えずに消えていく");
	}
	{   // 近接（sword）：狙う相手に1回当てて、相手の所から次の部品。
		ClassicPart s; s.func = CLASSIC_SWORD; s.has_str = true; s.next[CLASSIC_NEXT] = {1};
		ClassicPart c = missile(0, 0); c.time = 1; c.damage = -2;
		ClassicBook b; b.parts = {s, c}; b.skills = {{0}};
		FakeWorld w; w.units = {{Vec2(20, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 2);
		CHECK(w.units[0].hits == 1 && r.shots.size() == 1 && r.shots[0].part == 1, "sword は1回当てて次の部品");
	}
	{   // homing：向きを1コマ最大 homing 度ずつ相手へ曲げる。
		ClassicPart p = missile(4, 1000); p.homing = 10; p.damage = -1;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(0, 200), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), 0, w);
		run(b, w, r, 120);
		CHECK(r.shots.empty(), "homing は横を向いて撃っても相手に届く");
	}
	// ---- 段階4（#1495）：動きの型と変化 ----
	{   // throw：放物線で飛び、途中の敵には当たらず、落ちた所で1回当たる。time は落ちてからのコマ。
		ClassicPart p = missile(10, 0); p.movetype = CLASSIC_MOVE_THROW; p.time = 5;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(50, 0), 1}, {Vec2(100, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), 1, w);
		run(b, w, r, 5);
		CHECK(std::fabs(r.shots[0].pos.x - 50) < 0.01f && std::fabs(r.shots[0].z - 50) < 0.01f,
				"throw：半分進んだ所で山の高さ（距離100 × 50% = 50px）");
		run(b, w, r, 5);
		CHECK(w.units[0].hits == 0 && w.units[1].hits == 1, "throw：空中の敵には当たらず、落ちた所の敵に当たる");
	}
	{   // throw：落ちた後 time コマで消える（hard≠0 なら落ちてから hard コマごとに当たる）。
		ClassicPart p = missile(50, 0); p.movetype = CLASSIC_MOVE_THROW; p.time = 6; p.hard = 3;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(100, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), 0, w);
		run(b, w, r, 30);
		CHECK(w.units[0].hits == 3 && r.shots.empty(), "throw hard=3 time=6：落ちてから 0・3・6 コマ目の3回当たって消える");
	}
	{   // drop：目標の上 height から speed ずつ落ち、落ちたコマに当たる。
		ClassicPart p = missile(20, 0); p.movetype = CLASSIC_MOVE_DROP; p.height = 100; p.time = 3;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(60, 60), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(60, 60), 0, w);
		CHECK(r.pending.empty() && r.shots.size() == 1 && r.shots[0].pos.x == 60 && r.shots[0].z == 100,
				"drop：目標の所の高さ100に出る");
		run(b, w, r, 4);
		CHECK(w.units[0].hits == 0, "drop：落ちるまで当たらない");
		run(b, w, r, 1);
		CHECK(w.units[0].hits == 1, "drop：5コマ目に落ちて当たる");
	}
	{   // drop で speed が負：地面から上がる。すぐ当たる。
		ClassicPart p = missile(-10, 0); p.movetype = CLASSIC_MOVE_DROP; p.height = 30; p.time = 10; p.hard = 100;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(60, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(60, 0), 0, w);
		run(b, w, r, 5);
		CHECK(w.units[0].hits == 1 && r.shots[0].z == 30, "drop 上がる型：最初のコマに当たり、height まで上がって止まる");
	}
	{   // #2013 time を書かない上がる drop：原作は time の既定が 0 で、上がりきった後に終わる（next_last を出す）。
		ClassicPart p = missile(-10, 0); p.movetype = CLASSIC_MOVE_DROP; p.height = 30; p.damage = -3; p.next_last = true;
		ClassicPart after = missile(0, 0); after.time = 5; after.damage = -3;
		p.next[CLASSIC_NEXT] = {1};
		ClassicBook b; b.parts = {p, after}; b.skills = {{0}};
		FakeWorld w; w.units = {{Vec2(60, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(60, 0), 0, w);
		run(b, w, r, 2);
		CHECK(r.shots.size() == 1 && r.shots[0].part == 0 && r.shots[0].z == 20, "#2013 上がる drop（time なし）：上がっている間は残る");
		run(b, w, r, 3);
		CHECK(r.shots.size() == 1 && r.shots[0].part == 1, "#2013 上がる drop（time なし）：上がりきった次のコマで終わり、next_last を出す");
	}
	{   // #2013 time を書かない落ちる drop で hard≠0：落ちた次のコマで終わる（残り続けない）。
		ClassicPart p = missile(20, 0); p.movetype = CLASSIC_MOVE_DROP; p.height = 40; p.hard = 4;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(60, 60), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(60, 60), 0, w);
		run(b, w, r, 20);
		CHECK(w.units[0].hits == 1 && r.shots.empty(), "#2013 落ちる drop hard=4（time なし）：落ちたコマに1回当たって消える");
	}
	{   // arc：半円で飛ぶ。90度で真ん中・高さ＝半径。
		ClassicPart p = missile(30, 0); p.movetype = CLASSIC_MOVE_ARC; p.time = 0;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(50, 0), 1}, {Vec2(100, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), 1, w);
		run(b, w, r, 3);
		CHECK(std::fabs(r.shots[0].pos.x - 50) < 0.01f && std::fabs(r.shots[0].z - 50) < 0.01f, "arc：90度で真ん中、高さは半径50");
		run(b, w, r, 10);
		CHECK(w.units[0].hits == 0 && w.units[1].hits == 1 && r.shots.empty(), "arc：落ちた所で当たり、time 0 で消える");
	}
	{   // circle：持ち主のまわりを回る（右回り、1コマ90度）。
		ClassicPart p = missile(32.0f * 3.14159265f / 2.0f, 0); p.movetype = CLASSIC_MOVE_CIRCLE; p.circle_spin = 2; p.time = 20;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(0, 0), 0}, {Vec2(0, 32), 1}};
		ClassicRunner r; r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(100, 0), 1, w);
		CHECK(std::fabs(r.shots[0].pos.x - 32) < 0.01f, "circle：出す向きに半径32で出る");
		run(b, w, r, 1);
		CHECK(w.units[1].hits == 1, "circle：90度回った所の敵に当たる");
	}
	{   // circle：height は1周ごとに伸びる半径。持ち主が動くとついて行く。
		ClassicPart p = missile(10, 0); p.movetype = CLASSIC_MOVE_CIRCLE; p.circle_spin = 1; p.height = 64; p.time = 1000;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(0, 0), 0}};
		ClassicRunner r; r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		float turned = 0;
		for (int i = 0; i < 2000 && std::fabs(turned) < 360; i++) {
			const float before = r.shots[0].turn;
			run(b, w, r, 1);
			turned += r.shots[0].turn - before;
		}
		CHECK(turned < 0 && std::fabs(r.shots[0].radius - 96) < 1.5f, "circle：左回りで1周すると半径が 32 → 96");
		w.units[0].p = Vec2(500, 0);
		run(b, w, r, 1);
		CHECK(std::fabs(r.shots[0].pos.distance_to(Vec2(500, 0)) - r.shots[0].radius) < 0.01f, "circle：動いた持ち主のまわりを回る");
	}
	{   // swing：start_degree −90 から目標の側へ range 度振る。
		ClassicPart p = missile(30, 120); p.movetype = CLASSIC_MOVE_SWING; p.start_degree = -90; p.start_degree_type = 1; p.h = 96;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(0, 0), 0}, {Vec2(48, 0), 1}};
		ClassicRunner r; r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(100, 0), 1, w);
		CHECK(std::fabs(r.shots[0].pos.y - 48) < 0.01f, "swing：−90度（原作は反時計回りが＋なので画面の下）ずれた所（持ち主から h の半分）に出る");
		run(b, w, r, 1);
		CHECK(w.units[1].hits == 0, "swing：30度ではまだ届かない");
		run(b, w, r, 2);
		CHECK(w.units[1].hits == 1, "swing：振っている途中で目標の側の敵に当たる");
	}
	{   // swing：range 度振りきると消える。
		ClassicPart p = missile(30, 120); p.movetype = CLASSIC_MOVE_SWING; p.start_degree = -90; p.start_degree_type = 1; p.h = 48;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(0, 0), 0}};
		ClassicRunner r; r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(100, 0), -1, w);
		run(b, w, r, 3);
		CHECK(r.shots.size() == 1, "swing：90度ではまだ残る");
		run(b, w, r, 1);
		CHECK(r.shots.empty(), "swing：120度振ったら消える");
	}
	{   // homing2：ずらした向きから目標へ直し、合ったらまっすぐ。
		ClassicPart p = missile(10, 0); p.start_degree = 60; p.start_degree_type = 1; p.homing2 = 10; p.time = 100; p.damage = -2;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(400, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(400, 0), 0, w);
		run(b, w, r, 3);
		CHECK(!r.shots[0].aligned, "homing2：3コマではまだ向きが合わない");
		run(b, w, r, 7);
		CHECK(r.shots[0].aligned, "homing2：向きが合う");
		const Vec2 d = r.shots[0].dir;
		w.units[0].p = Vec2(0, 400);
		run(b, w, r, 3);
		CHECK(r.shots[0].dir.distance_to(d) < 1e-4f, "homing2：合った後は目標が動いてもまっすぐ");
	}
	{   // resize：幅は resize_start から resize_interval ごとに足し、上限で止める。
		ClassicPart p = missile(0, 0); p.time = 50; p.damage = -2; p.w = 10;
		p.resize_w.step = 2; p.resize_interval = 2; p.resize_start = 4; p.resize_w.max = 14;
		ClassicBook b = one(p);
		FakeWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		run(b, w, r, 4);
		CHECK(r.shots[0].w == 10, "resize：resize_start まで変わらない");
		run(b, w, r, 1);
		CHECK(r.shots[0].w == 12, "resize：始まりのコマで足す");
		run(b, w, r, 10);
		CHECK(r.shots[0].w == 14, "resize：上限で止まる");
	}
	{   // resize_reverse：決めたコマ数ごとに増やす・減らすが入れ替わる。不透明度は 255 で止まる。
		ClassicPart p = missile(0, 0); p.time = 50; p.damage = -2; p.resize_a.step = -10; p.resize_reverse = 2;
		ClassicBook b = one(p);
		FakeWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		run(b, w, r, 2);
		CHECK(r.shots[0].alpha == 235, "resize_reverse：始めの2コマは減る");
		run(b, w, r, 3);
		CHECK(r.shots[0].alpha == 245, "resize_reverse：次の2コマは増え、その次はまた減る");
	}
	{   // resize_s：速さが変わる。
		ClassicPart p = missile(2, 0); p.time = 50; p.damage = -2; p.resize_s.step = 1;
		ClassicBook b = one(p);
		FakeWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		run(b, w, r, 3);
		CHECK(std::fabs(r.shots[0].travel - 12) < 0.01f, "resize_s：速さ 3・4・5 で 12 進む");
	}
	// ---- 段階4c（#1690）：follow と相殺 ----
	{   // follow：rush の後の弾は先頭の後ろに間をあけて並び、先頭と同じ向きへ進む。
		ClassicPart p = missile(5, 0); p.rush = 3; p.rush_interval = 0; p.follow = true; p.follow_gap = 20; p.time = 50; p.damage = -2;
		p.start_random_degree = 0;
		ClassicBook b = one(p);
		FakeWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), -1, w);
		run(b, w, r, 4);
		CHECK(r.shots.size() == 3 && std::fabs(r.shots[1].pos.x - (r.shots[0].pos.x - 20)) < 0.01f &&
				std::fabs(r.shots[2].pos.x - (r.shots[0].pos.x - 40)) < 0.01f, "follow：先頭の 20px・40px 後ろに並ぶ");
	}
	ClassicPart shield = missile(0, 0); shield.time = 100; shield.w = 32; shield.h = 32; shield.damage = -2;
	shield.offset_mode = 2; shield.offset_tags = {7};
	ClassicPart bolt = missile(-4, 0); bolt.time = 100; bolt.vt.attr = 7; bolt.offset_mode = 1; bolt.damage = -2;
	{   // 相殺：盾（属性7を相殺できる）と属性7の弾が重なると両方消え、弾は collision の部品を出す。
		ClassicBook b;
		b.parts = {shield, bolt, missile(0, 0)};
		b.parts[2].time = 3; b.parts[2].damage = -2;
		b.parts[1].collision = {2};
		b.skills = {{0}, {1}};
		FakeWorld w;
		ClassicRunner r;
		r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		r.cast(b, 1, -1, 1, Vec2(60, 0), Vec2(61, 0), -1, w);
		run(b, w, r, 12);
		bool shield_left = false, bolt_left = false, spark = false;
		for (const ClassicShot &s : r.shots) {
			shield_left |= s.part == 0;
			bolt_left |= s.part == 1;
			spark |= s.part == 2;
		}
		CHECK(r.cancels_this_run == 2 && !shield_left && !bolt_left, "相殺：重なると両方消える");
		CHECK(spark, "相殺された弾は collision の部品を出す");
	}
	{   // hard2：盾の方が強ければ、弾だけ消えて盾は残る。
		ClassicBook b;
		b.parts = {shield, bolt};
		b.parts[0].hard2 = 2;
		b.skills = {{0}, {1}};
		FakeWorld w;
		ClassicRunner r;
		r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		r.cast(b, 1, -1, 1, Vec2(60, 0), Vec2(61, 0), -1, w);
		run(b, w, r, 12);
		CHECK(r.shots.size() == 1 && r.shots[0].part == 0, "hard2：強い方は消えずに残る");
	}
	{   // §41.4・54.1：辺だけは除外。強い盾でも1回の探索で止める候補は1個。
		ClassicBook b;
		b.parts = {shield, bolt};
		b.parts[0].hard2 = 2;
		b.parts[1].speed = 0;
		b.parts[1].w = 8;
		b.skills = {{0}, {1}};
		FakeWorld w;
		ClassicRunner r;
		r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		for (int x : {20, 18, 17}) r.cast(b, 1, -1, 1, Vec2(x, 0), Vec2(x + 1, 0), -1, w);
		run(b, w, r, 1);
		CHECK(r.shots.size() == 3, "相殺：重なった2発のうち最初の1発だけを消す");
		run(b, w, r, 1);
		CHECK(r.shots.size() == 2 && r.shots[1].pos.x == 20, "相殺：次のコマも辺で触れるだけの弾は残る");
	}
	{   // 相殺できない組（属性が違う、相手が offset 無し、同じ陣営）は消えない。
		ClassicBook b;
		b.parts = {shield, bolt, bolt, bolt};
		b.parts[1].vt.attr = 8;
		b.parts[2].offset_mode = 0;
		b.skills = {{0}, {1}, {2}, {3}};
		FakeWorld w;
		ClassicRunner r;
		r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		r.cast(b, 1, -1, 1, Vec2(60, 0), Vec2(61, 0), -1, w);
		r.cast(b, 2, -1, 1, Vec2(60, 10), Vec2(61, 10), -1, w);
		r.cast(b, 3, -1, 0, Vec2(60, -10), Vec2(61, -10), -1, w);
		run(b, w, r, 12);
		CHECK(r.cancels_this_run == 0 && r.shots.size() == 4, "属性が違う・offset 無し・同じ陣営は相殺しない");
	}
	{   // afterdeath（#1587）：倒したときだけ、撃ち手から倒した所へ向けて部品を出す。rush は見ず、func は飛び道具扱い。
		ClassicBook b;
		b.parts = {missile(10, 300), missile(0, 0)};
		b.parts[0].afterdeath = {1};
		b.parts[1].func = CLASSIC_SWORD;   // 剣でも飛び道具として残る
		b.parts[1].rush = 3;
		b.parts[1].damage = -2;
		b.parts[1].time = 50;
		b.skills = {{0}};
		FakeWorld w;
		w.units = {{Vec2(0, 0), 0}, {Vec2(40, 0), 1}, {Vec2(40, 30), 1}};
		w.units[1].hp = 1;
		w.units[2].hp = 5;
		ClassicRunner r;
		r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(40, 0), 1, w);
		run(b, w, r, 6);
		int deaths = 0;
		for (const ClassicShot &s : r.shots) {
			if (s.part == 1) {
				deaths++;
				CHECK(s.plain && s.pos.x < 1.0f && std::fabs(s.dir.x - 1.0f) < 1e-3f, "afterdeath：撃ち手の所から倒した所へ向けて出る");
			}
		}
		CHECK(deaths == 1 && !w.units[1].alive, "afterdeath：倒したら1発だけ出る（rush を見ない）");
		ClassicRunner r2;
		r2.cast(b, 0, 0, 0, Vec2(0, 30), Vec2(40, 30), 2, w);
		run(b, w, r2, 6);
		bool any = false;
		for (const ClassicShot &s : r2.shots) any = any || s.part == 1;
		CHECK(w.units[2].alive && !any, "afterdeath：倒さなければ出ない");
	}
	{   // afterdeath の相手の種類：召喚物・物は afterdeath_kind に印があるときだけ。
		for (int kind_flag = 0; kind_flag < 4; kind_flag++) {
			int made = 0;
			for (int victim_kind : {0, (int)CLASSIC_DEATH_SUMMON, (int)CLASSIC_DEATH_OBJECT}) {
				ClassicBook b;
				b.parts = {missile(10, 300), missile(1, 100)};
				b.parts[0].afterdeath = {1};
				b.parts[0].afterdeath_kind = kind_flag;
				b.parts[1].damage = -2;
				b.skills = {{0}};
				FakeWorld w;
				w.units = {{Vec2(0, 0), 0}, {Vec2(40, 0), 1}};
				w.units[1].hp = 1;
				w.units[1].kind = victim_kind;
				ClassicRunner r;
				r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(40, 0), 1, w);
				run(b, w, r, 6);
				for (const ClassicShot &s : r.shots) made += s.part == 1 ? 1 << victim_kind : 0;
			}
			// 普通（1）はいつも、召喚物（2）は印 1、物（4）は印 2 のとき。
			const int expect = 1 | ((kind_flag & 1) ? 2 : 0) | ((kind_flag & 2) ? 4 : 0);
			char label[96];
			std::snprintf(label, sizeof label, "afterdeath_kind %d：出る相手の種類が合う", kind_flag);
			CHECK(made == expect, label);
		}
	}
	{   // afterhit（#1754）：当たって倒れなかったときだけ、撃ち手から当たった相手へ向けて出す。物・召喚物でも出る。
		for (int victim_kind : {0, (int)CLASSIC_DEATH_SUMMON, (int)CLASSIC_DEATH_OBJECT}) {
			for (float hp : {5.0f, 1.0f}) {
				ClassicBook b;
				b.parts = {missile(10, 300), missile(0, 0), missile(0, 0)};
				b.parts[0].afterhit = {1};
				b.parts[0].afterdeath = {2};
				b.parts[1].rush = 3;
				b.parts[1].damage = -2;
				b.parts[1].time = 50;
				b.parts[2].damage = -2;
				b.parts[2].time = 50;
				b.skills = {{0}};
				FakeWorld w;
				w.units = {{Vec2(0, 0), 0}, {Vec2(40, 0), 1}};
				w.units[1].hp = hp;
				w.units[1].kind = victim_kind;
				ClassicRunner r;
				r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(40, 0), 1, w);
				run(b, w, r, 6);
				int hits = 0, deaths = 0;
				bool from_caster = true;
				for (const ClassicShot &s : r.shots) {
					if (s.part == 1) {
						hits++;
						from_caster = from_caster && s.plain && s.pos.x < 1.0f && std::fabs(s.dir.x - 1.0f) < 1e-3f;
					}
					deaths += s.part == 2 ? 1 : 0;
				}
				char label[96];
				if (hp > 1.0f) {
					std::snprintf(label, sizeof label, "afterhit（相手の種類 %d）：倒れなければ撃ち手から1発", victim_kind);
					CHECK(w.units[1].alive && hits == 1 && deaths == 0 && from_caster, label);
				} else {
					std::snprintf(label, sizeof label, "afterhit（相手の種類 %d）：倒れたら出ない", victim_kind);
					CHECK(!w.units[1].alive && hits == 0, label);
				}
			}
		}
	}
	{   // collision の部品も rush を見ない（#1587 で原作の決まりに合わせた）。
		ClassicPart spark = missile(0, 0);
		spark.rush = 4;
		spark.damage = -2;
		spark.time = 50;
		ClassicBook b;
		b.parts = {shield, bolt, spark};
		b.parts[1].collision = {2};
		b.skills = {{0}, {1}};
		FakeWorld w;
		ClassicRunner r;
		r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		r.cast(b, 1, -1, 1, Vec2(60, 0), Vec2(61, 0), -1, w);
		run(b, w, r, 12);
		int sparks = 0;
		for (const ClassicShot &s : r.shots) sparks += s.part == 2 ? 1 : 0;
		CHECK(sparks == 1, "collision の部品は1発だけ出る");
	}
	{   // wave（#1588、原作 0x548F05・0x54D1F7）：mode 1 は片側の端から ±90 度の間を振る。
		ClassicPart p = missile(4, 4000); p.wave_mode = 1; p.wave_rate = 10; p.wave_oneside = 100;
		ClassicBook b = one(p);
		FakeWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		const ClassicShot first = r.pending.empty() ? r.shots[0] : r.pending[0];
		CHECK(first.wave_sign == 1 && std::fabs(first.wave_angle + 90.0f) < 1e-4f, "wave：on なら数の向き、mode 1 は −90 度の端から");
		float lo = 0, hi = 0, max_y = 0, min_y = 0;
		for (int i = 0; i < 80; i++) {
			r.step_frame(b, w);
			if (r.shots.empty()) break;
			lo = std::min(lo, r.shots[0].wave_angle); hi = std::max(hi, r.shots[0].wave_angle);
			max_y = std::max(max_y, r.shots[0].pos.y); min_y = std::min(min_y, r.shots[0].pos.y);
		}
		CHECK(lo >= -90.0f && hi <= 90.0f && hi > 80.0f && lo < -80.0f, "wave：±90 度の端で折り返す");
		CHECK(max_y > 10.0f && min_y < -10.0f && !r.shots.empty() && r.shots[0].pos.x > 40.0f, "wave：左右に揺れながら前へ進む");
	}
	{   // wave：fix のあいだはまっすぐ。free は向きに足し続ける。
		ClassicPart p = missile(4, 4000); p.wave_mode = 2; p.wave_rate = 5; p.wave_oneside = 100; p.wave_fix = 10; p.wave_hold = 100;
		ClassicBook b = one(p);
		FakeWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), -1, w);
		for (int i = 0; i < 10; i++) r.step_frame(b, w);
		const bool straight = !r.shots.empty() && std::fabs(r.shots[0].pos.y) < 1e-3f && std::fabs(r.shots[0].wave_angle) < 1e-4f;
		for (int i = 0; i < 10; i++) r.step_frame(b, w);
		CHECK(straight, "wave：fix のコマ数はまっすぐ進む");
		CHECK(!r.shots.empty() && r.shots[0].wave_angle > 40.0f && r.shots[0].pos.y < -5.0f,
				"wave：free は同じ向きへ曲がり続ける（hold 100 なら向きを変えない）。正は画面で左回り（上へ）");
	}
	// ---- #1800：終わる手立ての無い弾を残さない ----
	{   // throw で time を書かない：落ちた所に誰もいなければ、落ちたコマで消える（next_last は出す）。
		ClassicPart p = missile(10, 0); p.movetype = CLASSIC_MOVE_THROW; p.next_last = true; p.next[CLASSIC_NEXT] = {1};
		ClassicPart spark = missile(0, 0); spark.time = 3; spark.damage = -2;
		ClassicBook b = one(p); b.parts.push_back(spark);
		FakeWorld w; w.units = {{Vec2(200, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), 0, w);
		run(b, w, r, 10);
		const bool landed_left = !r.shots.empty() && r.shots[0].part == 0;
		CHECK(!landed_left && w.units[0].hits == 0, "#1800 throw：外れても落ちた後に止まったまま残らない");
		CHECK(r.shots.size() == 1 && r.shots[0].part == 1, "#1800 throw：終わるので next_last の部品は出る");
		run(b, w, r, 10);
		CHECK(r.shots.empty(), "#1800 next_last の部品も time で消える");
	}
	{   // 止まった弾（speed 0）で time を書かない：経過 == damage+1 の1回の当たりを調べたら消える。
		ClassicPart p = missile(0, 0); p.damage = 2; p.bom = true;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(500, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 2);
		const bool kept = r.shots.size() == 1;
		run(b, w, r, 1);
		CHECK(kept && r.shots.empty(), "#1800 止まった弾：当たりを調べるコマまでは残り、その後は消える");
	}
	{   // time を書かなくても、当たり直す弾（hard）は残す（これまでどおり）。
		ClassicPart p = missile(0, 0); p.hard = 5; p.bom = true;
		ClassicBook b = one(p);
		FakeWorld w; w.units = {{Vec2(500, 0), 1}};
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(1, 0), 0, w);
		run(b, w, r, 50);
		CHECK(r.shots.size() == 1, "#1800 hard の止まった弾は残る");
	}
	{   // range も time も書かないまっすぐの弾：地図の外へ遠く出たら消える（次の部品は出さない）。
		struct FieldWorld : FakeWorld { Vec2 field_px() const override { return Vec2(320, 320); } };
		ClassicPart p = missile(16, 0); p.next_last = true; p.next[CLASSIC_NEXT] = {0};
		ClassicBook b = one(p);
		FieldWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(160, 160), Vec2(400, 160), -1, w);
		run(b, w, r, 20);
		const bool inside = r.shots.size() == 1;
		run(b, w, r, 30);
		CHECK(inside && r.shots.empty() && r.pending.empty(), "#1800 地図の外へ遠く出た弾は消える");
		FakeWorld open;
		ClassicRunner r2; r2.cast(b, 0, -1, 0, Vec2(160, 160), Vec2(400, 160), -1, open);
		run(b, open, r2, 50);
		CHECK(r2.shots.size() == 1, "#1800 広さを決めない世界ではこれまでどおり進み続ける");
	}
	{   // #1902 start_degree_type：1＝そのまま（原作は反時計回りが＋＝画面の上）、2＝逆、4＝画面の向き、7＝撃ち手の向き。
		struct FaceWorld : FakeWorld { Vec2 unit_facing(int) const override { return Vec2(0, 1); } };
		const auto dir_of = [](int type, float degree) {
			ClassicPart p = missile(10, 0); p.start_degree = degree; p.start_degree_type = type; p.time = 5;
			ClassicBook b = one(p);
			FaceWorld w;
			ClassicRunner r; r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(100, 0), -1, w);
			return r.shots.empty() ? Vec2(0, 0) : r.shots[0].dir;
		};
		CHECK(dir_of(1, 30).y < -0.4f, "#1902 型1：+30 度は画面の上へ");
		CHECK(dir_of(2, 30).y > 0.4f, "#1902 型2：+30 度を逆にして画面の下へ");
		const Vec2 abs4 = dir_of(4, 90);
		CHECK(std::fabs(abs4.x) < 0.01f && abs4.y < -0.99f, "#1902 型4：目標が右でも 90 度＝画面の上へ");
		const Vec2 face7 = dir_of(7, 30);
		CHECK(std::fabs(face7.x) < 0.01f && face7.y > 0.99f, "#1902 型7：撃ち手の向き（下）へ。start_degree は使わない");
	}
	{   // #1902 start_random_degree は ±半分、random_space は狙う点を輪の中へ、wait_time2 は待ちの乱数。
		ClassicPart p = missile(10, 0); p.start_random_degree = 40; p.start_degree_type = 1; p.time = 5;
		p.random_space = 100; p.random_space_min = 50; p.wait_time = 10; p.wait_time2 = 2;
		ClassicBook b = one(p);
		FakeWorld w;
		float widest = 0.0f;
		bool ring = true, waits = true;
		int lo = 99, hi = -1;
		for (int k = 0; k < 200; k++) {
			ClassicRunner r; r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(1000, 0), -1, w);
			const ClassicShot &s = r.shots.empty() ? r.pending[0] : r.shots[0];
			const Vec2 to = s.goal - Vec2(1000, 0);
			const float off = to.length();
			ring = ring && off >= 49.0f && off <= 100.5f;
			const Vec2 aim_dir = s.goal.normalized();
			widest = std::max(widest, std::fabs(std::atan2(aim_dir.x * s.dir.y - aim_dir.y * s.dir.x, aim_dir.x * s.dir.x + aim_dir.y * s.dir.y)) * 57.29578f);
			waits = waits && s.wait >= 2 && s.wait <= 10;
			lo = std::min(lo, s.wait);
			hi = std::max(hi, s.wait);
		}
		CHECK(widest <= 20.01f && widest > 10.0f, "#1902 start_random_degree 40 は ±20 度まで");
		CHECK(ring, "#1902 random_space：狙う点が半径 50〜100 の輪の中にずれる");
		CHECK(waits && lo < hi, "#1902 wait_time2：待ちは 2〜10 の乱数");
	}
	{   // §57.2。近い目標でも damage=-3 の静止中継を射程まで延ばす。落下の連射も各方向へ。
		for (bool drop : {false, true}) {
			ClassicPart p = missile(0, 200);
			p.damage = -3; p.next_last = true; p.time = 0;
			if (drop) {
				p.movetype = CLASSIC_MOVE_DROP; p.speed = 6; p.height = 400;
				p.rush = 4; p.rush_degree = 90;
				p.next[CLASSIC_NEXT] = {1};
			} else {
				p.vt_chain = true; p.next[CLASSIC_NEXT3] = {1};
			}
			ClassicBook b; b.parts = {p, missile(0, 0)}; b.skills = {{0}};
			FakeWorld w;
			ClassicRunner r;
			r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(64, 0), -1, w);
			bool ok = r.shots.size() == (drop ? 4u : 1u);
			for (const auto &s : r.shots) ok &= std::fabs(s.pos.length() - 200) < 0.01f;
			if (drop && ok) ok = (r.shots[0].pos - r.shots[2].pos).length() > 399.9f;
			CHECK(ok, "静止中継・落下の各弾は近い照準でも射程端へ");
		}
	}
	{   // #1905 目標を渡す：§27.6。send_target は再照準、joint_skill と次の homing は親角も渡す。無ければ目標なしで今の向き。
		const auto child_of = [](bool send, bool joint, float homing) {
			ClassicPart a = missile(10, 0); a.time = 5; a.next_first = true; a.send_target = send; a.joint_skill = joint;
			a.start_degree_type = 1;
			a.next[CLASSIC_NEXT] = {1};
			ClassicPart c = missile(10, 0); c.time = 5; c.start_degree_type = 1; c.homing = homing;
			ClassicBook b; b.parts = {a, c}; b.skills.push_back({0});
			FakeWorld w; w.units.push_back({Vec2(0, -300), 1});   // 目標は真上。親は右へ撃つ
			ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), 0, w);
			run(b, w, r, 1);
			for (const ClassicShot &s : r.pending) if (s.part == 1) return s;
			for (const ClassicShot &s : r.shots) if (s.part == 1) return s;
			return ClassicShot();
		};
		const ClassicShot plain = child_of(false, false, 0);
		CHECK(plain.part == 1 && plain.target == -1 && plain.dir.x > 0.99f, "#1905 渡さない：目標なし、今の向き（右）");
		const ClassicShot send = child_of(true, false, 0);
		CHECK(send.target == 0 && send.dir.y < -0.9f, "#1905 send_target：目標を持ち、目標（上）の方へ");
		const ClassicShot joint = child_of(false, true, 0);
		CHECK(joint.target == 0 && joint.dir.x > 0.99f, "#1905 joint_skill：上の目標を持つが親の角度（右）を保つ");
		const ClassicShot homing = child_of(false, false, 5);
		CHECK(homing.target == 0 && homing.dir.x > 0.99f, "#1905 homing は目標と親角を受け取る");
	}
	{   // #1956 send_image_degree：次の部品を、rotate で回った絵の角度の向きへ出す。無ければ進む向き。
		const auto child_of = [](bool image) {
			ClassicPart a = missile(0, 0); a.time = 30; a.next_interval = 10; a.rotate = 9; a.send_image_degree = image;
			a.start_degree_type = 1;
			a.next[CLASSIC_NEXT] = {1};
			ClassicPart c = missile(10, 0); c.time = 5; c.start_degree_type = 1;
			ClassicBook b; b.parts = {a, c}; b.skills.push_back({0});
			FakeWorld w; w.units.push_back({Vec2(0, -300), 1});
			ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), -1, w);
			run(b, w, r, 11);
			ClassicShot last;   // 0コマ目と10コマ目に出る。後の方を見る
			for (const ClassicShot &s : r.shots) if (s.part == 1 && s.id > last.id) last = s;
			for (const ClassicShot &s : r.pending) if (s.part == 1 && s.id > last.id) last = s;
			return last;
		};
		const ClassicShot turned = child_of(true);
		CHECK(turned.part == 1 && turned.dir.y > 0.98f, "#1956 send_image_degree：回った絵の角度（11コマ × 9度）の向き（ほぼ下）へ出す");
		const ClassicShot plain = child_of(false);
		CHECK(plain.part == 1 && plain.dir.x > 0.99f, "#1956 send_image_degree なし：進む向き（右）へ出す");
	}
	{   // #1915 homing：速さ 0 の弾は撃ち手にくっつく。fix はずれを保ち、hold は撃ち手の向きへ。origin は撃ち手へ戻る。
		struct MoveWorld : FakeWorld { Vec2 unit_facing(int) const override { return Vec2(0, 1); } };
		const auto stuck = [](float homing, bool end) {
			ClassicPart p = missile(0, 0); p.time = 20; p.homing = homing; p.damage = -2; p.h = 40; p.center_end = end;
			p.start_degree_type = 1;
			ClassicBook b = one(p);
			MoveWorld w; w.units.push_back({Vec2(100, 100), 0}); w.units.push_back({Vec2(300, 100), 1});
			ClassicRunner r; r.cast(b, 0, 0, 0, Vec2(110, 100), Vec2(300, 100), 1, w);
			run(b, w, r, 2);
			w.units[0].p = Vec2(200, 200);   // 撃ち手が動く
			run(b, w, r, 2);
			return r.shots.empty() ? Vec2(-1, -1) : r.shots[0].pos;
		};
		const Vec2 on = stuck(180, false);
		CHECK(std::fabs(on.x - 200) < 0.01f && std::fabs(on.y - 200) < 0.01f, "#1915 on：撃ち手の中心について行く");
		const Vec2 fix = stuck(1810, false);
		CHECK(std::fabs(fix.x - 210) < 0.01f && std::fabs(fix.y - 200) < 0.01f, "#1915 fix：出たときのずれ（右 10）を保つ");
		const Vec2 hold = stuck(3610, false);
		CHECK(std::fabs(hold.x - 200) < 0.01f && std::fabs(hold.y - 210) < 0.01f, "#1915 hold：ずれの長さだけ撃ち手の向き（下）へ");
		const Vec2 end = stuck(180, true);
		CHECK(std::fabs(end.x - 220) < 0.01f && std::fabs(end.y - 200) < 0.01f, "#1915 center=end：絵の向きへ h の半分前");
		ClassicPart back = missile(5, 0); back.time = 30; back.homing = -180; back.damage = -2; back.start_degree_type = 1;
		ClassicBook bb = one(back);
		FakeWorld w; w.units.push_back({Vec2(0, 0), 0}); w.units.push_back({Vec2(100, 0), 1});
		ClassicRunner r; r.cast(bb, 0, 0, 0, Vec2(50, 0), Vec2(100, 0), 1, w);
		run(bb, w, r, 3);
		CHECK(!r.shots.empty() && r.shots[0].dir.x < -0.99f, "#1915 origin：撃ち手の方へ向き直る");
	}
	{   // #1915 start_degree_fix：homing2 はそのコマまで向きを直さない。
		ClassicPart p = missile(10, 0); p.start_degree = 60; p.start_degree_type = 1; p.homing2 = 10; p.time = 100; p.damage = -2;
		p.start_degree_fix = 5;
		ClassicBook b = one(p);
		FakeWorld w; w.units.push_back({Vec2(0, 0), 0}); w.units.push_back({Vec2(1000, 0), 1});
		ClassicRunner r; r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(1000, 0), 1, w);
		run(b, w, r, 4);
		const Vec2 early = r.shots[0].dir;
		run(b, w, r, 4);
		CHECK(std::fabs(early.y + 0.866f) < 0.01f && r.shots[0].dir.y > early.y + 0.1f, "#1915 start_degree_fix 5：5コマ目まで直さず、その後直す");
	}
	{   // #1915 start_degree_turnunit：弾を出すとき撃ち手をその向きへ向ける。
		struct TurnWorld : FakeWorld { Vec2 faced; void turn_unit(int, Vec2 d) override { faced = d; } };
		ClassicPart p = missile(10, 0); p.time = 5; p.start_degree_turnunit = true; p.start_degree_type = 1;
		ClassicBook b = one(p);
		TurnWorld w; w.units.push_back({Vec2(0, 0), 0});
		ClassicRunner r; r.cast(b, 0, 0, 0, Vec2(0, 0), Vec2(0, 100), -1, w);
		CHECK(w.faced.y > 0.99f, "#1915 start_degree_turnunit：撃ち手を弾の向き（下）へ向ける");
	}
	{   // #1919 drop_degree2：落ちる向きは drop_degree〜drop_degree2 の乱数。
		ClassicPart p = missile(5, 0); p.time = 5; p.drop_degree = 10; p.drop_degree2 = 50;
		ClassicBook b = one(p);
		FakeWorld w;
		float lo = 999, hi = -999;
		for (int k = 0; k < 100; k++) {
			ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), -1, w);
			const ClassicShot &s = r.shots.empty() ? r.pending[0] : r.shots[0];
			lo = std::min(lo, s.drop_degree); hi = std::max(hi, s.drop_degree);
		}
		CHECK(lo >= 10.0f && hi <= 50.0f && hi - lo > 20.0f, "#1919 drop_degree2：10〜50 度の乱数");
		ClassicPart q = missile(5, 0); q.time = 5; q.drop_degree = 30;
		ClassicBook bq = one(q);
		ClassicRunner rq; rq.cast(bq, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), -1, w);
		CHECK((rq.shots.empty() ? rq.pending[0] : rq.shots[0]).drop_degree == 30.0f, "#1919 drop_degree2 が無ければ drop_degree のまま");
	}
	{   // #1923 カットイン：部品が出た刻みに cutin(番号, 撃ち手) を1回呼ぶ。cutin が −1 なら呼ばない。
		struct CutinWorld : FakeWorld {
			int calls = 0, number = -1, owner = -1;
			void cutin(int n, int o) override { calls++; number = n; owner = o; }
		};
		ClassicPart p = missile(5, 0); p.time = 5; p.rush = 3; p.rush_interval = 1; p.cutin = 7;
		ClassicBook b = one(p);
		CutinWorld w;
		ClassicRunner r; r.cast(b, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), -1, w);
		CHECK(w.calls == 1 && w.number == 7 && w.owner == -1, "#1923 カットインは部品が出た刻みに1回、番号と撃ち手を渡す");
		ClassicPart q = missile(5, 0); q.time = 5;
		ClassicBook bq = one(q);
		CutinWorld wq;
		ClassicRunner rq; rq.cast(bq, 0, -1, 0, Vec2(0, 0), Vec2(100, 0), -1, wq);
		CHECK(wq.calls == 0, "#1923 cutin が −1 なら呼ばない");
	}
	std::printf(fails ? "FAILED %d\n" : "ALL OK\n", fails);
	{   // 投げる弾の上がり方（classic_shot_climb、原作 0x54C0B0〜：絵は画面の上の進む向きを向く）
		ClassicPart p = missile(10, 0); p.movetype = CLASSIC_MOVE_THROW; p.height = 50; p.throw_max = 1000;
		ClassicShot s; s.start = Vec2(0, 0); s.goal = Vec2(100, 0);
		s.pos = Vec2(25, 0);
		const float up = classic_shot_climb(p, s);
		s.pos = Vec2(50, 0);
		const float top = classic_shot_climb(p, s);
		s.pos = Vec2(75, 0);
		const float down = classic_shot_climb(p, s);
		CHECK(up > 0.5f && std::fabs(top) < 1e-3f && down < -0.5f && std::fabs(up + down) < 1e-3f, "throw：上りは正、山で 0、下りは負");
		s.landed = 3;
		CHECK(classic_shot_climb(p, s) == 0.0f, "落ちた弾は 0");
		ClassicPart a = missile(10, 0); a.movetype = CLASSIC_MOVE_ARC;
		ClassicShot t; t.start = Vec2(0, 0); t.goal = Vec2(100, 0); t.turn = 45;
		const float a_up = classic_shot_climb(a, t);
		t.turn = 135;
		CHECK(std::fabs(a_up - 1.0f) < 1e-3f && std::fabs(classic_shot_climb(a, t) + 1.0f) < 1e-3f, "arc：45 度で 1、135 度で −1");
	}
	return fails ? 1 : 0;
}
