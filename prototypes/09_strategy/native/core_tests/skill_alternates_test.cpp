// #1112：1人に複数の技（新方式の技、UnitType::skill_alternates）の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/skill_alternates_test.cpp battle_*.cpp classic_core.cpp -o /tmp/sat && /tmp/sat
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 確かめること：
//   - set_unit_type_skill_alternates の受け付け（原作式・回復・補助・自分・範囲外は断る。原作式の型には付けない）
//   - 攻撃するときは 自分の技 → 一覧の順に見て、届いて使える最初の技を使う（原作 §5.1 と同じ選び方）
//   - 自分の技が届かなくても、ほかの技が届けば立ち止まって撃つ
//   - 作者の条件（SkillCastGate）で断られた技は飛ばして次を使う
//   - 一覧の無い型は今までどおり（自分の技だけ）
//   - 途中保存から戻しても一覧が残る（型の記録には入らないので、登録した今の値を残す）
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <vector>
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
}

// 動かず攻撃もしない的
static UnitType target_type() {
	UnitType t; t.hp = 1000000; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 1000; t.reach = 0.1f;
	return t;
}

// 近接の技（届く距離 0.6）
static UnitType melee_type() {
	UnitType t; t.hp = 1000; t.atk = 10; t.def = 0; t.speed = 0; t.cooldown = 0.2f; t.reach = 0.6f;
	return t;
}

// 弾を飛ばさずすぐ当たる遠くの技（届く距離 reach）
static UnitType ranged_type(float reach, float atk = 7) {
	UnitType t = melee_type(); t.ranged = true; t.reach = reach; t.atk = atk;
	return t;
}

static int leader(Battle &b, int team, int type, Vec2 p) {
	const int s = b.add_squad(team, type, p, Vec2(1, 0));
	return b.squads[s].leader;
}

// 刻みを進め、unit が当てた EV_HIT の cast_profile を順に集める。
static std::vector<int> hits(Battle &b, int unit, int ticks, const SkillCastGate &casts = {}) {
	std::vector<int> out;
	for (int i = 0; i < ticks; i++) {
		b.step(nullptr, 0, {}, casts);
		for (const Event &e : b.events) if (e.type == EV_HIT && e.a == unit) out.push_back(e.cast_profile);
	}
	return out;
}

