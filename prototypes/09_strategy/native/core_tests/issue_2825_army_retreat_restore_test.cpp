// #2825：途中保存を読み戻しても、全軍の撤退（rules.vt.army_retreat）の陣営ごとの閾値が残り、撤退が起きる。
//   ふつうの読み戻しと、地図切替の後の読み戻しで作る新しい計算（adopt_registered、#2817）の両方。
//   自作の平らな地図と自作の兵種だけを使う（classic_battle_test の全軍の撤退と同じ組み）。
#include <cstdio>
#include <vector>
#define private public
#include "battle_core.h"
#undef private

using namespace vx;

static const int W = 32, H = 32;
static int fails = 0;
static void check(bool ok, const char *label) { printf("%s %s\n", ok ? "ok" : "NG", label); fails += !ok; }

static void flat(Battle &b) {
	const int n = W * H;
	b.set_map(W, H, std::vector<int>(n, 0), std::vector<uint8_t>(n, 1), std::vector<int>(n, 10), std::vector<uint32_t>(n));
	b.auto_team[0] = b.auto_team[1] = false;
	b.rules.vt.enabled = true;
	b.rules.vt.army_retreat = true;
	b.rules.vt.army_kosen = 100.0f;
	b.rules.vt.army_review_frames = 1.0f;
}

static UnitType idle_type(float strength) {
	UnitType t; t.hp = 1000; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f;
	t.vt.action_speed = 0; t.army_strength = strength;
	return t;
}

// 開始の直後（まだ見直していない）。強い敵は後から呼ばずに最初から置き、tick 0 で保存する。
static void make(Battle &b, int &me) {
	flat(b);
	const int tw = b.add_unit_type(idle_type(10));
	const int ts = b.add_unit_type(idle_type(100));
	b.begin(5);
	me = b.squads[b.add_squad(0, tw, Vec2(5.5f, 5.5f), Vec2(1, 0))].leader;
	b.add_squad(1, ts, Vec2(20.5f, 5.5f), Vec2(-1, 0));
	b.finish_setup();
}

int main() {
	int me = -1;
	Battle a; make(a, me);
	const auto threshold = a.army_retreat_at;
	const std::vector<uint8_t> saved = a.capture_checkpoint();
	check(!saved.empty(), "保存できる");
	// ふつうの読み戻し（同じ組みの戦闘へ）。
	Battle c; make(c, me);
	check(c.restore_checkpoint(saved.data(), saved.size()), "読み戻せる");
	check(c.army_retreat_at == threshold, "ふつうの読み戻しで閾値が残る");
	c.step();
	check(c.army_retreating[0] && c.units[me].retreating, "読み戻した戦闘でも全軍の撤退が起きる");
	// 地図切替の後の読み戻しで作る新しい計算：開始時の状態を空の計算へ読み、今の戦闘から写す。
	Battle fresh;
	check(fresh.restore_checkpoint(saved.data(), saved.size()), "新しい計算へ読める");
	fresh.adopt_registered(a);
	check(fresh.army_retreat_at == threshold, "新しい計算へ閾値を写す");
	printf("%s\n", fails ? "NG" : "ok all");
	return fails ? 1 : 0;
}
