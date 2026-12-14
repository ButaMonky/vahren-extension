// 当たり判定の「流され方」（sweep、#818）の試験。none（今まで通り）は押されながら自分の場所へ歩いて戻り、
// carry は中にいる間は自分で歩かず押す力だけで動き、weaken は戻る歩きが弱まることを確かめる。
// 途中保存（F5）の写しと戻しで流され方が残ることも確かめる。
// 組み立て：cd native/core && g++ -std=c++17 -O2 -fno-fast-math -ffp-contract=off -I. ../core_tests/hazard_sweep_test.cpp battle_*.cpp classic_core.cpp -o /tmp/hs && /tmp/hs
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <cmath>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

struct Layout { int leader = -1, member = -1; };

// 隊長＋兵1人の部隊（その場を守る）と、遠くの敵。兵のいる行だけを覆う当たり判定を2つ置く：
//   30〜60 刻み：右へ 6 マス/秒で押す。60〜120 刻み：押さない（「まだ水の中」）。どちらも同じ流され方。
static Layout setup(Battle &b, int sweep, float walk_scale, bool with_hazards = true) {
	const int W = 40, H = 14;
	b.set_map(W, H, std::vector<int>(W * H, 0), std::vector<uint8_t>(W * H, 1), std::vector<int>(W * H, 10),
			std::vector<uint32_t>(W * H, 0));
	UnitType s; s.hp = 100; s.atk = 5; s.reach = 0.3f; s.cooldown = 1; s.speed = 2.0f; s.radius = 0.35f;
	const int ts = b.add_unit_type(s);
	b.begin(818);
	b.auto_team[0] = b.auto_team[1] = false;
	const int ours = b.add_squad(0, ts, Vec2(8.5f, 7.5f), Vec2(0, 1));
	b.set_squad_hold(ours, true);
	b.add_troops(ours, {ts});
	const int foes = b.add_squad(1, ts, Vec2(38.5f, 12.5f), Vec2(-1, 0));
	b.set_squad_hold(foes, true);
	b.finish_setup();
	Layout l;
	l.leader = b.squads[ours].leader;
	for (int id : b.squads[ours].members) if (id != l.leader) l.member = id;
	if (with_hazards) {
		const int row = (int)std::floor(b.units[l.member].pos.y);
		Hazard push; push.shape = 1; push.x0 = 0; push.x1 = W - 1; push.y0 = push.y1 = row;
		push.t0 = 30; push.t1 = 60; push.push = Vec2(6.0f, 0.0f); push.sweep = sweep; push.walk_scale = walk_scale;
		Hazard still = push; still.t0 = 60; still.t1 = 120; still.push = Vec2(0.0f, 0.0f);
		b.add_hazard(push);
		b.add_hazard(still);
	}
	return l;
}

struct Run { float pushed = 0, returned = 0; };

static Run run(int sweep, float walk_scale = 0.3f) {
	Battle b; const Layout l = setup(b, sweep, walk_scale);
	// 押すのは 30〜59 刻み、押さないで中にいるのは 60〜119 刻み（t1 の刻みはもう外）。
	while (b.tick < 29) b.step();
	const float x29 = b.units[l.member].pos.x;
	while (b.tick < 59) b.step();
	const float x59 = b.units[l.member].pos.x;
	while (b.tick < 119) b.step();
	const float x119 = b.units[l.member].pos.x;
	Run r; r.pushed = x59 - x29; r.returned = x59 - x119;
	std::printf("   sweep=%d 押された %.3f マス、戻った %.3f マス\n", sweep, r.pushed, r.returned);
	return r;
}

