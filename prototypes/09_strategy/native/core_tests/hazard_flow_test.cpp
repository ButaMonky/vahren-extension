// 当たり判定の「流れ」（shape 2、#817）の試験。曲がった道筋に沿って前線が進み、前線が通った所だけが当たり、
// 押す向きはその場所の道筋の向きになること、tail（通った後に当たる秒数）、流され方（#818）との組み合わせ、
// 途中保存（F5）の写しと戻しを確かめる。
// 組み立て：cd native/core && g++ -std=c++17 -O2 -fno-fast-math -ffp-contract=off -I. ../core_tests/hazard_flow_test.cpp battle_*.cpp classic_core.cpp -o /tmp/hf && /tmp/hf
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <cmath>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

// L 字の川：(2.5, 5.5) → (20.5, 5.5) → (20.5, 25.5)。前線は 30 刻み目から 4 マス/秒、幅 3、押す強さ 3 マス/秒。
static Hazard river(float tail = 0.0f, int sweep = SWEEP_NONE) {
	Hazard h;
	h.shape = HAZARD_FLOW;
	h.path = { Vec2(2.5f, 5.5f), Vec2(20.5f, 5.5f), Vec2(20.5f, 25.5f) };
	h.front_speed = 4.0f; h.width = 3.0f; h.strength = 3.0f; h.tail = tail;
	h.t0 = 30; h.t1 = 30 + 30 * 20; h.sweep = sweep;
	return h;
}

struct Layout { int a = -1, b = -1, c = -1; };

// 1人だけの部隊（命令なしなので自分では歩かない）：a は最初の区間（始点から 4 マス）、b は曲がった後の区間
// （始点から 31 マス）、c は川から 4 マス離れた所。敵は遠くに1人。
static Layout setup(Battle &b, bool with_river = true, float tail = 0.0f) {
	const int W = 40, H = 30;
	b.set_map(W, H, std::vector<int>(W * H, 0), std::vector<uint8_t>(W * H, 1), std::vector<int>(W * H, 10),
			std::vector<uint32_t>(W * H, 0));
	UnitType s; s.hp = 100; s.atk = 5; s.reach = 0.3f; s.cooldown = 1; s.speed = 2.0f; s.radius = 0.35f;
	const int ts = b.add_unit_type(s);
	b.begin(817);
	b.auto_team[0] = b.auto_team[1] = false;
	Layout l;
	const int sa = b.add_squad(0, ts, Vec2(6.5f, 5.5f), Vec2(1, 0));
	const int sb = b.add_squad(0, ts, Vec2(20.5f, 18.5f), Vec2(1, 0));
	const int sc = b.add_squad(0, ts, Vec2(10.5f, 9.5f), Vec2(1, 0));
	const int foe = b.add_squad(1, ts, Vec2(38.5f, 28.5f), Vec2(-1, 0));
	for (int q : {sa, sb, sc, foe}) b.set_squad_hold(q, true);
	b.finish_setup();
	l.a = b.squads[sa].leader; l.b = b.squads[sb].leader; l.c = b.squads[sc].leader;
	if (with_river) b.add_hazard(river(tail));
	return l;
}

static void step_to(Battle &b, int tick) { while (b.tick < tick) b.step(); }