int main() {
	// ---- 1. 受け付け ----
	{
		Battle b; map(b);
		const int base = b.add_unit_type(melee_type());
		const int far = b.add_unit_type(ranged_type(5));
		UnitType heal = melee_type(); heal.ally_heal_amount = 5;
		const int healer = b.add_unit_type(heal);
		UnitType buff = melee_type(); buff.ally_buff.enabled = true;
		const int buffer = b.add_unit_type(buff);
		UnitType classic = melee_type(); classic.classic_skill = 0;
		const int classic_type = b.add_unit_type(classic);
		CHECK(b.set_unit_type_skill_alternates(base, {far}), "受け付け：新方式の攻撃の技は付けられる");
		CHECK(b.types[base].skill_alternates == std::vector<int>({far}), "受け付け：一覧が入る");
		CHECK(!b.set_unit_type_skill_alternates(base, {base}), "受け付け：自分は入れられない");
		CHECK(!b.set_unit_type_skill_alternates(base, {99}) && !b.set_unit_type_skill_alternates(base, {-1}), "受け付け：範囲外は断る");
		CHECK(!b.set_unit_type_skill_alternates(base, {healer}) && !b.set_unit_type_skill_alternates(base, {buffer}),
				"受け付け：回復・補助の型は断る");
		CHECK(!b.set_unit_type_skill_alternates(base, {classic_type}), "受け付け：原作式の技の型は断る");
		CHECK(!b.set_unit_type_skill_alternates(classic_type, {far}), "受け付け：原作式の技を持つ型には付けない");
		CHECK(!b.set_unit_type_skill_alternates(-1, {far}), "受け付け：範囲外の型は断る");
		CHECK(b.types[base].skill_alternates == std::vector<int>({far}), "受け付け：断ったときは前の一覧のまま");
		CHECK(!b.set_unit_type_classic_alternates(base, {classic_type}), "受け付け：新方式の一覧がある型に原作式の一覧は付けない");
		CHECK(b.set_unit_type_skill_alternates(base, {}) && b.types[base].skill_alternates.empty(), "受け付け：空の一覧で外せる");
	}
	// ---- 2. 自分の技が届かなくても、ほかの技が届けば立ち止まって撃つ ----
	{
		Battle b; map(b);
		UnitType m = melee_type(); m.speed = 1.0f;
		const int base = b.add_unit_type(m);
		const int far = b.add_unit_type(ranged_type(5));
		const int tt = b.add_unit_type(target_type());
		CHECK(b.set_unit_type_skill_alternates(base, {far}), "遠くの技：付けられる");
		b.begin(1);
		const int a = leader(b, 0, base, Vec2(10, 10));
		leader(b, 1, tt, Vec2(13, 10));
		b.finish_setup();
		const Vec2 before = b.units[a].pos;
		const std::vector<int> got = hits(b, a, 60);
		bool all_far = !got.empty();
		for (int p : got) all_far = all_far && p == far;
		CHECK(all_far, "遠くの技：届かない近接の技の代わりに、届くほかの技を使う");
		CHECK(b.units[a].pos.distance_to(before) < 0.01f, "遠くの技：届くので歩かずに撃つ");
	}
	// ---- 3. 両方届くときは自分の技（一覧の先頭）を使う ----
	{
		Battle b; map(b);
		const int base = b.add_unit_type(melee_type());
		const int far = b.add_unit_type(ranged_type(5));
		const int tt = b.add_unit_type(target_type());
		b.set_unit_type_skill_alternates(base, {far});
		b.begin(1);
		const int a = leader(b, 0, base, Vec2(10, 10));
		leader(b, 1, tt, Vec2(10.9f, 10));
		b.finish_setup();
		const std::vector<int> got = hits(b, a, 60);
		bool all_own = !got.empty();
		for (int p : got) all_own = all_own && p < 0;
		CHECK(all_own, "並び順：両方届けば自分の技を使う");
	}
	// ---- 4. ほかの技どうしも並び順。届かない技は飛ばす ----
	{
		Battle b; map(b);
		const int base = b.add_unit_type(melee_type());
		const int mid = b.add_unit_type(ranged_type(2));
		const int far1 = b.add_unit_type(ranged_type(6));
		const int far2 = b.add_unit_type(ranged_type(6));
		const int tt = b.add_unit_type(target_type());
		b.set_unit_type_skill_alternates(base, {mid, far1, far2});
		b.begin(1);
		const int a = leader(b, 0, base, Vec2(10, 10));
		leader(b, 1, tt, Vec2(14, 10));
		b.finish_setup();
		const std::vector<int> got = hits(b, a, 60);
		bool all_first = !got.empty();
		for (int p : got) all_first = all_first && p == far1;
		CHECK(all_first, "並び順：届かない技を飛ばし、届く技のうち先にある技を使う");
	}
	// ---- 5. 作者の条件で断られた技は飛ばす ----
	{
		Battle b; map(b);
		const int base = b.add_unit_type(melee_type());
		const int far1 = b.add_unit_type(ranged_type(6));
		const int far2 = b.add_unit_type(ranged_type(6));
		const int tt = b.add_unit_type(target_type());
		b.set_unit_type_skill_alternates(base, {far1, far2});
		std::vector<uint8_t> gate(b.types.size(), 0);
		gate[far1] = 1;
		SkillCastGate casts;
		casts.enabled = gate.data();
		casts.count = gate.size();
		casts.evaluate = [](const Unit &, const Unit *, int, int) { return false; };
		b.begin(1);
		const int a = leader(b, 0, base, Vec2(10, 10));
		leader(b, 1, tt, Vec2(14, 10));
		b.finish_setup();
		const std::vector<int> got = hits(b, a, 60, casts);
		bool all_second = !got.empty();
		for (int p : got) all_second = all_second && p == far2;
		CHECK(all_second, "作者の条件：断られた技を飛ばして次の技を使う");
	}
	// ---- 6. 一覧の無い型は今までどおり（届かなければ撃たない） ----
	{
		Battle b; map(b);
		const int base = b.add_unit_type(melee_type());
		b.add_unit_type(ranged_type(5));
		const int tt = b.add_unit_type(target_type());
		b.begin(1);
		const int a = leader(b, 0, base, Vec2(10, 10));
		leader(b, 1, tt, Vec2(13, 10));
		b.finish_setup();
		CHECK(hits(b, a, 60).empty(), "一覧なし：届かない近接の技だけなので撃たない");
	}
	// ---- 7. 途中保存から戻しても一覧が残る ----
	{
		Battle b; map(b);
		const int base = b.add_unit_type(melee_type());
		const int far = b.add_unit_type(ranged_type(5));
		const int tt = b.add_unit_type(target_type());
		b.set_unit_type_skill_alternates(base, {far});
		b.begin(1);
		leader(b, 0, base, Vec2(10, 10));
		leader(b, 1, tt, Vec2(13, 10));
		b.finish_setup();
		hits(b, 0, 5);
		const std::vector<uint8_t> saved = b.capture_checkpoint();
		CHECK(b.restore_checkpoint(saved.data(), saved.size()), "途中保存：戻せる");
		CHECK(b.types[base].skill_alternates == std::vector<int>({far}), "途中保存：戻した後もほかの技の一覧が残る");
	}
	std::printf(fails ? "失敗 %d\n" : "全部 ok\n", fails);
	return fails ? 1 : 0;
}
