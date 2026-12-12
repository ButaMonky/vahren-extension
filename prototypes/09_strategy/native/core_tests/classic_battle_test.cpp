// #1493 段階2b：原作式の技を戦闘（Battle）につないだときの C++ 単体試験。自作の数値だけを使う。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/classic_battle_test.cpp classic_core.cpp battle_core.cpp battle_checkpoint.cpp -o /tmp/cbt && /tmp/cbt
// 弾が飛んで当たる・新方式の式でダメージ・range_min より近いと撃たない・1秒100コマの換算・弾の無い時は数えない。
#define private public
#include "battle_core.h"
#undef private
#include <cmath>
#include <cstdio>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 32, H = 32;

static void map(Battle &b) {
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0.0f;
	b.auto_team[0] = b.auto_team[1] = false;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f;
	b.set_vt_rules(v);
}

static UnitType idle_type(float hp) {
	UnitType t; t.hp = hp; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f;
	t.vt.action_speed = 0;
	return t;
}

static int leader(Battle &b, int team, int type, Vec2 p) {
	const int s = b.add_squad(team, type, p, Vec2(1, 0));
	return b.squads[s].leader;
}

static int hits_by(const Battle &b, int a, float *sum) {
	int n = 0;
	for (const Event &e : b.events) if (e.type == EV_HIT && e.a == a) { n++; if (sum) *sum += e.value; }
	return n;
}

// 矢（10 px/コマ、range 320）。str attack 100%。
static ClassicPart arrow() {
	ClassicPart p; p.func = CLASSIC_MISSILE; p.has_str = true; p.vt.str_type = VT_STR_ATTACK; p.vt.str_pct = 100;
	p.speed = 10; p.range = 320; p.w = 8; p.h = 8;
	return p;
}

struct Setup { Battle b; int archer = -1, foe = -1; };

static void setup(Setup &s, float distance_tiles, float range_min_px) {
	Battle &b = s.b; map(b);
	UnitType a = idle_type(1000); a.atk = 30; a.reach = 10; a.ranged = true; a.vt.action_speed = 4000;   // 毎刻み技を使える
	const int ta = b.add_unit_type(a);
	UnitType f = idle_type(1000); f.def = 10;
	const int tf = b.add_unit_type(f);
	const int part = b.add_classic_part(arrow());
	const int skill = b.add_classic_skill(part);
	CHECK(b.set_unit_type_classic_skill(ta, skill, range_min_px, 320), "兵種に原作式の技を持たせる");
	b.begin(7);
	s.archer = leader(b, 0, ta, Vec2(5.5f, 5.5f));
	s.foe = leader(b, 1, tf, Vec2(5.5f + distance_tiles, 5.5f));
	b.finish_setup();
	b.units[s.archer].target = s.foe;
}

int main() {
	{   // 弾が飛んで当たる。ダメージは新方式の式（30 − 10 = 20、乱数は 1.0 に固定）。
		Setup s; setup(s, 4.0f, 0);
		float sum = 0; int hits = 0, first_hit_tick = -1;
		for (int i = 0; i < 30 && first_hit_tick < 0; i++) {
			s.b.step();
			if (hits_by(s.b, s.archer, &sum) > 0) { first_hit_tick = s.b.tick; hits++; }
		}
		CHECK(first_hit_tick > 0, "原作式の矢が当たる");
		CHECK(std::fabs(sum - 20.0f) < 0.01f, "ダメージは新方式の式（攻撃30 − 守り10）");
		// 4マス＝128px。当たりは 8px の四角と半径 16px の円：128−4−16=108px → 11コマ目。30刻み/秒で 11コマ ≒ 4刻み。
		CHECK(first_hit_tick >= 3 && first_hit_tick <= 6, "1秒100コマの換算で、4マス先へ数刻みで届く");
	}
	{   // range_min より近いと撃たない（待ちも減らさない）。
		Setup s; setup(s, 1.0f, 64);
		for (int i = 0; i < 20; i++) s.b.step();
		CHECK(s.b.classic.shots.empty() && hits_by(s.b, s.archer, nullptr) == 0, "range_min より近い相手には撃たない");
	}
	{   // 弾の無い時間はコマを数えない：届かない所で 90 刻み待った後に撃っても、一度に何百コマも進まない。
		Setup s; setup(s, 20.0f, 0);
		for (int i = 0; i < 90; i++) s.b.step();
		CHECK(s.b.tick == 90 && s.b.classic.shots.empty(), "届かない間は撃たない");
		s.b.units[s.foe].pos = Vec2(5.5f + 8.0f, 5.5f);
		for (int i = 0; i < 40 && s.b.classic.shots.empty(); i++) s.b.step();
		const bool moved_little = !s.b.classic.shots.empty() && s.b.classic.shots[0].travel <= 40.0f;
		CHECK(moved_little, "待った後の最初の弾は、その刻みの分（3〜4コマ）しか進まない");
	}
	{   // 途中保存（版33。版32の原作式の弾に、新方式の状態の値 #1579 を足した版）：飛んでいる弾と型の技の番号が、読み戻した後も同じ。
		Setup s; setup(s, 8.0f, 0);
		for (int i = 0; i < 40 && s.b.classic.shots.empty(); i++) s.b.step();
		CHECK(!s.b.classic.shots.empty(), "途中保存の前に弾が飛んでいる");
		const std::vector<uint8_t> saved = s.b.capture_checkpoint();
		CHECK(saved.size() > 8 && saved[4] == 33, "原作式の技のある新方式の戦闘は版33で保存する");
		const float travel = s.b.classic.shots[0].travel;
		const int count = (int)s.b.classic.shots.size();
		for (int i = 0; i < 20; i++) s.b.step();
		CHECK(s.b.restore_checkpoint(saved.data(), saved.size()), "版33を読み戻せる");
		CHECK((int)s.b.classic.shots.size() == count && std::fabs(s.b.classic.shots[0].travel - travel) < 1e-4f, "飛んでいた弾が戻る");
		CHECK(s.b.types[s.b.units[s.archer].type].classic_skill == 0, "型の技の番号が残る");
		float sum = 0;
		for (int i = 0; i < 30; i++) s.b.step();
		CHECK(hits_by(s.b, s.archer, &sum) >= 0 && !s.b.classic_book.parts.empty(), "読み戻した後も部品の表がある");
		Battle other; map(other); other.add_unit_type(idle_type(1)); other.add_unit_type(idle_type(1));
		CHECK(!other.restore_checkpoint(saved.data(), saved.size()), "別の戦闘には読まない");
	}
	std::printf(fails ? "FAILED %d\n" : "ALL OK\n", fails);
	return fails ? 1 : 0;
}
