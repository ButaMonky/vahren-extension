// #1359 個別の能力の加算（add_hp / add_atk / add_def / add_speed）と途中保存の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/unit_growth_test.cpp battle_*.cpp classic_core.cpp -o /tmp/ug && /tmp/ug
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 加算で与えるダメージ・受けるダメージ・最大体力・速さが変わること、加算 0 なら従来と同じ結果、
// 途中保存の往復で加算が残ること、加算の無い戦闘は従来の版（27 以下）で保存され 0 で読めることを確かめる。
#define private public
#include "battle_core.h"
#undef private
#include <cmath>
#include <cstdio>
#include <cstring>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

struct Setup { int attacker = -1, target = -1; };

// 動かない的と、隣で殴る兵を1体ずつ置く。乱数の揺れは 0 にする。
static Setup build(Battle &b, float atk_add, float def_add, float hp_add = 0) {
	const int W = 16, H = 16;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0.0f;
	UnitType fighter; fighter.hp = 100; fighter.atk = 20; fighter.def = 0; fighter.reach = 1.5f; fighter.cooldown = 1; fighter.speed = 2;
	UnitType dummy; dummy.hp = 1000; dummy.atk = 0; dummy.def = 5; dummy.speed = 0; dummy.cooldown = 100;
	const int tf = b.add_unit_type(fighter), td = b.add_unit_type(dummy);
	b.begin(7);
	const int sa = b.add_squad(0, tf, Vec2(6, 8), Vec2(1, 0));
	const int sd = b.add_squad(1, td, Vec2(7, 8), Vec2(-1, 0));
	Setup s{b.squads[sa].leader, b.squads[sd].leader};
	if (atk_add != 0 || hp_add != 0) CHECK(b.set_unit_growth(s.attacker, hp_add, atk_add, 0, 0), "攻め手へ加算を渡せる");
	if (def_add != 0) CHECK(b.set_unit_growth(s.target, 0, 0, def_add, 0), "的へ防御の加算を渡せる");
	b.finish_setup();
	return s;
}

// 的が受けた合計ダメージ。
static float damage_after(float atk_add, float def_add, int ticks) {
	Battle b;
	const Setup s = build(b, atk_add, def_add);
	for (int i = 0; i < ticks && b.winner == -1; i++) b.step();
	return 1000.0f - b.units[s.target].hp;
}

int main() {
	const float plain = damage_after(0, 0, 120);
	const float plain_again = damage_after(0, 0, 120);
	const float stronger = damage_after(10, 0, 120);
	const float guarded = damage_after(0, 5, 120);
	std::printf("plain=%g stronger=%g guarded=%g\n", plain, stronger, guarded);
	CHECK(plain > 0 && plain == plain_again, "加算なしは同じ結果");
	// 1発の基礎は (20-5)=15。攻撃+10 で (30-5)=25、防御+5 で (20-10)=10。
	CHECK(stronger > plain * 1.5f, "攻撃の加算で与えるダメージが増える");
	CHECK(guarded < plain * 0.8f, "防御の加算で受けるダメージが減る");

	{
		Battle b;
		const Setup s = build(b, 0, 0);
		Unit &u = b.units[s.attacker];
		CHECK(u.max_hp == 100 && u.hp == 100, "加算前は兵種の体力");
		u.hp = 60;
		CHECK(b.set_unit_growth(s.attacker, 30, 0, 0, 0) && u.max_hp == 130 && u.hp == 90, "最大体力が増えたら増えた分だけ体力も足す");
		CHECK(b.set_unit_growth(s.attacker, 30, 4, 0, 0) && u.max_hp == 130 && u.hp == 90 && u.add_atk == 4, "置き換え（同じ体力なら体力はそのまま）");
		CHECK(b.set_unit_growth(s.attacker, -50, 0, 0, 0) && u.max_hp == 50 && u.hp == 50, "最大体力が減るなら頭打ち");
		CHECK(!b.set_unit_growth(s.attacker, -100, 0, 0, 0) && u.max_hp == 50, "最大体力が1未満になる加算は拒否");
		CHECK(!b.set_unit_growth(s.attacker, NAN, 0, 0, 0) && !b.set_unit_growth(999, 0, 0, 0, 0), "数でない値・無い番号は拒否");
	}

	{
		// 速さの加算で同じ刻みに進む距離が増える（移動の命令で15刻み進める）。
		float moved[2];
		for (int k = 0; k < 2; k++) {
			Battle b;
			const int W = 16, H = 16;
			std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
			std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
			b.set_map(W, H, hts, walk, mc, te);
			UnitType runner; runner.hp = 100; runner.speed = 2; runner.cooldown = 1;
			UnitType dummy; dummy.hp = 100; dummy.atk = 0; dummy.speed = 0; dummy.cooldown = 100;
			const int tr = b.add_unit_type(runner), td = b.add_unit_type(dummy);
			b.begin(3);
			const int sr = b.add_squad(0, tr, Vec2(2, 2), Vec2(0, 1));
			b.add_squad(1, td, Vec2(14, 14), Vec2(-1, 0));
			const int id = b.squads[sr].leader;
			if (k == 1) b.set_unit_growth(id, 0, 0, 0, 2);
			b.finish_setup();
			const Vec2 start = b.units[id].pos;
			b.order_move(sr, Vec2(2, 13));
			for (int i = 0; i < 60; i++) b.step();
			moved[k] = (b.units[id].pos - start).length();
		}
		std::printf("move plain=%g fast=%g\n", moved[0], moved[1]);
		CHECK(moved[1] > moved[0] * 1.5f, "速さの加算で進む距離が増える");
	}

	{
		// 途中保存の往復。加算のある戦闘は版28、無い戦闘は従来の版で保存し、0 で読む。
		Battle b;
		const Setup s = build(b, 7, 3, 20);
		for (int i = 0; i < 10; i++) b.step();
		const std::vector<uint8_t> bytes = b.capture_checkpoint();
		uint32_t version = 0;
		if (bytes.size() > 8) std::memcpy(&version, bytes.data() + 4, 4);
		CHECK(!bytes.empty() && version == 28, "加算のある戦闘は版28で保存");
		Battle r;
		CHECK(r.restore_checkpoint(bytes.data(), bytes.size()), "版28を読める");
		const Unit &a = r.units[s.attacker];
		CHECK(a.add_hp == 20 && a.add_atk == 7 && a.add_def == 0 && r.units[s.target].add_def == 3 && a.max_hp == 120,
				"往復で加算と最大体力が残る");
		for (int i = 0; i < 60; i++) { b.step(); r.step(); }
		CHECK(b.units[s.target].hp == r.units[s.target].hp, "復元後も同じ進み方");

		Battle p;
		build(p, 0, 0);
		const std::vector<uint8_t> old_bytes = p.capture_checkpoint();
		uint32_t old_version = 0;
		if (old_bytes.size() > 8) std::memcpy(&old_version, old_bytes.data() + 4, 4);
		CHECK(!old_bytes.empty() && old_version <= 27, "加算の無い戦闘は従来の版で保存");
		Battle q;
		CHECK(q.restore_checkpoint(old_bytes.data(), old_bytes.size()) && q.units[0].add_hp == 0 && q.units[0].add_atk == 0
				&& q.units[1].add_def == 0 && q.units[1].add_speed == 0, "古い版は加算 0 で読む");
	}
	std::printf(fails ? "FAIL\n" : "ok\n");
	return fails;
}