int main() {
	{
		Battle b; const Layout l = setup(b, SWEEP_NONE, 0.3f);
		CHECK(std::floor(b.units[l.leader].pos.y) != std::floor(b.units[l.member].pos.y), "準備：隊長は当たり判定の外");
		Hazard d;
		CHECK(d.sweep == SWEEP_NONE, "既定の流され方は none（今まで通り）");
	}
	const Run none = run(SWEEP_NONE), carry = run(SWEEP_CARRY), weak = run(SWEEP_WEAKEN, 0.3f);
	CHECK(none.pushed > 2.0f && none.pushed < 5.5f, "none：押されながら逆向きに歩くので 6 マスより短い");
	CHECK(none.returned > 3.0f, "none：押す力が消えると元の場所へ歩いて戻る");
	CHECK(std::fabs(carry.pushed - 6.0f) < 0.05f, "carry：自分で歩かないので押す力のとおり 6 マス流される");
	CHECK(std::fabs(carry.returned) < 1e-6f, "carry：当たり判定の中にいる間は歩いて戻らない");
	CHECK(weak.pushed > none.pushed && weak.pushed < carry.pushed, "weaken：押される距離は none と carry の間");
	CHECK(weak.returned > 0.1f && weak.returned < none.returned * 0.5f, "weaken：戻る歩きが弱まる（0.3 倍）");
	{
		const Run zero = run(SWEEP_WEAKEN, 0.0f), one = run(SWEEP_WEAKEN, 1.0f);
		CHECK(std::fabs(zero.pushed - carry.pushed) < 1e-6f && std::fabs(zero.returned) < 1e-6f, "weaken 0 倍は carry と同じ");
		CHECK(one.pushed == none.pushed && one.returned == none.returned, "weaken 1 倍は none と同じ");
	}
	// ---- 途中保存：流され方が写しに入り、当たり判定の無い計算へ戻しても続きが同じ ----
	{
		Battle a; const Layout l = setup(a, SWEEP_CARRY, 0.3f);
		while (a.tick < 90) a.step();
		const std::vector<uint8_t> bytes = a.capture_checkpoint();
		Battle c; setup(c, SWEEP_NONE, 0.3f, false);
		const bool ok = !bytes.empty() && c.restore_checkpoint(bytes.data(), bytes.size());
		CHECK(ok && c.hazards.size() == 2 && c.hazards[1].sweep == SWEEP_CARRY && c.hazards[1].walk_scale == 0.3f,
				"途中保存：当たり判定の流され方と倍率を戻す");
		const float x90 = a.units[l.member].pos.x;
		for (int i = 0; i < 20; i++) { a.step(); c.step(); }
		CHECK(ok && c.units[l.member].pos.x == a.units[l.member].pos.x && a.units[l.member].pos.x == x90,
				"途中保存：戻した後も中にいる間は歩かない（元と同じ位置）");
		Battle w; const Layout lw = setup(w, SWEEP_WEAKEN, 0.45f);
		while (w.tick < 40) w.step();
		const std::vector<uint8_t> wb = w.capture_checkpoint();
		Battle wc; setup(wc, SWEEP_NONE, 0.3f, false);
		const bool wok = wc.restore_checkpoint(wb.data(), wb.size());
		for (int i = 0; i < 60; i++) { w.step(); wc.step(); }
		CHECK(wok && wc.hazards[0].sweep == SWEEP_WEAKEN && wc.hazards[0].walk_scale == 0.45f
				&& wc.units[lw.member].pos.x == w.units[lw.member].pos.x, "途中保存：weaken の倍率も戻り、続きが同じ");
		Battle bad; setup(bad, SWEEP_NONE, 0.3f);
		bad.hazards[0].sweep = 7;
		const std::vector<uint8_t> bb = bad.capture_checkpoint();
		Battle bc; setup(bc, SWEEP_NONE, 0.3f, false);
		CHECK(bb.empty() || !bc.restore_checkpoint(bb.data(), bb.size()), "途中保存：知らない流され方の値は読まない");
	}
	std::printf(fails == 0 ? "ALL OK\n" : "FAILED %d\n", fails);
	return fails == 0 ? 0 : 1;
}