int main() {
	{
		Battle b; const Layout l = setup(b);
		const Vec2 a0 = b.units[l.a].pos, b0 = b.units[l.b].pos, c0 = b.units[l.c].pos;
		step_to(b, 29);
		CHECK(b.units[l.a].pos.x == a0.x && b.units[l.a].pos.y == a0.y, "始まる前は当たらない");
		step_to(b, 30 + 15);   // 前線は 2 マス（a まではまだ）
		CHECK(b.units[l.a].pos.x == a0.x, "前線がまだ届かない所（前線の 2 マス先・幅の外）は押されない");
		step_to(b, 30 + 60);   // 前線は 8 マス（a を通り過ぎた）
		CHECK(b.units[l.a].pos.x > a0.x + 0.5f && std::fabs(b.units[l.a].pos.y - a0.y) < 1e-4f,
				"前線が通った所は、最初の区間の向き（右）に押される");
		step_to(b, 240);   // 前線は 28 マス（b は 31 マス）
		CHECK(b.units[l.b].pos.x == b0.x && b.units[l.b].pos.y == b0.y, "曲がった先の、前線より先のユニットは押されない");
		step_to(b, 330);   // 前線は 40 マス
		const Vec2 bp = b.units[l.b].pos;
		std::printf("   b：(%.3f, %.3f) → (%.3f, %.3f)\n", b0.x, b0.y, bp.x, bp.y);
		CHECK(bp.y > b0.y + 0.5f && std::fabs(bp.x - b0.x) < 1e-4f, "前線が通ると、曲がった後の区間の向き（下）に押される");
		const Vec2 ap = b.units[l.a].pos;
		std::printf("   a：(%.3f, %.3f) → (%.3f, %.3f)\n", a0.x, a0.y, ap.x, ap.y);
		CHECK(ap.y > a0.y + 1.0f && ap.x > 19.0f && ap.x < 22.0f, "最初の区間で流されたユニットは角で向きを変えて下へ流れる");
		CHECK(b.units[l.c].pos.x == c0.x && b.units[l.c].pos.y == c0.y, "川の幅（3 マス）の外は押されない");
	}
	// ---- tail：前線が通ってから 0.25 秒だけ当たる。押される速さ（3）が前線（4）より遅いので、やがて取り残される ----
	{
		Battle b; const Layout l = setup(b, true, 0.25f);
		step_to(b, 30 + 30 * 8);
		const Vec2 mid = b.units[l.a].pos;
		step_to(b, 30 + 30 * 12);
		const Vec2 end = b.units[l.a].pos;
		std::printf("   tail 0.25 秒：a は (%.3f, %.3f) で止まった\n", end.x, end.y);
		CHECK(mid.x > 7.5f && mid.x == end.x && mid.y == end.y && end.x < 19.0f, "tail：前線が通り過ぎてしばらくすると押されなくなる");
	}
	// ---- 前線の速さが 0 以下なら、道筋全体が最初から当たる ----
	{
		Battle b; const Layout l = setup(b, false);
		Hazard h = river(); h.front_speed = 0.0f; b.add_hazard(h);
		const Vec2 b0 = b.units[l.b].pos;
		step_to(b, 31);
		CHECK(b.units[l.b].pos.y > b0.y, "前線の速さ 0：道筋全体が最初から当たる");
	}
	// ---- 流され方（#818）と組み合わせる ----
	{
		Battle b; const Layout l = setup(b, false);
		b.add_hazard(river(0.0f, SWEEP_CARRY));
		step_to(b, 30 + 60);
		CHECK(b.swept_walk_scale(b.units[l.a]) == 0.0f && b.swept_walk_scale(b.units[l.b]) == 1.0f
				&& b.swept_walk_scale(b.units[l.c]) == 1.0f, "流れ＋carry：前線が通った川の中だけ歩けない");
	}
	// ---- 同じ準備なら同じ結果・途中保存 ----
	{
		Battle x; const Layout l = setup(x);
		Battle y; setup(y);
		step_to(x, 150); step_to(y, 150);
		bool same = true;
		for (size_t i = 0; i < x.units.size(); i++) same &= x.units[i].pos.x == y.units[i].pos.x && x.units[i].pos.y == y.units[i].pos.y;
		CHECK(same, "同じ準備なら同じ位置");
		const std::vector<uint8_t> bytes = x.capture_checkpoint();
		Battle z; setup(z, false);
		const bool ok = !bytes.empty() && z.restore_checkpoint(bytes.data(), bytes.size());
		CHECK(ok && z.hazards.size() == 1 && z.hazards[0].shape == HAZARD_FLOW && z.hazards[0].path.size() == 3
				&& z.hazards[0].front_speed == 4.0f && z.hazards[0].width == 3.0f && z.hazards[0].strength == 3.0f,
				"途中保存：流れの道筋・速さ・幅・強さを戻す");
		step_to(x, 400); step_to(z, 400);
		same = ok;
		for (size_t i = 0; ok && i < x.units.size(); i++) same &= x.units[i].pos.x == z.units[i].pos.x && x.units[i].pos.y == z.units[i].pos.y;
		CHECK(same && z.units[l.b].pos.y > 19.0f, "途中保存：戻した後も前線が進み、続きが同じ");
		Battle bad; setup(bad);
		bad.hazards[0].path[1].x = std::nanf("");
		const std::vector<uint8_t> bb = bad.capture_checkpoint();
		Battle bz; setup(bz, false);
		CHECK(bb.empty() || !bz.restore_checkpoint(bb.data(), bb.size()), "途中保存：壊れた道筋は読まない");
	}
	std::printf(fails == 0 ? "ALL OK\n" : "FAILED %d\n", fails);
	return fails == 0 ? 0 : 1;
}
